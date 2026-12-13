# HomeCrave - Backend (Supabase)

Project: **home crave** - URL `https://dmgscczhdzinsonahqpy.supabase.co` - region ap-southeast-1.
Only the *publishable* key is inside the app (`lib/core/config/supabase_config.dart`). Never put a service-role key in the app.
This is a **separate** project from Moments Salon (the requirements document asks for two separate databases).

## What is set up (migrations 01-03)
| Part | What it does |
|---|---|
| **Auth** | Email + password. A trigger creates a `profiles` row for every sign-up: role `customer`, or `seller` if the person chose "I want to sell". Nobody can sign up as admin, and nobody can change their own role. |
| **Tables (20)** | `profiles`, `app_settings`, `seller_profiles`, `seller_applications`, `categories`, `food_items`, `seller_delivery_zones`, `customer_addresses`, `favourites`, `orders`, `order_items`, `order_status_history`, `conversations`, `messages`, `reviews`, `commission_ledger`, `commission_settlements`, `reports`, `notifications`, `device_tokens`. Money uses `numeric`; orders store name/price **snapshots**. |
| **Row Level Security** | On every table. Customers see only their own orders, addresses, favourites and chats. Sellers see only their own menu, zones, orders and commission. Only the admin approves sellers, manages categories, records settlements and reads everything. Direct writes to orders, reviews, ledger and settlements are not possible: they go through checked functions. |
| **Checked functions (RPC)** | `submit_seller_application`, `review_seller_application`, `set_seller_suspension`, `set_account_status`, `create_order`, `set_order_status`, `submit_review`, `moderate_review`, `seller_commission_summary`, `commission_balances`, `record_settlement`, `admin_stats`, `resolve_report`, `mark_messages_read`, `register_device_token`. |
| **Storage** | Public-read bucket `media` (JPG/PNG/WebP/MP4, max 20 MB). Everyone can only upload into their own folder `<user id>/...`. |
| **Realtime** | `orders`, `messages`, `notifications`, `seller_applications`, `seller_profiles`. |
| **Seed** | 9 food categories and the settings row (commission 10%). |

## Rules enforced by the database
* A seller cannot sell (or even add a menu) until the admin sets `approved`; suspended sellers disappear from customers' screens.
* **One order = one seller.** `create_order` checks: customer role and active account, ordering switched on, seller approved and open, every item belongs to that seller and is available, delivery only inside an active zone of the seller (fee comes from the zone), pickup only if enabled, at most 5 pending orders. Subtotal, delivery fee, total and commission are **calculated on the server** (commission rate is snapshotted).
* Order status moves one step at a time: customer can cancel only `pending`; seller: pending -> accepted/rejected -> preparing -> out_for_delivery (delivery) or ready_for_pickup (pickup) -> completed. Every change is written to `order_status_history` and the other person is notified.
* Commission = food subtotal x rate, **accrues only when an order is completed** (delivery fee excluded). The admin records manual settlements: amount must be positive and not above the outstanding balance, and the same reference cannot be recorded twice.
* A review is allowed once, only for your own completed order; the seller's rating is recalculated.
* Chat conversations are created with the order; only the customer and that seller can read or write.

## Create the admin account (private - there is no public admin sign-up)
1. Dashboard -> **Authentication -> Users -> Add user -> Create new user**: enter the admin email and a strong password, tick **Auto Confirm User**.
2. Dashboard -> **SQL Editor**, run (replace the email):
   ```sql
   update public.profiles set role = 'admin' where email = 'ADMIN_EMAIL_HERE';
   ```
3. In the app tap **Admin sign-in** at the bottom of the login screen.

## Rebuild the backend from scratch
The whole backend lives in this repo. In a new Supabase project: run `supabase/migrations/01_...sql` to `07_...sql` in order in the SQL Editor (change the project URL inside `04_push_trigger.sql`), deploy `supabase/functions/send-push/index.ts` (verify-JWT off), and put the new URL and publishable key into `lib/core/config/supabase_config.dart`.

