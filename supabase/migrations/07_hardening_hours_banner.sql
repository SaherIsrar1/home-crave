-- Opening hours (Pakistan time), promo banner, advisor fixes.

alter table public.app_settings
  add column promo_active boolean not null default true,
  add column promo_title text not null default 'Fresh from home kitchens',
  add column promo_text text not null default 'Order from neighbours who cook with love',
  add column promo_emoji text not null default '🍲';

create function public.seller_open_now(s public.seller_profiles) returns boolean
language sql stable set search_path = public as $f$
  select s.open_status and (
    case when s.opens_at <= s.closes_at
         then (now() at time zone 'Asia/Karachi')::time between s.opens_at and s.closes_at
         else (now() at time zone 'Asia/Karachi')::time >= s.opens_at or (now() at time zone 'Asia/Karachi')::time <= s.closes_at end);
$f$;
grant execute on function public.seller_open_now(public.seller_profiles) to authenticated;

-- Fixed search_path on the trigger helpers.
alter function public.protect_profile() set search_path = public;
alter function public.protect_seller() set search_path = public;

-- Categories: one policy per action (admin only writes).
drop policy "categories: admin writes" on public.categories;
create policy "categories: admin adds" on public.categories for insert to authenticated with check ((select public.is_admin()));
create policy "categories: admin edits" on public.categories for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "categories: admin deletes" on public.categories for delete to authenticated using ((select public.is_admin()));

-- Indexes on foreign keys.
create index if not exists idx_seller_applications_seller on public.seller_applications(seller_id);
create index if not exists idx_seller_applications_reviewed_by on public.seller_applications(reviewed_by);
create index if not exists idx_food_items_seller on public.food_items(seller_id);
create index if not exists idx_food_items_category on public.food_items(category_id);
create index if not exists idx_zones_seller on public.seller_delivery_zones(seller_id);
create index if not exists idx_addresses_customer on public.customer_addresses(customer_id);
create index if not exists idx_order_items_food on public.order_items(food_item_id);
create index if not exists idx_history_changed_by on public.order_status_history(changed_by);
create index if not exists idx_conv_customer on public.conversations(customer_id);
create index if not exists idx_conv_seller on public.conversations(seller_id);
create index if not exists idx_conv_seller_user on public.conversations(seller_user_id);
create index if not exists idx_messages_sender on public.messages(sender_id);
create index if not exists idx_messages_reply_to on public.messages(reply_to);
create index if not exists idx_messages_reply_sender on public.messages(reply_sender);
create index if not exists idx_reviews_customer on public.reviews(customer_id);
create index if not exists idx_reviews_seller on public.reviews(seller_id);
create index if not exists idx_ledger_seller on public.commission_ledger(seller_id);
create index if not exists idx_settlements_seller on public.commission_settlements(seller_id);
create index if not exists idx_settlements_admin on public.commission_settlements(recorded_by_admin);
create index if not exists idx_reports_reporter on public.reports(reporter_id);
create index if not exists idx_reports_reviewed_by on public.reports(reviewed_by);

-- create_order: final version (open_status + opening hours + delivery radius).
create or replace function public.create_order(p_seller_id uuid, p_fulfilment public.fulfilment_type, p_items jsonb, p_address jsonb, p_zone_id uuid, p_notes text)
returns public.orders language plpgsql security definer set search_path = public as $f$
declare me public.profiles; sp public.seller_profiles; st public.app_settings; o public.orders; it jsonb; fi public.food_items;
        zn public.seller_delivery_zones; qty int; sub numeric := 0; fee numeric := 0; zname text; pend int; dist double precision;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null or me.role <> 'customer' then raise exception 'Only customers can place orders' using errcode = '42501'; end if;
  if me.account_status <> 'active' then raise exception 'Your account is suspended'; end if;
  select * into st from public.app_settings where id = 1;
  if not st.ordering_open then raise exception 'Ordering is paused right now'; end if;
  select * into sp from public.seller_profiles where id = p_seller_id;
  if sp.id is null or sp.approval_status <> 'approved' then raise exception 'This seller is not available'; end if;
  if not sp.open_status then raise exception 'This seller is closed right now'; end if;
  if not public.seller_open_now(sp) then
    raise exception 'This kitchen is closed now. Opening hours: % - %', to_char(sp.opens_at, 'HH12:MI AM'), to_char(sp.closes_at, 'HH12:MI AM');
  end if;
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
    sub := sub + fi.price * qty;
  end loop;
  insert into public.orders (customer_id, seller_id, fulfilment, address_snapshot, zone_name, customer_name, customer_phone, notes,
                             food_subtotal, delivery_fee, total, commission_rate_snapshot, commission_amount)
  values (me.id, sp.id, p_fulfilment, case when p_fulfilment = 'delivery' then p_address end, zname, me.full_name, me.phone, left(coalesce(p_notes, ''), 300),
          sub, fee, sub + fee, st.commission_percent, round(sub * st.commission_percent / 100, 2))
  returning * into o;
  for it in select * from jsonb_array_elements(p_items) loop
    qty := (it ->> 'quantity')::int;
    select * into fi from public.food_items where id = (it ->> 'food_item_id')::uuid;
    insert into public.order_items (order_id, food_item_id, item_name_snapshot, unit_price_snapshot, quantity, line_total)
    values (o.id, fi.id, fi.name, fi.price, qty, fi.price * qty);
  end loop;
  insert into public.order_status_history (order_id, old_status, new_status, changed_by) values (o.id, null, 'pending', me.id);
  insert into public.conversations (order_id, customer_id, seller_id, seller_user_id) values (o.id, me.id, sp.id, sp.user_id);
  perform public.app_notify(sp.user_id, 'order_new', 'New order received', '#' || o.order_no || '  -  Rs. ' || o.total, o.id);
  return o;
end;
$f$;
