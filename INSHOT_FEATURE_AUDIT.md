# INSHOT FEATURE AUDIT

**Project audited:** `flutter_starter_kit/`  
**Date:** 2026-08-20  
**Method:** Static inspection of `lib/`, `pubspec.yaml`, Android/iOS manifests, Firebase rules, and env templates. No runtime testing. No packages installed. No application code was changed.

**Scope note:** This repository is a **generic Flutter starter kit** (auth, profile, demo posts, settings). It is **not** an InShot-like video editor. There is no `video_player`, FFmpeg, timeline, editor screen, or AI video pipeline in app code.

---

## 1. ALREADY IMPLEMENTED

Features that are genuinely implemented and wired to UI (starter-kit product, not video editing).

### Authentication (email/password)

- **Feature:** Email/password sign-up and sign-in  
- **Relevant file(s):** `lib/features/auth/screens/login_screen.dart`, `signup_screen.dart`, `lib/features/auth/data/auth_repository.dart`, `lib/features/auth/providers/auth_provider.dart`  
- **Current implementation:** Firebase Auth `createUserWithEmailAndPassword` / `signInWithEmailAndPassword`. On success, Firebase ID token is written to Hive (`LocalStorage.authTokenKey`) for Dio Bearer headers.  
- **Status:** COMPLETE (as a starter auth flow; not video-editor session/project auth)

### Authentication (phone OTP)

- **Feature:** SMS OTP send + verify  
- **Relevant file(s):** `lib/features/auth/screens/otp_screen.dart`, `auth_repository.dart`  
- **Current implementation:** `verifyPhoneNumber` / `PhoneAuthProvider.credential`; Android auto-retrieval path exists.  
- **Status:** COMPLETE (Firebase Phone Auth; requires SHA keys / APNs in a real Firebase project)

### Auth-gated navigation

- **Feature:** Logged-out users redirected to login; logged-in users kept off auth screens  
- **Relevant file(s):** `lib/core/router/app_router.dart`  
- **Current implementation:** `go_router` `redirect` + `authStateProvider`. Public: `/login`, `/signup`, `/otp`. Protected: `/home`, `/profile`, `/settings`. Bottom nav shell: Home / Profile / Settings.  
- **Status:** COMPLETE

### User profile (Firestore)

- **Feature:** Create, read, update, realtime watch, soft-delete  
- **Relevant file(s):** `lib/features/profile/data/profile_repository.dart`, `lib/features/profile/screens/profile_screen.dart`, `lib/features/profile/models/user_profile.dart`  
- **Current implementation:** Collection `profiles`, document id = Auth uid. Name/bio form + live stream.  
- **Status:** COMPLETE (sample profile, not editor projects)

### Gallery image pick + compress + Firebase Storage upload

- **Feature:** Pick photo from gallery, compress JPEG, upload avatar, save `photoUrl`  
- **Relevant file(s):** `lib/core/services/image_upload_service.dart`, `lib/features/profile/providers/profile_provider.dart`, `storage.rules`  
- **Current implementation:** `image_picker` (`ImageSource.gallery` only) → `flutter_image_compress` → `FirebaseStorage.putFile` → download URL. Storage rules: owner-only, `image/*`, max 5MB.  
- **Status:** COMPLETE (avatars only; not media import for editing)

### Runtime permissions (partial product use)

