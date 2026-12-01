# OrderFlow (SSW3401)

Flutter + Supabase order management app for SMEs.

## Setup
1. Create a project at https://supabase.com
2. SQL Editor: paste and run `supabase/schema.sql`
3. (Demo convenience) Authentication > Providers > Email: turn off "Confirm email"
4. Put your Project URL and anon key in `lib/config.dart`
   (Project Settings > API)
5. In this folder run:
   ```
   flutter create . --project-name orderflow --platforms android,ios
   flutter pub get
   flutter run
   ```
   `flutter create .` generates android/ios folders without touching lib/.
6. Android release builds need
   `<uses-permission android:name="android.permission.INTERNET"/>`
   in `android/app/src/main/AndroidManifest.xml`.

## Features
Auth (email/password), customers, products + stock, multi-item orders,
order status flow, payment status, PDF invoices (share to WhatsApp etc.),
dashboard (sales, to-fulfil, unpaid, top products, low stock), order history
per customer. Data is private per user via Row Level Security.
