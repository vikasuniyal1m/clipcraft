# ClipCraft — AI Features Roadmap (Video · Photo · Collage)

Full feature + AI provider map for making ClipCraft a professional, AI-integrated editor.
Results must always write into the project model (timeline / photo / collage) — not chat-only.

**Legend**

| Mark | Meaning |
|------|---------|
| ✅ | Already shipping |
| 🔧 | Improve existing |
| ➕ | New to build |

**AI stack principle**


| Layer | Use | Examples |
|-------|-----|----------|
| On-device | Free, private, fast CV | ML Kit, MediaPipe, FFmpeg heuristics |
| Edge/API (cheap) | STT, LLM copy, light assist | Groq Whisper, Groq Llama / Gemini Flash |
| Cloud pro | TTS, enhance, erase, cutout refine | ElevenLabs / Google TTS, Replicate, Cloud Vision |
| Generative heavy | Text→video, seamless blend, avatars | Kling / Seedance / Runway — later phase |

**Rule:** All paid API keys live on a ClipKit backend proxy — never only in client `.env` for production.

---

## Shared AI infrastructure (all modes)

| Capability | AI / tech | Notes |
|------------|-----------|--------|
| Backend AI gateway | Firebase Functions / Cloud Run | Auth, credits, rate limit, provider switch |
| LLM (copy, assist, captions) | **Groq Llama 3.3 / Gemini 2.0 Flash** | Primary brain for text + commands |
| STT | **Groq Whisper `whisper-large-v3-turbo`** ✅ | Already wired for video captions |
| Embeddings (optional) | Gemini Embedding / OpenAI text-embedding | Semantic highlight, music mood |
| Credits + premium gating | Firestore counters | Free daily credits; heavy jobs = premium |
| Job queue | Cloud Tasks + Storage | Long jobs: enhance, erase, render |

---

# 1. VIDEO

## 1.1 Already shipping

| Feature | Tech today |
|---------|------------|
| Auto Caption | Groq Whisper STT |
| AI Cut (silence) | FFmpeg `silencedetect` |
| Scene Cut | FFmpeg scene detect |
| Beat Sync | Volume-peak splits |
| Highlight Reel | Face / interest heuristics |
| Auto Reframe | ML Kit face-biased crop |
| Privacy Blur | ML Kit face detect |
| Dock tools | Canvas, Audio, Text, Sticker, Filter, Effect, Crop, Speed, Transition, PIP, AI |

---

## 1.2 Features to add / improve (Video)

### A. Captions & text

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| V1 | Karaoke / word-highlight captions | ✅ | Whisper word timestamps → `TextLayer.words` + preview/export bake | Text layers |
| V2 | Caption style packs (viral) | 🔧 | Templates (no AI) + optional LLM tone | Styled cues |
| V3 | Caption → title / hashtags / description | ✅ | **Gemini** `generateSharePack` + AI panel Share Copy | Dialog + clipboard |
| V4 | Multi-lang translate captions | ✅ | **Gemini** translate + language chip | Cue rewrite |
| V5 | Hook / CTA rewrite | ✅ | **Gemini** rewriteHooks | Text layers |

### B. Audio & voice

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| V6 | AI TTS voiceover | ✅ | **ElevenLabs** → VO lane audio track | Audio track |
| V7 | Speech denoise / enhance | ➕ | **RNNoise / Adobe-like API** or DeepFilterNet via Replicate | Clean VO |
| V8 | Auto duck music under VO | 🔧 | Loudness detect (FFmpeg) + rules | Volume envelopes |
| V9 | AI music mood match | ➕ | Transcript/tags → **LLM** + BPM from beat detect | Track suggest |
| V10 | Filler-word trim | 🔧 | Whisper transcript + cut map | Clip trims |

### C. Edit intelligence

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| V11 | In-editor AI Assistant | ➕ | **LLM** → tool-calling into `editor_action_provider` | Real edits |
| V12 | Semantic Highlight Reel | 🔧 | Transcript + scene + **LLM/embeddings** | New project cut |
| V13 | AutoCut from templates | ➕ | Template graph + beat/scene + **LLM** hooks | Full timeline |
| V14 | Script / topic → timeline | ➕ | **LLM** script → markers, text, CTA timing | Project draft |
| V15 | Shot / B-roll suggestions | ➕ | **LLM** on transcript | Markers |

