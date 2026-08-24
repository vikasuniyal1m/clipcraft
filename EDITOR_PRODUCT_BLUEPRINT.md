# Editor Product Blueprint (Step 0)

**Product:** InShot-like AI video editor (same feature roadmap, different branding)  
**Base:** `flutter_starter_kit` reusable boilerplate  
**State:** Riverpod 2 · go_router · `Result` repositories · core UI kit  
**Status:** Step 0 — planning only (no editor code in this doc phase)

Related: [INSHOT_FEATURE_AUDIT.md](./INSHOT_FEATURE_AUDIT.md) · [INSHOT_NEXT_TASKS.md](./INSHOT_NEXT_TASKS.md)

---

## 0. Rules this build will follow

Every implementation step must reuse the master kit patterns:

| Rule | Detail |
|------|--------|
| Folders | `lib/features/<name>/{models,data,providers,screens}` |
| Data layer | `I*Repository` + `Result<T>` — never throw to UI |
| State | Riverpod: `Provider`, `StreamProvider`, `AsyncNotifierProvider` |
| UI | Reuse `core/widgets/*` — no duplicate loaders/buttons/dialogs |
| Theme | `AppTheme`, `AppConstants` padding/radius |
| Routes | `AppRoutes` constants + `app_router.dart` |
| Permissions | `PermissionService` only |
| Hive | Token, theme, prefs only — **not** timeline/projects |
| Scope | Minimal diff per step; no unrelated refactors |

---

## 1. Branding (different from InShot)

| Item | Default (change before store) |
|------|-------------------------------|
| App name | `AppConstants.appName` → your brand |
| Seed color | `AppTheme.seedColor` |
| Bundle id | Android `applicationId` / iOS bundle |
| Firebase project | `flutterfire configure` for new project |

**UX flow matches InShot;** assets, name, and colors are yours.

---

## 2. Product vision & phases

### North-star loop (build this first)

```
Projects → Import video → Editor (trim) → Export MP4 → Save to gallery / Share
```

Until this loop works, do **not** start AI, stickers library, or subscriptions.

### Phase map (InShot parity over time)

| Phase | Scope | InShot coverage (approx.) |
|-------|--------|---------------------------|
| **P0** | Projects, import, preview, trim, canvas ratio, export 720p/1080p | ~15% |
| **P1** | Music, text overlay, basic filters, save/share polish | ~35% |
| **P2** | Transitions, speed/reverse, stickers, voice-over | ~55% |
| **P3** | PIP, multi-layer, keyframes, 4K/60 | ~70% |
| **P4** | AI captions, BG remove, enhancement, cloud jobs | ~85% |
| **P5** | Monetization, asset store, polish | ~95% |

Full task checklist: [INSHOT_NEXT_TASKS.md](./INSHOT_NEXT_TASKS.md).

---

## 3. V1 feature list (first shippable)

### In scope (V1)

- [ ] Project list (create, rename, delete, last opened)
- [ ] Import **one or more** videos from gallery
- [ ] Copy media to app sandbox; read metadata (duration, size, rotation)
- [ ] Thumbnail per clip (for timeline)
- [ ] Canvas presets: **9:16**, **1:1**, **16:9**
- [ ] Single video track timeline (clip bars, playhead, zoom later)
- [ ] **Trim** in/out, split, delete clip, reorder
- [ ] Preview synced to playhead (single composition)
- [ ] Export **MP4 H.264** — 720p / 1080p @ 30fps
- [ ] Export progress, cancel, error message
- [ ] Save to gallery + system share sheet
- [ ] Autosave project document locally

### Out of scope for V1 (explicit)

- AI (captions, BG remove, assistant)
- Music / voice-over / multi audio tracks
- Text / stickers / transitions / filters (UI may show placeholders)
- PIP, chroma key, keyframes
- Cloud sync / backend transcode
- Subscriptions
- 4K / 60fps export

---

## 4. Engine decision (Step 0 lock-in)

### Recommendation for this project

| Layer | V1 choice | V2 upgrade |
|-------|-----------|------------|
| **Export / trim / concat** | **FFmpeg** (`ffmpeg_kit_flutter`) | Optional native encode path |
| **Preview playback** | **`video_player`** | Texture / native preview if needed |
| **Thumbnails** | FFmpeg frame extract or plugin | Same |
| **Long-term InShot feel** | Plan native module (Media3 / AVFoundation) after V1 ships | Replace export backend behind same repository interface |

### Why FFmpeg first

