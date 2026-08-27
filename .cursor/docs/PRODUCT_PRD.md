# ClipKit — Product Requirements (PRD)

**Status:** Source of truth for implementation  
**Codebase baseline:** `.cursor/tasks/00-audit-existing-app.md`  
**Brand:** ClipKit — original professional AI video editor (not a clone of any third-party editor)

---

## 1. Product vision

ClipKit is a mobile-first editor for short-form video: import clips, shape them on a canvas/timeline, enhance with audio and overlays, optionally use AI assists, and export a shareable MP4.

**Promise:** What you see in preview is what you export (honest composition).

**Non-goals (V1):** social feed, multi-user collab, licensed music store, 4K/60 realtime, on-device foundation models.

---

## 2. Target users

- Creators shipping Reels/Shorts/TikTok-length videos  
- Small-business / promo clips  
- Students and casual editors who want trim → music → export without desktop software  

Primary device: **portrait phone**. Tablet/landscape is best-effort, not V1.

---

## 3. Core user flows

1. **Create:** Projects → Video → (new or draft) → media picker → editor  
2. **Edit:** Preview + timeline + tool dock → Canvas / Audio / Crop (then later tools)  
3. **Export:** Top bar Export → resolution → progress → save to gallery / share  
4. **Return:** Back → projects (drafts persist locally)

Auth remains as in the kit (gated app). Guest editing is **out of V1** unless a later decision says otherwise.

---

## 4. Projects

- Hub: create Video; Photo/Collage stay “later” until scoped  
- List/open/rename/delete **local drafts** (UI currently hidden — product requires it)  
- New project: name + canvas preset (9:16 / 1:1 / 16:9 at minimum)  
- Open → `/editor/:projectId`

---

## 5. Media import

- Multi-select **videos** from device gallery (existing picker)  
- Copy into app sandbox; never edit originals  
- Duration + thumbnail on import  
- Add more clips from the editor timeline  
- V1: video only. Photos-as-clips = V2  

---

## 6. Canvas

- Aspect presets + size/pan in preview **and export**  
- Background fill (letterbox)  
- Reuse existing canvas panel/frame  

---

## 7. Timeline

- One video lane, playhead, scrub, clip select  
- Audio lane when music exists  
- Trim in/out (existing trim panel)  
- V2: split, reorder, magnetic snap, zoom  

---

## 8. Audio

- Import music (device + featured catalog)  
- Volume; preview synced to playhead  
- **V1 requirement:** music mixed into exported MP4  
- V2: trim music, fade, voice-over  
- Denoise/AI speech: V3 / AI track — UI may exist earlier as non-functional  

---

## 9. Text

- Add/edit/move/scale text on canvas with start/end on timeline  
- Persist in `EditorProject` (replace empty `textLayers`)  
- **Must burn into export** when shipped  
- V1 can ship **without** text if overlay+export are not ready; do not ship preview-only text  

---

## 10. Stickers

- Same overlay model as text (asset + transform + timing)  
- Original ClipKit sticker set or user images later  
- Same burn-in rule as text  

---

## 11. Filters

- Clip- or project-level color grade  
- V2. Not dock-complete until preview **and** export  

---

## 12. Effects

- Timed visual FX (blur, glow, etc.)  
- V2/V3. Dock item may stay inert until then  

---

## 13. Crop

- Reuse existing crop panel + `VideoClip` crop fields  
- V1: apply in **preview and export** (today: partial UI / not exported)  
- Remove dead-end snackbars once canvas+crop are honest  

---

## 14. Speed

- `VideoClip.speed` already persisted  
- V1.5/V2: control in UI + preview + export (`setpts` or native)  
- Do not show a working control until engines honor it  

---

## 15. Transitions

- Cut is default  
- V2: dissolve between clips, duration in graph  
- Export must match preview  

---

## 16. Overlays

- Single overlay stack on the canvas (text, stickers, captions)  
- Hit-testing, z-order, playhead-aware visibility  
- `EditorDoodleStage` is **branding only**, not an overlay system  

---

## 17. Export

- MP4 H.264 + AAC, 720p/1080p @ 30fps (existing settings)  
- Progress, cancel, gallery (`gal`), share  
- **V1 bar:** trims + canvas letterbox + **audio mix**  
- Then: crop, speed, burned overlays  
- No second export architecture; extend FFmpeg adapter until a native engine is an explicit later task  

---

## 18. AI features

- V1: **UI only** (dock “AI”) — no APIs, no keys  
- V2+: captions (STT), TTS as audio clips, optional enhance / BG remove via **backend jobs**  
- Results must write into `EditorProject` (layers or new media), never silent file swaps  
- Provider-agnostic; ClipKit backend owns keys  

---

## 19. Persistence

- Keep JSON `EditorProject` + sandbox media  
- Autosave on committed edits  
- Prefer **project-relative paths** before many devices (known risk)  
- Hive: prefs/token only  
- Cloud sync: not V1 (Storage rules are profile images only)  

---

## 20. Responsive UX

- Portrait phone first; keep current column: top bar → preview → playback → dock → timeline  
- Top bar **always visible** (Back, name, disabled undo/redo, Export)  
- Horizontal tool dock; no overflow  
- Tool panels reuse `EditorToolPanelShell`  

---

## 21. Error / loading / empty states

- Reuse `LoadingIndicator`, `ErrorStateWidget`, existing empty preview CTA  
- Permission denied → settings dialog (existing pattern)  
- Export failure/cancel: existing sheet states  
- Missing source file: clear error, no crash  

---

## 22. V1 / V2 / V3 priority

| Version | Ship |
|---------|------|
| **V1** | Projects + drafts list, import, editor chrome, canvas, trim/timeline, crop honest, audio in preview **and** export, 720/1080 export, save/share |
| **V2** | Speed, text+stickers burned in, music trim/fade, transitions, filters, split/reorder |
| **V3** | VO, PIP, richer FX, AI jobs, cloud drafts, Photo/Collage |

**Do not** implement overlay/AI engines before V1 export honesty.

---

## Implementation constraints (from audit)

- Reuse Riverpod, routes, repos, editor widgets.  
- One `EditorToolBar`. One `EditorTopBar`.  
- Undo/redo stay disabled until a history task.  
- Original UI; no third-party editor assets or layout copies.  