### D. Visual pro + AI

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| V16 | Keyframes (pos/scale/rot/opacity) | ➕ | No AI — engine feature | Clip anim |
| V17 | Multi video tracks (B-roll) | ➕ | No AI — engine feature | Timeline |
| V18 | True speed-ramp export | 🔧 | FFmpeg/PVE time-map | Export |
| V19 | ML person BG remove (video) | ➕ | **MediaPipe / MODNet / cloud matting** | Cutout bake |
| V20 | Magic erase / object remove | ➕ | **Inpaint (LaMa / SD)** via Replicate | Baked frames |
| V21 | Stabilize | ➕ | FFmpeg vidstab / OpenCV | Clip |
| V22 | Motion track (text follow) | ➕ | Optical flow / ML Kit object | Layer bind |
| V23 | AI Auto Color Grade | ➕ | Stats + **LLM look pick** or LUT net | Filter state |
| V24 | LUT import + HSL | ➕ | No AI — color science | Filter |
| V25 | 4K / 60fps + platform presets | ➕ | Export pipeline | Export |

### E. Delivery AI

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| V26 | Thumbnail AI variants | ➕ | Frame pick + **LLM** title overlay ideas | Images |
| V27 | Post-export “make another cut” | ➕ | Same as V12/V13 | New draft |

### Video ship waves

| Wave | Items | Goal |
|------|-------|------|
| **A** | V1, V2, V3, V16, V17, V18 | Pro feel + caption stickiness |
| **B** | Shared gateway, V6, V7, V11, V12, V13 | Core AI editor |
| **C** | V19–V25, V14, V9, V26 | Cinema + generative cleanup |

### Video — recommended AI providers

| Job | Primary | Fallback |
|-----|---------|----------|
| STT | Groq Whisper ✅ | OpenAI Whisper API |
| LLM assist / copy | Groq Llama 3.3 70B | Gemini 2.0 Flash |
| TTS | ElevenLabs (quality) | Google Cloud TTS (cost) |
| Speech clean | DeepFilterNet / RNNoise (Replicate or on-device) | Cloud Speech enhance |
| Video matting | Cloud MODNet / SAM2 pipeline | ML Kit selfie (preview only) |
| Inpaint | LaMa / SD inpaint (Replicate) | Manual crop workaround |
| Text→video (later) | Kling / Seedance | Skip until credits economy ready |

---

# 2. PHOTO

## 2.1 Already shipping

| Feature | Tech today |
|---------|------------|
| Filter / Adjust / Curves | Local |
| Text, Sticker, PIP, Crop, Canvas, Frame, Doodle | Local |
| Effects catalog | Local (some approximations) |
| Selfie cutout / green / neon | ML Kit selfie segmentation |
| Face beauty (smooth + mesh) | ML Kit face |
| Object blur / labels | ML Kit object / labeling |
| Pose overlay | ML Kit pose |
| OCR → text layers | ML Kit text recognition |
| Hashtag suggest | ML Kit image labeling |
| Auto Enhance | Pixel stats (B/C/S) |
| Smart auto-crop | ML Kit object |
| Sky / cartoon / sketch creative | Heuristic / classic CV |
| Export | PNG + drafts |

---

## 2.2 Features to add / improve (Photo)

### A. Retouch & beauty

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| P1 | Face reshape (slim, eyes, jaw) | 🔧 | **ML Kit face mesh** + warp OR cloud portrait API | Baked image |
| P2 | Makeup AI | ➕ | Face parse + overlay / beauty API | Bake |
| P3 | Teeth / eye enhance | ➕ | Segment + local adjust or GFPGAN-style | Bake |
| P4 | Healing / clone brush | ➕ | OpenCV patch / **LaMa** for auto | Bake |
| P5 | Liquify | ➕ | Mesh warp (no AI) | Bake |
| P6 | Global undo + non-destructive stack | ➕ | App architecture | History |

### B. Cutout, BG, generative

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| P7 | Better edges / hair refine | 🔧 | **ML Kit** + guided filter; optional **SAM** cloud | Cutout |
| P8 | Any-object cutout | ➕ | **SAM / mobile segmenter** | Cutout |
| P9 | BG library + AI BG | 🔧 | Presets + **LLM** prompt → image gen (Flux/SD) | Canvas BG |
| P10 | Magic Erase / inpaint | ➕ | **LaMa / SD inpaint (Replicate)** | Bake |
| P11 | Generative expand (outpaint) | ➕ | **SD / Flux outpaint** | New canvas |
| P12 | Object replace | ➕ | Segment + **gen fill** | Bake |
| P13 | Neural sky replace | 🔧 | Sky segmentation model (not color heuristic) | Bake |
| P14 | AI Relight | ➕ | Portrait relight model / IC-Light-style API | Bake |

### C. Color & style

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| P15 | LUT import + HSL | ➕ | Local color science | Filter |
| P16 | Real AI style packs | 🔧 | **Style models / LUT nets** not quantize | Filter/bake |
| P17 | One-tap looks (Film/Reels/Wedding) | ➕ | Preset LUTs + optional **LLM** pick | Filter |
| P18 | AI Auto Enhance (pro) | 🔧 | Exposure AI + optional **GFPGAN** face restore | Filter/bake |

