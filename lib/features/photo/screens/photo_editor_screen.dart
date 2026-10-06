// Photo editor — single-image canvas reusing the video editor's filter,
// text and sticker tools (ClipFilterState / TextLayer / StickerLayer are
// media-agnostic, so the same panels work here unchanged).

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';

import '../../editor/widgets/editor_emoji_browser.dart';
import '../../editor/widgets/editor_filter_panel.dart';
import '../../editor/widgets/editor_text_input_dialog.dart';
import '../../editor/widgets/editor_text_style_panel.dart';
import '../../projects/data/emoji_catalog.dart';
import '../../projects/models/filter_catalog.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../collage/models/collage_project.dart' show CollageCellTransform;
import '../models/background_fill.dart';
import '../models/doodle_stroke.dart';
import '../models/effect_catalog.dart';
import '../models/frame_shape.dart';
import '../models/photo_project.dart';
import '../providers/photo_editor_provider.dart';
import '../utils/photo_compositor.dart';
import '../utils/photo_exporter.dart';

enum _SaveChoice { gallery, draft }

enum _PhotoTool {
  none,
  filter,
  text,
  sticker,
  crop,
  canvas,
  frame,
  doodle,
  pip,
  effect,
}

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

class _PhotoEditorScreenState extends ConsumerState<PhotoEditorScreen> {
  _PhotoTool _tool = _PhotoTool.none;
  String? _selectedTextId;
  String? _selectedStickerId;
  bool _exporting = false;
  bool _textComposerOpen = false;
  int _doodleColor = _kDoodleColors.first;
  double _doodleWidth = 6;
  int _effectCategoryIndex = 0;
  int _backgroundCategoryIndex = 0;
  CollageCellTransform? _shapeGestureBase;
  Offset _shapePanAccum = Offset.zero;
  CollageCellTransform? _cropGestureBase;
  Offset _cropPanAccum = Offset.zero;

  ui.Image? _sourceImage;
  String? _sourceImagePath;

  /// Fraction of available body height the tool panel occupies; the drag
  /// handle lets the user pull it up to reveal more sliders/options.
  double _panelHeightFraction = 0.30;

