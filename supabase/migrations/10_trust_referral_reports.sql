-- Verified kitchens, photo reviews + chef replies, referral rewards, sales report.

-- ---------- verified kitchen ----------
alter table public.seller_profiles add column verified boolean not null default false;

create or replace function public.protect_seller() returns trigger language plpgsql set search_path = public as $f$
begin
  if current_user in ('authenticated', 'anon') then
    new.id := old.id; new.user_id := old.user_id; new.approval_status := old.approval_status;
    new.rating_avg := old.rating_avg; new.rating_count := old.rating_count; new.created_at := old.created_at;
    new.verified := old.verified;
  end if;
  return new;
end;
$f$;

create function public.set_seller_verified(p_seller_id uuid, p_verified boolean) returns void
language plpgsql security definer set search_path = public as $f$
declare uid uuid;
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  update public.seller_profiles set verified = p_verified where id = p_seller_id returning user_id into uid;
  if uid is null then raise exception 'Seller not found'; end if;
  if p_verified then perform public.app_notify(uid, 'seller_verified', 'Your kitchen is verified', 'Customers now see the Verified kitchen badge.', p_seller_id); end if;
end;
$f$;
revoke execute on function public.set_seller_verified(uuid, boolean) from public, anon;
grant execute on function public.set_seller_verified(uuid, boolean) to authenticated;

-- ---------- photo reviews and chef replies ----------
alter table public.reviews
  add column photo_path text,
  add column seller_reply text check (seller_reply is null or length(seller_reply) <= 500),
  add column replied_at timestamptz;

drop function public.submit_review(uuid, int, text);
create function public.submit_review(p_order_id uuid, p_rating int, p_text text, p_photo text default null) returns public.reviews
language plpgsql security definer set search_path = public as $f$
declare o public.orders; r public.reviews; sp public.seller_profiles;
begin
  select * into o from public.orders where id = p_order_id;
  if o.id is null or o.customer_id <> auth.uid() then raise exception 'You can only review your own orders' using errcode = '42501'; end if;
  if o.status <> 'completed' then raise exception 'You can review an order after it is completed'; end if;
  if exists (select 1 from public.reviews where order_id = o.id) then raise exception 'You already reviewed this order'; end if;
  if p_photo is not null and p_photo not like auth.uid()::text || '/%' then raise exception 'Invalid photo'; end if;
  insert into public.reviews (order_id, customer_id, seller_id, rating, review_text, photo_path)
  values (o.id, o.customer_id, o.seller_id, p_rating, left(coalesce(p_text, ''), 800), p_photo) returning * into r;
  perform public.recalc_seller_rating(o.seller_id);
  select * into sp from public.seller_profiles where id = o.seller_id;
  perform public.app_notify(sp.user_id, 'review_new', 'New review: ' || p_rating || ' stars', left(coalesce(p_text, ''), 100), o.id);
  return r;
end;
$f$;
revoke execute on function public.submit_review(uuid, int, text, text) from public, anon;
grant execute on function public.submit_review(uuid, int, text, text) to authenticated;

create function public.reply_to_review(p_review_id uuid, p_reply text) returns void
language plpgsql security definer set search_path = public as $f$
declare r public.reviews;
begin
  select * into r from public.reviews where id = p_review_id;
  if r.id is null or r.seller_id <> public.my_seller_id() then raise exception 'You can only reply to your own reviews' using errcode = '42501'; end if;
  if length(trim(coalesce(p_reply, ''))) < 2 then raise exception 'Please write a reply'; end if;
  update public.reviews set seller_reply = left(trim(p_reply), 500), replied_at = now() where id = r.id;
  perform public.app_notify(r.customer_id, 'review_reply', 'The chef replied to your review', left(trim(p_reply), 100), r.order_id);
end;
$f$;
revoke execute on function public.reply_to_review(uuid, text) from public, anon;
grant execute on function public.reply_to_review(uuid, text) to authenticated;

-- ---------- referral ----------
alter table public.profiles add column referral_code text unique, add column referred_by uuid references public.profiles(id) on delete set null;
create index idx_profiles_referred_by on public.profiles(referred_by);
alter table public.app_settings add column referral_reward numeric(10,2) not null default 100, add column referral_min_order numeric(10,2) not null default 300;
alter table public.promo_codes add column owner_id uuid references public.profiles(id) on delete cascade;
create index idx_promo_owner on public.promo_codes(owner_id);
create policy "promos: owner reads own" on public.promo_codes for select to authenticated using (owner_id = (select auth.uid()));

update public.profiles set referral_code = upper(substr(md5(id::text || random()::text), 1, 6)) where referral_code is null;