### D. Layers & composition

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| P19 | Multi photo layers + blend modes | ➕ | Local compositor | Layers |
| P20 | Non-destructive cutout+beauty+filter | 🔧 | Layer pipeline | Project |
| P21 | Shadow / reflection | ➕ | Local | Layer FX |
| P22 | Perspective / warp | ➕ | Local mesh | Transform |
| P23 | AI depth blur (bokeh) | ➕ | **Depth Anything / ML Kit** depth | Bake |

### E. Assist & export

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| P24 | AI Assistant (photo) | ➕ | **LLM** tool-calling | Actions |
| P25 | Caption + hashtags (LLM) | 🔧 | Labels → **LLM** | Share pack |
| P26 | Smart crop for IG/Reels sizes | 🔧 | Face + saliency + ratios | Crop |
| P27 | Batch same-look apply | ➕ | Recipe replay (+ optional AI enhance) | Many drafts |
| P28 | JPG / WebP / quality / social presets | 🔧 | Export pipeline | Files |

### Photo ship waves

| Wave | Items | Goal |
|------|-------|------|
| **A** | P6, P10, P7, P18, P28 | Erase + enhance + undo = pro daily use |
| **B** | P1–P3, P8, P9, P15–P17, P25 | Portrait + looks + copy |
| **C** | P11–P14, P19–P24, P27 | Generative + layers + assistant |

### Photo — recommended AI providers

| Job | Primary | Fallback |
|-----|---------|----------|
| Face / OCR / labels / selfie | **ML Kit** ✅ | MediaPipe |
| Magic erase / inpaint | **LaMa (Replicate)** | SD inpaint |
| Outpaint / replace | **Flux / SD (Replicate or Fal)** | Skip free tier |
| Face restore / beauty boost | **GFPGAN / CodeFormer** (Replicate) | Local blur smooth ✅ |
| Depth / bokeh | Depth Anything small / ML Kit | Gaussian approx |
| Caption LLM | Groq / Gemini Flash | On-device labels only |
| BG image gen | Flux Schnell (cheap) | Static BG pack |

---

# 3. COLLAGE

## 3.1 Already shipping

| Mode | Features | Tech today |
|------|----------|------------|
| **Grid** | Layouts 2–20, spacing, ratio, filter, text, sticker, doodle, cell swap/zoom, face-center, Suggest Layout, Smart Order, Smart Captions | Heuristics + ML Kit face/OCR/labels |
| **Freestyle** | Free place, z-order, manual eraser cutout, outline, undo/redo | Local |
| **AI Blend** | Base + overlays, blend modes, opacity, erase mask | Photoshop-style blend (**not** generative morph) |
| **Stitch** | V/H strip, spacing, per-item filter | Local |
| Export | PNG + drafts | Local |

---

## 3.2 Features to add / improve (Collage)

### A. Templates & layouts

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| C1 | Aesthetic layout suggest | 🔧 | Subject count + **embeddings/score** | Layout id |
| C2 | Template / theme marketplace | ➕ | Curated packs (no AI) + tags | Project |
| C3 | Theme packs (Polaroid, scrapbook, Y2K) | ➕ | Assets | Style |
| C4 | Path / shape cells | ➕ | Local masks | Layout |
| C5 | Paper depth / shadow / tilt | ➕ | Local FX | Look |
| C6 | Alignment guides + snap | ➕ | Local | UX |

### B. Per-cell photo power

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| C7 | Per-cell filter / enhance | ➕ | Reuse Photo filter + **P18** | Cell state |
| C8 | Per-cell ML cutout / beauty | ➕ | **ML Kit** selfie/face | Cell bake |
| C9 | Freestyle ML cutout (replace eraser-only) | 🔧 | **ML Kit** + refine | Item mask |
| C10 | Exposure / color match across cells | ➕ | Histogram match (+ optional AI grade) | Cell filters |
| C11 | Grid full undo history | 🔧 | Same as freestyle stack | History |

### C. Captions & story AI

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| C12 | LLM smart captions per cell | 🔧 | OCR/labels → **LLM** | Text layers |
| C13 | Collage title + narrative | ➕ | **LLM** over all cells | Title text |
| C14 | Share hashtag pack | ➕ | **LLM** | Copy |
| C15 | AI “story from photos” | ➕ | **LLM** order + layout + captions (+ music mood) | Full collage |
| C16 | Smart Order upgrade | 🔧 | Aesthetic score + optional **LLM** story arc | Cell order |

