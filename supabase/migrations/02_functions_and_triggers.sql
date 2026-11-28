-- ---------- helpers ----------
create function public.is_admin() returns boolean language sql stable security definer set search_path = public as $f$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin' and account_status = 'active');
$f$;
create function public.my_seller_id() returns uuid language sql stable security definer set search_path = public as $f$
  select id from public.seller_profiles where user_id = auth.uid();
$f$;
create function public.is_order_party(p_order uuid) returns boolean language sql stable security definer set search_path = public as $f$
  select exists (select 1 from public.orders o where o.id = p_order
    and (o.customer_id = auth.uid() or o.seller_id = (select id from public.seller_profiles where user_id = auth.uid())));
$f$;
create function public.is_conv_party(p_conv uuid) returns boolean language sql stable security definer set search_path = public as $f$
  select exists (select 1 from public.conversations c where c.id = p_conv and (c.customer_id = auth.uid() or c.seller_user_id = auth.uid()));
$f$;
create function public.app_notify(p_user uuid, p_type text, p_title text, p_body text, p_related uuid) returns void
language plpgsql security definer set search_path = public as $f$
begin
  insert into public.notifications (user_id, type, title, body, related_id) values (p_user, p_type, p_title, coalesce(p_body, ''), p_related);
end;
$f$;

-- ---------- new users ----------
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $f$
declare r public.user_role := 'customer';
begin
  -- A person can ask to be a seller; nobody can ever sign up as admin.
  if new.raw_user_meta_data ->> 'intended_role' = 'seller'
     and (select seller_signup_open from public.app_settings where id = 1) then r := 'seller'; end if;
  insert into public.profiles (id, full_name, email, phone, role)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'full_name', ''), 120), new.email,
          left(coalesce(new.raw_user_meta_data ->> 'phone', ''), 30), r);
  return new;
end;
$f$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

create function public.protect_profile() returns trigger language plpgsql as $f$
begin
  if current_user in ('authenticated', 'anon') then
    new.id := old.id; new.role := old.role; new.account_status := old.account_status; new.email := old.email; new.created_at := old.created_at;
  end if;
  return new;
end;
$f$;
create trigger protect_profile_columns before update on public.profiles for each row execute function public.protect_profile();

create function public.protect_seller() returns trigger language plpgsql as $f$
begin
  if current_user in ('authenticated', 'anon') then
    new.id := old.id; new.user_id := old.user_id; new.approval_status := old.approval_status;
    new.rating_avg := old.rating_avg; new.rating_count := old.rating_count; new.created_at := old.created_at;
  end if;
  return new;
end;
$f$;
create trigger protect_seller_columns before update on public.seller_profiles for each row execute function public.protect_seller();

-- New chat message -> notify the other person.
create function public.notify_new_message() returns trigger language plpgsql security definer set search_path = public as $f$
declare c public.conversations; o public.orders; target uuid; nm text;
begin
  select * into c from public.conversations where id = new.conversation_id;
  select * into o from public.orders where id = c.order_id;
  if new.sender_id = c.customer_id then
    target := c.seller_user_id; nm := coalesce(nullif(o.customer_name, ''), 'A customer');
  else
    target := c.customer_id; select business_name into nm from public.seller_profiles where id = c.seller_id;
  end if;
  insert into public.notifications (user_id, type, title, body, related_id)
  values (target, 'message', 'New message from ' || coalesce(nm, 'HomeCrave'), left(new.message_text, 100), c.id);
  return new;
end;
$f$;
create trigger messages_notify after insert on public.messages for each row execute function public.notify_new_message();

-- ---------- seller applications ----------
create function public.submit_seller_application(p_business_name text, p_description text, p_address text, p_neighbourhood text, p_categories text[], p_profile_path text)
returns public.seller_profiles language plpgsql security definer set search_path = public as $f$
declare me public.profiles; sp public.seller_profiles; app uuid;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null or me.role <> 'seller' then raise exception 'Only seller accounts can apply' using errcode = '42501'; end if;
  if length(trim(coalesce(p_business_name, ''))) < 2 then raise exception 'Please enter your business name'; end if;
  select * into sp from public.seller_profiles where user_id = me.id;
  if sp.id is null then
    insert into public.seller_profiles (user_id, business_name, description, address, neighbourhood, categories, profile_path)
    values (me.id, trim(p_business_name), left(coalesce(p_description, ''), 600), left(coalesce(p_address, ''), 250), coalesce(p_neighbourhood, ''), coalesce(p_categories, '{}'), p_profile_path)
    returning * into sp;
  else
    if sp.approval_status not in ('rejected', 'submitted') then raise exception 'Your application is already being handled'; end if;
    update public.seller_profiles set business_name = trim(p_business_name), description = left(coalesce(p_description, ''), 600),
      address = left(coalesce(p_address, ''), 250), neighbourhood = coalesce(p_neighbourhood, ''), categories = coalesce(p_categories, '{}'),
      profile_path = coalesce(p_profile_path, profile_path) where id = sp.id returning * into sp;
    perform set_config('app.resubmit', '1', true);
  end if;
  update public.seller_profiles set approval_status = 'submitted' where id = sp.id returning * into sp;
  insert into public.seller_applications (seller_id, submitted_details)
  values (sp.id, jsonb_build_object('business_name', sp.business_name, 'description', sp.description, 'address', sp.address, 'neighbourhood', sp.neighbourhood, 'categories', sp.categories))
  returning id into app;
  insert into public.notifications (user_id, type, title, body, related_id)
  select p.id, 'seller_application', 'New seller application', sp.business_name, sp.id from public.profiles p where p.role = 'admin';
  return sp;