## One-time dashboard settings
1. **Authentication -> URL Configuration -> Redirect URLs**: add `homecrave://reset-password` (the "Forgot password" e-mail link opens the app on its own screen).
2. **Authentication -> Passwords**: turn on leaked-password protection.
3. **Edge Functions -> Secrets**: add `FCM_SERVICE_ACCOUNT` = the Firebase service-account JSON of project `home-crave` (Firebase console -> Project settings -> Service accounts -> Generate new private key). Never commit this file.

## Push notifications (Firebase Cloud Messaging)
The app saves each phone's token (`register_device_token`). Every new `notifications` row triggers the Edge Function `send-push`, which sends it once to all of that person's phones (channel `homecrave_default`). Without the secret above, only in-app live notifications work.

## Test checklist
1. Register a seller ("I want to sell") -> fill business details -> status "Submitted".
2. Admin: Sellers -> Review -> **Approve**. The seller's phone moves to the dashboard by itself.
3. Seller: add food (picture, price), set delivery zones (e.g. "Islam Pura") and pickup.
4. Register a customer -> add an address in the same neighbourhood -> add food to the cart -> checkout (cash).
5. Seller: accept -> preparing -> out for delivery -> completed. Customer: follows live and then reviews.
6. Admin: Commission -> Settle -> check the balance drops and a duplicate reference is refused.
7. Security: a customer cannot open another customer's order; a seller cannot edit another seller's menu; nobody can approve themselves.

## Good to know
* Free plan: projects can pause after inactivity (see the Moments Salon keep-awake GitHub job for a workaround).
* Turn on leaked-password protection under Authentication -> Passwords.

## Added later (migrations 04-06)
| Part | What it does |
|---|---|
| **Push** (04) | Trigger on `notifications` calls the Edge Function `send-push` (needs the secret `FCM_SERVICE_ACCOUNT` for Firebase project `home-crave`). Channel id `homecrave_default`. |
| **Chat: reply, seen, clear, delete** (05) | `messages.reply_to / reply_preview / reply_sender` (a reply must be in the same chat: `reply_target_ok`), seen ticks from `read_at`, `clear_chat` + `chat_clears` hide old messages for one person only, and you can delete your own messages. The app applies live events one by one, so chats do not lag. |
| **Free maps** (06) | `seller_profiles.lat / lng` (kitchen pin) and `customer_addresses.lat / lng` (already existed). `distance_km()` (haversine) and `create_order` refuse **delivery** when both pins exist and the address is farther than the chef's `max_radius_km`. Without a pin only the neighbourhood zone rule applies. |

## Opening hours, banner, reviews, hardening (migration 07)
* **Opening hours**: `seller_open_now()` uses Pakistan time (`Asia/Karachi`); `create_order` refuses a closed kitchen ("This kitchen is closed now. Opening hours: ..."). The app greys out checkout with the same rule.
* **Home banner**: admin edits `promo_active / promo_title / promo_text / promo_emoji` in Settings; customers see it on Home.
* **Reviews moderation**: Admin -> More -> Customer reviews hides/shows a review (`moderate_review`); hidden reviews leave the chef's rating.
* **Reports**: customers can report a chef, chefs can report a customer from an order; the admin resolves them in Reports.
* Advisor fixes: fixed `search_path` on trigger helpers, indexes on all foreign keys, one RLS policy per action on `categories`.

## Update 1: scheduled orders, daily portions, promo codes, reorder (migration 09)
* **Scheduled orders**: create_order takes p_scheduled. It must be 30 minutes to 7 days ahead and inside the kitchen's opening hours (Pakistan time). Scheduled orders skip the closed-now check. Sellers and customers see a **Scheduled for ...** banner.
* **Daily portions**: ood_items.daily_limit (empty = unlimited). The server counts portions ordered for that day (not cancelled/rejected) and refuses more; ood_availability() tells the app how many are left, so the card shows N left or Sold out.
* **Promo codes**: table promo_codes (admin only). check_promo previews, create_order applies. One use per customer, optional minimum order, optional total uses, percent or Rs. amount. The discount comes off the food price and commission is charged on the discounted amount; the order stores discount and promo_code.
* **Order again**: from a finished order the cart is refilled with the items that are still available.
* Admin: More > Promo codes. Seller: food form > Portions per day.