### D. Blend, stitch, motion

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| C17 | Rename clarity: Blend Studio | 🔧 | Product copy (current blend modes) | UX |
| C18 | True seamless AI Blend | ➕ | **SD/Flux morph / Poisson + gen** (heavy) | Baked merge |
| C19 | Style-match overlays | ➕ | Match color + optional **LLM** look | Filters |
| C20 | Panorama-grade stitch seams | ➕ | OpenCV stitcher / exposure compensate | Stitch |
| C21 | Magic unified BG | ➕ | Cutouts + **BG gen** | Canvas |
| C22 | Collage → Reel (animated export) | ➕ | Ken Burns + beat + optional TTS | MP4 |
| C23 | Music mood for animated collage | ➕ | Same as Video V9 | Audio |

### E. Export

| # | Feature | Status | AI / tech to use | Output |
|---|---------|--------|------------------|--------|
| C24 | JPG + IG post/story presets | 🔧 | Export pipeline | Files |
| C25 | Credits on story/blend AI | ➕ | Gateway | Monetize |

### Collage ship waves

| Wave | Items | Goal |
|------|-------|------|
| **A** | C7, C11, C9, C2, C3, C6 | Per-cell quality + templates + polish |
| **B** | C12–C16, C10, C24 | Story AI + match + export |
| **C** | C18, C20–C23, C15 | True AI blend + Reel export |

### Collage — recommended AI providers

| Job | Primary | Fallback |
|-----|---------|----------|
| Face center / labels / OCR | **ML Kit** ✅ | — |
| Captions / story / order | **Groq / Gemini Flash** | Template strings from labels |
| Per-cell enhance / cutout | Reuse Photo stack (ML Kit + optional cloud) | Manual |
| Seamless AI Blend | Fal / Replicate img2img morph | Keep Blend Studio modes |
| Collage → Reel VO | ElevenLabs / Google TTS | Mute + captions only |
| Music mood | LLM tags + local catalog | Manual pick |

---

# 4. Cross-mode feature matrix (AI)

| User need | Video | Photo | Collage | AI |
|-----------|-------|-------|---------|-----|
| Captions / copy | V1–V5 | P25 | C12–C14 | Whisper + LLM |
| Voice | V6–V7 | — | C22–C23 | TTS + denoise |
| Remove unwanted | V20 | P10 | C9 | Inpaint / cutout |
| BG remove / replace | V19 | P7–P9 | C8, C21 | ML Kit / matting / gen BG |
| One-tap pro look | V23 | P17–P18 | C7, C10 | LUT + enhance AI |
| Assistant | V11 | P24 | C15 | LLM tool-calling |
| Auto assemble | V12–V14 | P26–P27 | C15, C22 | LLM + heuristics |
| Export pro | V25 | P28 | C24 | Pipeline |

---

# 5. Monetization (AI options)

| Tier | Includes |
|------|----------|
| **Free** | On-device ML Kit, basic Auto Caption (daily cap), heuristic AI Cut/Scene/Beat, basic enhance |
| **Plus** | Karaoke styles, LLM title/hashtags, TTS minutes, Magic Erase credits, pro Auto Enhance |
| **Pro** | Multi-track / keyframes (video), LUT/HSL, batch photo, story-from-photos, collage→Reel, priority cloud jobs |

---

# 6. Implementation notes

1. **Single `AiGateway`** — app calls ClipKit backend; backend routes to Groq / Gemini / ElevenLabs / Replicate.
2. **Tool-calling assistant** — LLM returns structured actions (`addCaptions`, `applyFilter`, `removeBg`) mapped to existing providers (`editor_action_provider`, `photo_editor_provider`, collage providers).
3. **Prefer on-device first** — ML Kit for face/OCR/cutout preview; cloud only for generative / heavy quality.
4. **Every AI result** must land in `EditorProject` / `PhotoProject` / collage project models and survive export.
5. **Do not ship** client-only production API keys; migrate STT off raw `.env` for release builds.

---

# 7. Suggested build order (all modes)

| Phase | Focus | Video | Photo | Collage |
|-------|--------|-------|-------|---------|
| **1** | Sticky AI + polish | Karaoke, caption pack | Magic Erase, undo, enhance | Per-cell enhance, templates, guides |
| **2** | Gateway + voice/assist | TTS, denoise, Assistant, semantic highlights | Portrait AI, looks, LLM captions | LLM story captions, order |
| **3** | Pro engine | Keyframes, multi-track, cutout video | Layers, outpaint, relight | Collage→Reel, stitch quality |
| **4** | Generative wow | Inpaint, grade, optional text→video | Object replace, AI BG | True AI Blend |

---

*Doc version: 1.0 — aligns with product discussion (Video + Photo + Collage AI roadmap).*