end;
$f$;

create function public.review_seller_application(p_seller_id uuid, p_status public.approval_status, p_note text)
returns public.seller_profiles language plpgsql security definer set search_path = public as $f$
declare sp public.seller_profiles;
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  if p_status not in ('under_review', 'approved', 'rejected') then raise exception 'Invalid decision'; end if;
  select * into sp from public.seller_profiles where id = p_seller_id for update;
  if sp.id is null then raise exception 'Seller not found'; end if;
  if sp.approval_status = 'suspended' then raise exception 'This seller is suspended. Reactivate first.'; end if;
  update public.seller_profiles set approval_status = p_status where id = sp.id returning * into sp;
  update public.seller_applications set review_status = p_status, reviewed_by = auth.uid(), review_note = left(coalesce(p_note, ''), 500), reviewed_at = now()
   where id = (select id from public.seller_applications where seller_id = sp.id order by submitted_at desc limit 1);
  perform public.app_notify(sp.user_id, 'seller_' || p_status::text,
    case p_status when 'approved' then 'You are approved!' when 'rejected' then 'Application not approved' else 'Application under review' end,
    case when coalesce(p_note, '') <> '' then p_note when p_status = 'approved' then 'You can now add your menu and start selling.' else '' end, sp.id);
  return sp;
end;
$f$;

create function public.set_seller_suspension(p_seller_id uuid, p_suspend boolean)
returns public.seller_profiles language plpgsql security definer set search_path = public as $f$
declare sp public.seller_profiles;
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  select * into sp from public.seller_profiles where id = p_seller_id for update;
  if sp.id is null then raise exception 'Seller not found'; end if;
  if p_suspend then
    update public.seller_profiles set approval_status = 'suspended' where id = sp.id returning * into sp;
  else
    if sp.approval_status <> 'suspended' then raise exception 'This seller is not suspended'; end if;
    update public.seller_profiles set approval_status = 'approved' where id = sp.id returning * into sp;
  end if;
  perform public.app_notify(sp.user_id, 'seller_status', case when p_suspend then 'Your storefront is suspended' else 'Your storefront is active again' end, '', sp.id);
  return sp;
end;
$f$;

create function public.set_account_status(p_user_id uuid, p_status public.account_status)
returns void language plpgsql security definer set search_path = public as $f$
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  if (select role from public.profiles where id = p_user_id) = 'admin' then raise exception 'You cannot change an admin account'; end if;
  update public.profiles set account_status = p_status where id = p_user_id;
end;
$f$;

-- ---------- orders ----------
-- (create_order is replaced by the version in 07_hardening_hours_banner.sql)
create function public.create_order(p_seller_id uuid, p_fulfilment public.fulfilment_type, p_items jsonb, p_address jsonb, p_zone_id uuid, p_notes text)
returns public.orders language plpgsql security definer set search_path = public as $f$
declare me public.profiles; sp public.seller_profiles; st public.app_settings; o public.orders; it jsonb; fi public.food_items;
        zn public.seller_delivery_zones; qty int; sub numeric := 0; fee numeric := 0; zname text; pend int;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null or me.role <> 'customer' then raise exception 'Only customers can place orders' using errcode = '42501'; end if;
  if me.account_status <> 'active' then raise exception 'Your account is suspended'; end if;
  select * into st from public.app_settings where id = 1;
  if not st.ordering_open then raise exception 'Ordering is paused right now'; end if;
  select * into sp from public.seller_profiles where id = p_seller_id;
  if sp.id is null or sp.approval_status <> 'approved' then raise exception 'This seller is not available'; end if;
  if not sp.open_status then raise exception 'This seller is closed right now'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your cart is empty'; end if;
  select count(*) into pend from public.orders where customer_id = me.id and status = 'pending';
  if pend >= 5 then raise exception 'You already have 5 pending orders'; end if;
  if p_fulfilment = 'delivery' then
    if not sp.delivery_enabled then raise exception 'This seller does not deliver'; end if;
    select * into zn from public.seller_delivery_zones where id = p_zone_id and seller_id = sp.id and active;
    if zn.id is null then raise exception 'Delivery is not available to your area'; end if;
    if p_address is null or coalesce(p_address ->> 'address_text', '') = '' then raise exception 'Please add a delivery address'; end if;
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

