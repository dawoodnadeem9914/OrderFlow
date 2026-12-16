# OrderFlow – Launch checklist (Phase 5)

Work through these in order. Ticks show what the app files already do.

## 1. Already done in the code
- [x] App name **OrderFlow** (Android, iPhone, web tab)
- [x] New app icon (Android adaptive icon + web icons + favicon)
- [x] Android app ID `com.orderflow.app` (android/app/build.gradle.kts)
- [x] Internet permission for the release build (AndroidManifest.xml)
- [x] Release signing reads `android/key.properties`
- [x] Privacy policy inside the app (login page, customer Profile, Shop settings)
      and as a web page `web/privacy.html`
- [x] "Delete my account" for customers (Profile) and owners (Shop settings)
- [x] Friendly error and "No internet connection" messages

## 2. Before you publish (you do these)
1. **Choose the final app ID.** `com.orderflow.app` may already be taken on
   Google Play. If Play says so, change `applicationId` in
   `android/app/build.gradle.kts` (e.g. `com.dawood.orderflow`).
   It can never change after the first upload.
2. **Privacy policy email.** Replace `your-email@example.com` in
   `lib/screens/privacy_policy_screen.dart` and `web/privacy.html`.
3. **Version.** In `pubspec.yaml`, `version: 1.0.0+1` = name 1.0.0, build 1.
   Increase the number after `+` for every upload (1.0.1+2, ...).

## 3. Create your upload key (once)
In PowerShell:
```
keytool -genkey -v -keystore C:\Users\Dawood\orderflow-upload-key.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
(keytool comes with Android Studio: `C:\Android\AndroidStudio\jbr\bin\keytool.exe`
if the command is not found.)

Then copy `android/key.properties.example` to `android/key.properties`
and fill in the passwords and path. Back up the .jks file and passwords
somewhere safe (not in Git).

## 4. Build
```
flutter clean
flutter pub get
flutter build appbundle --release
```
Upload file: `build/app/outputs/bundle/release/app-release.aab`

To test the release build on your phone first:
```
flutter build apk --release
flutter install
```
Check that sign-in, the shop, images and checkout work (this catches
release-only problems such as missing internet permission).

## 5. Supabase settings (Dashboard)
- **Authentication → URL Configuration → Site URL**: set to your website
  (where the web version is hosted). The confirmation email links go there.
- **Authentication → Emails**: optionally customise the confirmation email
  with the OrderFlow name.
- **Database → Backups**: the free plan has daily backups for 7 days only;
  export important data regularly (Reports → Download CSV).
- Keep the **service_role key out of the app** (the app only uses the anon key).

## 6. Host the web version + privacy policy link
```
flutter build web --release
```
Upload the `build/web` folder to any static host (Firebase Hosting, Netlify,
GitHub Pages, Vercel). Your privacy policy link is then
`https://YOUR-SITE/privacy.html`; Google Play needs this link.

## 7. Google Play Console
1. Create a developer account (one-time USD 25 fee) and create the app.
2. **Store listing**: name, short description, full description, the
   512×512 icon (`web/icons/Icon-512.png`), a 1024×500 feature graphic and
   at least 2 phone screenshots.
3. **App content**:
   - Privacy policy: your `privacy.html` link.
   - **Data safety**: the app collects name, email, phone, address, photos
     (optional), purchase history; all sent over HTTPS; not shared with
     third parties for ads; users can request deletion (in-app).
   - **Account deletion**: in-app (Profile / Shop settings → Delete my
     account) plus your privacy page as the web link.
   - App access: give reviewers a test **owner** login and a test
     **customer** login.
   - Ads: No. Target audience: 18+ (or 13+).
4. **Testing**: new personal accounts must run a **closed test with at
   least 12 testers for 14 days** before production access.
5. Upload the `.aab` to the testing track, then production.