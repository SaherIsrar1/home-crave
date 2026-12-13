-- Riders: a chef adds a rider by e-mail, assigns delivery orders, and the rider's position is shared
-- with the customer and the chef only while the order is out for delivery.

create table public.seller_riders (
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  rider_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (seller_id, rider_id)
);
create index idx_seller_riders_rider on public.seller_riders(rider_id);
alter table public.seller_riders enable row level security;
create policy "riders: chef or rider reads" on public.seller_riders for select to authenticated
  using (seller_id = (select public.my_seller_id()) or rider_id = (select auth.uid()) or (select public.is_admin()));
revoke all on public.seller_riders from anon, authenticated;
grant select on public.seller_riders to authenticated;
grant select, insert, update, delete on public.seller_riders to service_role;

alter table public.orders
  add column rider_id uuid references public.profiles(id) on delete set null,
  add column rider_name text,
  add column rider_phone text;
create index idx_orders_rider on public.orders(rider_id);

create table public.rider_locations (
  order_id uuid primary key references public.orders(id) on delete cascade,
  rider_id uuid not null references public.profiles(id) on delete cascade,
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  updated_at timestamptz not null default now()
);
create index idx_rider_locations_rider on public.rider_locations(rider_id);
alter table public.rider_locations enable row level security;

-- The assigned rider is now one of the people on an order.
create or replace function public.is_order_party(p_order uuid) returns boolean language sql stable security definer set search_path = public as $f$
  select exists (select 1 from public.orders o where o.id = p_order
    and (o.customer_id = auth.uid() or o.rider_id = auth.uid() or o.seller_id = (select id from public.seller_profiles where user_id = auth.uid())));
$f$;
create policy "orders: assigned rider reads" on public.orders for select to authenticated using (rider_id = (select auth.uid()));
create policy "rider location: order parties read" on public.rider_locations for select to authenticated
  using ((select public.is_order_party(order_id)) or (select public.is_admin()));
revoke all on public.rider_locations from anon, authenticated;
grant select on public.rider_locations to authenticated;
grant select, insert, update, delete on public.rider_locations to service_role;
alter publication supabase_realtime add table public.rider_locations;

-- Sign-up: customer, seller or rider (never admin).
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $f$
declare r public.user_role := 'customer'; ref uuid; mycode text; st public.app_settings; wc text;
begin
  if new.raw_user_meta_data ->> 'intended_role' = 'seller'
     and (select seller_signup_open from public.app_settings where id = 1) then r := 'seller';
  elsif new.raw_user_meta_data ->> 'intended_role' = 'rider' then r := 'rider';
  end if;
  mycode := upper(substr(md5(new.id::text || random()::text), 1, 6));
  if r = 'customer' and coalesce(new.raw_user_meta_data ->> 'referral_code', '') <> '' then
    select id into ref from public.profiles where referral_code = upper(trim(new.raw_user_meta_data ->> 'referral_code')) and role = 'customer';
  end if;
  insert into public.profiles (id, full_name, email, phone, role, referral_code, referred_by)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 120), new.email,
          left(coalesce(new.raw_user_meta_data ->> 'phone', ''), 30), r, mycode, ref);
  if ref is not null then
    select * into st from public.app_settings where id = 1;
    wc := 'FRIEND' || mycode;
    insert into public.promo_codes (code, amount_off, min_order, max_uses, owner_id) values (wc, st.referral_reward, st.referral_min_order, 1, new.id);
    perform public.app_notify(new.id, 'reward', 'Welcome gift', 'Use code ' || wc || ' for Rs. ' || st.referral_reward || ' off your first order.', null);
  end if;
  return new;
end;
$f$;

-- ---------- chef: manage riders ----------
create function public.add_rider(p_email text) returns void language plpgsql security definer set search_path = public as $f$
declare sid uuid := public.my_seller_id(); p public.profiles;
begin
  if sid is null or (select approval_status from public.seller_profiles where id = sid) <> 'approved' then
    raise exception 'Only an approved chef can add riders' using errcode = '42501';
  end if;
  select * into p from public.profiles where lower(email) = lower(trim(p_email)) and role = 'rider';
  if p.id is null then raise exception 'No rider account has this e-mail. Ask the rider to register as a rider first.'; end if;
  if p.account_status <> 'active' then raise exception 'This rider account is suspended'; end if;
  insert into public.seller_riders (seller_id, rider_id) values (sid, p.id) on conflict do nothing;
  perform public.app_notify(p.id, 'rider_added', 'You can now deliver',
    (select business_name from public.seller_profiles where id = sid) || ' added you as a rider.', null);