create function public.set_order_status(p_order_id uuid, p_status public.order_status, p_reason text default '')
returns public.orders language plpgsql security definer set search_path = public as $f$
declare o public.orders; sp public.seller_profiles; is_cust boolean; is_sell boolean; ok boolean := false; old public.order_status;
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

-- ---------- reviews ----------
create function public.recalc_seller_rating(p_seller uuid) returns void language plpgsql security definer set search_path = public as $f$
begin
  update public.seller_profiles s set
    rating_avg = coalesce((select round(avg(rating)::numeric, 2) from public.reviews where seller_id = p_seller and moderation_status = 'visible'), 0),
    rating_count = (select count(*) from public.reviews where seller_id = p_seller and moderation_status = 'visible')
  where s.id = p_seller;
end;
$f$;

create function public.submit_review(p_order_id uuid, p_rating int, p_text text) returns public.reviews
language plpgsql security definer set search_path = public as $f$
declare o public.orders; r public.reviews; sp public.seller_profiles;
begin
  select * into o from public.orders where id = p_order_id;
  if o.id is null or o.customer_id <> auth.uid() then raise exception 'You can only review your own orders' using errcode = '42501'; end if;
  if o.status <> 'completed' then raise exception 'You can review an order after it is completed'; end if;
  if exists (select 1 from public.reviews where order_id = o.id) then raise exception 'You already reviewed this order'; end if;
  insert into public.reviews (order_id, customer_id, seller_id, rating, review_text) values (o.id, o.customer_id, o.seller_id, p_rating, left(coalesce(p_text, ''), 800)) returning * into r;
  perform public.recalc_seller_rating(o.seller_id);
  select * into sp from public.seller_profiles where id = o.seller_id;
  perform public.app_notify(sp.user_id, 'review_new', 'New review: ' || p_rating || ' stars', left(coalesce(p_text, ''), 100), o.id);
  return r;
end;
$f$;

create function public.moderate_review(p_review_id uuid, p_status text) returns void language plpgsql security definer set search_path = public as $f$
declare sid uuid;
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  if p_status not in ('visible', 'hidden', 'flagged') then raise exception 'Invalid status'; end if;
  update public.reviews set moderation_status = p_status where id = p_review_id returning seller_id into sid;
  if sid is not null then perform public.recalc_seller_rating(sid); end if;
end;
$f$;

-- ---------- commission ----------
create function public.seller_commission_summary(p_seller_id uuid default null)
returns table (accrued numeric, settled numeric, outstanding numeric) language plpgsql stable security definer set search_path = public as $f$
declare sid uuid := coalesce(p_seller_id, public.my_seller_id());
begin
  if sid is null then raise exception 'No seller'; end if;
  if not (public.is_admin() or sid = public.my_seller_id()) then raise exception 'Not allowed' using errcode = '42501'; end if;
  return query select
    coalesce((select sum(commission_amount) from public.commission_ledger where seller_id = sid), 0),
    coalesce((select sum(amount) from public.commission_settlements where seller_id = sid), 0),
    coalesce((select sum(commission_amount) from public.commission_ledger where seller_id = sid), 0) - coalesce((select sum(amount) from public.commission_settlements where seller_id = sid), 0);
end;
$f$;

create function public.commission_balances()
returns table (seller_id uuid, business_name text, accrued numeric, settled numeric, outstanding numeric) language plpgsql stable security definer set search_path = public as $f$
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  return query select s.id, s.business_name,
    coalesce((select sum(l.commission_amount) from public.commission_ledger l where l.seller_id = s.id), 0),
    coalesce((select sum(c.amount) from public.commission_settlements c where c.seller_id = s.id), 0),
    coalesce((select sum(l.commission_amount) from public.commission_ledger l where l.seller_id = s.id), 0) - coalesce((select sum(c.amount) from public.commission_settlements c where c.seller_id = s.id), 0)
  from public.seller_profiles s where s.approval_status in ('approved', 'suspended') order by 5 desc;
end;
$f$;

