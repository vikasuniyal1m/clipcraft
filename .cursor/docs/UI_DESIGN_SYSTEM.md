# ClipKit — UI Design System

**Status:** UI source of truth (with `PRODUCT_PRD.md`)  
**Code:** Extend `AppTheme`, `EditorHomeTheme`, `AppConstants`. Reuse `CustomButton`, `CustomDialog`, `CustomBottomSheet`, `LoadingIndicator`, `ErrorStateWidget`, editor shells (`EditorTopBar`, `EditorToolBar`, `EditorToolPanelShell`).

---

## 1. Brand direction

- **Name:** ClipKit  
- **Voice:** calm, precise, creator-tool — not playful clone, not generic Material demo  
- **Motif:** deep ink + one violet accent (already in `EditorHomeTheme`); original doodle assets only  
- **Layout:** ClipKit’s own stack (top bar → canvas → playback → dock → timeline). Do not replicate third-party editor chrome.

---

## 2. Editor dark theme

Editor workspace is **always dark chrome** (even if app Material theme is light).

| Token | Role | Start from |
|--------|------|------------|
| `editorSurface` | Top bar, dock, panels | Blend toward `#0D0D0D` + `pageBackgroundGradientEnd` (as `EditorTopBar`) |
| `editorCanvasWell` | Letterbox around frame | Near-black |
| `editorOnSurface` | Icons/text | `#F5F3FF` |
| `editorAccent` | Export, selected tool | `linkTextColor` |
| `editorMuted` | Unselected / disabled | on-surface @ 32–45% |

Do not restyle the whole app to this; **editor routes only**.

---

## 3. Projects / home theme

Keep **light/dark `EditorHomeTheme`** (gradients, create card, Video/Photo/Collage circles, doodles). Home stays branded landing; editor stays dark tool.

---

## 4. Colors

Reuse existing:

- Home: `brandTextColor`, `sectionLabelColor`, `linkTextColor`, `actionVideoColor` / `Photo` / `Collage`, `createCardColor`, `doodleColor`  
- Semantic: `ColorScheme.error` for failures; success = accent, not a new green unless needed  
- **Do not** add a second palette file. Add editor tokens as `EditorHomeTheme` fields or a small `EditorChromeTheme` extension **when implementing**.

---

## 5. Typography hierarchy

Material `textTheme` + ClipKit weights:

| Role | Size / weight |
|------|----------------|
| Home brand | existing header style |
| Editor title | 15 w700 (top bar) |
| Section label | 12–13 w600 letter-spacing (home `CREATE NEW`) |
| Body | 14–16 w400–500 |
| Tool label | 11 w500; selected w700 |
| Caption / hint | 12 muted |

One line + ellipsis in chrome (project name, tool labels).

---

## 6. Spacing scale

Use `AppConstants` (`defaultPadding` 24, `compactPadding` 16). Editor chrome: **4 / 8 / 12**. Preview inset 8. Dock item width ~68.

---

## 7. Corner radius

`AppConstants.defaultRadius` 12. Panels: top 16–18 (existing shell). Sheets/dialogs: existing 16. Timeline clips: 6–8.

---

## 8. Icon sizing

| Context | Size |
|---------|------|
| Top bar / dock | 22–24 |
| Playback play | 36 |
| Empty preview | 48 |
| Panel action tile | 26 |

Hit target ≥ 40px (`EditorTopBar` `_iconExtent`).

---

## 9. Buttons

- Primary actions: `CustomButton` (home, empty import)  
- Editor Export: compact `TextButton`, accent, disabled when no clips  
- Icon buttons: compact, no extra labels in the top bar  

---

## 10. Tool dock — `EditorToolBar`

- Horizontal scroll, bouncing, no wrap overflow  
- Selected: accent icon + 14% accent fill  
- One dock only; PIP lives under More later  

---

## 11. Tool panels — `EditorToolPanelShell`

- Confirm ✓, optional back, title, fixed height + SafeArea below  
- Live drafts until confirm (canvas/crop pattern)  
- Placeholder tools: do **not** mass-create panels until the PRD version ships that tool  

---

## 12. Bottom sheets — `CustomBottomSheet`

Export, video entry, drafts, create project. Drag handle, 16 top radius, dark or home surface matching context.

---

## 13. Dialogs — `CustomDialog`

Permissions, delete draft, destructive confirm. Title + body + cancel/confirm.

---

## 14. Timeline states

| State | Treatment |
|--------|-----------|
| Idle clip | Thumb + muted border |
| Selected | Accent outline |
| Playhead | Thin accent needle, full dock height |
| Audio lane | Distinct track color, fake waveform OK until peaks |
| Adding | Existing busy on + control |

---

## 15. Selected / unselected / disabled

- Selected tool/clip: accent  
- Unselected: `editorMuted`  
- Disabled (undo/redo): 32% opacity, `onPressed: null`, tooltip still ok  

---

## 16. Sliders

Volume/canvas size: theme `Slider` + accent active track, muted inactive. Labels 11–12.

---

## 17. Chips

Aspect / export resolution: `SegmentedButton` or choice chips; selected = accent fill. Reuse export sheet pattern.

---

## 18. Cards

Home create + What’s New: `createCardColor`, existing radius/shadow. Editor: avoid extra cards; panels are enough.

---

## 19. Empty states

Reuse empty preview: icon + “Add media…” + `CustomButton`. Projects with no drafts: short line, not a second empty widget unless `ErrorStateWidget`/`Empty` core exists.

---

## 20. Loading

`LoadingIndicator` on project load / import. Export: linear progress in sheet (existing).

---

## 21. Error

`ErrorStateWidget` + retry. SnackBars for non-fatal (permission, coming-soon). Export errors stay in sheet.

---

## 22. Overlay selection handles (V2)

When text/stickers ship: bounding box, corner scale, rotation handle, accent stroke 1.5–2px, ~12px handles. Do not implement in V1.

---

## 23. Export UI

Keep `ExportSheet`: title, 720/1080 segmented, progress, cancel, save/share. Dark sheet on editor. Copy: “Export video”.

---

## 24. Responsive rules

- Portrait phone primary  
- Top bar always on  
- Preview `Expanded`; dock+timeline intrinsic height  
- No horizontal overflow; dock scrolls  
- Landscape: letterbox canvas, same chrome (best-effort)

---

## 25. Accessibility / readability

- Contrast: `#F5F3FF` on dark bar ≥ WCAG AA for large text  
- Tooltips on icon-only controls  
- `maxLines` + ellipsis on titles  
- Disabled vs missing: disabled looks inert; don’t use disabled styling for “not built” if the control is hidden  

---

## 26. Motion

- `AppConstants.shortAnimation` 200ms / `mediumAnimation` 300ms  
- Panel switch: existing fade+slide (`AnimatedSwitcher`)  
- No decorative motion on export encode  
- Doodles stay on **home** only  

---

## Component names (reuse / later)

| Name | Now |
|------|-----|
| `EditorTopBar` | Yes |
| `EditorToolBar` | Yes |
| `EditorToolPanelShell` | Yes |
| `EditorToolActionTile` | Yes |
| `EditorCanvasFrame` / `Panel` | Yes |
| `EditorTimelineDock` | Yes |
| `EditorPlaybackBar` | Yes |
| `ExportSheet` | Yes |
| `EditorOverlayStack` | V2 only |
| `EditorPlaceholderPanel` | Only if a shipped version needs a single stub |

No duplicate buttons, bars, or themes.