create or replace function public.protect_profile() returns trigger language plpgsql set search_path = public as $f$
begin
  if current_user in ('authenticated', 'anon') then
    new.id := old.id; new.role := old.role; new.account_status := old.account_status; new.email := old.email; new.created_at := old.created_at;
    new.referral_code := old.referral_code; new.referred_by := old.referred_by;
  end if;
  return new;
end;
$f$;

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $f$
declare r public.user_role := 'customer'; ref uuid; mycode text; st public.app_settings; wc text;
begin
  if new.raw_user_meta_data ->> 'intended_role' = 'seller'
     and (select seller_signup_open from public.app_settings where id = 1) then r := 'seller'; end if;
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

-- Rewards the customer can still use.
create function public.my_rewards() returns table (code text, amount_off numeric, min_order numeric, used boolean)
language sql stable security definer set search_path = public as $f$
  select p.code, p.amount_off, p.min_order,
         exists (select 1 from public.orders o where o.promo_code = p.code and o.status not in ('cancelled', 'rejected')) as used
  from public.promo_codes p where p.owner_id = auth.uid() and p.active order by p.created_at desc;
$f$;
revoke execute on function public.my_rewards() from public, anon;
grant execute on function public.my_rewards() to authenticated;

create or replace function public.promo_discount(p_code text, p_subtotal numeric, p_customer uuid) returns numeric
language plpgsql security definer set search_path = public as $f$
declare pc public.promo_codes; used int; d numeric;
begin
  select * into pc from public.promo_codes where code = upper(trim(p_code));
  if pc.code is null or not pc.active or (pc.owner_id is not null and pc.owner_id <> p_customer) then raise exception 'This promo code is not valid'; end if;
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

-- set_order_status: same rules as before, plus the referral reward on a friend's first completed order.
create or replace function public.set_order_status(p_order_id uuid, p_status public.order_status, p_reason text default '')
returns public.orders language plpgsql security definer set search_path = public as $f$
declare o public.orders; sp public.seller_profiles; is_cust boolean; is_sell boolean; ok boolean := false; old public.order_status;
        ref uuid; st public.app_settings; rc text;
begin
  select * into o from public.orders where id = p_order_id for update;
  if o.id is null then raise exception 'Order not found'; end if;
  select * into sp from public.seller_profiles where id = o.seller_id;
  is_cust := o.customer_id = auth.uid(); is_sell := sp.user_id = auth.uid();
  if not (is_cust or is_sell) then raise exception 'Not allowed' using errcode = '42501'; end if;
  if is_cust then
    ok := (o.status = 'pending' and p_status = 'cancelled');
  else
    ok := (o.status = 'pending' and p_status in ('accepted', 'rejected'))
       or (o.status = 'accepted' and p_status = 'preparing')
       or (o.status = 'preparing' and ((o.fulfilment = 'pickup' and p_status = 'ready_for_pickup') or (o.fulfilment = 'delivery' and p_status = 'out_for_delivery')))
       or (o.status in ('ready_for_pickup', 'out_for_delivery') and p_status = 'completed');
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
  else
    perform public.app_notify(o.customer_id, 'order_' || p_status::text,
      case p_status when 'accepted' then 'Order accepted' when 'rejected' then 'Order rejected' when 'preparing' then 'Your food is being prepared'
        when 'ready_for_pickup' then 'Ready for pickup' when 'out_for_delivery' then 'Out for delivery' else 'Order completed' end,
      sp.business_name || '  -  #' || o.order_no, o.id);
  end if;
  return o;
end;
$f$;

-- ---------- seller sales report (day / week / month) ----------
create function public.seller_sales_report(p_period text, p_count int) returns table (period_start date, orders int, sales numeric, commission numeric)
language plpgsql stable security definer set search_path = public as $f$
declare sid uuid := public.my_seller_id();
begin
  if sid is null then raise exception 'No seller'; end if;
  if p_period not in ('day', 'week', 'month') then raise exception 'Invalid period'; end if;
  if p_count < 1 or p_count > 60 then raise exception 'Invalid count'; end if;
  return query
  with series as (
    select (date_trunc(p_period, now() at time zone 'Asia/Karachi') - ((g::text || ' ' || p_period)::interval))::date as d
    from generate_series(0, p_count - 1) g)
  select s.d, count(o.id)::int, coalesce(sum(o.food_subtotal - o.discount), 0)::numeric, coalesce(sum(o.commission_amount), 0)::numeric
  from series s left join public.orders o
    on o.seller_id = sid and o.status = 'completed'
   and date_trunc(p_period, o.updated_at at time zone 'Asia/Karachi')::date = s.d
  group by s.d order by s.d;
end;
$f$;
revoke execute on function public.seller_sales_report(text, int) from public, anon;
grant execute on function public.seller_sales_report(text, int) to authenticated;
