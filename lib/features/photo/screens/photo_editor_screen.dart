// Photo editor — single-image canvas reusing the video editor's filter,
// text and sticker tools (ClipFilterState / TextLayer / StickerLayer are
// media-agnostic, so the same panels work here unchanged).

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lottie/lottie.dart';

import '../../editor/data/lottie_catalog.dart';
import '../../editor/widgets/editor_emoji_browser.dart';
import '../../editor/widgets/editor_filter_panel.dart';
import '../../editor/widgets/editor_sticker_transform_panel.dart';
import '../../editor/widgets/editor_text_input_dialog.dart';
import '../../editor/widgets/editor_text_style_panel.dart';
import '../../editor/widgets/transformable_sticker_layer.dart';
import '../../editor/widgets/transformable_text_layer.dart';
import '../../projects/data/emoji_catalog.dart';
import '../../projects/models/filter_catalog.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../collage/models/collage_project.dart' show CollageCellTransform;
import '../models/background_fill.dart';
import '../models/doodle_stroke.dart';
import '../models/effect_catalog.dart';
import '../../../core/ai/caption_share_pack.dart';
import '../../../core/ai/llm_repository.dart';
import '../../../core/api/api_result.dart';
import '../ml/face_beauty_processor.dart';
import '../ml/image_labeling_processor.dart';
import '../ml/object_detection_processor.dart';
import '../ml/pose_detection_processor.dart';
import '../models/photo_creative_mode.dart';
import '../ml/selfie_cutout_processor.dart';
import '../ml/text_scan_processor.dart';
import '../utils/auto_enhance.dart';
import '../utils/background_color_suggester.dart';
import '../utils/batch_photo_exporter.dart';
import '../utils/blur_detector.dart';
import '../models/frame_shape.dart';
import '../models/photo_export_options.dart';
import '../models/photo_project.dart';
import '../providers/photo_editor_provider.dart';
import '../utils/photo_compositor.dart';
import '../utils/photo_exporter.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../../core/utils/adaptive_layout.dart';

enum _SaveChoice { gallery, draft }

enum _PhotoTool {
  none,
  filter,
  text,
  sticker,
  crop,
  canvas,
  background,
  frame,
  doodle,
  magicErase,
  pip,
  effect,
  cutout,
  faceBeauty,
  object,
  lottie,
  pose,
  creative,
  aiAssist,
  enhance,
  rotate,
}

/// InShot-style Enhance sub-modes.
enum _EnhanceMode { original, enhance, compare }

/// InShot-style Rotate sub-modes.
enum _RotateMode { flip, rotate, angle, zoom }

const _kCropRatios = <(String, double?)>[
  ('Free', null),
  ('1:1', 1.0),
  ('4:5', 4 / 5),
  ('3:4', 3 / 4),
  ('9:16', 9 / 16),
  ('16:9', 16 / 9),
];

/// Canvas ratio presets — "No frame" (null) plus 11 common ratios,
/// matching InShot's Canvas tool.
const _kCanvasRatios = <(String, double?)>[
  ('No frame', null),
  ('1:1', 1.0),
  ('4:5', 4 / 5),
  ('9:16', 9 / 16),
  // Phone wallpaper — tall portrait near modern 9:19.5 screens.
  ('Wallpaper', 9 / 19.5),
  ('3:4', 3 / 4),
  ('4:3', 4 / 3),
  ('2:3', 2 / 3),
  ('3:2', 3 / 2),
  ('2.35:1', 2.35),
  ('2:1', 2.0),
  ('1:2', 0.5),
];

const _kDoodleColors = <int>[
  0xFFFFFFFF,
  0xFF000000,
  0xFFEF4444,
  0xFF38BDF8,
  0xFF34D399,
  0xFFFBBF24,
];

const _kFrameColors = <int?>[
  null,
  0xFFFFFFFF,
  0xFF000000,
  0xFFEF4444,
  0xFF38BDF8,
  0xFFFBBF24,
];

/// Full-screen single-image editor (Filter / Text / Sticker / Export).
class PhotoEditorScreen extends ConsumerStatefulWidget {
  const PhotoEditorScreen({super.key});

  @override
  ConsumerState<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

/// Minimum panel height that fits the Filter tab's content (horizontal
/// swatch row + intensity slider) without overflowing — raising this floor
/// is what fixed the "RenderFlex overflowed" crash in that tab.
const double _kMinPanelHeight = 220.0;

/// Crop's menu (ratio row + flip/rotate row) is much shorter — a smaller
/// floor keeps it from taking preview space it doesn't need.
const double _kCropPanelMinHeight = 128.0;

/// EditorTextStylePanel is a compact, tabbed panel (its own
/// EditorToolPanelShell asks for only ~162 design-px) — reusing the generic
/// 220px floor wasted space the image preview could have had instead.
const double _kTextStylePanelMinHeight = 170.0;

/// EditorStickerTransformPanel (shared with sticker/emoji/PIP — all the
/// same StickerLayer model) scrolls internally, so it doesn't need the full
/// 220px floor either — a smaller one still leaves room for Position/
/// Scale/Rotation to show without scrolling, while giving the preview more
/// space than the generic floor would.
const double _kStickerStylePanelMinHeight = 190.0;

class _PhotoEditorScreenState extends ConsumerState<PhotoEditorScreen>
    with WidgetsBindingObserver {
  _PhotoTool _tool = _PhotoTool.none;
  String? _selectedTextId;
  String? _selectedStickerId;
  bool _exporting = false;
  bool _textComposerOpen = false;

  /// Temporary brush strokes for Magic Erase (not stored on the project).
  List<DoodleStroke> _eraseStrokes = [];
  double _eraseBrush = 8;
  PhotoExportFormat _exportFormat = PhotoExportFormat.jpg;
  PhotoSocialPreset _exportPreset = PhotoSocialPreset.original;
  int _exportJpgQuality = 92;

  /// Mirrors the composer's text on every keystroke so the canvas shows a
  /// live preview of what's being typed, InShot-style, instead of only
  /// revealing it once the composer is confirmed. For an edit, this carries
  /// the EXISTING layer's id (so its on-canvas text swaps live); for a new
  /// add, the id doesn't match anything in [PhotoProject.textLayers] yet,
  /// so it's rendered as a separate, non-interactive centered preview.
  TextLayer? _liveTextPreview;

  /// Keyed to the canvas Stack so drags can convert the finger's global
  /// position into that Stack's own local space (see
  /// TransformableTextLayer/TransformableStickerLayer's canvasKey) instead
  /// of assuming raw global-pixel deltas already line up with it.
  final GlobalKey _canvasKey = GlobalKey();
  int _doodleColor = _kDoodleColors.first;
  double _doodleWidth = 6;
  bool _doodleEraser = false;
  int _effectCategoryIndex = 0;
  int _backgroundCategoryIndex = 0;
  _EnhanceMode _enhanceMode = _EnhanceMode.original;
  ClipFilterState? _enhanceBaseline;
  ClipFilterState? _enhanceResult;
  bool _enhanceBusy = false;
  _RotateMode _rotateMode = _RotateMode.rotate;
  CollageCellTransform? _shapeGestureBase;
  Offset _shapePanAccum = Offset.zero;
  CollageCellTransform? _cropGestureBase;
  Offset _cropPanAccum = Offset.zero;

  ui.Image? _sourceImage;
  String? _sourceImagePath;
  ui.Image? _customBgImage;
  String? _customBgPath;

  /// Fraction of available body height the tool panel occupies; the drag
  /// handle lets the user pull it up to reveal more sliders/options.
  double _panelHeightFraction = 0.30;

  Timer? _autoSaveDebounce;
  bool _autoSaving = false;
  ProviderSubscription<PhotoProject?>? _autoSaveSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Silently keeps a resumable draft up to date as the user edits, so an
    // accidental app close (OS kill, swipe-away, crash) never loses work —
    // only the explicit "Discard changes?" path (PopScope below) removes
    // it, since that's the one place the user actually asked to throw the
    // edit away.
    _autoSaveSub = ref.listenManual<PhotoProject?>(
      photoEditorProvider,
      (previous, next) => _scheduleAutoSave(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSaveDebounce?.cancel();
    _autoSaveSub?.close();
    _sourceImage?.dispose();
    _sourceImage = null;
    _customBgImage?.dispose();
    _customBgImage = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // paused/detached is the last reliable callback before the OS can
    // actually kill the process — save immediately instead of waiting out
    // the debounce, which a kill could cut off mid-timer.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _autoSaveDebounce?.cancel();
      unawaited(_autoSaveNow(refreshThumbnail: true));
    }
  }

  void _scheduleAutoSave() {
    _autoSaveDebounce?.cancel();
    _autoSaveDebounce = Timer(
      const Duration(milliseconds: 1200),
      () => unawaited(_autoSaveNow()),
    );
  }

  /// Best-effort, silent draft save — no snackbar, no navigation, no
  /// [_exporting] flag (that's reserved for the user-visible Save button).
  /// Reuses/overwrites the same draft id across calls so editing doesn't
  /// spawn a new draft file every autosave tick.
  Future<void>? _autoSaveRun;

  Future<void> _autoSaveNow({bool refreshThumbnail = false}) {
    if (_autoSaving || !mounted) return Future.value();
    final project = ref.read(photoEditorProvider);
    if (project == null) return Future.value();
    return _autoSaveRun = _runAutoSave(project, refreshThumbnail);
  }

  Future<void> _runAutoSave(PhotoProject project, bool refreshThumbnail) async {
    _autoSaving = true;
    try {
      final existingId = ref.read(activePhotoDraftIdProvider);
      final id = await ref
          .read(photoDraftRepositoryProvider)
          .saveDraft(
            project,
            existingId: existingId,
            refreshThumbnail: refreshThumbnail,
          );
      if (!mounted) return;
      ref.read(activePhotoDraftIdProvider.notifier).state = id;
    } catch (_) {
      // Best-effort — a failed autosave shouldn't interrupt editing.
    } finally {
      _autoSaving = false;
    }
  }

  Future<void> _ensureSourceImageLoaded(String path) async {
    if (_sourceImagePath == path && _sourceImage != null) return;
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    final previous = _sourceImage;
    setState(() {
      _sourceImage = frame.image;
      _sourceImagePath = path;
    });
    if (previous != null) {
      // Free the old full-res texture once the frame using it is done.
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> _ensureCustomBgLoaded(String? path) async {
    if (path == null) {
      if (_customBgImage != null) {
        final previous = _customBgImage;
        setState(() {
          _customBgImage = null;
          _customBgPath = null;
        });
        previous?.dispose();
      }
      return;
    }
    if (_customBgPath == path && _customBgImage != null) return;
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      final previous = _customBgImage;
      setState(() {
        _customBgImage = frame.image;
        _customBgPath = path;
      });
      if (previous != null) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => previous.dispose());
      }
    } catch (_) {
      // Keep solid canvas color if decode fails.
    }
  }