## Update 2: trust, referral and reports (migration 10)
* **Verified kitchen**: seller_profiles.verified, set only by the admin (set_seller_verified; a seller cannot change it). Admin > Sellers > seller > Verified switch. Customers see the green tick on cards and the storefront.
* **Photo reviews and chef reply**: eviews.photo_path (stored in the customer's own folder, checked by submit_review), eply_to_review for the chef; the storefront lists the latest 10 visible reviews.
* **Share**: food page and storefront have a Share button (Android share sheet, so WhatsApp etc.).
* **Referral**: each customer has profiles.referral_code. A new customer who enters it gets a private promo code (FRIEND...); when that friend's first order is completed the inviter gets THANKS.... Reward amount and minimum order are in pp_settings.referral_reward / referral_min_order (default Rs. 100 off orders from Rs. 300). Private codes work only for their owner (promo_codes.owner_id). Customers see them in Profile > Invite friends and rewards.
* **Earnings charts**: seller_sales_report(period, count) (days, weeks, months). Seller > Profile > Earnings charts.
* **Order slip PDF**: seller order details > Print or save order slip (Android print dialog, can save as PDF).

## Update 3: Google sign-in and keep-awake (migration 11)
* **Keep awake**: .github/workflows/keep-supabase-awake.yml calls the public function ping() every 3 days so the free Supabase project does not pause. Nothing to configure (it uses the public URL and publishable key).
* **Google sign-in**: the code is in the app; the button shows only after the Web client ID is put in lib/core/config/google_config.dart. Setup: Google Cloud Console (project of the Firebase app) > OAuth consent screen, then Credentials > an **Android** OAuth client (package com.example.home_crave plus the SHA-1 of the signing key) and a **Web application** client. Supabase > Authentication > Providers > Google: enable, paste the Web client ID and secret, switch on **Skip nonce check**. New Google users become customers; chefs still register by e-mail. Google gives no phone number, so checkout asks for one first.

## Update 4: riders and live tracking (migrations 13 and 14)
* A **rider** registers in the app (Deliver tab). The chef adds them by e-mail (More > My riders) and picks one on a delivery order after accepting it.
* The rider taps **Picked up - start delivery**; the phone shares its position (Android foreground service with a visible notification) until **Delivered**. The customer and the chef see the rider on an OpenStreetMap map that updates live.
* Privacy: table `rider_locations` holds one point per order, readable only by that order's customer, chef, rider and the admin, and it is deleted when the order leaves `out_for_delivery`.
* Limits: the map shows positions and straight-line distance, not a road route or arrival time.

## Update 5: Urdu
* Switch with the button on the login screen or in Profile / More; the choice is remembered. Urdu lays out right to left.
* Text lives in `lib/core/i18n/urdu.dart`. `test/urdu_test.dart` fails if a new screen sentence has no translation.
* Not translated: push notifications (sent by the server), the PDF order slip, dates, and anything people type.

## Final test list (do on the phone)
Register customer + seller (two phones), approve the seller as admin, add menu + zone + opening hours, order, chat (reply, swipe, clear), push pop-up with the app closed, review, hide the review as admin, record a settlement, "Forgot password" link.

## Maps (free, no key)
* Map tiles: OpenStreetMap through the `flutter_map` package (credit line "OpenStreetMap contributors" is shown on every map, as their licence requires). The public tile server is meant for light use; if the app grows, switch the `urlTemplate` in `lib/core/widgets/map_widgets.dart` to a free-tier provider (MapTiler, Stadia) or self-host.
* "Use my location" uses the phone GPS (`geolocator`); directions open the phone's own maps app (`geo:` link), so no routing service is needed.
* Seller: More > Profile > Business profile > Pin your kitchen. Customer: address form > Pin on the map; the storefront shows the map and the distance; checkout checks the radius.