end;
$f$;

create function public.remove_rider(p_rider uuid) returns void language plpgsql security definer set search_path = public as $f$
declare sid uuid := public.my_seller_id();
begin
  if sid is null then raise exception 'Not allowed' using errcode = '42501'; end if;
  if exists (select 1 from public.orders where seller_id = sid and rider_id = p_rider and status = 'out_for_delivery') then
    raise exception 'This rider is delivering an order right now';
  end if;
  update public.orders set rider_id = null, rider_name = null, rider_phone = null
    where seller_id = sid and rider_id = p_rider and status in ('pending', 'accepted', 'preparing');
  delete from public.seller_riders where seller_id = sid and rider_id = p_rider;
end;
$f$;

create function public.my_riders() returns table (rider_id uuid, full_name text, phone text, email text)
language sql stable security definer set search_path = public as $f$
  select p.id, p.full_name, p.phone, p.email from public.seller_riders r join public.profiles p on p.id = r.rider_id
  where r.seller_id = public.my_seller_id() and p.account_status = 'active' order by p.full_name;
$f$;

create function public.assign_rider(p_order uuid, p_rider uuid) returns void language plpgsql security definer set search_path = public as $f$
declare o public.orders; p public.profiles; sid uuid := public.my_seller_id();
begin
  select * into o from public.orders where id = p_order for update;
  if o.id is null or sid is null or o.seller_id <> sid then raise exception 'Not allowed' using errcode = '42501'; end if;
  if o.fulfilment <> 'delivery' then raise exception 'This is a pickup order'; end if;
  if o.status not in ('accepted', 'preparing') then raise exception 'A rider can be chosen after accepting and before the food leaves'; end if;
  select pr.* into p from public.seller_riders r join public.profiles pr on pr.id = r.rider_id
    where r.seller_id = sid and r.rider_id = p_rider and pr.account_status = 'active';
  if p.id is null then raise exception 'Add this person as your rider first'; end if;
  update public.orders set rider_id = p.id, rider_name = p.full_name, rider_phone = p.phone, updated_at = now() where id = o.id;
  perform public.app_notify(p.id, 'rider_assigned', 'New delivery', 'Order #' || o.order_no || ' is yours. Rs. ' || o.total || ' to collect.', o.id);
end;
$f$;

-- ---------- rider: share position ----------
create function public.update_rider_location(p_order uuid, p_lat double precision, p_lng double precision) returns void
language plpgsql security definer set search_path = public as $f$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order;
  if o.id is null or o.rider_id is distinct from auth.uid() then raise exception 'Not your delivery' using errcode = '42501'; end if;
  if o.status <> 'out_for_delivery' then raise exception 'This order is not out for delivery'; end if;
  insert into public.rider_locations (order_id, rider_id, lat, lng) values (o.id, auth.uid(), p_lat, p_lng)
  on conflict (order_id) do update set rider_id = excluded.rider_id, lat = excluded.lat, lng = excluded.lng, updated_at = now();
end;
$f$;

-- The position is deleted as soon as the delivery is over.
create function public.drop_rider_location() returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if new.status <> 'out_for_delivery' then delete from public.rider_locations where order_id = new.id; end if;
  return new;
end;
$f$;
create trigger orders_drop_rider_location after update of status on public.orders for each row execute function public.drop_rider_location();

revoke execute on function public.add_rider(text), public.remove_rider(uuid), public.my_riders(), public.assign_rider(uuid, uuid),
  public.update_rider_location(uuid, double precision, double precision), public.drop_rider_location() from public, anon, authenticated;
grant execute on function public.add_rider(text), public.remove_rider(uuid), public.my_riders(), public.assign_rider(uuid, uuid),
  public.update_rider_location(uuid, double precision, double precision) to authenticated;

