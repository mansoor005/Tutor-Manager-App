# Tutor Manager: release checklist

Do these steps in order before the first Play Store upload.

## 1. Create your upload key (once, ever)

The upload key proves future updates come from you. **If you lose it or its
password, you need Google support to reset it.** Keep it OUTSIDE the project
folder and back it up (for example, a USB drive and your password manager).

Run in PowerShell. It asks you to choose a password and for your name /
organisation (Codedway):

```powershell
New-Item -ItemType Directory -Force "$env:USERPROFILE\keys"
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v -keystore "$env:USERPROFILE\keys\tutor_manager_upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

## 2. Create `android/key.properties`

Create the file `android/key.properties` (it is git-ignored, never share it)
with your own password and Windows user name. Use forward slashes in the path:

```properties
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=upload
storeFile=C:/Users/YOUR_WINDOWS_USER/keys/tutor_manager_upload.jks
```

When this file exists, release builds are signed with your key. Without it they
fall back to debug keys, which Play rejects.

## 3. Put in the real AdMob ids

In the AdMob console: add the app (Android, not yet on Play is fine), create a
**Banner** ad unit, and publish a GDPR message under **Privacy & messaging**.

- `android/app/src/main/AndroidManifest.xml`: replace the test value of
  `com.google.android.gms.ads.APPLICATION_ID` (`ca-app-pub-...~...`).
- `lib/services/ads.dart`: replace `_realBanner` (`ca-app-pub-.../...`).

Debug builds always show test ads anyway. **Never tap your own real ads.**

## 4. Privacy policy

Publish the text in `docs/privacy_policy.md` (fill in your contact email first)
on the Codedway website or Google Sites, then set `privacyPolicyUrl` in
`lib/screens/settings_screen.dart` to that link. The same link goes into Play
Console.

## 5. Build the bundle

```powershell
flutter build appbundle
```

Output: `build/app/outputs/bundle/release/app-release.aab`. Upload this file.

## 6. Every update after that

Bump the build number in `pubspec.yaml` (`version: 1.0.0+1` -> `1.0.1+2`) and
`appVersion` in `lib/screens/settings_screen.dart`, then build again.

## 7. Play Console

- Store listing and app content answers: `docs/play_store_listing.md`.
- App icon (512x512) and feature graphic (1024x500): `docs/store_assets/`.
- Screenshots: take them on your phone (Today, Student detail with dues,
  Reports, Reminder sheet, Students "With dues") with realistic sample names.
- Personal developer account: run a **closed test with at least 12 testers
  opted in for 14 days in a row** before you can apply for production.
  Recruit 15-20 to be safe.
