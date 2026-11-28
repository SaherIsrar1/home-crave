grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;

create policy "profiles: own or admin read" on public.profiles for select to authenticated using (id = (select auth.uid()) or (select public.is_admin()));
create policy "profiles: edit own" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "settings: everyone signed in reads" on public.app_settings for select to authenticated using (true);
create policy "settings: admin edits" on public.app_settings for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "sellers: public approved, own, admin" on public.seller_profiles for select to authenticated
  using (approval_status = 'approved' or user_id = (select auth.uid()) or (select public.is_admin()));
create policy "sellers: edit own" on public.seller_profiles for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "applications: own or admin" on public.seller_applications for select to authenticated using (seller_id = (select public.my_seller_id()) or (select public.is_admin()));

create policy "categories: active or admin" on public.categories for select to authenticated using (active or (select public.is_admin()));
create policy "categories: admin writes" on public.categories for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create policy "food: visible" on public.food_items for select to authenticated using (
  seller_id = (select public.my_seller_id()) or (select public.is_admin())
  or exists (select 1 from public.seller_profiles s where s.id = seller_id and s.approval_status = 'approved'));
create policy "food: approved seller adds" on public.food_items for insert to authenticated with check (
  seller_id = (select public.my_seller_id()) and exists (select 1 from public.seller_profiles s where s.id = seller_id and s.approval_status = 'approved'));
create policy "food: seller edits own" on public.food_items for update to authenticated using (seller_id = (select public.my_seller_id())) with check (seller_id = (select public.my_seller_id()));
create policy "food: seller deletes own" on public.food_items for delete to authenticated using (seller_id = (select public.my_seller_id()));

create policy "zones: visible" on public.seller_delivery_zones for select to authenticated using (
  seller_id = (select public.my_seller_id()) or (select public.is_admin())
  or exists (select 1 from public.seller_profiles s where s.id = seller_id and s.approval_status = 'approved'));
create policy "zones: approved seller adds" on public.seller_delivery_zones for insert to authenticated with check (
  seller_id = (select public.my_seller_id()) and exists (select 1 from public.seller_profiles s where s.id = seller_id and s.approval_status = 'approved'));
create policy "zones: seller edits own" on public.seller_delivery_zones for update to authenticated using (seller_id = (select public.my_seller_id())) with check (seller_id = (select public.my_seller_id()));
create policy "zones: seller deletes own" on public.seller_delivery_zones for delete to authenticated using (seller_id = (select public.my_seller_id()));

create policy "addresses: own" on public.customer_addresses for all to authenticated using (customer_id = (select auth.uid())) with check (customer_id = (select auth.uid()));
create policy "favourites: own" on public.favourites for all to authenticated using (customer_id = (select auth.uid())) with check (customer_id = (select auth.uid()));

create policy "orders: parties or admin read" on public.orders for select to authenticated
  using (customer_id = (select auth.uid()) or seller_id = (select public.my_seller_id()) or (select public.is_admin()));
create policy "order items: parties or admin read" on public.order_items for select to authenticated using ((select public.is_order_party(order_id)) or (select public.is_admin()));
create policy "history: parties or admin read" on public.order_status_history for select to authenticated using ((select public.is_order_party(order_id)) or (select public.is_admin()));

create policy "conversations: participants" on public.conversations for select to authenticated using (customer_id = (select auth.uid()) or seller_user_id = (select auth.uid()));
create policy "messages: participants read" on public.messages for select to authenticated using ((select public.is_conv_party(conversation_id)));
create policy "messages: participants send" on public.messages for insert to authenticated with check (sender_id = (select auth.uid()) and (select public.is_conv_party(conversation_id)));

create policy "reviews: visible or involved" on public.reviews for select to authenticated using (
  moderation_status = 'visible' or customer_id = (select auth.uid()) or seller_id = (select public.my_seller_id()) or (select public.is_admin()));

create policy "ledger: own seller or admin" on public.commission_ledger for select to authenticated using (seller_id = (select public.my_seller_id()) or (select public.is_admin()));
create policy "settlements: own seller or admin" on public.commission_settlements for select to authenticated using (seller_id = (select public.my_seller_id()) or (select public.is_admin()));

create policy "reports: send" on public.reports for insert to authenticated with check (reporter_id = (select auth.uid()));
create policy "reports: own or admin read" on public.reports for select to authenticated using (reporter_id = (select auth.uid()) or (select public.is_admin()));

create policy "notifications: own read" on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy "notifications: own update" on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "tokens: own read" on public.device_tokens for select to authenticated using (user_id = (select auth.uid()));
create policy "tokens: own delete" on public.device_tokens for delete to authenticated using (user_id = (select auth.uid()));

-- Only the tables a person may edit directly keep write grants; everything else is read-only (writes go through checked functions).
revoke insert, update, delete on public.orders, public.order_items, public.order_status_history, public.conversations, public.reviews,
  public.commission_ledger, public.commission_settlements, public.seller_applications from authenticated;
revoke insert, delete on public.profiles, public.seller_profiles from authenticated;
revoke insert, delete on public.notifications from authenticated;
revoke insert, update on public.device_tokens from authenticated;
revoke update, delete on public.messages, public.reports from authenticated;
revoke delete on public.app_settings from authenticated; revoke insert on public.app_settings from authenticated;

-- ---------- storage ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 20971520, array['image/jpeg', 'image/png', 'image/webp', 'video/mp4'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
create policy "media: upload into your own folder" on storage.objects for insert to authenticated with check (
  bucket_id = 'media' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin())));
create policy "media: see your own files" on storage.objects for select to authenticated using (
  bucket_id = 'media' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin())));
create policy "media: delete your own files" on storage.objects for delete to authenticated using (
  bucket_id = 'media' and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin())));

-- ---------- realtime ----------
alter publication supabase_realtime add table public.orders, public.messages, public.notifications, public.seller_applications, public.seller_profiles;
