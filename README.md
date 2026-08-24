# Flutter Starter Kit

Reusable Flutter template with **Riverpod**, **Dio**, **Hive**, **Firebase Auth**, **Firestore**, **Storage**, **FCM**, **Analytics**, **Crashlytics**, and **go_router**.

**InShot-like video editor:** audit [INSHOT_FEATURE_AUDIT.md](./INSHOT_FEATURE_AUDIT.md) · tasks [INSHOT_NEXT_TASKS.md](./INSHOT_NEXT_TASKS.md) · **Step 0 blueprint** [EDITOR_PRODUCT_BLUEPRINT.md](./EDITOR_PRODUCT_BLUEPRINT.md).

[![CI](https://github.com/OWNER/REPO/actions/workflows/ci.yml/badge.svg)](https://github.com/OWNER/REPO/actions/workflows/ci.yml)

> Replace `OWNER/REPO` in the badge URL after you push this kit to GitHub.

## Table of contents

1. [Overview](#1-overview)
2. [Getting Started](#2-getting-started)
3. [Architecture](#3-architecture)
4. [Adding a New Feature](#4-adding-a-new-feature)
5. [Auth Flow](#5-auth-flow)
6. [Firestore Data Model Conventions](#6-firestore-data-model-conventions)
7. [Image Upload](#7-image-upload)
8. [Push Notifications Setup](#8-push-notifications-setup)
9. [Adding a New Protected Route](#9-adding-a-new-protected-route)
10. [Environment Variables Reference](#10-environment-variables-reference)
11. [Cloning This Template for a New Project](#11-cloning-this-template-for-a-new-project)
12. [Analytics & Crashlytics](#12-analytics--crashlytics)
13. [Error Monitoring (Sentry)](#13-error-monitoring-sentry)
14. [Permissions](#14-permissions)
15. [Settings](#15-settings)

---

## 1. Overview

| Area | What's included |
|------|-----------------|
| Networking | `DioClient`, `ApiService`, sealed `Result` / `FailureException` |
| Storage | Hive `LocalStorage` (auth token for Dio) |
| State | Riverpod (`Provider` / `AsyncNotifier` / `StreamProvider`) |
| UI kit | Theme + reusable widgets (button, field, loading, error, empty, dialog, sheet, app bar) |
| Auth | Email/password + phone OTP (Firebase Auth) |
| Data | Firestore profile CRUD sample + Storage image upload |
| Push | FCM token on profile + foreground SnackBar |
| Permissions | `PermissionService` (camera, gallery, notifications) |
| Settings | Theme, notification pref, sign-out, app version |
| Analytics | `AnalyticsService` + Firebase Analytics |
| Crash reporting | Crashlytics wired in `main.dart` (+ debug test crash on Home) |
| Navigation | `go_router` with auth redirects + Home/Profile bottom nav |

Sample features: `lib/features/home/`, `lib/features/auth/`, `lib/features/profile/`.

---

## 2. Getting Started

```bash
git clone <this-repo>
cd flutter_starter_kit
flutter pub get
cp .env.example .env   # set BASE_URL if you use the REST API layer
```

Connect Firebase (required — config files are gitignored):

```bash
dart pub global activate flutterfire_cli
firebase login
flutterfire configure --project=<YOUR_PROJECT_ID> --platforms=android,ios,web
```

Enable **Email/Password** (and optionally **Phone**) under Authentication → Sign-in method.

Deploy rules (from repo root):

```bash
firebase use <YOUR_PROJECT_ID>
firebase deploy --only firestore:rules,storage
```

Run:

```bash
flutter run
```

---

## 3. Architecture

```text
lib/
  core/           # shared, no business features
    api/          # Dio, Result, error mapping
    constants/    # AppConstants, FirestoreConstants
    providers/    # localStorage, apiService, FCM
    router/       # go_router + MainShell
    services/     # ImageUploadService, FcmService
    theme/
    utils/        # LocalStorage
    widgets/
  features/
    auth/
    home/         # reference Riverpod + ApiService pattern
    profile/      # reference Firestore CRUD pattern
```

**Feature layout (copy this):**

```text
features/<name>/
  models/
  data/          # repository → Result
  providers/     # Riverpod
  screens/
```

Wire shared deps in `main.dart`: dotenv → Firebase → Hive → `ProviderScope` overrides → `MaterialApp.router`.

---

## 4. Adding a New Feature

1. Copy `lib/features/home/` → `lib/features/your_feature/`.
2. Rename `Post` → your model, `postsProvider` → your provider, etc.
3. Point the repository at your API (or Firestore) endpoint.
4. Keep `Success` → data and `Failure` → `throw FailureException(...)`.
5. Screen: `ref.watch` + `when(loading/error/data)` with core widgets.
6. Register a route (see [§9](#9-adding-a-new-protected-route)).

---

## 5. Auth Flow

- **Signup / login** → `authActionProvider` (form loading/errors) → `AuthRepository` → Firebase.
- **OTP** → `sendOtp` → `verificationId` → `verifyOtp`.
- On success, ID token is saved to `LocalStorage.authTokenKey` for Dio.
- **`authStateProvider`** drives router redirects (`null` = logged out).
- Keep form actions on `authActionProvider`; do not block the auth stream.

Routes: `/login`, `/signup`, `/otp` (public). `/home`, `/profile` (protected).

---

## 6. Firestore Data Model Conventions

| Rule | Detail |
|------|--------|
| Collection names | Lowercase plural — use `FirestoreConstants` (e.g. `profiles`) |
| Document ids | Prefer Auth `uid` for user-owned docs |
| Timestamps | `createdAt` / `updatedAt` as Firestore `Timestamp` (`FieldValue.serverTimestamp()`) |
| Soft delete | Prefer `isDeleted: true` over hard deletes |
| Models | `fromJson` / `toJson` + `fromFirestore` / `toFirestore` |

---

## 7. Image Upload

```dart
final result = await ref.read(imageUploadServiceProvider).pickAndUploadImage(
  storagePath: '${FirestoreConstants.profileStoragePath(uid)}/avatar.jpg',
);
```

- Gallery pick → compress → Firebase Storage → download URL.
- `Failure` with code `CANCELLED` = user dismissed picker.
- Storage rules: authenticated owner, `image/*`, max 5MB (`storage.rules`).

Profile screen camera button calls `ProfileActionNotifier.updatePhoto()`.

---

## 8. Push Notifications Setup

1. `flutterfire configure` (native config + `firebase_options.dart`).
2. iOS: Push capability + APNs key in Firebase Console.
3. App registers `firebaseMessagingBackgroundHandler` in `main` and calls `FcmService.initializeForUser(uid)` after login.
4. Token stored on `profiles/{uid}.fcmToken`.
5. Test: Console → Cloud Messaging → send test message using that token.

---

## 9. Adding a New Protected Route

Anything **not** in `AppRoutes.authPaths` already requires login (including `/profile`).

1. Add a path on `AppRoutes` (e.g. `static const settings = '/settings';`).
2. Add it to `AppRoutes.protectedPaths` (documentation).
3. Add a `GoRoute` — usually as a new `StatefulShellBranch` under the shell, or a top-level route.
4. **Do not** put it in `authPaths`.
5. Optional: add a `NavigationDestination` in `MainShell`.

```dart
// app_router.dart — redirect (unchanged logic)
if (!loggedIn && !onAuthRoute) return AppRoutes.login;
```

---

## 10. Environment Variables Reference

| Variable | File | Purpose |
|----------|------|---------|
| `BASE_URL` | `.env` | Dio base URL for `ApiService` |
| `SENTRY_DSN` | `.env` | Sentry DSN (optional; empty disables) |

- Template ships `.env.example` only; copy to `.env` locally (gitignored).
- Load in `main`: `await dotenv.load(fileName: '.env');`

---

## 11. Cloning This Template for a New Project

Manual steps after clone (cannot be automated for your new Firebase/app ids):

1. **Rename the app** — Android `applicationId` / `namespace` in `android/app/build.gradle.kts`, iOS `PRODUCT_BUNDLE_IDENTIFIER` in Xcode / `project.pbxproj`.
2. **Create a Firebase project** (or pick an existing one).
3. **Run** `flutterfire configure` so `lib/firebase_options.dart`, `google-services.json`, and `GoogleService-Info.plist` are generated (these are gitignored on purpose).
4. **Copy** `.env.example` → `.env` and set `BASE_URL`.
5. **Enable** Auth providers; create Firestore + Storage; `firebase deploy --only firestore:rules,storage`.
6. **Update** `AppConstants.appName` and theme seed in `app_theme.dart` for branding.
7. **Android Phone Auth** (if needed): add SHA-1/SHA-256 in Firebase project settings.
8. **iOS Push** (if needed): upload APNs key.
9. `flutter pub get` && `flutter run`.

Optional: delete sample features you do not need (`home` JSONPlaceholder demo) after you have your first real feature.

---

## 12. Analytics & Crashlytics

This kit includes `firebase_analytics` and `firebase_crashlytics`.

### Enable in Firebase Console

1. Open [Firebase Console](https://console.firebase.google.com/) → your project.
2. **Analytics** — usually enabled with the project; confirm Google Analytics is linked.
3. **Crashlytics** — open **Build → Crashlytics** and click **Enable Crashlytics** if you have not already. Until this is enabled, crashes will not appear in the dashboard.

### Usage in code

```dart
// Log a custom event
ref.read(analyticsServiceProvider).logEvent('button_tap', params: {'screen': 'home'});

// Log a screen view
ref.read(analyticsServiceProvider).logScreenView('profile');
```

`AnalyticsService` lives at `lib/core/services/analytics_service.dart` and is exposed via `analyticsServiceProvider`.

Crash reporting is wired in `main.dart`:

- `FlutterError.onError` → `FirebaseCrashlytics.recordFlutterFatalError`
- `PlatformDispatcher.instance.onError` → `recordError(..., fatal: true)`
- Collection is **off in debug** (so noisy local errors do not fill the console) and **on in profile/release**

### Verify Crashlytics

1. Run a **debug** build, open Home, tap the bug icon (debug-only). That button re-enables collection then calls `FirebaseCrashlytics.instance.crash()`.
2. Restart the app so the crash report can upload.
3. In Firebase Console → Crashlytics, wait a few minutes for the test crash to appear.

### Verify Analytics

1. Log an event from code (or open Home — it calls `logScreenView('home')`).
2. Firebase Console → Analytics → DebugView (enable debug mode on the device) or Events after 24h processing.

---

## 13. Error Monitoring (Sentry)

This kit uses **Sentry** (`sentry_flutter`) **alongside** Firebase Crashlytics.

| Tool | Use for |
|------|---------|
| **Sentry** | Detailed errors, breadcrumbs, context, performance traces, release health |
| **Crashlytics** | Native/Flutter fatal crash reporting in Firebase Console |

### Setup

1. Create a Sentry project (Flutter).
2. Put the DSN in `.env` as `SENTRY_DSN=…` (see `.env.example`).
3. Restart the app — `SentryFlutter.init` in `main.dart` reads the DSN.

Empty `SENTRY_DSN` disables sending (safe for local clones).

Unhandled errors are reported to **both** Sentry and Crashlytics via the shared `FlutterError.onError` / `PlatformDispatcher` handlers.

---

## 14. Permissions

Runtime permissions go through `PermissionService` (`lib/core/services/permission_service.dart`) using `permission_handler`.

| Permission | Method | Why |
|------------|--------|-----|
| Camera | `requestCameraPermission()` | Take a profile photo (ready for camera picker flows) |
| Gallery / photos | `requestGalleryPermission()` | Pick a profile image (`ImageUploadService`) |
| Notifications | `requestNotificationPermission()` | FCM push (`FcmService`) |

**Results:** `Success(true)` granted, `Success(false)` denied this time, `Failure` with `PERMISSION_PERMANENTLY_DENIED` → call `openAppSettingsPage()` (the upload flow shows an **Open Settings** dialog).

**Platform strings / manifests**

- **iOS** (`ios/Runner/Info.plist`): `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSUserTrackingUsageDescription`
- **iOS** (`ios/Podfile`): enables `PERMISSION_CAMERA`, `PERMISSION_PHOTOS`, `PERMISSION_NOTIFICATIONS` for `permission_handler`
- **Android** (`AndroidManifest.xml`): `CAMERA`, `READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE` (≤32), `POST_NOTIFICATIONS`

Denied notification permission does **not** crash the app — FCM init returns success and skips token registration.

---

## 15. Settings

Protected route **`/settings`** (bottom nav: Settings).

| Control | Behavior |
|---------|----------|
| Theme | Light / Dark via `SegmentedButton`, persisted in Hive (`theme_mode`) |
| Push notifications | In-app preference (`notifications_enabled`); when off, FCM is not initialized |
| Sign out | `CustomDialog` confirmation → `authActionProvider.signOut()` |
| Version | `package_info_plus` (`version` + build number) |

Providers live in `lib/features/settings/providers/settings_provider.dart`. `MyApp` watches `themeModeProvider` for `MaterialApp.router.themeMode`.
