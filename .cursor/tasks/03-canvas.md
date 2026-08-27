# TASK: CANVAS (V1)

Goal:
Make existing Canvas honest in preview (and persist for export later). Implement **only gaps**.

Inspect first (do not redesign):
- `EditorCanvasPanel`, `EditorCanvasFrame`, `CanvasPreset`, `ProjectCanvas` / `EditorProject`
- Canvas tool + `EditorToolPanelShell` draft/confirm
- Related tests

Reuse that architecture. No second canvas model, panel, frame, or provider tree.

## Scope

| Control | Requirement |
|---------|-------------|
| Aspect | 9:16, 16:9, 1:1, 4:3, 3:4, Original — chips; selected = accent |
| Fit | Fit = contain; Fill = cover |
| Background | Letterbox fill (`editorCanvasWell` / existing bg) |
| Scale / zoom | Existing size/scale control; live draft until confirm |
| Position | Pan inside frame |
| Reset | Restore preset defaults (aspect Original or last preset + contain + scale 0 + pan 0) |
| Preview | Frame aspect matches preset; media follows fit/scale/pan |
| Persist | Confirm writes `EditorProject` / `ProjectCanvas`; autosave as today |
| Layout | Portrait first; `Expanded` preview; no overflow; dock already scrolls |

Out of scope: backend, Firebase, auth, FFmpeg/export encode changes, new packages, Crop/Audio/overlays, duplicate chrome.

## Rules

- Missing only; keep working canvas code.
- Live drafts until ✓ (existing pattern).
- Editor dark tokens from `UI_DESIGN_SYSTEM.md`; sliders/chips per that doc.
- No snackbar that blocks Crop after canvas is finalized.

## Tests / analyze

- Targeted `flutter analyze` on touched files only.
- Unit: `ProjectCanvas` / preset mapping (aspect, fit, reset, JSON round-trip).
- Widget (if cheap): panel confirm persists; frame aspect; no overflow on a narrow width.
- Do not run full-project analyze/test unless those fail.

## Acceptance

- All six aspects; Fit/Fill; bg; scale; pan; zoom; reset.
- Preview aspect correct; no overflow on phone portrait.
- Confirmed values survive reopen (`EditorProject`).
- Existing canvas files extended, not replaced.
- No extra deps; no auth/Firebase/FFmpeg edits.
