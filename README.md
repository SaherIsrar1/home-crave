# HomeCrave

Homemade food ordering marketplace for **Pir Mahal** (Customer, Seller/Home chef, Admin). Flutter + Supabase + Firebase Cloud Messaging, free OpenStreetMap maps.

* Design: Figma file "HomeCrave" (Brand Kit, Customer, Seller and Admin pages) - see `docs/DESIGN_PLAN.md`.
* Backend: `docs/BACKEND.md` (tables, security rules, functions, setup and test checklist).
* Database + server code: `supabase/migrations/01..07_*.sql` and `supabase/functions/send-push/index.ts`.
* Requirements: `HomeCrave_Requirements_Document.pdf` v1.0.

## Features
* **Customer**: browse food and chefs, search/categories, map + distance, cart (one chef per order), cash checkout (delivery zone or pickup), schedule for later, promo codes, order again, daily portions (N left / sold out), live order tracking, chat with the chef (reply, seen, clear), reviews, favourites, addresses with map pin, push notifications.
* **Seller**: application and admin approval, menu with photo/video, delivery zones, opening hours, kitchen pin and radius, order workflow, chat, commission balance.
* **Admin**: approvals, sellers/customers, categories, orders, commission settlements, reports, review moderation, app settings and home banner.

## Run
```
flutter pub get
flutter analyze
flutter test
flutter run
```
Release APK: `flutter build apk --release` -> `build/app/outputs/flutter-apk/app-release.apk`.

## Structure
```
lib/
  core/       config, theme (cream / terracotta / herb green / brown), router, shared widgets, utils, push
  features/
    auth/  customer/  seller/  admin/  chat/  notifications/  common/ (models, order widgets)
      viewmodels/  screens/            # simple MVVM with Provider, navigation with GoRouter
supabase/     migrations + Edge Function
docs/         design plan and backend guide
```

## Admin account
There is no public admin sign-up. Create the user in Supabase (Authentication -> Users, Auto Confirm) and run
`update public.profiles set role = 'admin' where email = '...';` (see `docs/BACKEND.md`).

Map data (c) OpenStreetMap contributors.
