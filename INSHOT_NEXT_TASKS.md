# InShot-like editor — next tasks

Use this checklist **after** the audit in `INSHOT_FEATURE_AUDIT.md`.  
Do **not** treat the current Home/Profile demo as the editor. Keep the starter kit patterns (Riverpod, repositories, `Result`, go_router).

Priority: **P0** must exist before a usable editor. **P1** makes it competitive. **P2** is InShot/AI polish.

---

## Phase 0 — Product and engine decision (do this first)

- [ ] **T0.1** Write a one-page product slice: first shippable loop = import 1 video → trim → export MP4 → save to gallery.  
- [ ] **T0.2** Choose engine (do not install until you decide):  
  - Android: MediaCodec / Media3 Transformer  
  - iOS: AVFoundation / VideoToolbox  
  - Cross-cut: FFmpeg (slower, easier to start, weaker for realtime preview)  
- [ ] **T0.3** Decide preview strategy: native texture view vs Flutter `video_player` for **playback only** (editing composition must still be native or GPU).  
- [ ] **T0.4** Decide local project format (JSON document: clips, in/out, canvas, audio tracks).

---

## Phase 1 — Foundations on this kit (P0)

- [ ] **T1.1** Add feature folders: `features/projects/`, `features/editor/`, `features/export/` (models + repository interfaces first).  
- [ ] **T1.2** Add routes: `/projects`, `/editor/:projectId`, `/export/:jobId` (follow `app_router.dart` protected-route comments).  
- [ ] **T1.3** Replace Hive-only drafts later; for now add a **project store** (Isar/Drift/SQLite) — do not store timelines as a single untyped Hive map.  
- [ ] **T1.4** Move Firebase ID token to **secure storage**; keep Dio interceptor.  
- [ ] **T1.5** Add Android `READ_MEDIA_VIDEO` / `RECORD_AUDIO` and iOS mic/photo-video usage strings **only when** those flows exist.  
- [ ] **T1.6** Extend Storage rules **only** when you actually upload video (separate path, larger size, `video/*`).  
- [ ] **T1.7** Raise upload timeouts; add Dio `onSendProgress` when uploads exist.  
- [ ] **T1.8** Stop using JSONPlaceholder as the “home” of the product; Home → project list.

---

## Phase 2 — Media management (P0)

- [ ] **T2.1** Multi-select video/image picker (`photo_manager` or platform pickers).  
- [ ] **T2.2** Copy/import files into app sandbox; never edit originals in place.  
- [ ] **T2.3** Probe metadata: duration, size, fps, rotation, audio channels.  
- [ ] **T2.4** Generate **thumbnails + optional proxy** (720p) off the UI isolate.  
- [ ] **T2.5** Media preview screen (play/pause/seek) before insert.  
- [ ] **T2.6** Create project from selected clips.

---

## Phase 3 — Minimum editor (P0)

- [ ] **T3.1** Canvas with aspect presets (9:16, 1:1, 16:9).  
- [ ] **T3.2** Timeline: one video track, playhead, clip bars, zoom.  
- [ ] **T3.3** Trim (in/out), split, delete, reorder.  
- [ ] **T3.4** Sync preview to playhead (even if preview is “single clip + cuts” at first).  
- [ ] **T3.5** Autosave project document.

---

## Phase 4 — Export (P0)

- [ ] **T4.1** Concat trimmed clips → H.264 MP4.  
- [ ] **T4.2** Progress + cancel + error states.  
- [ ] **T4.3** Save to gallery + share sheet.  
- [ ] **T4.4** Resolution preset: start with 720p/1080p @ 30fps; add 4K/60 later.  
- [ ] **T4.5** Run encode off UI thread / native background; consider foreground service on Android.

---

## Phase 5 — Audio (P1)

- [ ] **T5.1** Second timeline track: music import.  
- [ ] **T5.2** Audio trim + volume.  
- [ ] **T5.3** Fade in/out.  
- [ ] **T5.4** Voice-over record (mic permission).  
- [ ] **T5.5** Multiple audio tracks (after one works).

---

## Phase 6 — Text, stickers, effects (P1)

- [ ] **T6.1** Text overlay: position, font, size, color, alignment.  
- [ ] **T6.2** Burn text in export (not preview-only).  
- [ ] **T6.3** Simple cross-dissolve / cut transitions.  
- [ ] **T6.4** LUT / color filter.  
- [ ] **T6.5** Stickers/emoji as image layers.

---

## Phase 7 — Backend (P1, only if cloud is required)

- [ ] **T7.1** Real `BASE_URL` API: create/list projects, patch timeline JSON.  
- [ ] **T7.2** Resumable media upload + progress.  
- [ ] **T7.3** Job API: transcode / AI (`jobId` + poll or FCM).  
- [ ] **T7.4** Refresh token / 401 → sign-out.  
- [ ] **T7.5** Do not point this app at the website-builder SaaS unless you add video APIs there on purpose.

---

## Phase 8 — AI (P2 — after export works)

- [ ] **T8.1** Auto captions (STT → timed cues → editable).  
- [ ] **T8.2** Background removal (on-device or cloud).  
- [ ] **T8.3** Enhancement / denoise (optional).  
- [ ] **T8.4** Beat-aware cuts (optional).  
- [ ] **T8.5** NL commands last (needs a stable edit graph).

---

## Suggested first sprint (2 weeks)

1. T0.1–T0.4 (engine + project JSON)  
2. T1.1–T1.3, T1.8 (projects UI)  
3. T2.1–T2.6 (import)  
4. T3.1–T3.5 (trim on timeline)  
5. T4.1–T4.3 (export + save)

If those five land, the kit has become a **minimal editor**. Everything else is product expansion.

---

## Do not do yet

- Green screen, PIP, keyframes, 4K/60, subscriptions, “AI assistant”  
- Rewriting Riverpod/go_router “for cleanliness”  
- Installing FFmpeg **and** a full native engine before T0.2