-- set_order_status: as before, and the assigned rider may start and finish the delivery.
create or replace function public.set_order_status(p_order_id uuid, p_status public.order_status, p_reason text default '')
returns public.orders language plpgsql security definer set search_path = public as $f$
declare o public.orders; sp public.seller_profiles; is_cust boolean; is_sell boolean; is_ride boolean; ok boolean := false; old public.order_status;
        ref uuid; st public.app_settings; rc text;
begin
  select * into o from public.orders where id = p_order_id for update;
  if o.id is null then raise exception 'Order not found'; end if;
  select * into sp from public.seller_profiles where id = o.seller_id;
  is_cust := o.customer_id = auth.uid(); is_sell := sp.user_id = auth.uid(); is_ride := coalesce(o.rider_id = auth.uid(), false);
  if not (is_cust or is_sell or is_ride) then raise exception 'Not allowed' using errcode = '42501'; end if;
  if is_cust then
    ok := (o.status = 'pending' and p_status = 'cancelled');
  elsif is_sell then
    ok := (o.status = 'pending' and p_status in ('accepted', 'rejected'))
       or (o.status = 'accepted' and p_status = 'preparing')
       or (o.status = 'preparing' and ((o.fulfilment = 'pickup' and p_status = 'ready_for_pickup') or (o.fulfilment = 'delivery' and p_status = 'out_for_delivery')))
       or (o.status in ('ready_for_pickup', 'out_for_delivery') and p_status = 'completed');
  else
    ok := (o.fulfilment = 'delivery' and o.status = 'preparing' and p_status = 'out_for_delivery')
       or (o.status = 'out_for_delivery' and p_status = 'completed');
  end if;
  if not ok then raise exception 'That change is not allowed for this order'; end if;
  old := o.status;
  update public.orders set status = p_status, updated_at = now(),
    payment_status = case when p_status = 'completed' then 'paid' else payment_status end where id = o.id returning * into o;
  insert into public.order_status_history (order_id, old_status, new_status, changed_by, reason) values (o.id, old, p_status, auth.uid(), left(coalesce(p_reason, ''), 200));
  if p_status = 'completed' then
    insert into public.commission_ledger (seller_id, order_id, commission_amount) values (o.seller_id, o.id, o.commission_amount) on conflict (order_id) do nothing;
    select referred_by into ref from public.profiles where id = o.customer_id;
    if ref is not null and not exists (select 1 from public.orders x where x.customer_id = o.customer_id and x.status = 'completed' and x.id <> o.id) then
      select * into st from public.app_settings where id = 1;
      rc := 'THANKS' || upper(substr(md5(random()::text || o.id::text), 1, 6));
      insert into public.promo_codes (code, amount_off, min_order, max_uses, owner_id) values (rc, st.referral_reward, st.referral_min_order, 1, ref);
      perform public.app_notify(ref, 'reward', 'Your friend ordered!', 'Use code ' || rc || ' for Rs. ' || st.referral_reward || ' off.', null);
    end if;
  end if;
  if is_cust then
    perform public.app_notify(sp.user_id, 'order_cancelled', 'Order cancelled', '#' || o.order_no || ' was cancelled by the customer', o.id);
    if o.rider_id is not null then perform public.app_notify(o.rider_id, 'order_cancelled', 'Delivery cancelled', '#' || o.order_no || ' was cancelled', o.id); end if;
  else
    perform public.app_notify(o.customer_id, 'order_' || p_status::text,
      case p_status when 'accepted' then 'Order accepted' when 'rejected' then 'Order rejected' when 'preparing' then 'Your food is being prepared'
        when 'ready_for_pickup' then 'Ready for pickup' when 'out_for_delivery' then 'Out for delivery' else 'Order completed' end,
      sp.business_name || '  -  #' || o.order_no || case when p_status = 'out_for_delivery' and o.rider_name is not null then '  -  track ' || o.rider_name || ' on the map' else '' end, o.id);
    if is_ride then
      perform public.app_notify(sp.user_id, 'order_' || p_status::text, case p_status when 'completed' then 'Order delivered' else 'Rider is on the way' end,
        coalesce(o.rider_name, 'Your rider') || '  -  #' || o.order_no, o.id);
    end if;
  end if;
  return o;
end;
$f$;