- **Feature:** Gallery + notifications permission helpers; camera helper exists  
- **Relevant file(s):** `lib/core/services/permission_service.dart`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist`  
- **Current implementation:** Gallery used by avatar upload. Notifications used by FCM. Camera permission **API exists but is not called** from any feature. No microphone / video / media-video permissions.  
- **Status:** PARTIAL (see section 2)

### HTTP client + Result error mapping

- **Feature:** Dio client, `ApiService` GET/POST/PUT/DELETE, user-facing error mapping  
- **Relevant file(s):** `lib/core/api/dio_client.dart`, `api_service.dart`, `error_handler.dart`, `api_result.dart`  
- **Current implementation:** Base URL from `.env` `BASE_URL`. Bearer token from Hive. Timeouts 15s. Demo Home uses **absolute** JSONPlaceholder URL, not a product API.  
- **Status:** COMPLETE (generic networking layer only)

### Local key-value storage

- **Feature:** Persist theme, notification pref, auth token  
- **Relevant file(s):** `lib/core/utils/local_storage.dart`, `lib/features/settings/`  
- **Current implementation:** Hive box `app_storage`. Not encrypted. Not a project/draft database.  
- **Status:** COMPLETE (KV store only)

### Demo remote list UI

- **Feature:** Home posts list with loading/error/empty/retry  
- **Relevant file(s):** `lib/features/home/screens/home_screen.dart`, `home_repository.dart`  
- **Current implementation:** `GET https://jsonplaceholder.typicode.com/posts`. Reference Riverpod `AsyncValue` pattern.  
- **Status:** COMPLETE (demo only; unrelated to video)

### Observability + FCM

- **Feature:** Analytics, Crashlytics, Sentry, FCM token on profile  
- **Relevant file(s):** `lib/main.dart`, `lib/core/services/analytics_service.dart`, `fcm_service.dart`  
- **Current implementation:** Wired at app start; FCM after login.  
- **Status:** COMPLETE (ops, not editor)

---

## 2. PARTIALLY IMPLEMENTED

Code exists but is incomplete for InShot (or even incomplete inside this kit).

### Camera permission (unused)

- **What exists:** `PermissionService.requestCameraPermission()`, Android `CAMERA`, iOS `NSCameraUsageDescription`, camera icon on profile.  
- **What is missing:** No `ImageSource.camera` pick. Icon opens **gallery** upload. No video capture.  
- **Relevant files:** `permission_service.dart`, `image_upload_service.dart`, `profile_screen.dart`, `AndroidManifest.xml`, `Info.plist`

### REST API integration

- **What exists:** Dio + `BASE_URL` + Bearer interceptor + `ApiService`.  
- **What is missing:** No product endpoints (projects, upload, AI, export, jobs). Home bypasses `BASE_URL` with a hardcoded public URL. No token refresh / 401 logout. No upload progress. No WebSocket.  
- **Relevant files:** `dio_client.dart`, `api_service.dart`, `home_repository.dart`, `.env.example`

### Auth token for APIs

- **What exists:** ID token saved on login and `authStateChanges`.  
- **What is missing:** No `IdTokenChanges` / periodic refresh. Hive stores token in plaintext. Token is for Firebase, not a custom backend session.  
- **Relevant files:** `auth_repository.dart`, `local_storage.dart`, `dio_client.dart`

### Image upload

- **What exists:** Single still image → Storage.  
- **What is missing:** Video/audio pick, multi-file import, progress UI, background upload, video MIME in Storage rules (currently **images only**, 5MB).  
- **Relevant files:** `image_upload_service.dart`, `storage.rules`

### Architecture for a future editor

- **What exists:** `features/*/models|data|providers|screens`, repository interfaces, Riverpod providers.  
- **What is missing:** Domain layer, editor state, timeline models, DI beyond Riverpod, local DB for drafts, native video modules.  
- **Relevant files:** `lib/features/`, `lib/core/providers/core_providers.dart`

---

## 3. NOT IMPLEMENTED

These InShot-like areas have **zero** app implementation (not even stubs in `lib/`).

**Project / media:** create project, import video, import images as clips, camera/gallery for video, multiple media files, media preview player, media metadata (duration/fps/resolution), draft/project save, local project storage.

**Video editing:** trim, cut, split, merge, crop, rotate, resize, canvas/aspect ratio, speed, reverse, freeze frame, PIP, video layers, timeline, clip positioning, keyframes.

**Audio:** add music, audio timeline, trim audio, volume, fade, multiple tracks, voice recording, voice-over, audio extraction, beat detection.

