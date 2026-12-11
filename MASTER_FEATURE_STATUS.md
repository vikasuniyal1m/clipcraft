# ClipCraft — Master Feature Status (Video · Photo · Collage)

**Rule:** Ye list lock hai. “Complete” tabhi jab item ✅ ho. Scope chhota nahi karenge.

Legend: ✅ done · 🔧 improve · 🚧 in progress · ➕ not started

---

## VIDEO

### 1. Timeline & structure
| Feature | Status |
|---------|--------|
| Multi-clip trim/split/dup/delete | ✅ |
| Multi video tracks (B-roll) | ✅ lane + export + B-roll timeline row |
| Compound / nested sequences | ➕ |
| Magnetic timeline + snap | ✅ audio/text/sticker drag snaps to playhead + edges |
| Clip markers / chapters | ✅ Marker action + ClipMarker model |
| Keyframes (pos/scale/rot/opacity) | ✅ model + opacity panel + preview |
| Freeze / reverse / rotate | ✅ |
| Ripple edit / slip & slide | ➕ |

### 2. Color & look
| Feature | Status |
|---------|--------|
| Filters + Adjust + Curves | ✅ |
| LUT import (.cube) | ✅ Filter panel Import .cube + lutPath on ClipFilterState |
| HSL / selective color | ✅ Hue (HSL) slider on Adjust · selective still later |
| Match color (clip A → B) | ➕ |
| AI Auto Color Grade | ➕ |
| Film grain / halation packs | ✅ Film Grain + Halation in FilterCatalog |
| Style packs (Wedding/Reels/Product) | ✅ pack chips + Wedding/Reels/Product looks |

### 3. Motion, effects, transitions
| Feature | Status |
|---------|--------|
| Speed + speed curves (true export) | 🔧 |
| Velocity / speed ramp presets | ➕ |
| Transitions (expand set) | 🔧 |
| Effect intensity over time | 🔧 |
| Camera moves / Ken Burns | ➕ |
| Stabilization | ➕ |
| Motion tracking | ➕ |

### 4. Audio
| Feature | Status |
|---------|--------|
| Music / SFX / VO / extract | ✅ |
| Volume, fade, trim, beat | ✅ |
| Ducking under VO | ✅ (exists; keep as ✅) |
| AI Denoise / enhance speech | ➕ |
| AI TTS multi-lang | ✅ (ElevenLabs) |
| AI music mood match | ➕ |
| EQ / compressor / loudness | ➕ |
| Filler-word / silence deepen | 🔧 |

### 5. Captions & text
| Feature | Status |
|---------|--------|
| Auto Caption (Whisper) | ✅ |
| Karaoke / word highlight | ✅ |
| Caption style packs (viral) | ✅ (meme/neon/soft/boxed added) |
| Multi-lang translate | ✅ |
| AI title / hashtag / description | ✅ |
| AI hook rewrite | ✅ |
| Text animation library | 🔧 |

### 6. Cutout, mask, composite
| Feature | Status |
|---------|--------|
| Chroma key | ✅ |
| ML person BG remove (video) | ➕ |
| Magic erase | ➕ |
| Brush / track masks | ➕ |
| PIP + soft/shape masks | 🔧 |
| Green-screen AI replace | ➕ |
| Beauty on video | 🔧 |

### 7. AI editing brain
| Feature | Status |
|---------|--------|
| AI Cut / Scene / Beat / Highlights | ✅ |
| AI Assistant (chat → actions) | ✅ Ask AI → Gemini maps to tool |
| AutoCut from template | ➕ |
| Script / topic → timeline | ➕ |
| Semantic highlight reel | 🔧 |
| Auto reframe | 🔧 |
| Privacy blur | ✅ |
| AI shot suggestions | ➕ |
| Regenerate variants | ➕ |

### 8. Assets & templates
| Feature | Status |
|---------|--------|
| Stickers / emoji / GIF | ✅ |
| Viral AI templates | ➕ |
| Intro/outro packs | ➕ |
| Sound library | 🔧 |
| Brand kit | ➕ |

### 9. Export & delivery
| Feature | Status |
|---------|--------|
| 720 / 1080 | ✅ |
| 4K / 60fps | ✅ p2160 + 30/60 fps picker |
| Platform presets (Reels/Shorts/YT) | ✅ (chips + resolution) |
| Caption burn-in + SRT | 🔧 burn-in ✅ · SRT sidecar ✅ |
| Thumbnail AI variants | ➕ |
| Cloud render | ➕ |
| Watermark / C2PA | ➕ |

### 10. Product / monetize
| Feature | Status |
|---------|--------|
| Free daily AI credits | ➕ |
| Premium gating | ➕ |
| Pro tier | ➕ |
| Team / cloud drafts | ➕ |

---

## PHOTO

| Feature | Status |
|---------|--------|
| Filter / Adjust / Curves / Text / Sticker / Crop / Canvas / Frame / Doodle / Effects | ✅ |
| Selfie cutout / face / OCR / labels / pose / auto enhance / smart crop | ✅ |
| Global undo / non-destructive stack | ✅ AppBar undo/redo + stack |
| Magic Erase / inpaint | ✅ local heal brush (cloud LaMa later) |
| Better cutout + BG library | ✅ presets + custom photo BG pick |
| Portrait reshape / makeup | ✅ smoothSkin + softMakeup + mesh |
| LUT + HSL + style packs | ✅ style packs + Hue/HSL · .cube via Filter panel |
| Outpaint / expand | ✅ Expand canvas + padding + BG fill + local bake |
| Multi layers + blend | ✅ PIP/sticker layers + blend modes UI |
| AI Assistant (photo) | ✅ AI Assist action chips |
| Caption + hashtags (LLM) | ✅ Tags + Gemini caption pack |
| JPG / WebP / social presets | ✅ PNG/JPG/WebP + quality + IG sizes |
| Batch edit | ✅ batchExportPhotos + Batch Edit action |

---

## COLLAGE

| Feature | Status |
|---------|--------|
| Grid / Freestyle / Blend / Stitch modes | ✅ |
| Face-center / Suggest Layout / Smart Order / Smart Captions | ✅ |
| Per-cell filter / enhance (grid) | ✅ cell Filter UI + live preview + export |
| Grid full undo | ✅ AppBar undo/redo |
| ML cutout in freestyle | ✅ AI Cut (ML Kit) + manual erase Cutout |
| Template / theme packs | ✅ Clean/Polaroid/Scrapbook/Y2K/Minimal |
| Alignment guides + snap | ✅ freestyle center/edge snap + guide lines |
| LLM story captions / story-from-photos | ✅ AI Story (Gemini) + clipboard |
| Exposure match | ✅ Harmonize → per-cell auto-enhance |
| True seamless AI Blend | 🔧 BlendMode + edgeFeather · poisson seamless later |
| Collage → Reel export | ✅ Save as Reel (9:16 Ken Burns MP4) |
| JPG + IG presets | ✅ PNG/JPG/WebP + IG sizes (grid + freestyle) |

---

## Still later (need cloud / heavy infra — not fake-✅)

Video: nested seq, match color, AI grade, stabilize, motion track, video ML cutout, AutoCut templates, cloud render, credits/premium, C2PA · LUT live bake in export still 🔧.

Photo: true generative outpaint (LaMa/SD).

Collage: poisson seamless blend.

Updated as items ship.
