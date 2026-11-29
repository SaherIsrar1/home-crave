-- Scheduled orders, daily portion limits and promo codes.

-- ---------- columns ----------
alter table public.food_items add column daily_limit int check (daily_limit is null or daily_limit between 1 and 500);
alter table public.orders
  add column scheduled_for timestamptz,
  add column discount numeric(12,2) not null default 0,
  add column promo_code text;

-- ---------- promo codes (admin only) ----------
create table public.promo_codes (
  code text primary key check (code = upper(code) and length(code) between 3 and 20),
  percent_off int check (percent_off between 1 and 100),
  amount_off numeric(10,2) check (amount_off > 0),
  min_order numeric(10,2) not null default 0,
  max_uses int check (max_uses is null or max_uses > 0),
  expires_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  check ((percent_off is not null) <> (amount_off is not null))
);
alter table public.promo_codes enable row level security;
create policy "promos: admin all" on public.promo_codes for all to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
grant select, insert, update, delete on public.promo_codes to authenticated;
grant select, insert, update, delete on public.promo_codes to service_role;

-- Returns the discount for a code, or raises a readable error. Internal helper.
create function public.promo_discount(p_code text, p_subtotal numeric, p_customer uuid) returns numeric
language plpgsql security definer set search_path = public as $f$
declare pc public.promo_codes; used int; d numeric;
begin
  select * into pc from public.promo_codes where code = upper(trim(p_code));
  if pc.code is null or not pc.active then raise exception 'This promo code is not valid'; end if;
  if pc.expires_at is not null and pc.expires_at < now() then raise exception 'This promo code has expired'; end if;
  if p_subtotal < pc.min_order then raise exception 'This code needs an order of at least Rs. %', pc.min_order; end if;
  if exists (select 1 from public.orders where customer_id = p_customer and promo_code = pc.code and status not in ('cancelled', 'rejected')) then
    raise exception 'You already used this promo code';
  end if;
  if pc.max_uses is not null then
    select count(*) into used from public.orders where promo_code = pc.code and status not in ('cancelled', 'rejected');
    if used >= pc.max_uses then raise exception 'This promo code has been used up'; end if;
  end if;
  d := case when pc.percent_off is not null then round(p_subtotal * pc.percent_off / 100, 2) else pc.amount_off end;
  return least(d, p_subtotal);
end;
$f$;
revoke execute on function public.promo_discount(text, numeric, uuid) from public, anon, authenticated;

-- What the checkout screen calls to preview a code.
create function public.check_promo(p_code text, p_subtotal numeric) returns numeric
language plpgsql security definer set search_path = public as $f$
begin
  if auth.uid() is null then raise exception 'Sign in first' using errcode = '42501'; end if;
  return public.promo_discount(p_code, p_subtotal, auth.uid());
end;
$f$;
revoke execute on function public.check_promo(text, numeric) from public, anon;
grant execute on function public.check_promo(text, numeric) to authenticated;

-- ---------- daily portions ----------
create function public.food_sold_on(p_food uuid, p_day date) returns int
language sql stable security definer set search_path = public as $f$
  select coalesce(sum(oi.quantity), 0)::int
  from public.order_items oi join public.orders o on o.id = oi.order_id
  where oi.food_item_id = p_food and o.status not in ('cancelled', 'rejected')
    and (coalesce(o.scheduled_for, o.created_at) at time zone 'Asia/Karachi')::date = p_day;
$f$;
revoke execute on function public.food_sold_on(uuid, date) from public, anon, authenticated;

-- Portions left today for every limited item of an approved seller.
create function public.food_availability() returns table (food_item_id uuid, remaining int)
language sql stable security definer set search_path = public as $f$
  select f.id, greatest(0, f.daily_limit - public.food_sold_on(f.id, (now() at time zone 'Asia/Karachi')::date))
  from public.food_items f join public.seller_profiles s on s.id = f.seller_id
  where f.daily_limit is not null and s.approval_status = 'approved';
$f$;
revoke execute on function public.food_availability() from public, anon;
grant execute on function public.food_availability() to authenticated;

-- ---------- create_order: final version ----------
drop function public.create_order(uuid, public.fulfilment_type, jsonb, jsonb, uuid, text);
create function public.create_order(p_seller_id uuid, p_fulfilment public.fulfilment_type, p_items jsonb, p_address jsonb, p_zone_id uuid, p_notes text,
                                    p_scheduled timestamptz default null, p_promo text default null)