- One codebase for trim + concat + export
- Faster to reach “import → trim → export” on existing Riverpod app
- Repository interface hides engine — swap later without rewriting UI

### Engine boundary (architecture rule)

```
UI (Riverpod)  →  IEditorEngine / IExportService  →  FFmpeg (V1) or Native (V2)
```

**Never** call FFmpeg from widgets. Only from a `core/services/` or `features/editor/data/` adapter returning `Result<T>`.

---

## 5. Project document schema (local)

Storage: **SQLite via Drift** (recommended) or Isar — one row per project, JSON column for timeline graph.  
**Not** Hive (Hive stays for auth token + theme only).

### Top-level: `EditorProject`

```json
{
  "id": "uuid-v4",
  "name": "My Reel",
  "canvas": {
    "aspectRatio": "9:16",
    "width": 1080,
    "height": 1920,
    "backgroundColor": "#000000"
  },
  "videoTracks": [
    {
      "id": "track-v1",
      "clips": []
    }
  ],
  "audioTracks": [],
  "textLayers": [],
  "stickerLayers": [],
  "createdAt": "2026-08-21T10:00:00Z",
  "updatedAt": "2026-08-21T10:05:00Z",
  "version": 1
}
```

### `VideoClip`

```json
{
  "id": "clip-uuid",
  "sourcePath": "/app/sandbox/media/abc.mp4",
  "sourceDurationMs": 120000,
  "trimStartMs": 0,
  "trimEndMs": 15000,
  "timelineStartMs": 0,
  "speed": 1.0,
  "rotation": 0,
  "thumbnailPath": "/app/sandbox/thumbs/abc.jpg"
}
```

### Canvas presets

| Preset | Export size (default) |
|--------|------------------------|
| `9:16` | 1080 × 1920 |
| `1:1` | 1080 × 1080 |
| `16:9` | 1920 × 1080 |

### Versioning

- Increment `version` when schema changes
- Migration function in project repository on load

---

## 6. Screen map & navigation

### Routes (add to `AppRoutes`)

| Path | Screen | Auth | Shell tab? |
|------|--------|------|------------|
| `/projects` | `ProjectsScreen` | Yes | **Yes** (replaces Home tab) |
| `/editor/:projectId` | `EditorScreen` | Yes | No (full-screen) |
| `/export/:projectId` | `ExportScreen` | Yes | No |
| `/login`, `/signup`, `/otp` | existing | Public | — |
| `/profile`, `/settings` | existing | Yes | Yes |

### User flows

```text
[Projects tab]
  → Create project (pick canvas) → Editor
  → Tap project → Editor
  → Long-press → Rename / Delete

[Editor]
  → Import media → clips on timeline
  → Trim / split / delete
  → Export → Export screen → Gallery / Share

[Profile / Settings]
  → unchanged from starter kit
```

### Bottom nav (after Step 1)

Replace **Home** with **Projects** in `MainShell`:

| Tab | Route | Icon |
|-----|-------|------|
| Projects | `/projects` | `video_library` |
| Profile | `/profile` | `person` |
| Settings | `/settings` | `settings` |

---

## 7. Feature modules (new folders)

Copy pattern from `features/home/` and `features/profile/`.

```text
lib/features/
  projects/
    models/           editor_project.dart, canvas_preset.dart
    data/             i_project_repository.dart, project_repository.dart
    providers/        projects_provider.dart, project_action_provider.dart
    screens/          projects_screen.dart

  editor/
    models/           video_clip.dart, timeline_state.dart (if needed)
    data/             i_media_import_repository.dart, media_import_repository.dart
                      i_editor_engine.dart, ffmpeg_editor_engine.dart (V1)
    providers/        editor_project_provider.dart, editor_playback_provider.dart
                      editor_action_provider.dart
    screens/          editor_screen.dart
    widgets/          ONLY editor-specific composites (timeline strip, trim handles)
                      — still use core widgets for buttons/loading/errors

  export/
    models/           export_settings.dart, export_job.dart
    data/             i_export_repository.dart, export_repository.dart
    providers/        export_job_provider.dart
    screens/          export_screen.dart
```

**`features/editor/widgets/` rule:** Timeline/trim UI lives here; buttons still wrap `CustomButton`, errors use `ErrorStateWidget`.

---

## 8. Riverpod provider plan