**Text / captions:** add/edit text, fonts, size, color, alignment, text animations, positioning, auto captions, caption timing/styling.

**Effects / filters:** filters, video effects, transitions, stickers, emoji, blur, background effects, chroma key / green screen.

**AI:** auto captions, background removal, object detection, smart tracking, face detection, AI effects/enhancement, voice enhancement, speech editing, auto beat, AI reel generation, AI assistant, NL editing commands.

**Video engine:** FFmpeg, MediaCodec, AVFoundation, VideoToolbox, OpenGL, Metal, GPU processing, hardware encoding, preview/export rendering.

**Export:** MP4 export, 720p/1080p/4K, 30/60 FPS, compression, progress, background export, save to gallery, share, export errors.

**Monetization:** subscription / IAP / RevenueCat / Stripe — none.

**Packages in `pubspec.yaml` with no video stack:** no `video_player`, `ffmpeg_kit`, `camera`, `photo_manager`, `just_audio`, `ml_kit`, etc.

---

## 4. FLUTTER FRONTEND STATUS

### Screens

| Route | Screen | Purpose |
|-------|--------|---------|
| `/login` | `LoginScreen` | Email/password |
| `/signup` | `SignupScreen` | Email/password |
| `/otp` | `OtpScreen` | Phone OTP |
| `/home` | `HomeScreen` | JSONPlaceholder posts |
| `/profile` | `ProfileScreen` | Firestore name/bio/avatar |
| `/settings` | `SettingsScreen` | Theme, notification pref, sign-out, version |

No editor, media library, timeline, export, or AI screens.

### Editor UI

None. UI kit is generic: `custom_button`, `custom_text_field`, `custom_app_bar`, dialogs, loading/error/empty widgets (`lib/core/widgets/`).

### Timeline

None.

### State management

**Riverpod 2** (`flutter_riverpod`): `Provider`, `StreamProvider`, `AsyncNotifierProvider`. Auth stream vs form actions split correctly. Profile stream vs mutations split. No editor state graph.

### Navigation

**go_router 17** + `StatefulShellRoute.indexedStack` (three tabs). Auth redirect. Documented pattern for adding protected routes.

### Media handling

Still images for avatars only. No video/audio widgets. `cached_network_image` for avatar URLs.

### Local storage

Hive KV: `auth_token`, `theme_mode`, `notifications_enabled`. No project JSON, no SQLite/Isar/Drift for timelines.

### Export UI

None.

---

## 5. BACKEND / API STATUS

Inspected **only** Flutter-connected code (plus Firebase rules in this repo). No video-editor backend exists in this Flutter project.

### Existing APIs

| Kind | Status |
|------|--------|
| API base URL | `BASE_URL` in `.env` (`https://api.example.com` in `.env.example`) |
| API client | Dio + `ApiService` |
| Authentication APIs | Firebase Auth SDK (not REST `/login`) |
| User APIs | Firestore `profiles` CRUD |
| Project APIs | None |
| Upload APIs | Firebase Storage `putFile` for avatars |
| AI APIs | None |
| Video processing APIs | None |
| Job/queue APIs | None |
| Export APIs | None |
| Subscription APIs | None |
| Error handling | Dio → `mapDioErrorToMessage`; Firebase exceptions mapped in repositories |
| Token handling | Firebase ID token in Hive → `Authorization: Bearer` |
| Upload progress | Not implemented (`putFile` awaited with no `snapshotEvents` UI) |
| WebSocket / realtime | Firestore `snapshots()` on profile only; no sockets |

### Demo HTTP

`HomeRepository.postsUrl` = `https://jsonplaceholder.typicode.com/posts` — public placeholder, not your backend.

### Missing backend integration (for InShot)

Project CRUD, media upload (multipart / resumable / GCS), transcode jobs, AI job polling, signed URLs, export status, entitlements. Website-builder SaaS under `MASTER_PROJ` is a **separate** Next.js/Prisma product and is **not** wired to this Flutter app.