  Future<void> _ensureSourceImageLoaded(String path) async {
    if (_sourceImagePath == path && _sourceImage != null) return;
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _sourceImage = frame.image;
      _sourceImagePath = path;
    });
  }

  Future<void> _addPipImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(photoEditorProvider.notifier).addPipImage(picked.path);
    setState(() => _tool = _PhotoTool.none);
  }

  void _startDoodleStroke(double nx, double ny) {
    ref
        .read(photoEditorProvider.notifier)
        .addDoodleStroke(
          DoodleStroke(
            points: [DoodlePoint(nx, ny)],
            colorArgb: _doodleColor,
            strokeWidth: _doodleWidth,
          ),
        );
  }

  void _continueDoodleStroke(double nx, double ny) {
    ref
        .read(photoEditorProvider.notifier)
        .appendToLastDoodleStroke(DoodlePoint(nx, ny));
  }

  void _setTool(_PhotoTool tool) {
    setState(() {
      final opening = _tool != tool;
      _tool = opening ? tool : _PhotoTool.none;
      _selectedTextId = null;
      _selectedStickerId = null;
      // Crop's menu is much shorter than Filter/Effect/etc. — default it
      // small so it doesn't eat preview space; still draggable to expand.
      if (opening && tool == _PhotoTool.crop) {
        _panelHeightFraction = 0.16;
      }
    });
  }

  // Matches the video editor's own addText flow exactly (editor_screen.dart
  // _onTextAction/EditorTextAction.addText): show the composer first, and
  // only add the real layer once text is actually confirmed non-empty —
  // nothing is ever added to the project while the user is still typing.
  // The photo editor used to pre-create an empty draft so it could preview
  // live on the canvas while typing, but that draft could be orphaned (e.g.
  // a double-tap before its cleanup ran) and sit forever as an invisible,
  // stuck-selected layer. This approach has no such state to leak.
  Future<void> _addText() async {
    if (_textComposerOpen) return;
    setState(() => _textComposerOpen = true);

    final result = await showEditorTextInputDialog(
      context: context,
      title: 'Add Text',
    );
    if (mounted) setState(() => _textComposerOpen = false);
    if (!mounted) return;

    if (result?.confirmed != true || result!.text.trim().isEmpty) return;

    // fontSize: 24 (the model default) reads as tiny against a full photo
    // canvas — start noticeably larger, like real apps' text tool does.
    final layer = TextLayer(
      id: TextLayer.newId(),
      text: result.text.trim(),
      timelineStartMs: 0,
      fontSize: 42,
    );
    ref.read(photoEditorProvider.notifier).addText(layer);
    setState(() {
      _selectedTextId = layer.id;
      _tool = _PhotoTool.none;
    });
  }

  /// Re-opens the composer pre-filled with [layer]'s current text, so the
  /// actual typed words can be changed — the Style panel only touches
  /// color/font/etc., never the content itself. The explicit "Edit" handle
  /// (top-right on a selected text layer) is what triggers this.
  Future<void> _editText(TextLayer layer) async {
    if (_textComposerOpen) return;
    setState(() => _textComposerOpen = true);

    final result = await showEditorTextInputDialog(
      context: context,
      title: 'Edit Text',
      initialText: layer.text,
    );
    if (mounted) setState(() => _textComposerOpen = false);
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
    setState(() {
      _selectedStickerId = layer.id;
      _tool = _PhotoTool.none;
    });
  }

  Future<void> _onSavePressed() async {
    if (_exporting) return;
    final choice = await showModalBottomSheet<_SaveChoice>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_rounded, color: Colors.white),
              title: const Text(
                'Save to Gallery',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Flattens everything into a final photo',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () => Navigator.of(context).pop(_SaveChoice.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded, color: Colors.white),
              title: const Text(
                'Save as Draft',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Keep editing later — crop, text and stickers stay editable',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () => Navigator.of(context).pop(_SaveChoice.draft),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _SaveChoice.gallery) {
      await _exportToGallery();
    } else {
      await _saveDraft();
    }
  }

  Future<void> _exportToGallery() async {
    final project = ref.read(photoEditorProvider);
    if (project == null) return;
    setState(() => _exporting = true);
    try {
      final path = await exportPhotoProject(project);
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
        await ref.read(photoDraftRepositoryProvider).deleteDraft(draftId);
      }
      if (!mounted) return;
      ref.read(activePhotoDraftIdProvider.notifier).state = null;
      ref.read(photoEditorProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved to gallery')));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save photo')));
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

    unawaited(_ensureSourceImageLoaded(project.imagePath));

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
              // Crop's content (ratio row + flip/rotate) is much shorter than
              // Filter/Effect/etc. — give it a smaller floor so it doesn't eat
              // preview space; still draggable up via the handle if wanted.
              final panelFloor = _tool == _PhotoTool.crop
                  ? _kCropPanelMinHeight
                  : _kMinPanelHeight;
              final panelCeiling = math.max(panelFloor, maxPanelHeight);
              final panelHeight = (_panelHeightFraction * constraints.maxHeight)
                  .clamp(panelFloor, panelCeiling)
                  .toDouble();
              final showTextPanel = _selectedTextId != null;
              final showPanel = showTextPanel || _tool != _PhotoTool.none;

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
    if (image == null || _sourceImagePath != project.imagePath) {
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
            child: Stack(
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
                        _tool == _PhotoTool.crop && project.cropRatio != null;
                    final scaleAdjustActive =
                        shapeAdjustActive || cropAdjustActive;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: _tool == _PhotoTool.doodle
                          ? (details) => _startDoodleStroke(
                              details.localPosition.dx / constraints.maxWidth,
                              details.localPosition.dy / constraints.maxHeight,
                            )
                          : null,
                      onPanUpdate: _tool == _PhotoTool.doodle
                          ? (details) => _continueDoodleStroke(
                              details.localPosition.dx / constraints.maxWidth,
                              details.localPosition.dy / constraints.maxHeight,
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
                                _cropGestureBase = project.cropImageTransform;
                                _cropPanAccum = Offset.zero;
                              } else {
                                _shapeGestureBase = project.frameImageTransform;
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
                        size: Size(constraints.maxWidth, constraints.maxHeight),
                        painter: _PhotoPreviewPainter(
                          image: image,
                          project: project,
                          layout: layout,
                          filterPaint: filterPaint,
                        ),
                      ),
                    );
                  },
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
                for (final layer in project.stickerLayers)
                  if (layer.sourcePath != null && !layer.isEmoji)
                    _DraggableOverlay(
                      // Guarantees this exact drag gesture's State (and its
                      // mid-gesture base/accumulator) survives the rebuilds
                      // that each onMoved tick triggers, instead of relying
                      // on implicit position-in-list matching.
                      key: ValueKey('pip-${layer.id}'),
                      x: layer.x,
                      y: layer.y,
                      selected: layer.id == _selectedStickerId,
                      scale: layer.scale,
                      rotationDeg: layer.rotation,
                      onTap: () =>
                          setState(() => _selectedStickerId = layer.id),
                      onMoved: (x, y) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(x: x, y: y)),
                      onScaleChanged: (s) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(scale: s)),
                      onRotationChanged: (r) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(rotation: r)),
                      onDelete: () {
                        ref
                            .read(photoEditorProvider.notifier)
                            .removeSticker(layer.id);
                        setState(() => _selectedStickerId = null);
                      },
                      // Capped — otherwise pinch/resize-handle could blow a
                      // PIP photo up to dwarf the whole canvas.
                      maxScale: 2.5,
                      // Bounded on BOTH axes — a width-only constraint let a
                      // tall/portrait PIP photo render at full proportional
                      // height, which could end up covering most of the
                      // canvas (and threw off the drag hitbox to match).
                      child: SizedBox(
                        width: 100,
                        height: 100,
                        child: Image.file(
                          File(layer.sourcePath!),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                for (final layer in project.textLayers)
                  _DraggableOverlay(
                    key: ValueKey('text-${layer.id}'),
                    x: layer.x,
                    y: layer.y,
                    selected: !_textComposerOpen && layer.id == _selectedTextId,
                    scale: layer.scale,
                    rotationDeg: layer.rotation,
                    onTap: () => setState(() => _selectedTextId = layer.id),
                    onMoved: (x, y) => ref
                        .read(photoEditorProvider.notifier)
                        .updateText(layer.copyWith(x: x, y: y)),
                    onScaleChanged: (s) => ref
                        .read(photoEditorProvider.notifier)
                        .updateText(layer.copyWith(scale: s)),
                    onRotationChanged: (r) => ref
                        .read(photoEditorProvider.notifier)
                        .updateText(layer.copyWith(rotation: r)),
                    onDelete: () {
                      ref
                          .read(photoEditorProvider.notifier)
                          .removeText(layer.id);
                      setState(() => _selectedTextId = null);
                    },
                    onEdit: () => unawaited(_editText(layer)),
                    child: Text(
                      layer.text,
                      style: TextStyle(
                        color: _parseHexColor(layer.color),
                        fontSize: layer.fontSize.toDouble(),
                        fontWeight: layer.bold
                            ? FontWeight.bold
                            : FontWeight.normal,
                        fontStyle: layer.italic
                            ? FontStyle.italic
                            : FontStyle.normal,
                      ),
                    ),
                  ),
                for (final layer in project.stickerLayers)
                  if (layer.isEmoji)
                    _DraggableOverlay(
                      key: ValueKey('emoji-${layer.id}'),
                      x: layer.x,
                      y: layer.y,
                      selected: layer.id == _selectedStickerId,
                      scale: layer.scale,
                      rotationDeg: layer.rotation,
                      onTap: () =>
                          setState(() => _selectedStickerId = layer.id),
                      onMoved: (x, y) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(x: x, y: y)),
                      onScaleChanged: (s) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(scale: s)),
                      onRotationChanged: (r) => ref
                          .read(photoEditorProvider.notifier)
                          .updateSticker(layer.copyWith(rotation: r)),
                      onDelete: () {
                        ref
                            .read(photoEditorProvider.notifier)
                            .removeSticker(layer.id);
                        setState(() => _selectedStickerId = null);
                      },
                      child: Text(
                        layer.glyph ?? '',
                        style: const TextStyle(fontSize: 48),
                      ),
                    ),
              ],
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
      case _PhotoTool.frame:
        return SizedBox(height: panelHeight, child: _buildFramePanel(project));
      case _PhotoTool.doodle:
        return SizedBox(height: panelHeight, child: _buildDoodlePanel(project));
      case _PhotoTool.effect:
        return SizedBox(height: panelHeight, child: _buildEffectPanel(project));
      case _PhotoTool.text:
      case _PhotoTool.pip:
      case _PhotoTool.none:
        return const SizedBox.shrink();
    }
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
          const SizedBox(height: 4),
          Text(
            'Background',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 6),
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
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          _hScrollHint(
            height: _backgroundCategoryIndex == 0 ? 32 : 64,
            child: _backgroundCategoryIndex == 0
                ? ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kBackgroundColorSwatches.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final argb = kBackgroundColorSwatches[index];
                      final selected =
                          project.backgroundFillId == null &&
                          argb == project.canvasBackgroundColor;
                      return GestureDetector(
                        onTap: () => ref
                            .read(photoEditorProvider.notifier)
                            .setCanvasBackgroundColor(argb),
                        child: Container(
                          width: 28,
                          height: 28,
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
                    itemCount:
                        kBackgroundCategories[_backgroundCategoryIndex - 1]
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
                              width: 44,
                              height: 44,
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

  Widget _buildDoodlePanel(PhotoProject project) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPanelHeader('Doodle'),
          SizedBox(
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
                        color: selected ? Colors.blueAccent : Colors.white24,
                        width: selected ? 2 : 1,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            children: [
              const Icon(Icons.brush, color: Colors.white54, size: 16),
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
    return Column(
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
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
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
    );
  }

  Widget _buildToolBar() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _ToolBarButton(
              icon: Icons.tune,
              label: 'Filter',
              active: _tool == _PhotoTool.filter,
              onTap: () => _setTool(_PhotoTool.filter),
            ),
            _ToolBarButton(
              icon: Icons.crop,
              label: 'Crop',
              active: _tool == _PhotoTool.crop,
              onTap: () => _setTool(_PhotoTool.crop),
            ),
            _ToolBarButton(
              icon: Icons.aspect_ratio,
              label: 'Canvas',
              active: _tool == _PhotoTool.canvas,
              onTap: () => _setTool(_PhotoTool.canvas),
            ),
            _ToolBarButton(
              icon: Icons.filter_frames_outlined,
              label: 'Frame',
              active: _tool == _PhotoTool.frame,
              onTap: () => _setTool(_PhotoTool.frame),
            ),
            _ToolBarButton(
              icon: Icons.auto_awesome,
              label: 'Effect',
              active: _tool == _PhotoTool.effect,
              onTap: () => _setTool(_PhotoTool.effect),
            ),
            _ToolBarButton(
              icon: Icons.brush_outlined,
              label: 'Doodle',
              active: _tool == _PhotoTool.doodle,
              onTap: () => _setTool(_PhotoTool.doodle),
            ),
            _ToolBarButton(
              icon: Icons.picture_in_picture_alt_outlined,
              label: 'PIP',
              active: false,
              onTap: () => unawaited(_addPipImage()),
            ),
            _ToolBarButton(
              icon: Icons.text_fields,
              label: 'Text',
              active: _tool == _PhotoTool.text,
              onTap: _addText,
            ),
            _ToolBarButton(
              icon: Icons.emoji_emotions_outlined,
              label: 'Sticker',
              active: _tool == _PhotoTool.sticker,
              onTap: () => _setTool(_PhotoTool.sticker),
            ),
          ],
        ),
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
class _PhotoPreviewPainter extends CustomPainter {
  const _PhotoPreviewPainter({
    required this.image,
    required this.project,
    required this.layout,
    required this.filterPaint,
  });

  final ui.Image image;
  final PhotoProject project;
  final PhotoLayout layout;
  final Paint filterPaint;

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
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PhotoPreviewPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.project != project ||
      oldDelegate.filterPaint != filterPaint;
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
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// A draggable overlay positioned via normalized (-1..1) [x]/[y], matching
/// [TextLayer]/[StickerLayer] position convention used by export.
/// A draggable overlay (text/sticker/PIP) positioned via normalized -1..1
/// [x]/[y] — supports single-finger drag AND two-finger pinch-to-resize /
/// twist-to-rotate (via [onScaleChanged]/[onRotationChanged]), matching
/// how real photo-editor apps let you move AND resize the same gesture.
class _DraggableOverlay extends StatefulWidget {
  const _DraggableOverlay({
    super.key,
    required this.x,
    required this.y,
    required this.child,
    required this.onMoved,
    required this.onTap,
    required this.selected,
    this.scale = 1.0,
    this.rotationDeg = 0,
    this.onScaleChanged,
    this.onRotationChanged,
    this.onDelete,
    this.onEdit,
    this.maxScale = 5.0,
  });

  final double x;
  final double y;
  final Widget child;
  final void Function(double x, double y) onMoved;
  final VoidCallback onTap;
  final bool selected;
  final double scale;
  final int rotationDeg;
  final ValueChanged<double>? onScaleChanged;
  final ValueChanged<int>? onRotationChanged;

  /// Shows a delete "×" button on the selected element when provided —
  /// explicit per-element delete, not just the app bar's trash icon.
  final VoidCallback? onDelete;

  /// Shows an "Edit" button (top-right, opposite delete) when provided —
  /// InShot-style third handle, e.g. re-opening the text composer to
  /// change the actual typed content (distinct from the Style panel,
  /// which only touches color/font/etc., not the words themselves).
  final VoidCallback? onEdit;
  final double maxScale;

  @override
  State<_DraggableOverlay> createState() => _DraggableOverlayState();
}

class _DraggableOverlayState extends State<_DraggableOverlay> {
  double _baseScale = 1.0;
  int _baseRotationDeg = 0;
  Offset _baseOffsetPx = Offset.zero;
  Offset _dragAccumPx = Offset.zero;
  double _resizeBaseScale = 1.0;
  Offset _resizeAccumPx = Offset.zero;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final left = (widget.x + 1) / 2 * constraints.maxWidth;
        final top = (widget.y + 1) / 2 * constraints.maxHeight;
        // NOT Positioned — Positioned requires a Stack as its DIRECT
        // ancestor (through non-RenderObjectWidgets only), but this sits
        // inside a LayoutBuilder, which has its own RenderObject in between
        // and only accepts plain box parent data. Flutter throws (and
        // silently fails to reposition) on every rebuild this causes —
        // which is every drag tick. Align+Transform.translate has no such
        // restriction and works inside any parent.
        return Align(
          alignment: Alignment.topLeft,
          child: Transform.translate(
            offset: Offset(left - 32, top - 24),
            // Stack (not the move GestureDetector alone) so the delete/
            // resize handles below are real, always-visible, explicit
            // controls on the selected element — matching how InShot/
            // CapCut-style editors expose resize/delete, instead of only
            // an undiscoverable pinch gesture.
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  // Without this, hit testing defers to the child's painted
                  // bounds — short text / small stickers end up with a hit box
                  // too tiny to reliably grab with a finger.
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  onScaleStart: (_) {
                    _baseScale = widget.scale;
                    _baseRotationDeg = widget.rotationDeg;
                    // Fixed for the whole gesture — NOT recomputed from `left`/
                    // `top` on every tick. Each onMoved call triggers a provider
                    // rebuild, and if pointer-move events arrive faster than that
                    // rebuild lands (very common), re-deriving the base from the
                    // latest build drops whatever movement happened in between —
                    // it feels like dragging randomly stalls/ignores input.
                    _baseOffsetPx = Offset(left, top);
                    _dragAccumPx = Offset.zero;
                  },
                  onScaleUpdate: (details) {
                    _dragAccumPx += details.focalPointDelta;
                    final newLeft = (_baseOffsetPx.dx + _dragAccumPx.dx).clamp(
                      0.0,
                      constraints.maxWidth,
                    );
                    final newTop = (_baseOffsetPx.dy + _dragAccumPx.dy).clamp(
                      0.0,
                      constraints.maxHeight,
                    );
                    widget.onMoved(
                      (newLeft / constraints.maxWidth) * 2 - 1,
                      (newTop / constraints.maxHeight) * 2 - 1,
                    );
                    widget.onScaleChanged?.call(
                      (_baseScale * details.scale).clamp(0.3, widget.maxScale),
                    );
                    if (widget.onRotationChanged != null) {
                      final deg =
                          (_baseRotationDeg + details.rotation * 180 / math.pi)
                              .round();
                      widget.onRotationChanged!(deg);
                    }
                  },
                  child: Container(
                    // Hugs the actual content — no forced minimum size.
                    // There's now a dedicated delete/resize handle for
                    // exactly this reason: the selection box doesn't need
                    // to be artificially inflated just to stay grabbable,
                    // matching InShot's tight box around short text.
                    // NO `alignment` here — Container+alignment with no
                    // explicit size EXPANDS TO FILL available space (so it
                    // can center its child within that larger area) instead
                    // of shrink-wrapping to the child. That's exactly what
                    // blew the box back up to canvas-filling size the
                    // moment the minWidth/minHeight constraints were
                    // removed — a well-known Container gotcha.
                    padding: const EdgeInsets.all(4),
                    decoration: widget.selected
                        ? BoxDecoration(
                            border: Border.all(color: Colors.white, width: 1),
                          )
                        : null,
                    child: Transform.scale(
                      scale: widget.scale,
                      child: widget.child,
                    ),
                  ),
                ),
                if (widget.selected && widget.onDelete != null)
                  Positioned(
                    // Inside the bounds, not overflowing outside them —
                    // negative offsets depend on every single ancestor
                    // correctly propagating Clip.none (LayoutBuilder/
                    // Align/Transform.translate/the outer ClipRect all sit
                    // in that chain), which isn't safely verifiable here.
                    // A small badge tucked just inside the corner can never
                    // be clipped by anything, full stop.
                    // Top-LEFT — matches InShot's own layout exactly.
                    left: 2,
                    top: 2,
                    child: GestureDetector(
                      onTap: widget.onDelete,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: const [
                            BoxShadow(color: Colors.black45, blurRadius: 3),
                          ],
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                if (widget.selected && widget.onEdit != null)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: GestureDetector(
                      onTap: widget.onEdit,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: Color(0xFF6366F1),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black45, blurRadius: 3),
                          ],
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                if (widget.selected)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: GestureDetector(
                      // Explicit drag-to-resize handle, independent of the
                      // pinch gesture on the element itself — a single
                      // finger on this corner always resizes, discoverable
                      // the way a real app's resize handle is.
                      onPanStart: (_) {
                        _resizeBaseScale = widget.scale;
                        _resizeAccumPx = Offset.zero;
                      },
                      onPanUpdate: (details) {
                        _resizeAccumPx += details.delta;
                        final delta =
                            (_resizeAccumPx.dx + _resizeAccumPx.dy) / 2;
                        final next = (_resizeBaseScale + delta / 100).clamp(
                          0.3,
                          widget.maxScale,
                        );
                        widget.onScaleChanged?.call(next);
                      },
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black45, blurRadius: 3),
                          ],
                        ),
                        child: const Icon(
                          Icons.open_in_full_rounded,
                          size: 14,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