returns public.orders language plpgsql security definer set search_path = public as $f$
declare me public.profiles; sp public.seller_profiles; st public.app_settings; o public.orders; it jsonb; fi public.food_items;
        zn public.seller_delivery_zones; qty int; sub numeric := 0; fee numeric := 0; zname text; pend int; dist double precision;
        disc numeric := 0; eff timestamptz; lt time; day date; sold int; promo text;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null or me.role <> 'customer' then raise exception 'Only customers can place orders' using errcode = '42501'; end if;
  if me.account_status <> 'active' then raise exception 'Your account is suspended'; end if;
  select * into st from public.app_settings where id = 1;
  if not st.ordering_open then raise exception 'Ordering is paused right now'; end if;
  select * into sp from public.seller_profiles where id = p_seller_id;
  if sp.id is null or sp.approval_status <> 'approved' then raise exception 'This seller is not available'; end if;
  if not sp.open_status then raise exception 'This seller is closed right now'; end if;

  if p_scheduled is null then
    if not public.seller_open_now(sp) then
      raise exception 'This kitchen is closed now. Opening hours: % - %', to_char(sp.opens_at, 'HH12:MI AM'), to_char(sp.closes_at, 'HH12:MI AM');
    end if;
    eff := now();
  else
    if p_scheduled < now() + interval '30 minutes' then raise exception 'Choose a time at least 30 minutes from now'; end if;
    if p_scheduled > now() + interval '7 days' then raise exception 'You can schedule up to 7 days ahead'; end if;
    lt := (p_scheduled at time zone 'Asia/Karachi')::time;
    if not (case when sp.opens_at <= sp.closes_at then lt between sp.opens_at and sp.closes_at else lt >= sp.opens_at or lt <= sp.closes_at end) then
      raise exception 'The kitchen is closed at that time. Opening hours: % - %', to_char(sp.opens_at, 'HH12:MI AM'), to_char(sp.closes_at, 'HH12:MI AM');
    end if;
    eff := p_scheduled;
  end if;
  day := (eff at time zone 'Asia/Karachi')::date;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your cart is empty'; end if;
  select count(*) into pend from public.orders where customer_id = me.id and status = 'pending';
  if pend >= 5 then raise exception 'You already have 5 pending orders'; end if;
  if p_fulfilment = 'delivery' then
    if not sp.delivery_enabled then raise exception 'This seller does not deliver'; end if;
    select * into zn from public.seller_delivery_zones where id = p_zone_id and seller_id = sp.id and active;
    if zn.id is null then raise exception 'Delivery is not available to your area'; end if;
    if p_address is null or coalesce(p_address ->> 'address_text', '') = '' then raise exception 'Please add a delivery address'; end if;
    if sp.lat is not null and sp.lng is not null
       and jsonb_typeof(p_address -> 'lat') = 'number' and jsonb_typeof(p_address -> 'lng') = 'number' then
      dist := public.distance_km(sp.lat, sp.lng, (p_address ->> 'lat')::double precision, (p_address ->> 'lng')::double precision);
      if dist > sp.max_radius_km then
        raise exception 'This chef delivers within % km, but your address is % km away', sp.max_radius_km, round(dist::numeric, 1);
      end if;
    end if;
    fee := zn.fee; zname := zn.zone_name;
  else
    if not sp.pickup_enabled then raise exception 'This seller does not offer pickup'; end if;
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    qty := (it ->> 'quantity')::int;
    if qty is null or qty < 1 or qty > 50 then raise exception 'Invalid quantity'; end if;
    select * into fi from public.food_items where id = (it ->> 'food_item_id')::uuid and seller_id = sp.id and is_available;
    if fi.id is null then raise exception 'An item in your cart is no longer available'; end if;
    if fi.daily_limit is not null then
      sold := public.food_sold_on(fi.id, day);
      if sold + qty > fi.daily_limit then
        raise exception '% has only % portion(s) left for that day', fi.name, greatest(0, fi.daily_limit - sold);
      end if;
    end if;
    sub := sub + fi.price * qty;
  end loop;

  if coalesce(trim(p_promo), '') <> '' then
    disc := public.promo_discount(p_promo, sub, me.id);
    promo := upper(trim(p_promo));
  end if;

  -- Commission is on what the food actually cost after the discount.
  insert into public.orders (customer_id, seller_id, fulfilment, address_snapshot, zone_name, customer_name, customer_phone, notes,
                             food_subtotal, delivery_fee, total, commission_rate_snapshot, commission_amount,
                             scheduled_for, discount, promo_code)
  values (me.id, sp.id, p_fulfilment, case when p_fulfilment = 'delivery' then p_address end, zname, me.full_name, me.phone, left(coalesce(p_notes, ''), 300),
          sub, fee, sub - disc + fee, st.commission_percent, round((sub - disc) * st.commission_percent / 100, 2),
          p_scheduled, disc, promo)
  returning * into o;
  for it in select * from jsonb_array_elements(p_items) loop
    qty := (it ->> 'quantity')::int;
    select * into fi from public.food_items where id = (it ->> 'food_item_id')::uuid;
    insert into public.order_items (order_id, food_item_id, item_name_snapshot, unit_price_snapshot, quantity, line_total)
    values (o.id, fi.id, fi.name, fi.price, qty, fi.price * qty);
  end loop;
  insert into public.order_status_history (order_id, old_status, new_status, changed_by) values (o.id, null, 'pending', me.id);
  insert into public.conversations (order_id, customer_id, seller_id, seller_user_id) values (o.id, me.id, sp.id, sp.user_id);
  perform public.app_notify(sp.user_id, 'order_new', 'New order received',
    '#' || o.order_no || '  -  Rs. ' || o.total || case when p_scheduled is not null then '  -  for ' || to_char(p_scheduled at time zone 'Asia/Karachi', 'DD Mon HH12:MI AM') else '' end, o.id);
  return o;
end;
$f$;
revoke execute on function public.create_order(uuid, public.fulfilment_type, jsonb, jsonb, uuid, text, timestamptz, text) from public, anon;
grant execute on function public.create_order(uuid, public.fulfilment_type, jsonb, jsonb, uuid, text, timestamptz, text) to authenticated;