---

## 6. VIDEO ENGINE STATUS

**None.**

| Technology | In this Flutter app? |
|------------|----------------------|
| FFmpeg | No |
| MediaCodec | No |
| AVFoundation | No (beyond whatever Flutter engine uses internally for the UI; **not** used for editing) |
| VideoToolbox | No |
| OpenGL / Metal / GPU video | No |
| Hardware encoding | No |
| Preview rendering | No |
| Export rendering | No |

`flutter_image_compress` is still-image compression for avatars, not a video pipeline.

---

## 7. AI STATUS

| Feature | Status |
|---------|--------|
| AI auto captions | Missing |
| AI background removal | Missing |
| Object detection | Missing |
| Smart tracking | Missing |
| Face detection | Missing |
| AI effects | Missing |
| AI enhancement | Missing |
| Voice enhancement | Missing |
| AI speech editing | Missing |
| Auto beat | Missing |
| AI reel generation | Missing |
| AI video editing assistant | Missing |
| Natural-language editing commands | Missing |

No ML Kit, TensorFlow Lite, Whisper, or LLM client in `lib/`.

---

## 8. ARCHITECTURE REVIEW

**Verdict: GOOD** (as a **mobile starter kit**) / **NEEDS IMPROVEMENT** (as an **InShot product**)

**Why GOOD for a kit:** Clear `core/` vs `features/`; repository interfaces; `Result` instead of thrown Dio errors; Riverpod overrides after async init; auth vs UI loading split; Firestore conventions; documented README.

**Why NEEDS IMPROVEMENT for InShot:** No domain models for clips/tracks; no native/FFI video layer; Hive is not a project store; 15s timeouts; no isolate strategy for media; Storage rules block video; camera unused; REST unused for product.

**Not MAJOR PROBLEMS** in the sense of a broken kit — the problem is **product mismatch**, not a messy editor codebase.

---

## 9. PERFORMANCE RISKS

These are **future** risks because there is no video path yet. Current app risks are small.

1. **No proxy/thumbnail pipeline** — when video is added later, full-resolution decode on the UI isolate will OOM / jank.  
2. **No isolates / `compute` in app code** — image compress runs on the plugin side; there is no isolate pattern for FFmpeg or frame extraction.  
3. **API timeout 15s** (`AppConstants.apiTimeout`) — will fail large uploads.  
4. **Storage 5MB image cap** — cannot store editor media as-is.  
5. **Home list** uses `itemExtent` (good); Crashlytics debug crash button is debug-only (fine).  
6. **4K/60fps** — UNKNOWN / NOT VERIFIED (no player, no encoder).  
7. **Hive on UI thread** — acceptable for KV; not for timeline JSON of large projects.

---

## 10. SECURITY RISKS

1. **Firebase ID token in unencrypted Hive** — `LocalStorage.authTokenKey`. Device backup / root can read it. Prefer `flutter_secure_storage` (or equivalent).  
2. **Firebase client API keys in `lib/firebase_options.dart`** — normal for Firebase apps; still restrict by App Check, SHA, bundle id. Do not treat as server secrets.  
3. **Sentry DSN in `.env`** — client DSN is expected; keep `.env` gitignored (template uses `.env.example`).  
4. **Bearer token on all Dio calls** — fine if `BASE_URL` is yours; dangerous if pointed at untrusted hosts.  
5. **Hardcoded JSONPlaceholder** — no secret, but shows REST is a demo.  
6. **Storage rules** — good for avatars (auth + owner + image + size). **Insufficient** for a video product (no video paths, no virus/type checks beyond contentType).  
7. **No App Check / Play Integrity** in code — UNKNOWN / NOT VERIFIED in Firebase console.  
8. **Camera unused but declared** — extra permission surface if shipped as-is.

Do **not** commit real `.env` secrets. This audit did not paste live DSN/token values.

---

## 11. INSHOT COVERAGE SCORE