  Future<void> _pickCustomBackground() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(photoEditorProvider.notifier).setBackgroundImage(picked.path);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Custom background set')),
    );
  }

  Future<void> _addPipImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    // Built directly (same shape as PhotoEditorNotifier.addPipImage) so the
    // new layer's id is known here and can be selected immediately —
    // opening its (shared, StickerLayer-based) Style panel right away.
    final layer = StickerLayer(
      id: StickerLayer.newId(),
      stickerId: 'image',
      timelineStartMs: 0,
      sourcePath: picked.path,
      scale: 0.5,
    );
    ref.read(photoEditorProvider.notifier).addSticker(layer);
    _selectSticker(layer.id);
    setState(() => _tool = _PhotoTool.none);
  }

  void _startDoodleStroke(double nx, double ny) {
    ref
        .read(photoEditorProvider.notifier)
        .addDoodleStroke(
          DoodleStroke(
            points: [DoodlePoint(nx, ny)],
            colorArgb: _doodleColor,
            // Eraser strokes are drawn noticeably thicker than ink by
            // default — matching real apps, since a precise 6px eraser is
            // too fiddly to actually clear anything with a finger.
            strokeWidth: _doodleEraser ? _doodleWidth * 3 : _doodleWidth,
            isEraser: _doodleEraser,
          ),
        );
  }

  void _continueDoodleStroke(double nx, double ny) {
    ref
        .read(photoEditorProvider.notifier)
        .appendToLastDoodleStroke(DoodlePoint(nx, ny));
  }

  void _startEraseStroke(double nx, double ny) {
    setState(() {
      _eraseStrokes = [
        ..._eraseStrokes,
        DoodleStroke(
          points: [DoodlePoint(nx, ny)],
          colorArgb: 0xAAEF4444,
          strokeWidth: _eraseBrush,
        ),
      ];
    });
  }

  void _continueEraseStroke(double nx, double ny) {
    if (_eraseStrokes.isEmpty) return;
    setState(() {
      final strokes = [..._eraseStrokes];
      strokes[strokes.length - 1] =
          strokes.last.withPoint(DoodlePoint(nx, ny));
      _eraseStrokes = strokes;
    });
  }

  Future<void> _applyMagicErase() async {
    if (_eraseStrokes.isEmpty) return;
    final project = ref.read(photoEditorProvider);
    final image = _sourceImage;
    if (project == null || image == null) return;
    try {
      // Brush is painted in canvas px; the healer expects diameter as a % of
      // the image's short side, so convert or it erases ~7x too much.
      final side = _canvasKey.currentContext?.size?.shortestSide ?? 360.0;
      final layout = computePhotoLayout(
        project,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      final widthScaled = [
        for (final s in _eraseStrokes)
          DoodleStroke(
            points: s.points,
            colorArgb: s.colorArgb,
            strokeWidth: s.strokeWidth / (side <= 0 ? 360.0 : side) * 100,
          ),
      ];
      // Canvas UV → source bitmap UV (crop / rotate / flip / letterbox).
      final strokes = mapCanvasStrokesToSourceImage(
        strokes: widthScaled,
        project: project,
        layout: layout,
        imageWidth: image.width.toDouble(),
        imageHeight: image.height.toDouble(),
      );
      await ref.read(photoEditorProvider.notifier).applyMagicErase(strokes);
      if (!mounted) return;
      setState(() => _eraseStrokes = []);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erased — undo if needed')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erase failed: $e')),
      );
    }
  }

  void _setTool(_PhotoTool tool) {
    setState(() {
      final opening = _tool != tool;
      _tool = opening ? tool : _PhotoTool.none;
      _selectedTextId = null;
      _selectedStickerId = null;
      if (!opening || tool != _PhotoTool.magicErase) {
        _eraseStrokes = [];
      }
      // Crop's menu is much shorter than Filter/Effect/etc. — default it
      // small so it doesn't eat preview space; still draggable to expand.
      if (opening && tool == _PhotoTool.crop) {
        _panelHeightFraction = 0.16;
      }
      if (opening && tool == _PhotoTool.enhance) {
        _panelHeightFraction = 0.20;
        final project = ref.read(photoEditorProvider);
        _enhanceBaseline = project?.filter;
        _enhanceResult = null;
        _enhanceMode = _EnhanceMode.original;
      }
      if (opening && tool == _PhotoTool.rotate) {
        _panelHeightFraction = 0.22;
        _rotateMode = _RotateMode.rotate;
      }
    });
  }

  // Matches the video editor's own addText flow exactly (editor_screen.dart
  // _onTextAction/EditorTextAction.addText): only add the real layer once
  // text is actually confirmed non-empty — nothing is ever added to the
  // PROJECT while the user is still typing. Unlike that approach, though,
  // the live keystrokes ARE mirrored onto the canvas via [_liveTextPreview]
  // — purely local widget state, never written to the project — so there's
  // no orphaned-draft risk (it's unconditionally cleared the moment the
  // composer closes, confirmed or cancelled) while still letting the user
  // see what/how they're writing as they type, like real text tools do.
  Future<void> _addText() async {
    if (_textComposerOpen) return;
    final draftId = TextLayer.newId();
    setState(() {
      _textComposerOpen = true;
      // fontSize: 24 (the model default) reads as tiny against a full
      // photo canvas — start noticeably larger, like real apps' text tool.
      _liveTextPreview = TextLayer(
        id: draftId,
        text: '',
        timelineStartMs: 0,
        fontSize: 42,
      );
    });

    final result = await showEditorTextInputDialog(
      context: context,
      title: 'Add Text',
      onChanged: (text) => setState(
        () => _liveTextPreview = _liveTextPreview?.copyWith(text: text),
      ),
    );
    if (mounted) {
      setState(() {
        _textComposerOpen = false;
        _liveTextPreview = null;
      });
    }
    if (!mounted) return;

    if (result?.confirmed != true || result!.text.trim().isEmpty) return;

    final layer = TextLayer(
      id: draftId,
      text: result.text.trim(),
      timelineStartMs: 0,
      fontSize: 42,
    );
    ref.read(photoEditorProvider.notifier).addText(layer);
    _selectText(layer.id);
    setState(() => _tool = _PhotoTool.none);
  }

  /// Selects a text layer, opening its (compact) Style panel. Like crop's
  /// own small default, this shrinks the panel height fraction so the
  /// panel doesn't reserve the generic 220px floor's worth of preview
  /// space it doesn't need — but only when the panel was CLOSED a moment
  /// ago, so tapping between different text layers while it's already
  /// open doesn't fight a height the user may have dragged manually.
  void _selectText(String id) {
    setState(() {
      final opening = _selectedTextId == null;
      _selectedTextId = id;
      if (opening) {
        _panelHeightFraction = 0.22;
      }
    });
  }

  /// Selects a sticker/emoji/PIP layer (all the same [StickerLayer] model),
  /// opening its shared Style panel — same compact-default idea as
  /// [_selectText].
  void _selectSticker(String id) {
    setState(() {
      final opening = _selectedStickerId == null;
      _selectedStickerId = id;
      if (opening) {
        _panelHeightFraction = 0.28;
      }
    });
  }

  /// Re-opens the composer pre-filled with [layer]'s current text, so the
  /// actual typed words can be changed — the Style panel only touches
  /// color/font/etc., never the content itself. The explicit "Edit" handle
  /// (top-right on a selected text layer) is what triggers this.
  Future<void> _editText(TextLayer layer) async {
    if (_textComposerOpen) return;
    setState(() {
      _textComposerOpen = true;
      _liveTextPreview = layer;
    });

    final result = await showEditorTextInputDialog(
      context: context,
      title: 'Edit Text',
      initialText: layer.text,
      onChanged: (text) => setState(
        () => _liveTextPreview = _liveTextPreview?.copyWith(text: text),
      ),
    );
    if (mounted) {
      setState(() {
        _textComposerOpen = false;
        _liveTextPreview = null;
      });
    }
    if (!mounted) return;

    if (result?.confirmed != true || result!.text.trim().isEmpty) return;
    ref
        .read(photoEditorProvider.notifier)
        .updateText(layer.copyWith(text: result.text.trim()));
  }

  void _addEmoji(String glyph) {
    final layer = StickerLayer(
      id: StickerLayer.newId(),
      stickerId: 'emoji',
      timelineStartMs: 0,
      glyph: glyph,
    );
    ref.read(photoEditorProvider.notifier).addSticker(layer);
    _selectSticker(layer.id);
    setState(() => _tool = _PhotoTool.none);
  }

  void _addLottieSticker(LottieStickerDef def) {
    final layer = StickerLayer(
      id: StickerLayer.newId(),
      stickerId: def.id,
      timelineStartMs: 0,
      lottieAssetPath: def.assetPath,
    );
    ref.read(photoEditorProvider.notifier).addSticker(layer);
    _selectSticker(layer.id);
    setState(() => _tool = _PhotoTool.none);
  }

  /// ML-Kit OCR: scans the current photo for text and drops each detected
  /// block in as its own editable [TextLayer], positioned at that block's
  /// location in the photo — so a photographed quote/sign/caption can be
  /// edited as text instead of retyped from scratch.
  Future<void> _scanTextFromPhoto() async {
    final image = _sourceImage;
    final project = ref.read(photoEditorProvider);
    if (image == null || project == null) return;
    if (ref.read(photoTextScanBusyProvider)) return;
    // Hold the notifier so the busy flag still resets if we unmount mid-scan.
    final busy = ref.read(photoTextScanBusyProvider.notifier);
    busy.state = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Scanning photo for text…'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final blocks = await TextScanProcessor.scan(
        sourcePath: project.renderImagePath,
        imageWidth: image.width,
        imageHeight: image.height,
      );
      if (!mounted) return;
      final notifier = ref.read(photoEditorProvider.notifier);
      for (final block in blocks) {
        notifier.addText(
          TextLayer(
            id: TextLayer.newId(),
            text: block.text,
            timelineStartMs: 0,
            x: (block.centerXFraction * 2 - 1).clamp(-1.0, 1.0),
            y: (block.centerYFraction * 2 - 1).clamp(-1.0, 1.0),
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            blocks.length == 1
                ? 'Added 1 text block from the photo.'
                : 'Added ${blocks.length} text blocks from the photo.',
          ),
        ),
      );
    } on NoTextFoundException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No text found in this photo.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not scan text from this photo.')),
      );
    } finally {
      busy.state = false;
    }
  }

  /// ML-Kit image labeling: identifies what's in the photo and shows it as
  /// copyable hashtags — saves having to think up tags for sharing.
  Future<void> _suggestHashtags() async {
    final project = ref.read(photoEditorProvider);
    if (project == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Analyzing photo…'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final tags = await ImageLabelingProcessor.suggestHashtags(
        project.renderImagePath,
      );
      CaptionSharePack? pack;
      final llm = LlmRepository();
      if (llm.isConfigured && tags.isNotEmpty) {
        final result = await llm.generateStoryFromPhotos(photoHints: tags);
        if (result case Success(:final data)) {
          pack = data;
        }
      }
      if (!mounted) return;
      _showHashtagSheet(tags, pack: pack);
    } on NoLabelsFoundException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not identify anything in this photo.'),
        ),
      );
    }
  }

  void _showHashtagSheet(List<String> tags, {CaptionSharePack? pack}) {
    final mergedTags = <String>[
      ...tags,
      if (pack != null)
        for (final t in pack.hashtags)
          if (!tags.contains(t)) t,
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pack == null ? 'Suggested hashtags' : 'Caption + hashtags',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (pack != null) ...[
                const SizedBox(height: 10),
                if (pack.title.isNotEmpty)
                  Text(
                    pack.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (pack.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    pack.description,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in mergedTags)
                    Chip(
                      label: Text(tag),
                      backgroundColor: Colors.white12,
                      labelStyle: const TextStyle(color: Colors.white),
                      side: BorderSide.none,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    final text = pack?.clipboardText ?? mergedTags.join(' ');
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(sheetContext).showSnackBar(
                      const SnackBar(content: Text('Copied to clipboard')),
                    );
                  },
                  child: Text(pack == null ? 'Copy All' : 'Copy Caption Pack'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Applies Auto Enhance into the project filter (and caches the result for
  /// the Enhance panel's Original / Enhance / Compare chips).
  Future<void> _autoEnhance({bool fromPanel = false}) async {
    final image = _sourceImage;
    final project = ref.read(photoEditorProvider);
    if (image == null || project == null) return;
    _enhanceBaseline ??= project.filter;
    setState(() => _enhanceBusy = true);
    final adjustments = await computeAutoEnhance(image);
    if (!mounted) return;
    setState(() => _enhanceBusy = false);
    if (adjustments.isNoOp) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This photo already looks balanced.')),
      );
      if (fromPanel) {
        setState(() => _enhanceMode = _EnhanceMode.original);
      }
      return;
    }
    final next = (_enhanceBaseline ?? project.filter).copyWith(
      brightness: adjustments.brightness,
      contrast: adjustments.contrast,
      saturation: adjustments.saturation,
    );
    _enhanceResult = next;
    ref.read(photoEditorProvider.notifier).updateFilter(next);
    if (fromPanel) {
      setState(() => _enhanceMode = _EnhanceMode.enhance);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo enhanced.')),
      );
    }
  }

  void _applyEnhanceOriginal() {
    final baseline = _enhanceBaseline;
    if (baseline == null) return;
    ref.read(photoEditorProvider.notifier).updateFilter(baseline);
    setState(() => _enhanceMode = _EnhanceMode.original);
  }

  Future<void> _applyEnhanceHd() async {
    if (_enhanceResult != null) {
      ref.read(photoEditorProvider.notifier).updateFilter(_enhanceResult!);
      setState(() => _enhanceMode = _EnhanceMode.enhance);
      return;
    }
    await _autoEnhance(fromPanel: true);
  }

  void _applyEnhanceCompare() {
    setState(() => _enhanceMode = _EnhanceMode.compare);
    // Ensure enhanced side exists so the split has something to show.
    if (_enhanceResult == null) {
      unawaited(_applyEnhanceHd());
    } else {
      ref.read(photoEditorProvider.notifier).updateFilter(_enhanceResult!);
    }
  }

  /// ML-Kit object detection, reused: finds the main subject's own aspect
  /// ratio and picks whichever preset in [_kCropRatios] is the closest
  /// match, then applies it — a dedicated "best standard ratio" suggestion,
  /// distinct from the Object tool's "Smart Crop to Subject" (which crops
  /// tightly to an arbitrary box instead of a named preset ratio).
  Future<void> _suggestCropRatio() async {
    final image = _sourceImage;
    final project = ref.read(photoEditorProvider);
    if (image == null || project == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Finding best crop ratio…'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final result = await ObjectDetectionProcessor.computeAutoCropFraction(
        project.imagePath,
      );
      if (!mounted) return;
      final boxWidth = (result.right - result.left) * image.width;
      final boxHeight = (result.bottom - result.top) * image.height;
      if (boxHeight <= 0) return;
      final subjectAspect = boxWidth / boxHeight;

      (String, double?)? best;
      var bestScore = double.infinity;
      for (final option in _kCropRatios) {
        final ratio = option.$2;
        if (ratio == null) continue;
        final score = (math.log(ratio / subjectAspect)).abs();
        if (score < bestScore) {
          bestScore = score;
          best = option;
        }
      }
      if (best == null) return;
      ref.read(photoEditorProvider.notifier).setCropRatio(best.$2);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Suggested ${best.$1} based on ${result.label}'),
        ),
      );
    } on NoObjectDetectedException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No object detected to suggest a ratio.')),
      );
    }
  }

  /// Laplacian-variance blur heuristic on the current photo (no ML model —
  /// see blur_detector.dart). Duplicate detection isn't attempted here: it
  /// needs a multi-photo gallery to compare against, which this
  /// single-photo-session editor doesn't have.
  Future<void> _checkSharpness() async {
    final image = _sourceImage;
    if (image == null) return;
    final result = await computeBlurCheck(image);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isBlurry
              ? 'This photo looks blurry — consider a sharper shot.'
              : 'This photo looks sharp.',
        ),
      ),
    );
  }

  Future<void> _onSavePressed() async {
    if (_exporting) return;
    final choice = await showModalBottomSheet<_SaveChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        var format = _exportFormat;
        var preset = _exportPreset;
        var quality = _exportJpgQuality;
        return SafeArea(
          child: StatefulBuilder(
            builder: (context, setSheet) => Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      'Format',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final f in PhotoExportFormat.values)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(switch (f) {
                              PhotoExportFormat.jpg => 'JPG',
                              PhotoExportFormat.webp => 'WebP',
                              PhotoExportFormat.png => 'PNG',
                            }),
                            selected: format == f,
                            onSelected: (_) => setSheet(() => format = f),
                          ),
                        ),
                    ],
                  ),
                  if (format != PhotoExportFormat.png) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Text(
                        'Quality $quality%',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ),
                    Slider(
                      value: quality.toDouble(),
                      min: 50,
                      max: 100,
                      divisions: 10,
                      onChanged: (v) =>
                          setSheet(() => quality = v.round()),
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
                    child: Text(
                      'Social size',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final entry in const [
                        (PhotoSocialPreset.original, 'Original'),
                        (PhotoSocialPreset.igPost, 'IG 1:1'),
                        (PhotoSocialPreset.igPortrait, 'IG 4:5'),
                        (PhotoSocialPreset.igStory, 'Story 9:16'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: preset == entry.$1,
                          onSelected: (_) =>
                              setSheet(() => preset = entry.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    leading:
                        const Icon(Icons.image_rounded, color: Colors.white),
                    title: const Text(
                      'Save to Gallery',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'Flattens with chosen format / size',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    onTap: () {
                      _exportFormat = format;
                      _exportPreset = preset;
                      _exportJpgQuality = quality;
                      Navigator.of(context).pop(_SaveChoice.gallery);
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.edit_note_rounded,
                      color: Colors.white,
                    ),
                    title: const Text(
                      'Save as Draft',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'Keep editing later — crop, text and stickers stay editable',
                      style:
                          TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    onTap: () =>
                        Navigator.of(context).pop(_SaveChoice.draft),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    if (choice == _SaveChoice.gallery) {
      final shouldProceed = await _confirmExportQuality();
      if (shouldProceed == false || !mounted) return;
      await _exportToGallery();
    } else {
      await _saveDraft();
    }
  }

  Future<bool> _confirmExportQuality() async {
    final image = _sourceImage;
    if (image == null) return true;

    final result = await computeBlurCheck(image);
    if (!mounted || !result.isBlurry) return true;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: const Text('Photo may be blurry'),
        content: const Text(
          'This image looks soft or blurry. You can still export it, but it may look less sharp than expected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Export Anyway'),
          ),
        ],
      ),
    );

    return proceed ?? false;
  }

  Future<void> _exportToGallery() async {
    final project = ref.read(photoEditorProvider);
    if (project == null) return;
    setState(() => _exporting = true);
    try {
      final path = await exportPhotoProject(
        project,
        options: PhotoExportOptions(
          format: _exportFormat,
          jpgQuality: _exportJpgQuality,
          preset: _exportPreset,
        ),
      );
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      // Exported to gallery — the editable draft (if any) is no longer
      // needed, so clean it up rather than leaving an orphaned entry.
      final draftId = ref.read(activePhotoDraftIdProvider);
      if (draftId != null) {
        await _autoSaveRun;
        await ref.read(photoDraftRepositoryProvider).deleteDraft(draftId);
      }
      if (!mounted) return;
      ref.read(activePhotoDraftIdProvider.notifier).state = null;
      ref.read(photoEditorProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved to gallery')));
      Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('Photo export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save photo: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _saveDraft() async {
    final project = ref.read(photoEditorProvider);
    if (project == null) return;
    setState(() => _exporting = true);
    try {
      final existingId = ref.read(activePhotoDraftIdProvider);
      await ref
          .read(photoDraftRepositoryProvider)
          .saveDraft(project, existingId: existingId);
      if (!mounted) return;
      ref.read(activePhotoDraftIdProvider.notifier).state = null;
      ref.read(photoEditorProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved as draft')));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save draft')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(photoEditorProvider);

    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    unawaited(_ensureSourceImageLoaded(project.renderImagePath));
    unawaited(_ensureCustomBgLoaded(project.backgroundImagePath));

    ref.listen<String?>(photoObjectMessageProvider, (previous, next) {
      if (next == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(next), duration: const Duration(seconds: 2)),
      );
      ref.read(photoObjectMessageProvider.notifier).state = null;
    });

    // One-time migration: _addText used to pre-create an empty draft before
    // the composer opened, which could get orphaned (e.g. a double-tap).
    // That path is gone, but this self-heals any such layer already stuck
    // in an existing project from before the fix — otherwise it'd sit
    // forever as an invisible, stuck-selected layer (a lone delete button
    // with nothing visibly under it).
    if (!_textComposerOpen) {
      final orphanIds = project.textLayers
          .where((l) => l.text.trim().isEmpty)
          .map((l) => l.id)
          .toList();
      if (orphanIds.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final notifier = ref.read(photoEditorProvider.notifier);
          for (final id in orphanIds) {
            notifier.removeText(id);
          }
          if (orphanIds.contains(_selectedTextId)) {
            setState(() => _selectedTextId = null);
          }
        });
      }
    }

    // Reset a selection that no longer points at an existing layer (e.g.
    // after an external state reset) so the style panel never indexes an
    // empty list.
    if (_selectedTextId != null &&
        !project.textLayers.any((l) => l.id == _selectedTextId)) {
      _selectedTextId = null;
    }
    if (_selectedStickerId != null &&
        !project.stickerLayers.any((l) => l.id == _selectedStickerId)) {
      _selectedStickerId = null;
    }

    final hasSelection = _selectedTextId != null || _selectedStickerId != null;

    return PopScope(
      canPop: !_hasUnsavedChanges(project),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        final discard = await _confirmDiscard(context);
        if (!discard || !mounted) return;
        _autoSaveDebounce?.cancel();
        // Explicit discard is the one place that should actually throw the
        // edit away — including whatever the silent autosave already
        // wrote, or confirming here would "discard" on screen while really
        // leaving a resumable draft behind.
        final draftId = ref.read(activePhotoDraftIdProvider);
        if (draftId != null) {
          await _autoSaveRun;
          await ref.read(photoDraftRepositoryProvider).deleteDraft(draftId);
        }
        if (!mounted) return;
        ref.read(activePhotoDraftIdProvider.notifier).state = null;
        ref.read(photoEditorProvider.notifier).clear();
        nav.pop();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // The text composer (showEditorTextInputDialog) is a bottom sheet that
        // already pads itself above the keyboard — letting the Scaffold also
        // resize would squeeze the whole photo preview into a sliver.
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Edit Photo'),
          actions: [
            IconButton(
              icon: const Icon(Icons.undo_rounded, color: Colors.white),
              tooltip: 'Undo',
              onPressed: () => ref.read(photoEditorProvider.notifier).undo(),
            ),
            IconButton(
              icon: const Icon(Icons.redo_rounded, color: Colors.white),
              tooltip: 'Redo',
              onPressed: () => ref.read(photoEditorProvider.notifier).redo(),
            ),
            // The shared TransformableTextLayer (same widget the video
            // editor uses) has no on-canvas corner "Edit" handle of its
            // own — unlike the old _DraggableOverlay, it only selects/
            // drags/pinches. Re-opening the composer to change the actual
            // words now lives here instead, next to Delete.
            if (_selectedTextId != null)
              IconButton(
                icon: const Icon(Icons.edit_rounded, color: Colors.white),
                tooltip: 'Edit text',
                onPressed: () {
                  final layer = project.textLayers
                      .cast<TextLayer?>()
                      .firstWhere(
                        (l) => l?.id == _selectedTextId,
                        orElse: () => null,
                      );
                  if (layer != null) unawaited(_editText(layer));
                },
              ),
            if (hasSelection)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.white),
                tooltip: 'Delete',
                onPressed: () {
                  final notifier = ref.read(photoEditorProvider.notifier);
                  if (_selectedTextId != null) {
                    notifier.removeText(_selectedTextId!);
                  } else if (_selectedStickerId != null) {
                    notifier.removeSticker(_selectedStickerId!);
                  }
                  setState(() {
                    _selectedTextId = null;
                    _selectedStickerId = null;
                  });
                },
              ),
            TextButton(
              onPressed: _exporting ? null : _onSavePressed,
              child: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Fraction-based + draggable so the user can pull the panel up
              // to see more options. Floor is high enough that the Filter
              // tab's swatch row + intensity slider never overflow; ceiling
              // leaves at least ~22% of the screen for the preview + toolbar.
              final maxPanelHeight = constraints.maxHeight * 0.75;
              final showTextPanel = _selectedTextId != null;
              final showStickerPanel =
                  !showTextPanel && _selectedStickerId != null;
              // Crop's content (ratio row + flip/rotate) and the Text/
              // Sticker Style panels are both much shorter than Filter/
              // Effect/etc. — give them a smaller floor so they don't
              // reserve preview space they don't need; still draggable up
              // via the handle if wanted.
              final panelFloor = AdaptiveLayout.s(
                context,
                showTextPanel
                    ? _kTextStylePanelMinHeight
                    : showStickerPanel
                    ? _kStickerStylePanelMinHeight
                    : _tool == _PhotoTool.crop
                    ? _kCropPanelMinHeight
                    : _kMinPanelHeight,
              );
              final panelCeiling = math.max(panelFloor, maxPanelHeight);
              final panelHeight = (_panelHeightFraction * constraints.maxHeight)
                  .clamp(panelFloor, panelCeiling)
                  .toDouble();
              final showPanel =
                  showTextPanel || showStickerPanel || _tool != _PhotoTool.none;

              void onHandleDrag(DragUpdateDetails details) {
                setState(() {
                  final deltaFraction =
                      -details.delta.dy / constraints.maxHeight;
                  _panelHeightFraction = (_panelHeightFraction + deltaFraction)
                      .clamp(0.0, 0.78);
                });
              }

              return Column(
                children: [
                  Expanded(child: _buildCanvas(project)),
                  if (showPanel) _buildDragHandle(onHandleDrag),
                  if (showTextPanel)
                    _buildTextStylePanel(project, panelHeight)
                  else if (showStickerPanel)
                    _buildStickerStylePanel(project, panelHeight)
                  else
                    _buildToolArea(project, panelHeight),
                  _buildToolBar(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Anything the "Discard changes?" prompt should actually warn about —
  /// adjustments, text/sticker layers, or a non-default filter.
  bool _hasUnsavedChanges(PhotoProject project) =>
      !project.isEmpty ||
      project.textLayers.isNotEmpty ||
      project.stickerLayers.isNotEmpty ||
      !project.filter.isIdentity;

  Future<bool> _confirmDiscard(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: const Text(
          'Discard changes?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'You have unsaved edits. Leaving now will lose them.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Discard',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Widget _buildDragHandle(void Function(DragUpdateDetails) onDrag) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onDrag,
      child: Container(
        color: Colors.black,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white38,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  /// Cover-fit crop size + pan slack (in SOURCE image pixels) for [zoom] —
  /// mirrors [coverFitSrcRect]'s own base/zoom math so the gesture handler
  /// can convert on-screen finger movement to pan 1:1 against what's
  /// actually draggable, instead of an arbitrary fixed denominator.
  ({double marginX, double marginY, double cropWidth, double cropHeight})
  _cropSourceMargins({
    required double imageWidth,
    required double imageHeight,
    required double destAspect,
    required double zoom,
  }) {
    final srcAspect = imageWidth / imageHeight;
    final double baseWidth;
    final double baseHeight;
    if (srcAspect > destAspect) {
      baseHeight = imageHeight;
      baseWidth = imageHeight * destAspect;
    } else {
      baseWidth = imageWidth;
      baseHeight = imageWidth / destAspect;
    }
    final z = zoom < 1.0 ? 1.0 : zoom;
    final cropWidth = baseWidth / z;
    final cropHeight = baseHeight / z;
    return (
      marginX: baseWidth - cropWidth,
      marginY: baseHeight - cropHeight,
      cropWidth: cropWidth,
      cropHeight: cropHeight,
    );
  }

  Widget _buildCanvas(PhotoProject project) {
    final image = _sourceImage;
    if (image == null || _sourceImagePath != project.renderImagePath) {
      return const Center(child: CircularProgressIndicator());
    }

    final cropBoxEditing =
        _tool == _PhotoTool.crop && project.cropRatio == null;
    final layout = computePhotoLayout(
      project,
      image.width.toDouble(),
      image.height.toDouble(),
      previewFullForCropBox: cropBoxEditing,
    );
    final aspectRatio = layout.canvasWidth / layout.canvasHeight;
    final look = project.filter.toPreviewLook(
      filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
    );
    final filterPaint = Paint()
      ..colorFilter = ColorFilter.matrix(look.colorMatrix());

    // InShot-style: the photo eases back a little while Crop is open (both
    // Free and a fixed ratio) so there's breathing room around the frame —
    // and eases back to fill the space the moment you confirm. Matters for
    // Free especially: without it, the corner handles sit flush against the
    // screen edge with no room to see what's being cropped away.
    final cropToolActive = _tool == _PhotoTool.crop;

    return Center(
      child: AnimatedScale(
        scale: cropToolActive ? 0.86 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, canvasConstraints) {
                final canvasSize = canvasConstraints.biggest;
                // Doodle/Crop/Frame all take direct gestures on the base
                // image itself — without this, a sticker/text layer sitting
                // on top of wherever the finger lands can steal that touch
                // (opening its own selection/edit, or just swallowing the
                // point so the stroke silently breaks there) instead of
                // letting it reach the canvas gesture these tools expect.
                final blockOverlayTaps =
                    _tool == _PhotoTool.doodle ||
                    _tool == _PhotoTool.magicErase ||
                    _tool == _PhotoTool.crop ||
                    _tool == _PhotoTool.frame;
                return Stack(
                  key: _canvasKey,
                  fit: StackFit.expand,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final shapeAdjustActive =
                            _tool == _PhotoTool.frame &&
                            project.frameShapeId != FrameShapeId.none;
                        // Crop tool: a fixed ratio uses pinch-to-zoom/drag-to-pan
                        // to pick which part of that ratio-shaped window to keep;
                        // Free uses the drag-box overlay below instead (so the two
                        // gestures don't fight over the same touch).
                        final cropAdjustActive =
                            _tool == _PhotoTool.crop &&
                            project.cropRatio != null;
                        final scaleAdjustActive =
                            shapeAdjustActive || cropAdjustActive;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: _tool == _PhotoTool.doodle
                              ? (details) => _startDoodleStroke(
                                  details.localPosition.dx /
                                      constraints.maxWidth,
                                  details.localPosition.dy /
                                      constraints.maxHeight,
                                )
                              : _tool == _PhotoTool.magicErase
                                  ? (details) => _startEraseStroke(
                                      details.localPosition.dx /
                                          constraints.maxWidth,
                                      details.localPosition.dy /
                                          constraints.maxHeight,
                                    )
                                  : null,
                          onPanUpdate: _tool == _PhotoTool.doodle
                              ? (details) => _continueDoodleStroke(
                                  details.localPosition.dx /
                                      constraints.maxWidth,
                                  details.localPosition.dy /
                                      constraints.maxHeight,
                                )
                              : _tool == _PhotoTool.magicErase
                                  ? (details) => _continueEraseStroke(
                                      details.localPosition.dx /
                                          constraints.maxWidth,
                                      details.localPosition.dy /
                                          constraints.maxHeight,
                                    )
                                  : null,
                          onScaleStart: scaleAdjustActive
                              ? (_) {
                                  // ScaleUpdateDetails.scale is cumulative from
                                  // THIS start, not a per-tick delta — the base
                                  // transform must stay fixed for the whole
                                  // gesture, or repeated multiplication makes zoom
                                  // run away / feel unresponsive. focalPointDelta
                                  // IS a per-tick delta, so it's accumulated
                                  // separately below.
                                  if (cropAdjustActive) {
                                    _cropGestureBase =
                                        project.cropImageTransform;
                                    _cropPanAccum = Offset.zero;
                                  } else {
                                    _shapeGestureBase =
                                        project.frameImageTransform;
                                    _shapePanAccum = Offset.zero;
                                  }
                                }
                              : null,
                          onScaleUpdate: scaleAdjustActive
                              ? (details) {
                                  if (cropAdjustActive) {
                                    final base =
                                        _cropGestureBase ??
                                        project.cropImageTransform;
                                    _cropPanAccum += details.focalPointDelta;
                                    // Map the finger's on-screen drag to the crop's
                                    // ACTUAL available pan range (in source-image
                                    // pixels) at the gesture's zoom — a fixed
                                    // half-screen-width denominator made the drag
                                    // feel "stuck"/arbitrary once margin shrank or
                                    // grew relative to it. This keeps finger
                                    // movement tracking the image 1:1 regardless
                                    // of zoom.
                                    final destAspect =
                                        project.cropRatio ??
                                        (image.width / image.height);
                                    final margins = _cropSourceMargins(
                                      imageWidth: image.width.toDouble(),
                                      imageHeight: image.height.toDouble(),
                                      destAspect: destAspect,
                                      zoom: base.scale,
                                    );
                                    final panDeltaX = margins.marginX > 0
                                        ? (_cropPanAccum.dx *
                                                  (margins.cropWidth /
                                                      constraints.maxWidth)) /
                                              (margins.marginX / 2)
                                        : 0.0;
                                    final panDeltaY = margins.marginY > 0
                                        ? (_cropPanAccum.dy *
                                                  (margins.cropHeight /
                                                      constraints.maxHeight)) /
                                              (margins.marginY / 2)
                                        : 0.0;
                                    // Negated: panX/panY move the crop VIEWPORT
                                    // inside the source image, so the photo itself
                                    // visually moves the opposite way — negate so
                                    // the photo follows the finger (drag right ->
                                    // photo moves right), matching how every
                                    // direct-manipulation crop/pan UI behaves.
                                    final next = base.copyWith(
                                      scale: base.scale * details.scale,
                                      panX: base.panX - panDeltaX,
                                      panY: base.panY - panDeltaY,
                                    );
                                    ref
                                        .read(photoEditorProvider.notifier)
                                        .setCropImageTransform(next);
                                    return;
                                  }
                                  final base =
                                      _shapeGestureBase ??
                                      project.frameImageTransform;
                                  _shapePanAccum += details.focalPointDelta;
                                  // Negated: panX/panY move the source VIEWPORT
                                  // inside the image (coverFitSrcRect), so the
                                  // photo itself visually moves the opposite way
                                  // — negate so it follows the finger, same fix
                                  // as the crop pinch-pan gesture. Sensitivity is
                                  // scaled to the shape's own drawn size (not the
                                  // full canvas) — same convention Collage uses
                                  // for its cells — so the same finger movement
                                  // covers proportionally more of the available
                                  // range instead of feeling capped early.
                                  final shapeW =
                                      constraints.maxWidth *
                                      project.frameShapeScale;
                                  final shapeH =
                                      constraints.maxHeight *
                                      project.frameShapeScale;
                                  final next = base.copyWith(
                                    scale: base.scale * details.scale,
                                    panX:
                                        base.panX -
                                        _shapePanAccum.dx / (shapeW / 2),
                                    panY:
                                        base.panY -
                                        _shapePanAccum.dy / (shapeH / 2),
                                  );
                                  ref
                                      .read(photoEditorProvider.notifier)
                                      .setFrameImageTransform(next);
                                }
                              : null,
                          child: CustomPaint(
                            size: Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            ),
                            // isComplex+willChange: the doodle layer's
                            // saveLayer+BlendMode.clear (eraser) composites
                            // correctly on every individual paint, but
                            // without these hints the engine can cache/
                            // reuse a previous raster of this picture and
                            // skip recompositing it — the erase is applied
                            // (export reflects it) but the live frame on
                            // screen doesn't visibly update until something
                            // else forces a full repaint.
                            isComplex: project.doodleStrokes.isNotEmpty,
                            willChange: project.doodleStrokes.isNotEmpty,
                            painter: _PhotoPreviewPainter(
                              image: image,
                              project: project,
                              layout: layout,
                              filterPaint: filterPaint,
                              customBackground: _customBgImage,
                            ),
                          ),
                        );
                      },
                    ),
                    if (_tool == _PhotoTool.enhance &&
                        _enhanceMode == _EnhanceMode.compare &&
                        _enhanceBaseline != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ClipRect(
                            clipper: const _LeftHalfClipper(),
                            child: CustomPaint(
                              painter: _PhotoPreviewPainter(
                                image: image,
                                project: project,
                                layout: layout,
                                filterPaint: Paint()
                                  ..colorFilter = ColorFilter.matrix(
                                    _enhanceBaseline!
                                        .toPreviewLook(
                                          filterPresetName:
                                              FilterCatalog.presetNameForId(
                                            _enhanceBaseline!.filterId,
                                          ),
                                        )
                                        .colorMatrix(),
                                  ),
                                customBackground: _customBgImage,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_tool == _PhotoTool.enhance &&
                        _enhanceMode == _EnhanceMode.compare)
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(painter: _CompareDividerPainter()),
                        ),
                      ),
                    if (cropBoxEditing)
                      Positioned.fill(
                        child: _CropBoxOverlay(
                          box: project.cropBox,
                          onChanged: (box) => ref
                              .read(photoEditorProvider.notifier)
                              .setCropBox(box),
                        ),
                      ),
                    if (_tool == _PhotoTool.magicErase &&
                        _eraseStrokes.isNotEmpty)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _EraseMaskPainter(strokes: _eraseStrokes),
                          ),
                        ),
                      ),
                    // Same widget the video editor's canvas uses for its sticker
                    // layers (emoji/image/GIF, blend modes, in/out/loop
                    // animations, pinch-to-resize/rotate) — reused as-is instead
                    // of re-implemented, so photo stickers behave identically.
                    // playbackPositionMs is pinned past each layer's in-animation
                    // (there's no timeline/playhead here) so it always renders
                    // fully settled-in; the loop animation still runs on its own
                    // controller regardless.
                    for (final layer in project.stickerLayers)
                      IgnorePointer(
                        ignoring: blockOverlayTaps,
                        child: TransformableStickerLayer(
                          key: ValueKey('sticker-${layer.id}'),
                          layer: layer,
                          canvasSize: canvasSize,
                          canvasKey: _canvasKey,
                          isSelected: layer.id == _selectedStickerId,
                          onTap: () => _selectSticker(layer.id),
                          onUpdateLayer: (updated) => ref
                              .read(photoEditorProvider.notifier)
                              .updateSticker(updated),
                          playbackPositionMs:
                              layer.timelineStartMs +
                              layer.inAnimationDurationMs,
                        ),
                      ),
                    // Same widget the video editor's canvas uses for its
                    // text layers — reused as-is so text drags/pinches/
                    // rotates identically instead of the old, separately
                    // implemented _DraggableOverlay mechanism.
                    for (final layer in project.textLayers)
                      IgnorePointer(
                        ignoring: blockOverlayTaps,
                        child: TransformableTextLayer(
                          key: ValueKey('text-${layer.id}'),
                          // While this exact layer is being edited, show the
                          // composer's live keystrokes instead of the still-
                          // unconfirmed old text underneath it.
                          layer: _liveTextPreview?.id == layer.id
                              ? layer.copyWith(text: _liveTextPreview!.text)
                              : layer,
                          canvasSize: canvasSize,
                          canvasKey: _canvasKey,
                          isSelected:
                              !_textComposerOpen && layer.id == _selectedTextId,
                          onTap: () => _selectText(layer.id),
                          onUpdateLayer: (updated) => ref
                              .read(photoEditorProvider.notifier)
                              .updateText(updated),
                          playbackPositionMs:
                              layer.timelineStartMs +
                              layer.inAnimationDurationMs,
                        ),
                      ),
                    // Adding brand-new text: the draft isn't in
                    // project.textLayers yet (nothing's added to the
                    // project until the composer is confirmed), so it gets
                    // its own centered, non-interactive preview — purely
                    // visual, so the user can see what they're writing
                    // without it being draggable before it's even real.
                    if (_liveTextPreview != null &&
                        !project.textLayers.any(
                          (l) => l.id == _liveTextPreview!.id,
                        ))
                      IgnorePointer(
                        child: Center(
                          child: Text(
                            _liveTextPreview!.text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _parseHexColor(_liveTextPreview!.color),
                              fontSize: _liveTextPreview!.fontSize.toDouble(),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextStylePanel(PhotoProject project, double panelHeight) {
    final selectedId = _selectedTextId;
    if (selectedId == null) return const SizedBox.shrink();
    TextLayer? layer;
    for (final candidate in project.textLayers) {
      if (candidate.id == selectedId) {
        layer = candidate;
        break;
      }
    }
    if (layer == null) return const SizedBox.shrink();
    final selected = layer;

    void update(TextLayer next) {
      ref.read(photoEditorProvider.notifier).updateText(next);
    }

    return SizedBox(
      height: panelHeight,
      child: EditorTextStylePanel(
        layer: selected,
        onConfirm: () => setState(() => _selectedTextId = null),
        onBack: () => setState(() => _selectedTextId = null),
        onFontFamily: (v) => update(selected.copyWith(fontFamily: v)),
        onFontSize: (v) => update(selected.copyWith(fontSize: v)),
        onBold: (v) => update(selected.copyWith(bold: v)),
        onItalic: (v) => update(selected.copyWith(italic: v)),
        onUnderline: (v) => update(selected.copyWith(underline: v)),
        onColor: (v) => update(selected.copyWith(color: v)),
        onBackgroundColor: (v) => update(selected.copyWith(backgroundColor: v)),
        onOpacity: (v) => update(selected.copyWith(opacity: v)),
        onStrokeColor: (v) => update(selected.copyWith(strokeColor: v)),
        onStrokeWidth: (v) => update(selected.copyWith(strokeWidth: v)),
        onShadowEnabled: (v) => update(selected.copyWith(shadowEnabled: v)),
        onShadowColor: (v) => update(selected.copyWith(shadowColor: v)),
        onShadowOpacity: (v) => update(selected.copyWith(shadowOpacity: v)),
        onShadowBlur: (v) => update(selected.copyWith(shadowBlur: v)),
        onAlignment: (v) => update(selected.copyWith(alignment: v)),
      ),
    );
  }

  /// Shared with sticker, emoji, AND PIP — photo's "PIP" is just a
  /// non-emoji [StickerLayer] (see [_addPipImage]), so the same panel the
  /// video editor uses for sticker transforms (Position/Scale/Rotation/
  /// Opacity) covers all three here without re-implementing anything.
  Widget _buildStickerStylePanel(PhotoProject project, double panelHeight) {
    final selectedId = _selectedStickerId;
    if (selectedId == null) return const SizedBox.shrink();
    StickerLayer? layer;
    for (final candidate in project.stickerLayers) {
      if (candidate.id == selectedId) {
        layer = candidate;
        break;
      }
    }
    if (layer == null) return const SizedBox.shrink();
    final selected = layer;

    void update(StickerLayer next) {
      ref.read(photoEditorProvider.notifier).updateSticker(next);
    }

    return SizedBox(
      height: panelHeight,
      child: EditorStickerTransformPanel(
        layer: selected,
        onConfirm: () => setState(() => _selectedStickerId = null),
        onBack: () => setState(() => _selectedStickerId = null),
        onX: (v) => update(selected.copyWith(x: v)),
        onY: (v) => update(selected.copyWith(y: v)),
        onScale: (v) => update(selected.copyWith(scale: v)),
        onRotation: (v) => update(selected.copyWith(rotation: v)),
        onOpacity: (v) => update(selected.copyWith(opacity: v)),
        onBlendMode: (mode) => update(selected.copyWith(blendMode: mode)),
      ),
    );
  }

  Widget _buildToolArea(PhotoProject project, double panelHeight) {
    switch (_tool) {
      case _PhotoTool.filter:
        return SizedBox(
          height: panelHeight,
          child: EditorFilterPanel(
            state: project.filter,
            onChanged: (next) =>
                ref.read(photoEditorProvider.notifier).updateFilter(next),
            onConfirm: () => setState(() => _tool = _PhotoTool.none),
          ),
        );
      case _PhotoTool.sticker:
        return SizedBox(
          height: panelHeight,
          child: EditorEmojiBrowser(
            stickers: kEmojiStickers,
            recentlyUsed: const [],
            onStickerSelected: (sticker) {
              final glyph = sticker.source;
              _addEmoji(glyph);
            },
          ),
        );
      case _PhotoTool.crop:
        return SizedBox(height: panelHeight, child: _buildCropPanel(project));
      case _PhotoTool.canvas:
        return SizedBox(height: panelHeight, child: _buildCanvasPanel(project));
      case _PhotoTool.background:
        return SizedBox(
          height: panelHeight,
          child: _buildBackgroundPanel(project),
        );
      case _PhotoTool.enhance:
        return SizedBox(
          height: panelHeight,
          child: _buildEnhancePanel(project),
        );
      case _PhotoTool.rotate:
        return SizedBox(
          height: panelHeight,
          child: _buildRotatePanel(project),
        );
      case _PhotoTool.frame:
        return SizedBox(height: panelHeight, child: _buildFramePanel(project));
      case _PhotoTool.doodle:
        return SizedBox(height: panelHeight, child: _buildDoodlePanel(project));
      case _PhotoTool.magicErase:
        return SizedBox(
          height: panelHeight,
          child: _buildMagicErasePanel(project),
        );
      case _PhotoTool.effect:
        return SizedBox(height: panelHeight, child: _buildEffectPanel(project));
      case _PhotoTool.cutout:
        return SizedBox(height: panelHeight, child: _buildCutoutPanel(project));
      case _PhotoTool.faceBeauty:
        return SizedBox(
          height: panelHeight,
          child: _buildFaceBeautyPanel(project),
        );
      case _PhotoTool.object:
        return SizedBox(height: panelHeight, child: _buildObjectPanel(project));
      case _PhotoTool.pose:
        return SizedBox(height: panelHeight, child: _buildPosePanel(project));
      case _PhotoTool.creative:
        return SizedBox(height: panelHeight, child: _buildCreativePanel(project));
      case _PhotoTool.aiAssist:
        return SizedBox(
          height: panelHeight,
          child: _buildPhotoAiPanel(project),
        );
      case _PhotoTool.lottie:
        return SizedBox(height: panelHeight, child: _buildLottiePanel());
      case _PhotoTool.text:
      case _PhotoTool.pip:
      case _PhotoTool.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildPhotoAiPanel(PhotoProject project) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('AI Assist'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _aiChip('Auto Enhance', Icons.auto_fix_high, _autoEnhance),
              _aiChip('Remove BG', Icons.layers_clear, () async {
                await ref
                    .read(photoEditorProvider.notifier)
                    .setCutoutMode(SelfieCutoutMode.removeBackground);
              }),
              _aiChip('Smart Crop', Icons.crop_free, () async {
                await ref.read(photoEditorProvider.notifier).smartAutoCrop();
              }),
              _aiChip('Expand', Icons.open_in_full, () async {
                final baked =
                    await ref.read(photoEditorProvider.notifier).expandCanvas();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      baked
                          ? 'Outpaint expand baked'
                          : 'Expand applied as soft padding (bake failed)',
                    ),
                  ),
                );
              }),
              _aiChip('Caption Pack', Icons.sell_outlined, _suggestHashtags),
              _aiChip('Batch Edit', Icons.collections, _runBatchEdit),
              _aiChip('Makeup', Icons.brush_outlined, () async {
                await ref
                    .read(photoEditorProvider.notifier)
                    .setFaceBeautyMode(FaceBeautyMode.softMakeup);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _runBatchEdit() async {
    final picked = await ImagePicker().pickMultiImage(limit: 20);
    if (!mounted || picked.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Batch editing ${picked.length} photos…')),
    );
    try {
      final current = ref.read(photoEditorProvider)?.filter;
      final n = await batchExportPhotos(
        paths: [for (final x in picked) x.path],
        filter: current ?? ClipFilterState.identity,
        autoEnhance: true,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved $n photos to gallery')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Batch failed: $e')),
      );
    }
  }

  Widget _aiChip(String label, IconData icon, Future<void> Function() action) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: Colors.white70),
      label: Text(label, style: const TextStyle(color: Colors.white)),
      backgroundColor: Colors.white12,
      onPressed: () => unawaited(action()),
    );
  }

  static const _kCutoutOptions = <(SelfieCutoutMode, String, IconData)>[
    (SelfieCutoutMode.none, 'Original', Icons.image_outlined),
    (SelfieCutoutMode.removeBackground, 'Remove BG', Icons.layers_clear),
    (SelfieCutoutMode.greenScreen, 'Green Screen', Icons.theaters_outlined),
    (SelfieCutoutMode.neonOutline, 'Neon Outline', Icons.auto_fix_high),
  ];

  /// ML-Kit selfie segmentation: background removal / green-screen / neon
  /// outline, computed once per mode and baked into [PhotoProject.cutoutImagePath].
  Widget _buildCutoutPanel(PhotoProject project) {
    final busy = ref.watch(photoCutoutBusyProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Cutout'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in _kCutoutOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CutoutOptionChip(
                      label: option.$2,
                      icon: option.$3,
                      selected: project.cutoutMode == option.$1,
                      busy: busy,
                      onTap: () => ref
                          .read(photoEditorProvider.notifier)
                          .setCutoutMode(option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Detecting subject…',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
          if (!busy &&
              project.cutoutMode == SelfieCutoutMode.removeBackground &&
              project.cutoutImagePath != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextButton.icon(
                onPressed: () => unawaited(_suggestCutoutBackground(project)),
                icon: const Icon(Icons.palette_outlined, size: 16),
                label: const Text('Suggest Background'),
              ),
            ),
        ],
      ),
    );
  }

  /// Suggests a palette-matched background preset for a cutout subject,
  /// falling back to a complementary single-color canvas fill when no
  /// meaningful subject color is found.
  Future<void> _suggestCutoutBackground(PhotoProject project) async {
    final path = project.cutoutImagePath;
    if (path == null) return;

    final presetId = await suggestBackgroundPreset(path);
    if (presetId != null && mounted) {
      ref.read(photoEditorProvider.notifier).setBackgroundFill(presetId);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Suggested a matching background.')),
      );
      return;
    }

    final color = await suggestComplementaryBackground(path);
    if (color == null || !mounted) return;
    ref.read(photoEditorProvider.notifier).setCanvasBackgroundColor(color);
  }

  static const _kFaceBeautyOptions = <(FaceBeautyMode, String, IconData)>[
    (FaceBeautyMode.none, 'Original', Icons.image_outlined),
    (FaceBeautyMode.smoothSkin, 'Smooth Skin', Icons.face_retouching_natural),
    (FaceBeautyMode.softMakeup, 'Makeup', Icons.brush_outlined),
    (FaceBeautyMode.faceMesh, 'Face Mesh', Icons.grid_4x4),
  ];

  /// ML-Kit face detection: skin smoothing (blurred, feathered to the
  /// detected face oval) or a face-mesh wireframe overlay, baked into
  /// [PhotoProject.faceBeautyImagePath].
  Widget _buildFaceBeautyPanel(PhotoProject project) {
    final busy = ref.watch(photoFaceBeautyBusyProvider);
    final error = ref.watch(photoFaceBeautyErrorProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Face'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in _kFaceBeautyOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CutoutOptionChip(
                      label: option.$2,
                      icon: option.$3,
                      selected: project.faceBeautyMode == option.$1,
                      busy: busy,
                      onTap: () => ref
                          .read(photoEditorProvider.notifier)
                          .setFaceBeautyMode(option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (project.faceBeautyMode == FaceBeautyMode.smoothSkin ||
              project.faceBeautyMode == FaceBeautyMode.softMakeup)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.blur_on,
                    color: Colors.white54,
                    size: 16,
                  ),
                  Expanded(
                    child: Slider(
                      value: project.faceBeautyIntensity,
                      onChanged: busy
                          ? null
                          : (v) => ref
                              .read(photoEditorProvider.notifier)
                              .previewFaceBeautyIntensity(v),
                      onChangeEnd: (v) => ref
                          .read(photoEditorProvider.notifier)
                          .setFaceBeautyIntensity(v),
                    ),
                  ),
                ],
              ),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Detecting face…',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
          if (!busy && error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error,
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  static const _kObjectOptions = <(ObjectDetectionMode, String, IconData)>[
    (ObjectDetectionMode.none, 'Original', Icons.image_outlined),
    (ObjectDetectionMode.privacyBlur, 'Privacy Blur', Icons.blur_circular),
    (ObjectDetectionMode.labelBoxes, 'Show Boxes', Icons.crop_free),
  ];

  /// ML-Kit object detection: a one-off Smart Crop action (sets the Crop
  /// tool's own crop box around the most prominent object — no separate
  /// baked image needed) plus two persistent bakes, Privacy Blur and Show
  /// Boxes, written to [PhotoProject.objectImagePath].
  Widget _buildObjectPanel(PhotoProject project) {
    final busy = ref.watch(photoObjectBusyProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Object'),
          InkWell(
            onTap: busy
                ? null
                : () => ref.read(photoEditorProvider.notifier).smartAutoCrop(),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.crop_free, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'Smart Crop to Subject',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in _kObjectOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CutoutOptionChip(
                      label: option.$2,
                      icon: option.$3,
                      selected: project.objectMode == option.$1,
                      busy: busy,
                      onTap: () => ref
                          .read(photoEditorProvider.notifier)
                          .setObjectMode(option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Detecting objects…',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Grid of bundled Lottie (vector) animated stickers — tapping one adds
  /// a looping [StickerLayer] right away, same as tapping an emoji.
  Widget _buildLottiePanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Animated'),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: kLottieStickerCatalog.length,
              itemBuilder: (context, index) {
                final def = kLottieStickerCatalog[index];
                return InkWell(
                  onTap: () => _addLottieSticker(def),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Lottie.asset(
                      def.assetPath,
                      fit: BoxFit.contain,
                      repeat: true,
                      errorBuilder: (_, _, _) =>
                          Center(child: Text(def.previewEmoji, style: const TextStyle(fontSize: 28))),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static const _kPoseOptions = <(PoseOverlayMode, String, IconData)>[
    (PoseOverlayMode.none, 'Original', Icons.image_outlined),
    (PoseOverlayMode.skeleton, 'Skeleton', Icons.accessibility_new),
  ];

  /// ML-Kit pose detection: bakes a joint/bone skeleton overlay onto the
  /// photo, written to [PhotoProject.poseImagePath].
  Widget _buildPosePanel(PhotoProject project) {
    final busy = ref.watch(photoPoseBusyProvider);
    final error = ref.watch(photoPoseErrorProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Pose'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in _kPoseOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CutoutOptionChip(
                      label: option.$2,
                      icon: option.$3,
                      selected: project.poseMode == option.$1,
                      busy: busy,
                      onTap: () => ref
                          .read(photoEditorProvider.notifier)
                          .setPoseMode(option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Detecting pose…',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
          if (!busy && error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error,
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  static const _kCreativeOptions = <(PhotoCreativeMode, String, IconData)>[
    (PhotoCreativeMode.none, 'Original', Icons.image_outlined),
    (PhotoCreativeMode.skyBlue, 'Blue Sky', Icons.wb_sunny_outlined),
    (PhotoCreativeMode.skySunset, 'Sunset', Icons.wb_twilight),
    (PhotoCreativeMode.skyDramatic, 'Dramatic Sky', Icons.cloud_outlined),
    (PhotoCreativeMode.styleCartoon, 'Cartoon', Icons.brush),
    (PhotoCreativeMode.styleSketch, 'Sketch', Icons.edit_outlined),
    (PhotoCreativeMode.styleOilPainting, 'Oil Painting', Icons.palette),
  ];

  /// Sky replacement (color-heuristic mask) and style-transfer look-alike
  /// filters (cartoon/sketch/oil painting via pixel processing), baked to
  /// [PhotoProject.creativeImagePath].
  Widget _buildCreativePanel(PhotoProject project) {
    final busy = ref.watch(photoCreativeBusyProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPanelHeader('Creative'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in _kCreativeOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CutoutOptionChip(
                      label: option.$2,
                      icon: option.$3,
                      selected: project.creativeMode == option.$1,
                      busy: busy,
                      onTap: () => ref
                          .read(photoEditorProvider.notifier)
                          .setCreativeMode(option.$1),
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Applying…',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Wraps a horizontal scrollable [child] with a right-edge fade so it's
  /// visually obvious more options sit off-screen to the right.
  Widget _hScrollHint({required Widget child, required double height}) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          child,
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                width: 28,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0x00000000), Color(0xFF000000)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () => setState(() => _tool = _PhotoTool.none),
            icon: const Icon(Icons.check, color: Colors.white),
            label: const Text('OK', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildCropPanel(PhotoProject project) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Crop'),
          _hScrollHint(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _kCropRatios.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final (label, ratio) = _kCropRatios[index];
                return GestureDetector(
                  onTap: () => ref
                      .read(photoEditorProvider.notifier)
                      .setCropRatio(ratio),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: project.cropRatio == ratio
                            ? Colors.white
                            : Colors.white24,
                        width: project.cropRatio == ratio ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            project.cropRatio == null
                ? 'Drag the corner handles to crop · drag inside to move'
                : 'Pinch in to zoom, then drag to move the photo',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.flip, color: Colors.white70),
                tooltip: 'Flip horizontal',
                onPressed: () =>
                    ref.read(photoEditorProvider.notifier).toggleFlipH(),
              ),
              IconButton(
                icon: const Icon(Icons.rotate_right, color: Colors.white70),
                tooltip: 'Rotate',
                onPressed: () =>
                    ref.read(photoEditorProvider.notifier).rotateClockwise(),
              ),
              IconButton(
                icon: const Icon(Icons.auto_awesome, color: Colors.white70),
                tooltip: 'Suggest best ratio for the subject',
                onPressed: () => unawaited(_suggestCropRatio()),
              ),
              const Spacer(),
              // Always visible (not just once changed) so it's never hidden
              // when the user is looking for a way back to the original.
              TextButton.icon(
                onPressed: _cropIsAdjusted(project)
                    ? () => ref.read(photoEditorProvider.notifier).resetCrop()
                    : null,
                icon: Icon(
                  Icons.restart_alt_rounded,
                  color: _cropIsAdjusted(project)
                      ? Colors.white
                      : Colors.white30,
                ),
                label: Text(
                  'Reset',
                  style: TextStyle(
                    color: _cropIsAdjusted(project)
                        ? Colors.white
                        : Colors.white30,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _cropIsAdjusted(PhotoProject project) =>
      project.cropRatio != null ||
      !project.cropBox.isFull ||
      project.cropImageTransform != CollageCellTransform.identity;

  Widget _buildCanvasPanel(PhotoProject project) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Canvas'),
          _hScrollHint(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _kCanvasRatios.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final (label, ratio) = _kCanvasRatios[index];
                return GestureDetector(
                  onTap: () => ref
                      .read(photoEditorProvider.notifier)
                      .setCanvasRatio(ratio),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: project.canvasRatio == ratio
                            ? Colors.white
                            : Colors.white24,
                        width: project.canvasRatio == ratio ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.photo_size_select_actual_outlined,
                color: Colors.white54,
                size: 16,
              ),
              Expanded(
                child: Slider(
                  value: project.canvasPadding,
                  min: 0,
                  max: 0.4,
                  onChanged: (v) => ref
                      .read(photoEditorProvider.notifier)
                      .setCanvasPadding(v),
                ),
              ),
            ],
          ),
          Text(
            'Use Background tool for Blur / Color / Gradient fills',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRotatePanel(PhotoProject project) {
    Widget modeChip(_RotateMode mode, IconData icon, String label) {
      final selected = _rotateMode == mode;
      return GestureDetector(
        onTap: () {
          setState(() => _rotateMode = mode);
          if (mode == _RotateMode.flip) {
            ref.read(photoEditorProvider.notifier).toggleFlipH();
          } else if (mode == _RotateMode.rotate) {
            ref.read(photoEditorProvider.notifier).rotateClockwise();
          }
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: selected ? Colors.white : const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? Colors.white : Colors.white24,
                ),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.black : Colors.white70,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    final zoom = project.cropImageTransform.scale.clamp(1.0, 4.0);
    final angleTurns = project.rotationQuarterTurns % 4;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Rotate'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              modeChip(_RotateMode.flip, Icons.flip, 'Flip'),
              modeChip(
                _RotateMode.rotate,
                Icons.rotate_90_degrees_cw,
                'Rotate',
              ),
              modeChip(_RotateMode.angle, Icons.architecture, 'Angle'),
              modeChip(_RotateMode.zoom, Icons.zoom_in, 'Zoom'),
            ],
          ),
          const SizedBox(height: 12),
          if (_rotateMode == _RotateMode.angle) ...[
            Text(
              'Angle  ${angleTurns * 90}°',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            Slider(
              value: angleTurns.toDouble(),
              min: 0,
              max: 3,
              divisions: 3,
              label: '${angleTurns * 90}°',
              onChanged: (v) => ref
                  .read(photoEditorProvider.notifier)
                  .setRotationQuarterTurns(v.round()),
            ),
          ] else if (_rotateMode == _RotateMode.zoom) ...[
            Text(
              'Zoom  ${zoom.toStringAsFixed(1)}x',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            Slider(
              value: zoom,
              min: 1,
              max: 4,
              onChanged: (v) {
                final n = ref.read(photoEditorProvider.notifier);
                // Zoom needs a fixed crop window — use native aspect if none.
                if (project.cropRatio == null && _sourceImage != null) {
                  final img = _sourceImage!;
                  n.setCropRatio(img.width / img.height);
                }
                n.setCropImageTransform(
                  project.cropImageTransform.copyWith(scale: v),
                );
              },
            ),
          ] else
            Text(
              _rotateMode == _RotateMode.flip
                  ? 'Tap Flip again to mirror horizontally'
                  : 'Tap Rotate again for another 90° turn',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 11,
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  Widget _buildEnhancePanel(PhotoProject project) {
    Widget chip({
      required IconData icon,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return GestureDetector(
        onTap: _enhanceBusy ? null : onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: selected ? Colors.white : const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? Colors.white : Colors.white24,
                ),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.black : Colors.white70,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Enhance'),
          if (_enhanceBusy)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              chip(
                icon: Icons.block,
                label: 'Original',
                selected: _enhanceMode == _EnhanceMode.original,
                onTap: _applyEnhanceOriginal,
              ),
              chip(
                icon: Icons.hd,
                label: 'Enhance',
                selected: _enhanceMode == _EnhanceMode.enhance,
                onTap: () => unawaited(_applyEnhanceHd()),
              ),
              chip(
                icon: Icons.compare,
                label: 'Compare',
                selected: _enhanceMode == _EnhanceMode.compare,
                onTap: _applyEnhanceCompare,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _enhanceMode == _EnhanceMode.compare
                ? 'Left = Original · Right = Enhance'
                : 'Auto balance brightness, contrast, and saturation',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// InShot-style Background hub — Blur · Colors · Gradient (+ Aesthetic /
  /// Pattern / Texture) · Gallery import · None.
  Widget _buildBackgroundPanel(PhotoProject project) {
    // "None" = no preset / gallery fill (solid color alone still counts as Colors).
    final noneSelected = project.backgroundFillId == null &&
        project.backgroundImagePath == null &&
        project.canvasPadding <= 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Background'),
          _hScrollHint(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 1 + kBackgroundCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final selected = index == _backgroundCategoryIndex;
                final label = index == 0
                    ? 'Colors'
                    : kBackgroundCategories[index - 1].label;
                return GestureDetector(
                  onTap: () => setState(() => _backgroundCategoryIndex = index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.black : Colors.white70,
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          _hScrollHint(
            height: _backgroundCategoryIndex == 0 ? 40 : 72,
            child: _backgroundCategoryIndex == 0
                ? ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kBackgroundColorSwatches.length + 2,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return GestureDetector(
                          onTap: () {
                            final n = ref.read(photoEditorProvider.notifier);
                            n.setBackgroundFill(null);
                            n.setBackgroundImage(null);
                            n.setCanvasBackgroundColor(0xFF000000);
                            n.setCanvasPadding(0);
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF1C1C1E),
                              border: Border.all(
                                color: noneSelected
                                    ? Colors.white
                                    : Colors.white24,
                                width: noneSelected ? 2 : 1,
                              ),
                            ),
                            child: Icon(
                              Icons.block,
                              size: 16,
                              color: noneSelected
                                  ? Colors.white
                                  : Colors.white54,
                            ),
                          ),
                        );
                      }
                      if (index == 1) {
                        final selected = project.backgroundImagePath != null;
                        return GestureDetector(
                          onTap: () => unawaited(_pickCustomBackground()),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color:
                                    selected ? Colors.white : Colors.white24,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: const Icon(
                              Icons.image_outlined,
                              size: 16,
                              color: Colors.white70,
                            ),
                          ),
                        );
                      }
                      final argb = kBackgroundColorSwatches[index - 2];
                      final selected = project.backgroundImagePath == null &&
                          project.backgroundFillId == null &&
                          argb == project.canvasBackgroundColor;
                      return GestureDetector(
                        onTap: () => ref
                            .read(photoEditorProvider.notifier)
                            .setCanvasBackgroundColor(argb),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Color(argb),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? Colors.white : Colors.white24,
                              width: selected ? 2 : 1,
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kBackgroundCategories[_backgroundCategoryIndex - 1]
                        .presets
                        .length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final preset =
                          kBackgroundCategories[_backgroundCategoryIndex - 1]
                              .presets[index];
                      final selected = project.backgroundFillId == preset.id;
                      return GestureDetector(
                        onTap: () => ref
                            .read(photoEditorProvider.notifier)
                            .setBackgroundFill(preset.id),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: selected
                                      ? Colors.white
                                      : Colors.white24,
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: CustomPaint(
                                painter: _BackgroundThumbPainter(
                                  preset,
                                  _sourceImage,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              preset.label,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 9,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.photo_size_select_actual_outlined,
                color: Colors.white54,
                size: 16,
              ),
              Expanded(
                child: Slider(
                  value: project.canvasPadding,
                  min: 0,
                  max: 0.4,
                  onChanged: (v) => ref
                      .read(photoEditorProvider.notifier)
                      .setCanvasPadding(v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFramePanel(PhotoProject project) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Frame'),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kFrameShapes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final shape = kFrameShapes[index];
                final selected = project.frameShapeId == shape.id;
                return GestureDetector(
                  onTap: () => ref
                      .read(photoEditorProvider.notifier)
                      .setFrameShape(shape.id),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected ? Colors.white : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: shape.id == FrameShapeId.none
                            ? const Icon(
                                Icons.block,
                                color: Colors.white54,
                                size: 18,
                              )
                            : CustomPaint(painter: _ShapeIconPainter(shape.id)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        shape.label,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 9,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (project.frameShapeId != FrameShapeId.none) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.photo_size_select_small,
                  color: Colors.white54,
                  size: 16,
                ),
                Expanded(
                  child: Slider(
                    value: project.frameShapeScale,
                    min: 0.3,
                    max: 1.0,
                    onChanged: (v) => ref
                        .read(photoEditorProvider.notifier)
                        .setFrameShapeScale(v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pinch to zoom, drag to reposition the photo in the shape',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11,
                    ),
                  ),
                ),
                if (project.frameImageTransform !=
                    CollageCellTransform.identity)
                  TextButton.icon(
                    onPressed: () => ref
                        .read(photoEditorProvider.notifier)
                        .setFrameImageTransform(CollageCellTransform.identity),
                    icon: const Icon(
                      Icons.restart_alt_rounded,
                      color: Colors.white70,
                      size: 18,
                    ),
                    label: const Text(
                      'Reset',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _kFrameColors.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final argb = _kFrameColors[index];
                final selected = argb == project.frameColor;
                return GestureDetector(
                  onTap: () =>
                      ref.read(photoEditorProvider.notifier).setFrame(argb),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: argb == null ? Colors.transparent : Color(argb),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? Colors.blueAccent : Colors.white24,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: argb == null
                        ? const Icon(
                            Icons.block,
                            color: Colors.white54,
                            size: 16,
                          )
                        : null,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.border_all, color: Colors.white54, size: 16),
              Expanded(
                child: Slider(
                  value: project.frameWidth,
                  min: 4,
                  max: 60,
                  onChanged: (v) => ref
                      .read(photoEditorProvider.notifier)
                      .setFrame(project.frameColor, width: v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMagicErasePanel(PhotoProject _) {
    final busy = ref.watch(photoMagicEraseBusyProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Magic Erase'),
          Text(
            'Paint over what to remove, then Apply',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Brush', style: TextStyle(color: Colors.white70)),
              Expanded(
                child: Slider(
                  value: _eraseBrush,
                  min: 4,
                  max: 28,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _eraseBrush = v),
                ),
              ),
              TextButton(
                onPressed: busy || _eraseStrokes.isEmpty
                    ? null
                    : () => setState(() => _eraseStrokes = []),
                child: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: busy || _eraseStrokes.isEmpty
                ? null
                : () => unawaited(_applyMagicErase()),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_fix_off),
            label: Text(busy ? 'Healing…' : 'Apply Erase'),
          ),
        ],
      ),
    );
  }

  Widget _buildDoodlePanel(PhotoProject project) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Doodle'),
          Row(
            children: [
              Expanded(
                child: _buildDoodleModeButton(
                  icon: Icons.brush_rounded,
                  label: 'Pen',
                  selected: !_doodleEraser,
                  onTap: () => setState(() => _doodleEraser = false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildDoodleModeButton(
                  icon: Icons.auto_fix_normal_rounded,
                  label: 'Eraser',
                  selected: _doodleEraser,
                  onTap: () => setState(() => _doodleEraser = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Color picker is meaningless for the eraser (it only clears
          // previously-drawn ink, never paints) — dimmed and disabled
          // instead of hidden, so switching back to Pen doesn't lose the
          // last-picked color or jump the panel layout around.
          IgnorePointer(
            ignoring: _doodleEraser,
            child: Opacity(
              opacity: _doodleEraser ? 0.35 : 1.0,
              child: SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _kDoodleColors.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final argb = _kDoodleColors[index];
                    final selected = argb == _doodleColor;
                    return GestureDetector(
                      onTap: () => setState(() => _doodleColor = argb),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(argb),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? Colors.blueAccent
                                : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Row(
            children: [
              Icon(
                _doodleEraser ? Icons.auto_fix_normal_rounded : Icons.brush,
                color: Colors.white54,
                size: 16,
              ),
              Expanded(
                child: Slider(
                  value: _doodleWidth,
                  min: 2,
                  max: 24,
                  onChanged: (v) => setState(() => _doodleWidth = v),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.undo, color: Colors.white70),
                tooltip: 'Undo',
                onPressed: () => ref
                    .read(photoEditorProvider.notifier)
                    .undoLastDoodleStroke(),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.white70),
                tooltip: 'Clear',
                onPressed: () =>
                    ref.read(photoEditorProvider.notifier).clearDoodle(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDoodleModeButton({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? Colors.blueAccent : Colors.white24,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : Colors.white54,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white54,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A lightweight stand-in project for one effect-thumb preview — square
  /// crop regardless of the real crop (so thumbs line up), no frame/canvas/
  /// doodle, but keeps the current filter/rotation so the thumb matches
  /// what the photo actually looks like right now.
  PhotoProject _effectPreviewProject(PhotoProject project, String? effectId) {
    return PhotoProject(
      imagePath: project.imagePath,
      filter: project.filter,
      rotationQuarterTurns: project.rotationQuarterTurns,
      flipH: project.flipH,
      cropRatio: 1.0,
      effectId: effectId,
      effectIntensity: project.effectId == effectId
          ? project.effectIntensity
          : 0.6,
    );
  }

  Widget _buildEffectPanel(PhotoProject project) {
    final category = kEffectCategories[_effectCategoryIndex];
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildPanelHeader('Effect'),
          ),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: kEffectCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final selected = index == _effectCategoryIndex;
                return GestureDetector(
                  onTap: () => setState(() => _effectCategoryIndex = index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      kEffectCategories[index].label,
                      style: TextStyle(
                        color: selected ? Colors.black : Colors.white70,
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 82,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _EffectThumb(
                  label: 'None',
                  selected: project.effectId == null,
                  image: _sourceImage,
                  previewProject: _effectPreviewProject(project, null),
                  onTap: () =>
                      ref.read(photoEditorProvider.notifier).setEffect(null),
                ),
                for (final effect in category.effects)
                  _EffectThumb(
                    label: effect.label,
                    selected: project.effectId == effect.id,
                    image: _sourceImage,
                    previewProject: _effectPreviewProject(project, effect.id),
                    onTap: () => ref
                        .read(photoEditorProvider.notifier)
                        .setEffect(effect.id),
                  ),
              ],
            ),
          ),
          if (project.effectId != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(Icons.opacity, color: Colors.white54, size: 16),
                  Expanded(
                    child: Slider(
                      value: project.effectIntensity,
                      onChanged: (v) => ref
                          .read(photoEditorProvider.notifier)
                          .setEffectIntensity(v),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildToolBar() {
    final barHeight = AdaptiveLayout.s(context, 76);
    final padV = AdaptiveLayout.s(context, 6);
    final gap = AdaptiveLayout.s(context, 2);
    return Container(
      color: Colors.black,
      height: barHeight,
      padding: EdgeInsets.symmetric(vertical: padV),
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: AdaptiveLayout.s(context, 8),
        ),
        children: [
          _ToolBarButton(
            icon: Icons.tune,
            label: 'Filter',
            active: _tool == _PhotoTool.filter,
            onTap: () => _setTool(_PhotoTool.filter),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.hd_outlined,
            label: 'Enhance',
            active: _tool == _PhotoTool.enhance,
            onTap: () => _setTool(_PhotoTool.enhance),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.smart_toy_outlined,
            label: 'AI',
            active: _tool == _PhotoTool.aiAssist,
            onTap: () => _setTool(_PhotoTool.aiAssist),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.open_in_full,
            label: 'Expand',
            active: false,
            onTap: () => unawaited(() async {
              final baked =
                  await ref.read(photoEditorProvider.notifier).expandCanvas();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    baked
                        ? 'Outpaint expand baked'
                        : 'Expand applied as soft padding (bake failed)',
                  ),
                ),
              );
            }()),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.crop,
            label: 'Crop',
            active: _tool == _PhotoTool.crop,
            onTap: () => _setTool(_PhotoTool.crop),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.rotate_90_degrees_cw,
            label: 'Rotate',
            active: _tool == _PhotoTool.rotate,
            onTap: () => _setTool(_PhotoTool.rotate),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.aspect_ratio,
            label: 'Canvas',
            active: _tool == _PhotoTool.canvas,
            onTap: () => _setTool(_PhotoTool.canvas),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.wallpaper_outlined,
            label: 'Background',
            active: _tool == _PhotoTool.background,
            onTap: () => _setTool(_PhotoTool.background),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.filter_frames_outlined,
            label: 'Frame',
            active: _tool == _PhotoTool.frame,
            onTap: () => _setTool(_PhotoTool.frame),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.auto_awesome,
            label: 'Effect',
            active: _tool == _PhotoTool.effect,
            onTap: () => _setTool(_PhotoTool.effect),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.auto_fix_off,
            label: 'Remove',
            active: _tool == _PhotoTool.magicErase,
            onTap: () => _setTool(_PhotoTool.magicErase),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.portrait,
            label: 'Cutout',
            active: _tool == _PhotoTool.cutout,
            onTap: () => _setTool(_PhotoTool.cutout),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.face_retouching_natural,
            label: 'Portrait',
            active: _tool == _PhotoTool.faceBeauty,
            onTap: () => _setTool(_PhotoTool.faceBeauty),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.category_outlined,
            label: 'Object',
            active: _tool == _PhotoTool.object,
            onTap: () => _setTool(_PhotoTool.object),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.text_snippet_outlined,
            label: 'Scan Text',
            active: false,
            onTap: () => unawaited(_scanTextFromPhoto()),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.sell_outlined,
            label: 'Tags',
            active: false,
            onTap: () => unawaited(_suggestHashtags()),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.blur_on,
            label: 'Sharpness',
            active: false,
            onTap: () => unawaited(_checkSharpness()),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.accessibility_new,
            label: 'Pose',
            active: _tool == _PhotoTool.pose,
            onTap: () => _setTool(_PhotoTool.pose),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.auto_fix_normal,
            label: 'Creative',
            active: _tool == _PhotoTool.creative,
            onTap: () => _setTool(_PhotoTool.creative),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.brush_outlined,
            label: 'Doodle',
            active: _tool == _PhotoTool.doodle,
            onTap: () => _setTool(_PhotoTool.doodle),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.picture_in_picture_alt_outlined,
            label: 'PIP',
            active: false,
            onTap: () => unawaited(_addPipImage()),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.text_fields,
            label: 'Text',
            active: _tool == _PhotoTool.text,
            onTap: _addText,
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.emoji_emotions_outlined,
            label: 'Sticker',
            active: _tool == _PhotoTool.sticker,
            onTap: () => _setTool(_PhotoTool.sticker),
          ),
          SizedBox(width: gap),
          _ToolBarButton(
            icon: Icons.animation,
            label: 'Lottie',
            active: _tool == _PhotoTool.lottie,
            onTap: () => _setTool(_PhotoTool.lottie),
          ),
        ],
      ),
    );
  }
}

Color _parseHexColor(String hex) {
  var value = hex.replaceAll('#', '');
  if (value.length == 6) value = 'FF$value';
  return Color(int.parse(value, radix: 16));
}

/// Paints the full base photo (crop/rotate/canvas/effect/frame/doodle) using
/// the exact same routine the exporter uses, so preview matches export.
class _EraseMaskPainter extends CustomPainter {
  _EraseMaskPainter({required this.strokes});

  final List<DoodleStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = Color(stroke.colorArgb)
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      final first = stroke.points.first;
      path.moveTo(first.x * size.width, first.y * size.height);
      for (var i = 1; i < stroke.points.length; i++) {
        final p = stroke.points[i];
        path.lineTo(p.x * size.width, p.y * size.height);
      }
      if (stroke.points.length == 1) {
        canvas.drawCircle(
          Offset(first.x * size.width, first.y * size.height),
          stroke.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EraseMaskPainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}

class _PhotoPreviewPainter extends CustomPainter {
  const _PhotoPreviewPainter({
    required this.image,
    required this.project,
    required this.layout,
    required this.filterPaint,
    this.customBackground,
  });

  final ui.Image image;
  final PhotoProject project;
  final PhotoLayout layout;
  final Paint filterPaint;
  final ui.Image? customBackground;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / layout.canvasWidth;
    canvas.save();
    canvas.scale(scale, scale);
    paintPhotoBase(
      canvas: canvas,
      image: image,
      project: project,
      layout: layout,
      filterPaint: filterPaint,
      customBackground: customBackground,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PhotoPreviewPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.customBackground != customBackground ||
      oldDelegate.project != project ||
      // Paint has no value equality (a new one is built every frame), so
      // compare the ColorFilter inside it, which does.
      oldDelegate.filterPaint.colorFilter != filterPaint.colorFilter;
}

/// Draws a small outline preview of a [FrameShapeId] for the shape picker.
class _ShapeIconPainter extends CustomPainter {
  const _ShapeIconPainter(this.shapeId);

  final FrameShapeId shapeId;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Rect.fromLTWH(0, 0, size.width, size.height);
    final path = buildFrameShapePath(shapeId, bounds);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _ShapeIconPainter oldDelegate) =>
      oldDelegate.shapeId != shapeId;
}

/// Renders a real preview of a [BackgroundPreset] for the picker thumbnail
/// — same routine the canvas itself uses, so what's shown is exactly what
/// tapping it produces.
class _BackgroundThumbPainter extends CustomPainter {
  const _BackgroundThumbPainter(this.preset, this.sourceImage);

  final BackgroundPreset preset;
  final ui.Image? sourceImage;

  @override
  void paint(Canvas canvas, Size size) {
    paintBackgroundPreset(
      canvas: canvas,
      rect: Offset.zero & size,
      preset: preset,
      image: sourceImage,
    );
  }

  @override
  bool shouldRepaint(covariant _BackgroundThumbPainter oldDelegate) =>
      oldDelegate.preset != preset || oldDelegate.sourceImage != sourceImage;
}

/// Renders a real preview of one Effect option for the picker thumbnail —
/// same [paintPhotoBase] routine the canvas itself uses, square-cropped, so
/// what's shown is exactly what tapping it produces (not a generic icon).
class _EffectThumbPainter extends CustomPainter {
  const _EffectThumbPainter(this.image, this.previewProject);

  final ui.Image image;
  final PhotoProject previewProject;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = computePhotoLayout(
      previewProject,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final scale = size.width / layout.canvasWidth;
    canvas.save();
    canvas.scale(scale, scale);
    paintPhotoBase(
      canvas: canvas,
      image: image,
      project: previewProject,
      layout: layout,
      filterPaint: Paint()
        ..colorFilter = ColorFilter.matrix(
          previewProject.filter
              .toPreviewLook(
                filterPresetName: FilterCatalog.presetNameForId(
                  previewProject.filter.filterId,
                ),
              )
              .colorMatrix(),
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EffectThumbPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.previewProject.effectId != previewProject.effectId ||
      oldDelegate.previewProject.effectIntensity !=
          previewProject.effectIntensity ||
      oldDelegate.previewProject.filter != previewProject.filter;
}

class _EffectThumb extends StatelessWidget {
  const _EffectThumb({
    required this.label,
    required this.selected,
    required this.onTap,
    this.image,
    this.previewProject,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ui.Image? image;
  final PhotoProject? previewProject;

  @override
  Widget build(BuildContext context) {
    final img = image;
    final preview = previewProject;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? Colors.white : Colors.white24,
                  width: selected ? 2 : 1,
                ),
              ),
              child: img != null && preview != null
                  ? CustomPaint(painter: _EffectThumbPainter(img, preview))
                  : Icon(
                      selected
                          ? Icons.auto_awesome
                          : Icons.auto_awesome_outlined,
                      color: selected ? Colors.white : Colors.white38,
                    ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _CutoutOptionChip extends StatelessWidget {
  const _CutoutOptionChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: busy ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.white12,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? Colors.black : Colors.white70,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.black : Colors.white70,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolBarButton extends StatelessWidget {
  const _ToolBarButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.white : Colors.white70;
    final tileW = AdaptiveLayout.toolTileWidth(context);
    final iconSize = AdaptiveLayout.s(context, 24);
    final fontSize = AdaptiveLayout.s(context, 11);
    final gap = AdaptiveLayout.s(context, 4);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AdaptiveLayout.s(context, 12)),
      child: SizedBox(
        width: tileW,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: iconSize),
            SizedBox(height: gap),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: fontSize,
                height: 1.1,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

enum _CropHandle { topLeft, topRight, bottomLeft, bottomRight, move }

/// InShot-style drag crop box — 4 corner handles to resize, drag inside to
/// move. Shown over the FULL (uncropped) photo while Free crop is open; the
/// box itself (fractions 0..1) becomes the actual crop on confirm.
class _CropBoxOverlay extends StatefulWidget {
  const _CropBoxOverlay({required this.box, required this.onChanged});

  final PhotoCropBox box;
  final ValueChanged<PhotoCropBox> onChanged;

  @override
  State<_CropBoxOverlay> createState() => _CropBoxOverlayState();
}

class _CropBoxOverlayState extends State<_CropBoxOverlay> {
  static const _minSize = 0.12;
  static const _grabRadius = 36.0;

  PhotoCropBox? _dragBox;
  _CropHandle? _activeHandle;

  PhotoCropBox get _box => _dragBox ?? widget.box;

  void _handleStart() => _dragBox = widget.box;

  void _handleUpdate(_CropHandle handle, Offset deltaFraction) {
    final base = _dragBox ?? widget.box;
    final PhotoCropBox next;
    switch (handle) {
      case _CropHandle.topLeft:
        next = base.copyWith(
          left: (base.left + deltaFraction.dx).clamp(
            0.0,
            base.right - _minSize,
          ),
          top: (base.top + deltaFraction.dy).clamp(0.0, base.bottom - _minSize),
        );
      case _CropHandle.topRight:
        next = base.copyWith(
          right: (base.right + deltaFraction.dx).clamp(
            base.left + _minSize,
            1.0,
          ),
          top: (base.top + deltaFraction.dy).clamp(0.0, base.bottom - _minSize),
        );
      case _CropHandle.bottomLeft:
        next = base.copyWith(
          left: (base.left + deltaFraction.dx).clamp(
            0.0,
            base.right - _minSize,
          ),
          bottom: (base.bottom + deltaFraction.dy).clamp(
            base.top + _minSize,
            1.0,
          ),
        );
      case _CropHandle.bottomRight:
        next = base.copyWith(
          right: (base.right + deltaFraction.dx).clamp(
            base.left + _minSize,
            1.0,
          ),
          bottom: (base.bottom + deltaFraction.dy).clamp(
            base.top + _minSize,
            1.0,
          ),
        );
      case _CropHandle.move:
        final w = base.width;
        final h = base.height;
        final left = (base.left + deltaFraction.dx).clamp(0.0, 1.0 - w);
        final top = (base.top + deltaFraction.dy).clamp(0.0, 1.0 - h);
        next = base.copyWith(
          left: left,
          top: top,
          right: left + w,
          bottom: top + h,
        );
    }
    setState(() => _dragBox = next);
    widget.onChanged(next);
  }

  void _handleEnd() {
    _dragBox = null;
    _activeHandle = null;
  }

  /// Which handle (if any) a touch at [local] should grab — corners first
  /// (generous grab radius, since the visual dot is small), then inside the
  /// box for a move, else nothing. A single detector over the whole area
  /// avoids relying on small per-handle widgets winning the hit-test race
  /// right at the box's edge.
  _CropHandle? _handleAt(Offset local, Rect rect) {
    final corners = <_CropHandle, Offset>{
      _CropHandle.topLeft: rect.topLeft,
      _CropHandle.topRight: rect.topRight,
      _CropHandle.bottomLeft: rect.bottomLeft,
      _CropHandle.bottomRight: rect.bottomRight,
    };
    _CropHandle? nearest;
    var nearestDist = double.infinity;
    for (final entry in corners.entries) {
      final dist = (entry.value - local).distance;
      if (dist < _grabRadius && dist < nearestDist) {
        nearest = entry.key;
        nearestDist = dist;
      }
    }
    if (nearest != null) return nearest;
    final insideBox = rect.inflate(_grabRadius * 0.4).contains(local);
    if (insideBox) return _CropHandle.move;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final box = _box;
        final rect = Rect.fromLTRB(
          box.left * w,
          box.top * h,
          box.right * w,
          box.bottom * h,
        );

        Widget dot(Offset at) {
          return Positioned(
            left: at.dx - 9,
            top: at.dy - 9,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black38),
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (details) {
            _handleStart();
            _activeHandle = _handleAt(details.localPosition, rect);
          },
          onPanUpdate: (details) {
            final handle = _activeHandle;
            if (handle == null) return;
            _handleUpdate(
              handle,
              Offset(details.delta.dx / w, details.delta.dy / h),
            );
          },
          onPanEnd: (_) => _handleEnd(),
          child: IgnorePointer(
            child: Stack(
              children: [
                CustomPaint(
                  size: Size(w, h),
                  painter: _CropDimPainter(rect: rect),
                ),
                Positioned.fromRect(
                  rect: rect,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const CustomPaint(painter: _CropGridPainter()),
                  ),
                ),
                dot(rect.topLeft),
                dot(rect.topRight),
                dot(rect.bottomLeft),
                dot(rect.bottomRight),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CropDimPainter extends CustomPainter {
  const _CropDimPainter({required this.rect});
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    // 4 plain bands around the box instead of Path.combine(difference) —
    // when the box exactly matches the full canvas (the default state),
    // subtracting two coincident rects via path boolean ops can misbehave
    // and dim the ENTIRE canvas instead of nothing. Bands degrade to zero
    // width/height trivially and correctly in that case.
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.55);
    final r = rect;
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, r.top), paint); // top
    canvas.drawRect(
      Rect.fromLTRB(0, r.bottom, size.width, size.height),
      paint,
    ); // bottom
    canvas.drawRect(Rect.fromLTRB(0, r.top, r.left, r.bottom), paint); // left
    canvas.drawRect(
      Rect.fromLTRB(r.right, r.top, size.width, r.bottom),
      paint,
    ); // right
  }

  @override
  bool shouldRepaint(covariant _CropDimPainter oldDelegate) =>
      oldDelegate.rect != rect;
}

class _CropGridPainter extends CustomPainter {
  const _CropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CropGridPainter oldDelegate) => false;
}

/// Clips the Enhance Compare overlay to the left half of the preview.
class _LeftHalfClipper extends CustomClipper<Rect> {
  const _LeftHalfClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width / 2, size.height);

  @override
  bool shouldReclip(covariant _LeftHalfClipper oldClipper) => false;
}

class _CompareDividerPainter extends CustomPainter {
  const _CompareDividerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    canvas.drawCircle(Offset(x, size.height / 2), 10, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(x, size.height / 2),
      8,
      Paint()..color = const Color(0xFF1C1C1E),
    );
  }

  @override
  bool shouldRepaint(covariant _CompareDividerPainter oldDelegate) => false;
}