| Provider | Type | Responsibility |
|----------|------|----------------|
| `projectRepositoryProvider` | `Provider<IProjectRepository>` | CRUD projects (local DB) |
| `projectsListProvider` | `AsyncNotifierProvider` | List + refresh |
| `projectActionProvider` | `AsyncNotifierProvider` | Create / rename / delete |
| `editorProjectProvider` | `AsyncNotifierProvider` | Load project by id |
| `editorPlaybackProvider` | `NotifierProvider` | playhead, isPlaying, duration |
| `editorActionProvider` | `AsyncNotifierProvider` | trim, split, import, save |
| `mediaImportRepositoryProvider` | `Provider` | gallery pick + sandbox copy |
| `editorEngineProvider` | `Provider<IEditorEngine>` | FFmpeg adapter |
| `exportJobProvider` | `AsyncNotifierProvider` | progress, cancel, result path |

**Split rule (from starter kit):** playback UI state ≠ async mutations (same as `authStateProvider` vs `authActionProvider`).

---

## 9. Core widgets reuse matrix

| Screen need | Use |
|-------------|-----|
| App bar | `CustomAppBar` |
| Primary actions | `CustomButton` |
| Text inputs (rename project) | `CustomTextField` |
| Loading list | `LoadingIndicator` |
| Load failed | `ErrorStateWidget` + retry |
| No projects | `EmptyStateWidget` |
| Delete confirm | `showCustomDialog` |
| Export options sheet | `CustomBottomSheet` |
| Permission denied | `showCustomDialog` → `PermissionService.openAppSettingsPage()` |

**New widgets allowed:** timeline clip bar, trim handle, playhead ruler, preview canvas frame — editor-only, in `features/editor/widgets/`.

---

## 10. Permissions & platform (when implemented)

| Feature | Permission | Service method |
|---------|------------|----------------|
| Import video (gallery) | Photos / READ_MEDIA_VIDEO | Extend `PermissionService` |
| Save export to gallery | Photos add (platform-specific) | New method when export ships |
| Voice-over (P2) | Microphone | `requestMicrophonePermission()` |
| Camera capture (later) | Camera | `requestCameraPermission()` (already exists) |

Update `AndroidManifest.xml` / `Info.plist` only when the feature lands.

---

## 11. Packages (planned — install per step, not all at once)

| Step | Package | Purpose |
|------|---------|---------|
| Step 1 | `uuid` or use `dart:uuid` via package | Project ids |
| Step 1 | `drift` + `sqlite3_flutter_libs` | Project persistence |
| Step 2 | `photo_manager` or extend `image_picker` | Video import |
| Step 2 | `video_player` | Preview |
| Step 3 | `ffmpeg_kit_flutter` | Trim / export |
| Step 4 | `gal` or `image_gallery_saver` | Save to gallery |
| Step 4 | `share_plus` | Share sheet |
| P4 | Backend + STT APIs | AI captions |

**Rule:** User approves package installs per phase; no bulk add in Step 1 unless needed.

---

## 12. Backend / AI (later)

V1 is **fully offline** local projects + on-device export.

| Later capability | Integration |
|------------------|-------------|
| Cloud project backup | `ApiService` + your Node backend |
| AI captions | Upload → job API → poll → SRT → text layers |
| BG remove | Cloud or ML Kit |

Reuse existing `DioClient` + Firebase Auth token when backend exists.  
Do **not** point at website-builder SaaS unless you add video APIs there on purpose.

---

## 13. Step 1 implementation order (next coding session)

When approved, implement in this order:

1. **`features/projects/`** — model + `IProjectRepository` + Drift (or in-memory stub first if DB deferred)
2. **`AppRoutes.projects`** — replace Home tab with `ProjectsScreen`
3. **Create project** dialog (canvas preset) → navigate to empty `EditorScreen`
4. **Placeholder editor** — `CustomAppBar`, project name, “Import coming next”
5. Remove / demote JSONPlaceholder home demo

Each step: analyze clean, core widgets only, minimal diff.

---

## 14. Success criteria

### Step 0 (this document) ✅

- [x] V1 scope defined
- [x] Engine choice documented
- [x] Project JSON schema defined
- [x] Routes & feature folders planned
- [x] Riverpod + reuse rules linked

### Step 1 done when

- [x] User can open app → Projects tab → create project → open editor screen (empty)
- [x] Project persists across app restart
- [x] No new duplicate UI kit widgets
- [x] `flutter analyze` passes

### V1 done when

- Import → trim → export MP4 → gallery/share works on a real device

---

## 15. Approval

Step 0 complete. Next message to agent:

> **“Step 1 start — projects feature + routes”**

That begins code using this blueprint only.