create function public.record_settlement(p_seller_id uuid, p_amount numeric, p_date date, p_note text)
returns public.commission_settlements language plpgsql security definer set search_path = public as $f$
declare s public.commission_settlements; acc numeric; paid numeric; total_paid numeric; run numeric := 0; l record;
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  perform 1 from public.seller_profiles where id = p_seller_id for update;
  select coalesce(sum(commission_amount), 0) into acc from public.commission_ledger where seller_id = p_seller_id;
  select coalesce(sum(amount), 0) into paid from public.commission_settlements where seller_id = p_seller_id;
  if p_amount is null or p_amount <= 0 then raise exception 'Enter a valid amount'; end if;
  if p_amount > acc - paid then raise exception 'Amount is more than the outstanding balance (Rs. %)', acc - paid; end if;
  if coalesce(trim(p_note), '') <> '' and exists (select 1 from public.commission_settlements where seller_id = p_seller_id and reference_note = trim(p_note)) then
    raise exception 'A settlement with this reference was already recorded';
  end if;
  insert into public.commission_settlements (seller_id, amount, received_at, recorded_by_admin, reference_note)
  values (p_seller_id, p_amount, coalesce(p_date, current_date), auth.uid(), coalesce(trim(p_note), '')) returning * into s;
  total_paid := paid + p_amount;
  for l in select id, commission_amount from public.commission_ledger where seller_id = p_seller_id order by created_at loop
    run := run + l.commission_amount;
    update public.commission_ledger set status = case when run <= total_paid then 'settled' else 'accrued' end where id = l.id;
  end loop;
  perform public.app_notify((select user_id from public.seller_profiles where id = p_seller_id), 'settlement', 'Commission payment recorded', 'Rs. ' || p_amount, s.id);
  return s;
end;
$f$;

-- ---------- admin helpers ----------
create function public.admin_stats() returns jsonb language plpgsql stable security definer set search_path = public as $f$
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  return jsonb_build_object(
    'customers', (select count(*) from public.profiles where role = 'customer'),
    'sellers', (select count(*) from public.seller_profiles),
    'approved_sellers', (select count(*) from public.seller_profiles where approval_status = 'approved'),
    'pending_sellers', (select count(*) from public.seller_profiles where approval_status in ('submitted', 'under_review')),
    'orders', (select count(*) from public.orders),
    'completed_orders', (select count(*) from public.orders where status = 'completed'),
    'commission_accrued', coalesce((select sum(commission_amount) from public.commission_ledger), 0),
    'commission_outstanding', coalesce((select sum(commission_amount) from public.commission_ledger), 0) - coalesce((select sum(amount) from public.commission_settlements), 0));
end;
$f$;

create function public.resolve_report(p_id uuid, p_status text) returns void language plpgsql security definer set search_path = public as $f$
begin
  if not public.is_admin() then raise exception 'Only the admin can do this' using errcode = '42501'; end if;
  if p_status not in ('in_review', 'resolved', 'dismissed') then raise exception 'Invalid status'; end if;
  update public.reports set status = p_status, reviewed_by = auth.uid() where id = p_id;
end;
$f$;

create function public.mark_messages_read(p_conversation_id uuid) returns void language plpgsql security definer set search_path = public as $f$
begin
  if not public.is_conv_party(p_conversation_id) then raise exception 'Not allowed' using errcode = '42501'; end if;
  update public.messages set read_at = now() where conversation_id = p_conversation_id and sender_id <> auth.uid() and read_at is null;
end;
$f$;

create function public.register_device_token(p_token text) returns void language plpgsql security definer set search_path = public as $f$
begin
  if auth.uid() is null then raise exception 'Sign in first' using errcode = '42501'; end if;
  insert into public.device_tokens (token, user_id) values (p_token, auth.uid())
  on conflict (token) do update set user_id = auth.uid(), updated_at = now();
end;
$f$;

-- ---------- who may call what ----------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.is_admin(), public.my_seller_id(), public.is_order_party(uuid), public.is_conv_party(uuid) to authenticated;
grant execute on function public.submit_seller_application(text, text, text, text, text[], text), public.review_seller_application(uuid, public.approval_status, text),
  public.set_seller_suspension(uuid, boolean), public.set_account_status(uuid, public.account_status),
  public.create_order(uuid, public.fulfilment_type, jsonb, jsonb, uuid, text), public.set_order_status(uuid, public.order_status, text),
  public.submit_review(uuid, int, text), public.moderate_review(uuid, text), public.seller_commission_summary(uuid), public.commission_balances(),
  public.record_settlement(uuid, numeric, date, text), public.admin_stats(), public.resolve_report(uuid, text),
  public.mark_messages_read(uuid), public.register_device_token(text) to authenticated;