| Area | Score |
|------|------:|
| Media Management | 2/10 |
| Video Editing | 0/10 |
| Timeline | 0/10 |
| Audio | 0/10 |
| Text/Captions | 0/10 |
| Effects/Filters | 0/10 |
| AI Features | 0/10 |
| Video Engine | 0/10 |
| Export | 0/10 |
| Backend/API | 3/10 |
| Architecture | 7/10 |
| **Overall InShot-like Coverage** | **1/10** |

**Scoring notes:** Media 2 = gallery avatar + permissions scaffolding, not an editor library. Backend 3 = Firebase Auth/Firestore/Storage + empty Dio shell. Architecture 7 = clean kit, zero editor architecture.

---

## 12. TOP 20 MISSING FEATURES

1. Native/cross-platform **video preview + playback** (player + seek) — HIGH  
2. **Media import** (multi video/image from gallery; later camera) — HIGH  
3. **Project / draft model + local persistence** (clips, tracks, canvas) — HIGH  
4. **Timeline UI** (tracks, playhead, zoom, clip select) — HIGH  
5. **Trim / split / delete clips** on the timeline — HIGH  
6. **Export pipeline** (MP4, progress, cancel, error) — HIGH  
7. **Hardware-backed encode** (MediaCodec / VideoToolbox or FFmpeg with hwaccel) — HIGH  
8. **Proxy / thumbnail generation** for timeline (avoid full-res on UI) — HIGH  
9. **Canvas / aspect ratio** (9:16, 1:1, 16:9) — HIGH  
10. **Audio track** (import music, volume, trim) — HIGH  
11. **Save to gallery + share** after export — HIGH  
12. **Text overlays** (position, font, color) — MEDIUM  
13. **Transitions + basic filters** — MEDIUM  
14. **Speed / reverse / freeze** — MEDIUM  
15. **Crop / rotate / resize** — MEDIUM  
16. **Voice-over recording** — MEDIUM  
17. **Cloud project sync / resumable media upload** — MEDIUM  
18. **AI auto-captions** (speech-to-text + timing) — MEDIUM  
19. **PIP / multiple video layers / keyframes** — LOW (after core editor)  
20. **Chroma key, tracking, NL assistant, 4K/60 export options** — LOW (after engine exists)

---

## 13. CURRENT PROJECT VERDICT

**Can this current Flutter project realistically become an InShot-like AI video editor?**

### YES WITH MAJOR WORK

It can be the **application shell** (auth, profile, networking, navigation, theming). It **cannot** become InShot by iterating on current screens. Almost all editor value must be **new**: native video engine, timeline, export, and later AI.

**Biggest 5 reasons:**

1. **No video engine** — nothing to preview, compose, or export.  
2. **No editor UX** — no timeline, canvas, or media library screens.  
3. **Media stack is avatar-only** — gallery stills, 5MB image Storage rules, no video permissions.  
4. **No project persistence** — Hive KV cannot represent an NLE document.  
5. **No AI or processing backend** — Dio/Firebase are generic; JSONPlaceholder is a demo.

**What you should reuse:** Riverpod + go_router + `Result` repositories + Firebase Auth + (optionally) Firestore for user/cloud metadata — then add a dedicated `features/editor/` + native module.

---

## Appendix: File map (`lib/`)

```
lib/
  main.dart
  firebase_options.dart
  core/
    api/          dio_client, api_service, api_result, error_handler
    constants/    app_constants, firestore_constants
    providers/    core_providers, fcm_providers
    router/       app_router, main_shell
    services/     analytics, fcm, image_upload, permission
    theme/        app_theme
    utils/        local_storage
    widgets/      button, field, app bar, dialog, sheet, loading, error, empty
  features/
    auth/         login, signup, otp
    home/         JSONPlaceholder posts
    profile/      Firestore profile + avatar
    settings/     theme, notifications, sign-out
```

**Next actions:** see `INSHOT_NEXT_TASKS.md`.
