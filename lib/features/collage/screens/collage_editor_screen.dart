// Collage editor — pick a grid layout + canvas ratio, tap an empty cell to
// add a photo, pinch/drag a filled cell to zoom/pan, select a filled cell
// to rotate/flip/swap/replace it, adjust spacing/corners/background, then
// save the composited result to the gallery.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../../core/api/api_result.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../editor/widgets/editor_emoji_browser.dart';
import '../../editor/widgets/editor_filter_panel.dart';
import '../../editor/widgets/editor_text_input_dialog.dart';
import '../../editor/widgets/editor_text_style_panel.dart';
import '../../editor/widgets/sticker_blend_layer.dart';
import '../../editor/widgets/transformable_sticker_layer.dart';
import '../../editor/widgets/transformable_text_layer.dart';
import '../../media_gallery/constants/media_gallery_constants.dart';
import '../../media_gallery/widgets/album_gallery_panel.dart';
import '../../photo/models/doodle_stroke.dart';
import '../../photo/models/photo_export_options.dart';
import '../../projects/data/emoji_catalog.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/filter_catalog.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../models/collage_layout.dart';
import '../models/collage_mode.dart';
import '../models/blend_modes.dart';
import '../models/collage_project.dart';
import '../models/collage_theme_catalog.dart';
import '../models/freestyle_project.dart';
import '../models/stitch_project.dart';
import '../providers/ai_blend_provider.dart';
import '../providers/collage_provider.dart';
import '../providers/freestyle_provider.dart';
import '../providers/stitch_provider.dart';
import '../utils/alignment_snap.dart';
import '../utils/collage_exporter.dart';
import '../utils/collage_reel_exporter.dart';
import '../utils/freestyle_exporter.dart';
import '../utils/stitch_exporter.dart';

/// Touch target size for the freestyle item's corner handles — bigger
/// than their 28px visible circle so they're easy to land on first touch
/// instead of needing several careful taps (see _FreestyleItemTileState).
const _kHandleHitSize = 48.0;

const _kFreestyleBorderColors = <int?>[
  null,
  0xFFFFFFFF,
  0xFF000000,
  0xFFEF4444,
  0xFF38BDF8,
  0xFFFBBF24,
];

/// Crop ratio presets (label, width/height — null is "Free", keeps the
/// item's current box shape) — same row InShot's own crop screen shows.
const _kFreestyleCropRatios = <(String, double?)>[
  ('Free', null),
  ('1:1', 1.0),
  ('4:5', 4 / 5),
  ('9:16', 9 / 16),
  ('3:4', 3 / 4),
  ('16:9', 16 / 9),
  ('2:3', 2 / 3),
  ('3:2', 3 / 2),
];

const _kBackgroundSwatches = <int>[
  0xFFFFFFFF,
  0xFF000000,
  0xFF1C1C1E,
  0xFFF5F0E8,
  0xFFEF4444,
  0xFF38BDF8,
  0xFF34D399,
  0xFFFBBF24,
];

enum _CollageTool {
  none,
  gallery,
  layout,
  theme,
  adjust,
  ratio,
  filter,
  text,
  sticker,
  doodle,
}

const _kCollageDoodleColors = <int>[
  0xFFFFFFFF,
  0xFF000000,
  0xFFEF4444,
  0xFF38BDF8,
  0xFF34D399,
  0xFFFBBF24,
];

enum _FreestyleTool {
  none,
  background,
  ratio,
  theme,
  border,
  filter,
  sticker,
  text,
  doodle,
}

enum _StitchTool { none, adjust, blend, itemFilter }

/// Floor height for the Adjust tool panel (3 sliders need real room; same
/// "raise the floor" fix used for the Filter→Curve panel's overflow).
const _kMinPanelHeight = 170.0;

/// Full-screen collage editor. [initialMode] is fixed for the life of this
/// screen — picked once from the entry sheet, not switchable in-editor.
class CollageEditorScreen extends ConsumerStatefulWidget {
  const CollageEditorScreen({super.key, required this.initialMode});

  final CollageMode initialMode;

  @override
  ConsumerState<CollageEditorScreen> createState() =>
      _CollageEditorScreenState();
}

enum _SaveChoice { gallery, draft, reel }

class _CollageEditorScreenState extends ConsumerState<CollageEditorScreen>
    with WidgetsBindingObserver {
  bool _exporting = false;
  PhotoExportFormat _exportFormat = PhotoExportFormat.jpg;
  PhotoSocialPreset _exportPreset = PhotoSocialPreset.original;
  int _exportJpgQuality = 92;
  _CollageTool _tool = _CollageTool.none;
  int? _selectedCell;
  int? _swapSourceCell;
  /// When true, cell toolbar is replaced by a per-cell [EditorFilterPanel].
  bool _editingCellFilter = false;

  /// Which cell a photo is currently being drag-swapped onto (for the
  /// highlight), and the canvas Stack's key so each tile can hit-test its
  /// drag position against every other cell's rect.
  int? _dragHoverTarget;
  final _collageCanvasKey = GlobalKey();
  late CollageMode _mode;
  int? _selectedFreestyleId;
  int? _freestyleCropModeId;
  int? _freestyleCutoutModeId;
  double _freestyleEraseWidth = 40.0;
  _FreestyleTool _freestyleTool = _FreestyleTool.none;
  final _freestyleCanvasKey = GlobalKey();
  bool _snapShowVertical = false;
  bool _snapShowHorizontal = false;

  /// Toggle for whether items can be dragged/pinched partially off the
  /// canvas. On (default) = items are confined — their center is clamped
  /// to stay within the visible white canvas/background while still being
  /// freely draggable inside it, matching how the canvas should behave
  /// out of the box. Off = the old "no boundation" behavior for anyone
  /// who explicitly wants to drag an item outside the canvas.
  bool _freestyleConfineToCanvas = true;
  int? _selectedStitchIndex;
  _StitchTool _stitchTool = _StitchTool.none;

  /// Crop sub-mode for the selected stitch item — while true, dragging the
  /// tile pans/zooms its crop (same reframe gesture the grid collage's own
  /// cell crop uses) instead of just selecting/replacing it.
  bool _stitchCropMode = false;

  // Whole-collage overlay (filter/text/sticker/doodle) — same state shape
  // as PhotoEditorScreen, reused as-is on top of the grid.
  String? _selectedOverlayTextId;
  String? _selectedOverlayStickerId;
  bool _textComposerOpen = false;

  /// Mirrors the composer's text on every keystroke so the canvas shows a
  /// live preview of what's being typed — same as PhotoEditorScreen's own
  /// [_liveTextPreview]. For an edit, carries the EXISTING layer's id (its
  /// on-canvas text swaps live); for a new add, the id doesn't match
  /// anything in the project's textLayers yet, so it renders as a separate,
  /// centered, non-interactive preview instead.
  TextLayer? _liveTextPreview;
  int _doodleColor = _kCollageDoodleColors.first;
  double _doodleWidth = 6;
  bool _doodleEraser = false;

  Timer? _autoSaveDebounce;
  bool _autoSaving = false;
  ProviderSubscription<CollageProject?>? _autoSaveSub;
  ProviderSubscription<FreestyleProject?>? _freestyleAutoSaveSub;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    // The entry sheet already calls the matching provider's start(); this
    // only guards direct navigation (e.g. deep link) without that step.
    switch (_mode) {
      case CollageMode.grid:
        if (ref.read(collageProvider) == null) {
          ref.read(collageProvider.notifier).start(kCollageLayouts.first);
        }
      case CollageMode.freestyle:
      case CollageMode.aiBlend:
        // AI Blend IS the freestyle canvas (same engine InShot itself
        // uses) — the only difference is the entry flow auto-scatters the
        // initially picked photos instead of starting blank, and drafts
        // are saved to their own list (see _exportFreestyle/
        // _saveFreestyleDraft's mode-aware draft-repo selection below).
        final wasFresh = ref.read(freestyleProvider) == null;
        if (wasFresh) {
          ref.read(freestyleProvider.notifier).start();
        }
        // Entry flow: tapping Freestyle/AI Blend should go straight to the
        // gallery picker, then land on the editor with those photos
        // already placed — only on a genuinely fresh session, not every
        // return navigation.
        if (wasFresh) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_addFreestyleImages());
          });
        }
      case CollageMode.stitch:
        if (ref.read(stitchProvider) == null) {
          ref.read(stitchProvider.notifier).start();
        }
    }
    if (_mode == CollageMode.grid ||
        _mode == CollageMode.freestyle ||
        _mode == CollageMode.aiBlend) {
      WidgetsBinding.instance.addObserver(this);
      // Same silent resumable-draft pattern as PhotoEditorScreen — an
      // accidental app close never loses the collage in progress.
      switch (_mode) {
        case CollageMode.grid:
          _autoSaveSub = ref.listenManual<CollageProject?>(
            collageProvider,
            (previous, next) => _scheduleAutoSave(),
          );
        case CollageMode.freestyle:
        case CollageMode.aiBlend:
          _freestyleAutoSaveSub = ref.listenManual<FreestyleProject?>(
            freestyleProvider,
            (previous, next) => _scheduleAutoSave(),
          );
        case CollageMode.stitch:
          break;
      }
    }
  }

  @override
  void dispose() {
    if (_mode == CollageMode.grid ||
        _mode == CollageMode.freestyle ||
        _mode == CollageMode.aiBlend) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _autoSaveDebounce?.cancel();
    _autoSaveSub?.close();
    _freestyleAutoSaveSub?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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

  /// Best-effort, silent draft save — no snackbar, no navigation. Reuses/
  /// overwrites the same draft id across calls so editing doesn't spawn a
  /// new draft file every autosave tick.
  Future<void> _autoSaveNow({bool refreshThumbnail = false}) async {
    if (_autoSaving || !mounted) return;
    if (_mode == CollageMode.freestyle || _mode == CollageMode.aiBlend) {
      final project = ref.read(freestyleProvider);
      if (project == null || project.isEmpty) return;
      _autoSaving = true;
      try {
        // AI Blend drafts are kept in their own list (ai_blend_drafts),
        // even though the live session is the same FreestyleProject.
        final draftIdProvider = _mode == CollageMode.aiBlend
            ? activeAiBlendDraftIdProvider
            : activeFreestyleDraftIdProvider;
        final draftRepo = _mode == CollageMode.aiBlend
            ? ref.read(aiBlendDraftRepositoryProvider)
            : ref.read(freestyleDraftRepositoryProvider);
        final existingId = ref.read(draftIdProvider);
        final id = await draftRepo.saveDraft(
          project,
          existingId: existingId,
          refreshThumbnail: refreshThumbnail,
        );
        if (!mounted) return;
        ref.read(draftIdProvider.notifier).state = id;
      } catch (_) {
        // Best-effort — a failed autosave shouldn't interrupt editing.
      } finally {
        _autoSaving = false;
      }
      return;
    }
    final project = ref.read(collageProvider);
    if (project == null || !project.isComplete) return;
    _autoSaving = true;
    try {
      final existingId = ref.read(activeCollageDraftIdProvider);
      final id = await ref
          .read(collageDraftRepositoryProvider)
          .saveDraft(
            project,
            existingId: existingId,
            refreshThumbnail: refreshThumbnail,
          );
      if (!mounted) return;
      ref.read(activeCollageDraftIdProvider.notifier).state = id;
    } catch (_) {
      // Best-effort — a failed autosave shouldn't interrupt editing.
    } finally {
      _autoSaving = false;
    }
  }

  Future<void> _saveDraft() async {
    final project = ref.read(collageProvider);
    if (project == null) return;
    setState(() => _exporting = true);
    try {
      final existingId = ref.read(activeCollageDraftIdProvider);
      await ref
          .read(collageDraftRepositoryProvider)
          .saveDraft(project, existingId: existingId);
      if (!mounted) return;
      ref.read(activeCollageDraftIdProvider.notifier).state = null;
      ref.read(collageProvider.notifier).clear();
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

  Future<void> _showSaveSheet() async {
    final choice = await showModalBottomSheet<_SaveChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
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
                            label: Text(
                              switch (f) {
                                PhotoExportFormat.jpg => 'JPG',
                                PhotoExportFormat.webp => 'WebP',
                                PhotoExportFormat.png => 'PNG',
                              },
                            ),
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
                      onChanged: (v) => setSheet(() => quality = v.round()),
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
                  ListTile(
                    leading: const Icon(
                      Icons.image_outlined,
                      color: Colors.white,
                    ),
                    title: const Text(
                      'Save to Gallery',
                      style: TextStyle(color: Colors.white),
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
                      Icons.movie_creation_outlined,
                      color: Colors.white,
                    ),
                    title: const Text(
                      'Save as Reel',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      '9:16 MP4 with gentle zoom',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    onTap: () {
                      _exportFormat = format;
                      _exportPreset = preset;
                      _exportJpgQuality = quality;
                      Navigator.of(context).pop(_SaveChoice.reel);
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
      await _export();
    } else if (choice == _SaveChoice.reel) {
      await _exportReel();
    } else {
      await _saveDraft();
    }
  }

  Future<void> _exportReel() async {
    final project = ref.read(collageProvider);
    if (project == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportCollageAsReel(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putVideo(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reel saved to gallery')),
      );
    } catch (e, st) {
      debugPrint('Collage reel export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save Reel: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _confirmReset() async {
    final confirmed = await showCustomDialog(
      context: context,
      title: 'Reset collage?',
      message: 'This clears every photo and setting you\'ve added so far.',
      confirmLabel: 'Reset',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _selectedCell = null;
      _swapSourceCell = null;
      _selectedFreestyleId = null;
      _freestyleCropModeId = null;
      _freestyleCutoutModeId = null;
      _freestyleTool = _FreestyleTool.none;
      _selectedStitchIndex = null;
      _selectedOverlayTextId = null;
      _selectedOverlayStickerId = null;
      _tool = _CollageTool.none;
      _stitchTool = _StitchTool.none;
    });
    switch (_mode) {
      case CollageMode.grid:
        ref.read(collageProvider.notifier).start(kCollageLayouts.first);
      case CollageMode.freestyle:
      case CollageMode.aiBlend:
        ref.read(freestyleProvider.notifier).start();
      case CollageMode.stitch:
        ref.read(stitchProvider.notifier).start();
    }
  }

  /// AI Blend items are capped at 13, same entry-limit pattern as
  Future<void> _addStitchImages() async {
    final picked = await ImagePicker().pickMultiImage();
    if (!mounted || picked.isEmpty) return;
    ref
        .read(stitchProvider.notifier)
        .addImages(picked.map((p) => p.path).toList());
  }

  Future<void> _replaceStitchImage(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(stitchProvider.notifier).replaceAt(index, picked.path);
  }

  /// Drag-and-drop reorder tray — a thumbnail-strip modal, same "New /
  /// Resume" sheet shape as the entry sheets, so shuffling the stitch
  /// sequence doesn't require repeated Move up/down taps on the main
  /// toolbar.
  Future<void> _showStitchReorderSheet() async {
    final home = context.editorHomeTheme;
    final project = ref.read(stitchProvider);
    if (project == null || project.imagePaths.length < 2) return;
    var order = [for (var i = 0; i < project.imagePaths.length; i++) i];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: home.createCardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Drag to reorder',
                      style: TextStyle(
                        color: home.brandTextColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 96,
                      child: ReorderableListView(
                        scrollDirection: Axis.horizontal,
                        onReorderItem: (oldIndex, newIndex) {
                          // Provider reorders relative to its CURRENT order, so
                          // send the permutation from the previous display order.
                          final prev = List<int>.of(order);
                          setSheetState(() {
                            final moved = order.removeAt(oldIndex);
                            order.insert(
                              newIndex > oldIndex ? newIndex - 1 : newIndex,
                              moved,
                            );
                          });
                          ref.read(stitchProvider.notifier).reorder(
                                [for (final v in order) prev.indexOf(v)],
                              );
                        },
                        children: [
                          for (final i in order)
                            ClipRRect(
                              key: ValueKey('stitch-reorder-$i'),
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Image.file(
                                  File(project.imagePaths[i]),
                                  width: 80,
                                  height: 96,
                                  fit: BoxFit.cover,
                                  cacheWidth: 240,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _exportStitch() async {
    final project = ref.read(stitchProvider);
    if (project == null || project.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportStitchProject(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      if (!mounted) return;
      ref.read(stitchProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Collage saved to gallery')));
      Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('Stitch export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save collage: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Freestyle items are capped at 9 — matches the spec's "1 to 9 images"
  /// entry-point limit, applied both on first entry and every later Add.
  static const _kFreestyleMaxItems = 9;

  Future<void> _addFreestyleImages() async {
    final current = ref.read(freestyleProvider);
    final remaining = _kFreestyleMaxItems - (current?.items.length ?? 0);
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Freestyle collage allows up to 9 photos'),
        ),
      );
      return;
    }
    final picked = await ImagePicker().pickMultiImage(limit: remaining);
    if (!mounted || picked.isEmpty) return;
    await ref
        .read(freestyleProvider.notifier)
        .addImages(picked.map((p) => p.path).toList());
  }

  Future<void> _exportFreestyle() async {
    final project = ref.read(freestyleProvider);
    if (project == null || project.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportFreestyleProject(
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
      // AI Blend uses its own draft list even though it's the same
      // FreestyleProject underneath — see initState's mode-aware wiring.
      final draftIdProvider = _mode == CollageMode.aiBlend
          ? activeAiBlendDraftIdProvider
          : activeFreestyleDraftIdProvider;
      final draftRepo = _mode == CollageMode.aiBlend
          ? ref.read(aiBlendDraftRepositoryProvider)
          : ref.read(freestyleDraftRepositoryProvider);
      final draftId = ref.read(draftIdProvider);
      if (draftId != null) {
        await draftRepo.deleteDraft(draftId);
      }
      if (!mounted) return;
      ref.read(draftIdProvider.notifier).state = null;
      ref.read(freestyleProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Collage saved to gallery')));
      Navigator.of(context).pop();
    } catch (e, st) {
      // Surfaced instead of swallowed — a silent generic "could not save"
      // gives no way to diagnose what actually failed.
      debugPrint('Freestyle export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save collage: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _saveFreestyleDraft() async {
    final project = ref.read(freestyleProvider);
    if (project == null) return;
    setState(() => _exporting = true);
    try {
      final draftIdProvider = _mode == CollageMode.aiBlend
          ? activeAiBlendDraftIdProvider
          : activeFreestyleDraftIdProvider;
      final draftRepo = _mode == CollageMode.aiBlend
          ? ref.read(aiBlendDraftRepositoryProvider)
          : ref.read(freestyleDraftRepositoryProvider);
      final existingId = ref.read(draftIdProvider);
      await draftRepo.saveDraft(project, existingId: existingId);
      if (!mounted) return;
      ref.read(draftIdProvider.notifier).state = null;
      ref.read(freestyleProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved as draft')));
      Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('Freestyle draft save failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save draft: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _showFreestyleSaveSheet() async {
    final choice = await showModalBottomSheet<_SaveChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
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
                      onChanged: (v) => setSheet(() => quality = v.round()),
                    ),
                  ],
                  Wrap(
                    spacing: 8,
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
                  ListTile(
                    leading: const Icon(
                      Icons.image_outlined,
                      color: Colors.white,
                    ),
                    title: const Text(
                      'Save to Gallery',
                      style: TextStyle(color: Colors.white),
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
                      Icons.movie_creation_outlined,
                      color: Colors.white,
                    ),
                    title: const Text(
                      'Save as Reel',
                      style: TextStyle(color: Colors.white),
                    ),
                    onTap: () {
                      _exportFormat = format;
                      _exportPreset = preset;
                      _exportJpgQuality = quality;
                      Navigator.of(context).pop(_SaveChoice.reel);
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
      await _exportFreestyle();
    } else if (choice == _SaveChoice.reel) {
      await _exportFreestyleReel();
    } else {
      await _saveFreestyleDraft();
    }
  }

  Future<void> _exportFreestyleReel() async {
    final project = ref.read(freestyleProvider);
    if (project == null || project.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportFreestyleAsReel(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putVideo(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reel saved to gallery')),
      );
    } catch (e, st) {
      debugPrint('Freestyle reel export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save Reel: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// ML-Kit image labeling: reorders cells so content-similar photos end
  /// up next to each other.
  Future<void> _suggestContentOrder() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Analyzing photos…'),
        duration: Duration(seconds: 2),
      ),
    );
    final changed = await ref.read(collageProvider.notifier).suggestContentOrder();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed
              ? 'Reordered to group similar photos together.'
              : 'Add at least 2 photos to reorder, or the order already fits.',
        ),
      ),
    );
  }

  /// Samples every placed photo's exposure/saturation and applies one
  /// whole-grid filter adjustment tuned to the combined set.
  Future<void> _harmonizeColors() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Analyzing colors…'),
        duration: Duration(seconds: 2),
      ),
    );
    final changed = await ref.read(collageProvider.notifier).harmonizeColors();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed
              ? 'Harmonized colors across the collage.'
              : 'Add at least 2 photos to harmonize, or the look already fits.',
        ),
      ),
    );
  }

  /// OCR + image labeling: suggests and adds a one-line caption per placed
  /// photo, centered over that cell.
  Future<void> _addSmartCaptions() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Reading photos…'),
        duration: Duration(seconds: 2),
      ),
    );
    final count = await ref.read(collageProvider.notifier).addSmartCaptions();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 0
              ? 'Add at least one photo before generating a caption.'
              : 'Caption added. Tap it to edit, restyle, or delete.',
        ),
      ),
    );
  }

  Future<void> _addAiStory() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Writing story…'),
        duration: Duration(seconds: 2),
      ),
    );
    final result =
        await ref.read(collageProvider.notifier).addStoryFromPhotos();
    if (!mounted) return;
    switch (result) {
      case Failure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
        return;
      case Success(:final data):
        if (data.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('AI returned an empty story.')),
          );
          return;
        }
        await Clipboard.setData(ClipboardData(text: data));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Story on collage + copied')),
        );
    }
  }

  Future<void> _applyFreestyleMlCutout(int id) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Removing background…'),
        duration: Duration(seconds: 2),
      ),
    );
    final ok =
        await ref.read(freestyleProvider.notifier).applyMlCutout(id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Background removed'
              : 'Could not cut out — try a clear selfie / person shot.',
        ),
      ),
    );
  }

  Future<void> _pickImageFor(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(collageProvider.notifier).setImageAt(index, picked.path);
    setState(() => _selectedCell = index);
  }

  /// Gallery tool's tap handler — adds one more photo without closing the
  /// panel, so the user can keep tapping several in a row. Fills the first
  /// empty cell, or grows the layout by one cell (capped at 20, same limit
  /// as the entry picker) if every cell is already full.
  Future<void> _addGalleryAsset(AssetEntity asset) async {
    final file = await asset.file;
    if (!mounted || file == null) return;
    final added = ref.read(collageProvider.notifier).addImage(file.path);
    if (!added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You can have up to 20 photos.')),
      );
    }
  }

  // --- Whole-collage overlay: text/sticker/doodle --------------------
  // Same flow as PhotoEditorScreen (_addText/_editText/_addEmoji/doodle
  // stroke handlers), reused here for the overlay drawn on top of the
  // whole grid instead of a single photo.

  Future<void> _addOverlayText() async {
    if (_textComposerOpen) return;
    final draftId = TextLayer.newId();
    setState(() {
      _textComposerOpen = true;
      // fontSize: 24 (the model default) reads as tiny against a full
      // collage canvas — start noticeably larger, like real apps' text
      // tool (same default the photo editor's own _addText uses).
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
    if (_mode == CollageMode.freestyle) {
      ref.read(freestyleProvider.notifier).addText(layer);
    } else {
      ref.read(collageProvider.notifier).addText(layer);
    }
    setState(() {
      _selectedOverlayTextId = layer.id;
      _tool = _CollageTool.none;
      _freestyleTool = _FreestyleTool.none;
    });
  }

  Future<void> _editOverlayText(TextLayer layer) async {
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
    final updated = layer.copyWith(text: result.text.trim());
    if (_mode == CollageMode.freestyle) {
      ref.read(freestyleProvider.notifier).updateText(updated);
    } else {
      ref.read(collageProvider.notifier).updateText(updated);
    }
  }

  void _addOverlayEmoji(String glyph) {
    final layer = StickerLayer(
      id: StickerLayer.newId(),
      stickerId: 'emoji',
      timelineStartMs: 0,
      glyph: glyph,
    );
    if (_mode == CollageMode.freestyle) {
      ref.read(freestyleProvider.notifier).addOverlaySticker(layer);
    } else {
      ref.read(collageProvider.notifier).addOverlaySticker(layer);
    }
    setState(() {
      _selectedOverlayStickerId = layer.id;
      _tool = _CollageTool.none;
      _freestyleTool = _FreestyleTool.none;
    });
  }

  void _startOverlayDoodleStroke(double nx, double ny) {
    final stroke = DoodleStroke(
      points: [DoodlePoint(nx, ny)],
      colorArgb: _doodleColor,
      strokeWidth: _doodleEraser ? _doodleWidth * 3 : _doodleWidth,
      isEraser: _doodleEraser,
    );
    if (_mode == CollageMode.freestyle) {
      ref.read(freestyleProvider.notifier).addDoodleStroke(stroke);
    } else {
      ref.read(collageProvider.notifier).addDoodleStroke(stroke);
    }
  }

  void _continueOverlayDoodleStroke(double nx, double ny) {
    final point = DoodlePoint(nx, ny);
    if (_mode == CollageMode.freestyle) {
      ref.read(freestyleProvider.notifier).appendToLastDoodleStroke(point);
    } else {
      ref.read(collageProvider.notifier).appendToLastDoodleStroke(point);
    }
  }

  void _onCellTap(int index, bool hasImage) {
    if (!hasImage) {
      unawaited(_pickImageFor(index));
      return;
    }
    final swapSource = _swapSourceCell;
    if (swapSource != null && swapSource != index) {
      ref.read(collageProvider.notifier).swapCells(swapSource, index);
      setState(() {
        _swapSourceCell = null;
        _selectedCell = index;
        _editingCellFilter = false;
      });
      return;
    }
    setState(() {
      _swapSourceCell = null;
      _selectedCell = _selectedCell == index ? null : index;
      _editingCellFilter = false;
    });
  }

  Future<void> _export() async {
    final project = ref.read(collageProvider);
    if (project == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportCollageProject(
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
      final draftId = ref.read(activeCollageDraftIdProvider);
      if (draftId != null) {
        await ref.read(collageDraftRepositoryProvider).deleteDraft(draftId);
      }
      if (!mounted) return;
      ref.read(activeCollageDraftIdProvider.notifier).state = null;
      ref.read(collageProvider.notifier).clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Collage saved to gallery')));
      Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('Grid collage export failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save collage: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    // AI Blend reuses the freestyle canvas wholesale — see initState's
    // doc comment for why this isn't a separate implementation.
    if (_mode == CollageMode.freestyle || _mode == CollageMode.aiBlend) {
      return _buildFreestyleScaffold(home);
    }
    if (_mode == CollageMode.stitch) {
      return _buildStitchScaffold(home);
    }

    final project = ref.watch(collageProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    ref.listen<String?>(collageFaceCenterMessageProvider, (previous, next) {
      if (next == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(next), duration: const Duration(seconds: 2)),
      );
      ref.read(collageFaceCenterMessageProvider.notifier).state = null;
    });

    if (_selectedCell != null && project.imagePaths[_selectedCell!] == null) {
      _selectedCell = null;
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_mode.label),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo_rounded),
            tooltip: 'Undo',
            onPressed: () => ref.read(collageProvider.notifier).undo(),
          ),
          IconButton(
            icon: const Icon(Icons.redo_rounded),
            tooltip: 'Redo',
            onPressed: () => ref.read(collageProvider.notifier).redo(),
          ),
          if (_selectedOverlayTextId != null)
            IconButton(
              icon: const Icon(Icons.edit_rounded),
              tooltip: 'Edit text',
              onPressed: () {
                final layer = project.textLayers.cast<TextLayer?>().firstWhere(
                  (l) => l?.id == _selectedOverlayTextId,
                  orElse: () => null,
                );
                if (layer != null) unawaited(_editOverlayText(layer));
              },
            ),
          if (_selectedOverlayTextId != null ||
              _selectedOverlayStickerId != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
              onPressed: () {
                final notifier = ref.read(collageProvider.notifier);
                if (_selectedOverlayTextId != null) {
                  notifier.removeText(_selectedOverlayTextId!);
                } else if (_selectedOverlayStickerId != null) {
                  notifier.removeOverlaySticker(_selectedOverlayStickerId!);
                }
                setState(() {
                  _selectedOverlayTextId = null;
                  _selectedOverlayStickerId = null;
                });
              },
            ),
          IconButton(
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Reset',
            onPressed: _confirmReset,
          ),
          TextButton(
            onPressed: (project.isComplete && !_exporting)
                ? _showSaveSheet
                : null,
            child: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Save',
                    style: TextStyle(
                      color: project.isComplete ? Colors.white : Colors.white38,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Layout is just one row of 56px thumbnails — the generic
            // 170px floor (sized for Adjust's 3 sliders) left a big empty
            // gap below it. Give it just enough room for that single row
            // instead of reserving the same height every other tool needs.
            // Gallery is the opposite case — an actual photo grid needs
            // real browsing room, well past the other tools' floor.
            // Filter/Sticker/Doodle are the SAME widgets the photo editor
            // uses, built against ITS 220px floor — collage's own smaller
            // 170px floor (sized for Adjust's simpler 3 sliders) wasn't
            // enough room for them and overflowed.
            final isReusedPhotoTool =
                _tool == _CollageTool.filter ||
                _tool == _CollageTool.sticker ||
                _tool == _CollageTool.doodle;
            // Selecting a text overlay opens its Style panel (font/color/
            // bold/italic/stroke/shadow/alignment) — same as the photo
            // editor's own text tool — in place of whatever the bottom
            // toolbar's tool panel was showing, same priority order photo
            // editor uses (selection beats the open tool).
            final showTextStylePanel =
                _selectedOverlayTextId != null && !_textComposerOpen;
            final panelHeight = showTextStylePanel
                ? 180.0
                : _tool == _CollageTool.layout || _tool == _CollageTool.theme
                ? 116.0
                : _tool == _CollageTool.gallery
                ? (constraints.maxHeight * 0.55).clamp(260.0, 520.0)
                : isReusedPhotoTool
                ? (constraints.maxHeight * 0.32).clamp(220.0, 320.0)
                : (constraints.maxHeight * 0.24).clamp(_kMinPanelHeight, 220.0);
            final filledIndices = [
              for (var i = 0; i < project.imagePaths.length; i++)
                if (project.imagePaths[i] != null) i,
            ];
            return Column(
              children: [
                Expanded(child: _buildCanvas(project, home)),
                if (filledIndices.length > 1)
                  _ImageThumbnailCarousel(
                    count: filledIndices.length,
                    accent: home.actionCollageColor,
                    isSelected: (i) => _selectedCell == filledIndices[i],
                    onSelect: (i) =>
                        setState(() => _selectedCell = filledIndices[i]),
                    thumbnailBuilder: (i) => Image.file(
                      File(project.imagePaths[filledIndices[i]]!),
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                    ),
                  ),
                if (_selectedCell != null && _editingCellFilter)
                  SizedBox(
                    height: (constraints.maxHeight * 0.32).clamp(220.0, 320.0),
                    child: EditorFilterPanel(
                      state: project.cellFilterAt(_selectedCell!),
                      onChanged: (next) => ref
                          .read(collageProvider.notifier)
                          .updateCellFilter(_selectedCell!, next),
                      onConfirm: () =>
                          setState(() => _editingCellFilter = false),
                      onBack: () =>
                          setState(() => _editingCellFilter = false),
                    ),
                  )
                else if (_selectedCell != null)
                  _buildCellToolbar(project, home)
                else if (showTextStylePanel)
                  SizedBox(
                    height: panelHeight,
                    child: _buildOverlayTextStylePanel(project),
                  )
                else if (_tool != _CollageTool.none)
                  SizedBox(
                    height: panelHeight,
                    child: _buildToolPanel(project, home),
                  ),
                _buildBottomToolbar(home),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFreestyleScaffold(EditorHomeTheme home) {
    final project = ref.watch(freestyleProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_selectedFreestyleId != null &&
        !project.items.any((e) => e.id == _selectedFreestyleId)) {
      _selectedFreestyleId = null;
      _freestyleCropModeId = null;
      _freestyleCutoutModeId = null;
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_mode.label),
        actions: [
          IconButton(
            icon: Icon(
              _freestyleConfineToCanvas
                  ? Icons.crop_free_rounded
                  : Icons.open_in_full_rounded,
              color: _freestyleConfineToCanvas
                  ? Colors.white54
                  : home.actionCollageColor,
            ),
            tooltip: _freestyleConfineToCanvas
                ? 'Confined to canvas — tap to allow free drag outside'
                : 'Free drag outside canvas — tap to confine',
            onPressed: () => setState(
              () => _freestyleConfineToCanvas = !_freestyleConfineToCanvas,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.undo_rounded),
            tooltip: 'Undo',
            onPressed: () => ref.read(freestyleProvider.notifier).undo(),
          ),
          IconButton(
            icon: const Icon(Icons.redo_rounded),
            tooltip: 'Redo',
            onPressed: () => ref.read(freestyleProvider.notifier).redo(),
          ),
          IconButton(
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Start Over',
            onPressed: _confirmReset,
          ),
          TextButton(
            onPressed: (!project.isEmpty && !_exporting)
                ? _showFreestyleSaveSheet
                : null,
            child: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Save',
                    style: TextStyle(
                      color: project.isEmpty ? Colors.white38 : Colors.white,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  _buildFreestyleCanvas(project, home),
                  // Persistent Add button — stays available even while an
                  // item is selected (the bottom bar swaps to that item's
                  // contextual tools), per the "add anytime" requirement.
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: FloatingActionButton.small(
                      heroTag: 'freestyleAdd',
                      backgroundColor: home.actionCollageColor,
                      onPressed: () => unawaited(_addFreestyleImages()),
                      child: const Icon(Icons.add, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            if (project.items.length > 1)
              _ImageThumbnailCarousel(
                count: project.items.length,
                accent: home.actionCollageColor,
                isSelected: (i) =>
                    _selectedFreestyleId == project.items[i].id,
                onSelect: (i) => setState(() {
                  _selectedFreestyleId = project.items[i].id;
                  _freestyleCropModeId = null;
                  _freestyleCutoutModeId = null;
                }),
                thumbnailBuilder: (i) =>
                    Image.file(
                      File(project.items[i].imagePath),
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                    ),
              ),
            if (_selectedFreestyleId != null)
              _buildFreestyleItemToolbar(home)
            else if (_selectedOverlayTextId != null && !_textComposerOpen)
              SizedBox(
                height: 180,
                child: _buildFreestyleOverlayTextStylePanel(project),
              )
            else ...[
              if (_freestyleTool != _FreestyleTool.none)
                SizedBox(
                  height:
                      _freestyleTool == _FreestyleTool.sticker ||
                          _freestyleTool == _FreestyleTool.filter ||
                          _freestyleTool == _FreestyleTool.doodle
                      ? 260
                      : 120,
                  child: _buildFreestyleToolPanel(project, home),
                ),
              _buildFreestyleBottomBar(home),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFreestyleCanvas(FreestyleProject project, EditorHomeTheme home) {
    final look = project.filter.toPreviewLook(
      filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
    );
    // Doodle gets exclusive touch while its tool is active — items and the
    // text/sticker overlay stop intercepting touches so a stroke drawn
    // over them isn't swallowed by their own drag/tap gestures. Same
    // pattern as the grid collage's own whole-canvas doodle.
    final doodleActive = _freestyleTool == _FreestyleTool.doodle;

    return Center(
      child: AspectRatio(
        aspectRatio: project.canvasRatio,
        child: Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Color(project.backgroundColor),
            // Always-visible 1px boundary marking exactly where the canvas
            // clips (see the Stack's confined-mode Clip.hardEdge below) —
            // without this, a white-background canvas has no visible edge
            // against the editor's own white/light backgrounds, so there
            // was no way to tell where "outside the canvas" actually
            // starts. The user's own canvas Border tool (when set) draws
            // on top of this and is visually thicker/colored, so this
            // thin line never conflicts with it.
            border: Border.all(
              color: project.borderColor != null
                  ? Color(project.borderColor!)
                  : Colors.black26,
              width: project.borderColor != null ? project.borderWidth : 1,
            ),
          ),
          child: _OptionalColorFilter(
            matrix: look.colorMatrix(),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final canvasSize = Size(w, h);
                final minSide = w < h ? w : h;
                final sorted = [...project.items]
                  ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedFreestyleId = null;
                    _freestyleCropModeId = null;
                    _freestyleCutoutModeId = null;
                  }),
                  child: Stack(
                    key: _freestyleCanvasKey,
                    // Confined (default): hard-clip to the white canvas so
                    // a large/rotated item can never visually bleed past
                    // the edge, even though only its CENTER is clamped —
                    // confining the center alone isn't enough once the
                    // item is bigger than the canvas or rotated. Free
                    // mode keeps the old no-clip overflow so items can
                    // genuinely hang off the edge when that's wanted.
                    clipBehavior: _freestyleConfineToCanvas
                        ? Clip.hardEdge
                        : Clip.none,
                    children: [
                      // AI Blend's locked base layer — fills the canvas
                      // edge-to-edge (cover-fit), BELOW every overlay, with
                      // no drag/resize/rotate gesture of its own; it's the
                      // backdrop the overlays blend onto, not another
                      // floating item (see FreestyleProject.backgroundImagePath).
                      if (project.backgroundImagePath != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Image.file(
                              File(project.backgroundImagePath!),
                              fit: BoxFit.cover,
                              cacheWidth: 1080,
                            ),
                          ),
                        ),
                      IgnorePointer(
                        ignoring: doodleActive,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final item in sorted)
                              _FreestyleItemTile(
                                key: ValueKey(item.id),
                                item: item,
                                canvasWidth: w,
                                canvasHeight: h,
                                minSide: minSide,
                                canvasKey: _freestyleCanvasKey,
                                accent: home.actionCollageColor,
                                selected: _selectedFreestyleId == item.id,
                                cropMode: _freestyleCropModeId == item.id,
                                cutoutMode: _freestyleCutoutModeId == item.id,
                                eraseWidth: _freestyleEraseWidth,
                                onEraseStart: () => ref
                                    .read(freestyleProvider.notifier)
                                    .startEraseStroke(
                                      item.id,
                                      _freestyleEraseWidth,
                                    ),
                                onErasePoint: (x, y) => ref
                                    .read(freestyleProvider.notifier)
                                    .appendToEraseStroke(
                                      item.id,
                                      DoodlePoint(x, y),
                                    ),
                                onTap: () => setState(() {
                                  _selectedFreestyleId = item.id;
                                  _freestyleTool = _FreestyleTool.none;
                                  ref
                                      .read(freestyleProvider.notifier)
                                      .bringToFront(item.id);
                                }),
                                onDragStart: () => ref
                                    .read(freestyleProvider.notifier)
                                    .commitItemTransform(),
                                onGestureEnd: () {
                                  if (_snapShowVertical ||
                                      _snapShowHorizontal) {
                                    setState(() {
                                      _snapShowVertical = false;
                                      _snapShowHorizontal = false;
                                    });
                                  }
                                },
                                onChanged: (cx, cy, size, rotation) {
                                  final snapped = AlignmentSnap.snap(cx, cy);
                                  setState(() {
                                    _snapShowVertical = snapped.showVertical;
                                    _snapShowHorizontal =
                                        snapped.showHorizontal;
                                  });
                                  // Confine toggle — when on, clamp the
                                  // center back into 0..1 so the item can
                                  // be dragged freely WITHIN the canvas
                                  // but never partially off it; off
                                  // (default) keeps generous ±0.49 bounds
                                  // so items stay hit-testable.
                                  ref
                                      .read(freestyleProvider.notifier)
                                      .updateItemTransform(
                                        item.id,
                                        cx: _freestyleConfineToCanvas
                                            ? snapped.cx.clamp(0.0, 1.0)
                                            : snapped.cx.clamp(-0.49, 1.49),
                                        cy: _freestyleConfineToCanvas
                                            ? snapped.cy.clamp(0.0, 1.0)
                                            : snapped.cy.clamp(-0.49, 1.49),
                                        sizeFraction: size,
                                        rotation: rotation,
                                      );
                                },
                                onCropChanged: (zoom, panX, panY) => ref
                                    .read(freestyleProvider.notifier)
                                    .updateItemCrop(
                                      item.id,
                                      zoom: zoom,
                                      panX: panX,
                                      panY: panY,
                                    ),
                                onDelete: () {
                                  ref
                                      .read(freestyleProvider.notifier)
                                      .removeItem(item.id);
                                  setState(() => _selectedFreestyleId = null);
                                },
                              ),
                          ],
                        ),
                      ),
                      if (_snapShowVertical || _snapShowHorizontal)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _AlignmentGuidePainter(
                                showVertical: _snapShowVertical,
                                showHorizontal: _snapShowHorizontal,
                                color: home.actionCollageColor,
                              ),
                            ),
                          ),
                        ),
                      // Doodle layer — only takes gestures while its tool is
                      // open; passes through to items underneath otherwise.
                      IgnorePointer(
                        ignoring: !doodleActive,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (details) => _startOverlayDoodleStroke(
                            details.localPosition.dx / w,
                            details.localPosition.dy / h,
                          ),
                          onPanUpdate: (details) =>
                              _continueOverlayDoodleStroke(
                                details.localPosition.dx / w,
                                details.localPosition.dy / h,
                              ),
                          child: CustomPaint(
                            size: canvasSize,
                            painter: _CollageDoodlePainter(
                              project.doodleStrokes,
                            ),
                          ),
                        ),
                      ),
                      for (final layer in project.stickerLayers)
                        IgnorePointer(
                          ignoring: doodleActive,
                          child: TransformableStickerLayer(
                            key: ValueKey('fs-overlay-sticker-${layer.id}'),
                            layer: layer,
                            canvasSize: canvasSize,
                            canvasKey: _freestyleCanvasKey,
                            isSelected: _selectedOverlayStickerId == layer.id,
                            onTap: () => setState(
                              () => _selectedOverlayStickerId = layer.id,
                            ),
                            onUpdateLayer: (updated) => ref
                                .read(freestyleProvider.notifier)
                                .updateOverlaySticker(updated),
                            playbackPositionMs:
                                layer.timelineStartMs +
                                layer.inAnimationDurationMs,
                          ),
                        ),
                      for (final layer in project.textLayers)
                        IgnorePointer(
                          ignoring: doodleActive,
                          child: TransformableTextLayer(
                            key: ValueKey('fs-overlay-text-${layer.id}'),
                            layer: _liveTextPreview?.id == layer.id
                                ? layer.copyWith(text: _liveTextPreview!.text)
                                : layer,
                            canvasSize: canvasSize,
                            canvasKey: _freestyleCanvasKey,
                            isSelected:
                                !_textComposerOpen &&
                                _selectedOverlayTextId == layer.id,
                            onTap: () => setState(
                              () => _selectedOverlayTextId = layer.id,
                            ),
                            onDelete: () {
                              ref
                                  .read(freestyleProvider.notifier)
                                  .removeText(layer.id);
                              setState(() {
                                if (_selectedOverlayTextId == layer.id) {
                                  _selectedOverlayTextId = null;
                                }
                              });
                            },
                            onUpdateLayer: (updated) => ref
                                .read(freestyleProvider.notifier)
                                .updateText(updated),
                            playbackPositionMs:
                                layer.timelineStartMs +
                                layer.inAnimationDurationMs,
                          ),
                        ),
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
                                color: _parseOverlayHexColor(
                                  _liveTextPreview!.color,
                                ),
                                fontSize: _liveTextPreview!.fontSize.toDouble(),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFreestyleItemToolbar(EditorHomeTheme home) {
    final id = _selectedFreestyleId!;
    if (_freestyleCutoutModeId == id) {
      // Cutout-draw mode: body drag now erases (manual background
      // removal — see FreestyleItem.eraseStrokes) instead of moving the
      // item. Brush size + Feather (soft edges — the "Mask" tool's
      // feathering half) + Undo + Done, same shape as the photo editor's
      // own doodle panel.
      final cutoutItem = ref
          .watch(freestyleProvider)
          ?.items
          .cast<FreestyleItem?>()
          .firstWhere((i) => i?.id == id, orElse: () => null);
      final feather = cutoutItem?.eraseFeather ?? 0.0;
      return Container(
        color: Colors.black,
        height: 100,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.brush_outlined,
                  color: Colors.white70,
                  size: 18,
                ),
                Expanded(
                  child: Slider(
                    value: _freestyleEraseWidth,
                    min: 10,
                    max: 120,
                    onChanged: (v) => setState(() => _freestyleEraseWidth = v),
                  ),
                ),
                _CellToolButton(
                  icon: Icons.undo_rounded,
                  label: 'Undo',
                  onTap: () => ref
                      .read(freestyleProvider.notifier)
                      .undoLastEraseStroke(id),
                ),
                _CellToolButton(
                  icon: Icons.check_circle_outline,
                  label: 'Done',
                  onTap: () => setState(() => _freestyleCutoutModeId = null),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(
                  Icons.blur_on_rounded,
                  color: Colors.white70,
                  size: 18,
                ),
                Expanded(
                  child: Slider(
                    value: feather,
                    min: 0,
                    max: 20,
                    onChanged: (v) => ref
                        .read(freestyleProvider.notifier)
                        .setEraseFeatherLive(id, v),
                    onChangeEnd: (v) => ref
                        .read(freestyleProvider.notifier)
                        .setEraseFeather(id, v),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final project = ref.watch(freestyleProvider);
    final item = project?.items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    if (_freestyleCropModeId == id) {
      // Crop-adjust mode: body drag/pinch on the item now pans/zooms the
      // crop instead of moving/resizing it (see _FreestyleItemTile's
      // cropMode branch). Ratio presets reshape the item's own box (a
      // real rectangle, not a fixed square) — same as InShot's actual
      // crop screen (corner-handle rectangle + Free/1:1/4:5/9:16/… row),
      // confirmed from the reference screenshots.
      return Container(
        color: Colors.black,
        height: 108,
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final preset in _kFreestyleCropRatios)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _FreestyleRatioChip(
                        label: preset.$1,
                        active: preset.$2 == item?.cropAspect,
                        accent: home.actionCollageColor,
                        onTap: () => ref
                            .read(freestyleProvider.notifier)
                            .setCropAspect(id, preset.$2),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Drag to reposition, pinch to zoom the crop',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  _CellToolButton(
                    icon: Icons.check_circle_outline,
                    label: 'Done',
                    onTap: () => setState(() => _freestyleCropModeId = null),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    // AI Blend's own dedicated per-overlay toolbar — Opacity/Blend/Mask/
    // Align as PRIMARY actions (not one small button buried in Freestyle's
    // generic row), plus a compact quick-menu for Delete/Duplicate/
    // Bring-forward/Send-backward. Plain Freestyle keeps the generic row
    // below unchanged.
    if (_mode == CollageMode.aiBlend) {
      return _buildAiBlendItemToolbar(id, home);
    }
    return Container(
      color: Colors.black,
      height: 64,
      // Same "fade is invisible on black, use a chevron badge instead" fix
      // as the canvas-level bottom bar and the grid collage's own
      // toolbar — without it there's no hint Front/Done sit off-screen to
      // the right.
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // Same order InShot's own per-item toolbar uses (confirmed
                // from reference screenshots): Cutout, Outline, Border,
                // Flip, Rotate, Crop, Replace, Delete — Front/Done are
                // extras this app adds, kept at the end instead of the
                // front.
                _CellToolButton(
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Cutout',
                  active: item?.eraseStrokes.isNotEmpty ?? false,
                  accent: home.actionCollageColor,
                  onTap: () => setState(() => _freestyleCutoutModeId = id),
                ),
                _CellToolButton(
                  icon: Icons.person_off_outlined,
                  label: 'AI Cut',
                  accent: home.actionCollageColor,
                  onTap: () => unawaited(_applyFreestyleMlCutout(id)),
                ),
                // AI Blend's own tool — not shown in plain Freestyle, which
                // is what actually distinguishes the two now (both reuse
                // the same canvas/gesture engine otherwise, confirmed
                // against real InShot screenshots).
                if (_mode == CollageMode.aiBlend)
                  _CellToolButton(
                    icon: Icons.blur_linear_rounded,
                    label: 'Blend',
                    active:
                        (item?.blendModeIndex ?? ui.BlendMode.srcOver.index) !=
                            ui.BlendMode.srcOver.index ||
                        (item?.opacity ?? 1.0) < 1.0,
                    accent: home.actionCollageColor,
                    onTap: () => unawaited(_showFreestyleBlendSheet(id)),
                  ),
                _CellToolButton(
                  icon: Icons.format_shapes_rounded,
                  label: 'Outline',
                  active: item?.outlineColor != null,
                  accent: home.actionCollageColor,
                  onTap: () => unawaited(_showFreestyleOutlineSheet(id)),
                ),
                _CellToolButton(
                  icon: Icons.border_outer_rounded,
                  label: 'Border',
                  active: item?.borderColor != null,
                  accent: home.actionCollageColor,
                  onTap: () => unawaited(_showFreestyleBorderSheet(id)),
                ),
                // Single Flip — matches InShot's own one-button Flip (no
                // separate H/V), mirrors the item horizontally.
                _CellToolButton(
                  icon: Icons.flip,
                  label: 'Flip',
                  onTap: () =>
                      ref.read(freestyleProvider.notifier).flipHorizontal(id),
                ),
                _CellToolButton(
                  icon: Icons.rotate_90_degrees_cw_outlined,
                  label: 'Rotate',
                  onTap: () =>
                      ref.read(freestyleProvider.notifier).rotate90(id),
                ),
                _CellToolButton(
                  icon: Icons.crop_rounded,
                  label: 'Crop',
                  active: item?.cropEnabled ?? false,
                  accent: home.actionCollageColor,
                  onTap: () {
                    ref
                        .read(freestyleProvider.notifier)
                        .setCropEnabled(id, true);
                    setState(() => _freestyleCropModeId = id);
                  },
                ),
                _CellToolButton(
                  icon: Icons.filter_center_focus_rounded,
                  label: 'Center',
                  onTap: () => ref.read(freestyleProvider.notifier).centerItem(id),
                ),
                _CellToolButton(
                  icon: Icons.flip_to_back_rounded,
                  label: 'Backward',
                  onTap: () => ref.read(freestyleProvider.notifier).sendToBack(id),
                ),
                _CellToolButton(
                  icon: Icons.content_copy_rounded,
                  label: 'Duplicate',
                  onTap: () {
                    final newId = project?.nextId;
                    ref.read(freestyleProvider.notifier).duplicateItem(id);
                    if (newId != null) {
                      setState(() => _selectedFreestyleId = newId);
                    }
                  },
                ),
                _CellToolButton(
                  icon: Icons.find_replace_rounded,
                  label: 'Replace',
                  onTap: () => unawaited(_replaceFreestyleImage(id)),
                ),
                _CellToolButton(
                  icon: Icons.delete_outline,
                  label: 'Delete',
                  onTap: () {
                    ref.read(freestyleProvider.notifier).removeItem(id);
                    setState(() => _selectedFreestyleId = null);
                  },
                ),
                _CellToolButton(
                  icon: Icons.close,
                  label: 'Done',
                  onTap: () => setState(() => _selectedFreestyleId = null),
                ),
                // Reserved space so the chevron below never sits on top of
                // the last real button, even scrolled all the way.
                const SizedBox(width: 36),
              ],
            ),
          ),
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// AI Blend's dedicated per-overlay toolbar — see the branch in
  /// [_buildFreestyleItemToolbar] that routes here instead of Freestyle's
  /// generic row. Opacity/Blend/Mask/Align are primary, one-tap buttons
  /// (not buried behind a single "Blend" entry in a long scroll); Delete/
  /// Duplicate/Bring-forward/Send-backward live in one compact quick-menu
  /// instead of five more buttons competing for the same row.
  Widget _buildAiBlendItemToolbar(int id, EditorHomeTheme home) {
    if (_freestyleCutoutModeId == id) {
      // Mask tool — same cutout+feather panel Freestyle uses, just
      // reached from this dedicated toolbar's own "Mask" button instead
      // of a "Cutout" button in the generic row.
      return _buildFreestyleItemToolbar(home);
    }
    final project = ref.watch(freestyleProvider);
    final item = project?.items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    final hasBlend =
        (item?.blendModeIndex ?? ui.BlendMode.srcOver.index) !=
            ui.BlendMode.srcOver.index ||
        (item?.opacity ?? 1.0) < 1.0;
    return Container(
      color: Colors.black,
      height: 64,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
          _CellToolButton(
            icon: Icons.opacity_rounded,
            label: 'Opacity',
            active: (item?.opacity ?? 1.0) < 1.0,
            accent: home.actionCollageColor,
            onTap: () => unawaited(_showFreestyleBlendSheet(id)),
          ),
          _CellToolButton(
            icon: Icons.blur_linear_rounded,
            label: 'Blend',
            active: hasBlend,
            accent: home.actionCollageColor,
            onTap: () => unawaited(_showFreestyleBlendSheet(id)),
          ),
          _CellToolButton(
            icon: Icons.auto_fix_high_rounded,
            label: 'Mask',
            active: item?.eraseStrokes.isNotEmpty ?? false,
            accent: home.actionCollageColor,
            onTap: () => setState(() => _freestyleCutoutModeId = id),
          ),
          _CellToolButton(
            icon: Icons.flip,
            label: 'Flip',
            onTap: () => ref.read(freestyleProvider.notifier).flipHorizontal(id),
          ),
          _CellToolButton(
            icon: Icons.filter_center_focus_rounded,
            label: 'Align',
            onTap: () => ref.read(freestyleProvider.notifier).centerItem(id),
          ),
          _AiBlendQuickMenuButton(
            onDuplicate: () {
              final newId = project?.nextId;
              ref.read(freestyleProvider.notifier).duplicateItem(id);
              if (newId != null) setState(() => _selectedFreestyleId = newId);
            },
            onBringForward: () =>
                ref.read(freestyleProvider.notifier).bringToFront(id),
            onSendBackward: () =>
                ref.read(freestyleProvider.notifier).sendToBack(id),
            onDelete: () {
              ref.read(freestyleProvider.notifier).removeItem(id);
              setState(() => _selectedFreestyleId = null);
            },
          ),
          _CellToolButton(
            icon: Icons.close,
            label: 'Done',
            onTap: () => setState(() => _selectedFreestyleId = null),
          ),
        ],
        ),
      ),
    );
  }

  Future<void> _replaceFreestyleImage(int id) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(freestyleProvider.notifier).replaceImage(id, picked.path);
  }

  /// AI Blend only — swaps the locked base photo without touching any of
  /// the overlay layers on top of it.
  Future<void> _replaceAiBlendBackground() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(freestyleProvider.notifier).replaceBackground(picked.path);
  }

  Future<void> _showFreestyleBorderSheet(int id) async {
    double width = 10.0;
    double roundness = 0.0;
    final project = ref.read(freestyleProvider);
    final existing = project?.items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    if (existing != null) {
      width = existing.borderWidth;
      roundness = existing.borderRoundness;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Border',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final c in _kFreestyleBorderColors)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: GestureDetector(
                          onTap: () {
                            ref
                                .read(freestyleProvider.notifier)
                                .setBorder(
                                  id,
                                  color: c,
                                  width: width,
                                  roundness: roundness,
                                );
                            Navigator.of(context).pop();
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c == null ? Colors.transparent : Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white54,
                                width: 1,
                              ),
                            ),
                            child: c == null
                                ? const Icon(
                                    Icons.block,
                                    color: Colors.white54,
                                    size: 18,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const SizedBox(
                      width: 64,
                      child: Text(
                        'Width',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: width,
                        min: 2,
                        max: 30,
                        onChanged: (v) {
                          setSheetState(() => width = v);
                          ref
                              .read(freestyleProvider.notifier)
                              .updateBorderLive(id, width: v);
                        },
                        onChangeEnd: (v) => ref
                            .read(freestyleProvider.notifier)
                            .setBorder(
                              id,
                              color: existing?.borderColor ?? 0xFFFFFFFF,
                              width: v,
                              roundness: roundness,
                            ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(
                      width: 64,
                      child: Text(
                        'Round',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: roundness,
                        min: 0,
                        max: 60,
                        onChanged: (v) {
                          setSheetState(() => roundness = v);
                          ref
                              .read(freestyleProvider.notifier)
                              .updateBorderLive(id, roundness: v);
                        },
                        onChangeEnd: (v) => ref
                            .read(freestyleProvider.notifier)
                            .setBorder(
                              id,
                              color: existing?.borderColor ?? 0xFFFFFFFF,
                              width: width,
                              roundness: v,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showFreestyleOutlineSheet(int id) async {
    double width = 10.0;
    final project = ref.read(freestyleProvider);
    final existing = project?.items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    if (existing != null) width = existing.outlineWidth;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Outline',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final c in _kFreestyleBorderColors)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: GestureDetector(
                          onTap: () {
                            ref
                                .read(freestyleProvider.notifier)
                                .setOutline(id, color: c, width: width);
                            Navigator.of(context).pop();
                          },
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c == null ? Colors.transparent : Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white54,
                                width: 1,
                              ),
                            ),
                            child: c == null
                                ? const Icon(
                                    Icons.block,
                                    color: Colors.white54,
                                    size: 18,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      'Width',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    Expanded(
                      child: Slider(
                        value: width,
                        min: 2,
                        max: 30,
                        onChanged: (v) {
                          setSheetState(() => width = v);
                          ref
                              .read(freestyleProvider.notifier)
                              .updateOutlineWidthLive(id, v);
                        },
                        onChangeEnd: (v) => ref
                            .read(freestyleProvider.notifier)
                            .setOutline(
                              id,
                              color: existing?.outlineColor ?? 0xFFFFFFFF,
                              width: v,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// AI Blend's "Blend" tool — blend mode + opacity for one item. Doesn't
  /// exist in plain Freestyle; see the toolbar's `if (_mode == aiBlend)`
  /// guard around the button that opens this.
  Future<void> _showFreestyleBlendSheet(int id) async {
    final project = ref.read(freestyleProvider);
    final existing = project?.items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    if (existing == null) return;
    var mode = existing.blendMode;
    var opacity = existing.opacity;
    var edgeFeather = existing.edgeFeather;
    final home = context.editorHomeTheme;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Blend',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kAiBlendModes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final m = kAiBlendModes[i];
                      final selected = m == mode;
                      return GestureDetector(
                        onTap: () {
                          setSheetState(() => mode = m);
                          ref
                              .read(freestyleProvider.notifier)
                              .setItemBlendMode(id, m);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: selected
                                ? home.actionCollageColor.withValues(
                                    alpha: 0.25,
                                  )
                                : const Color(0xFF2A2A2C),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected
                                  ? home.actionCollageColor
                                  : Colors.white24,
                            ),
                          ),
                          child: Text(
                            aiBlendModeLabel(m),
                            style: TextStyle(
                              color: selected
                                  ? home.actionCollageColor
                                  : Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.opacity_rounded,
                      color: Colors.white54,
                      size: 16,
                    ),
                    Expanded(
                      child: Slider(
                        value: opacity,
                        min: 0,
                        max: 1,
                        onChanged: (v) {
                          setSheetState(() => opacity = v);
                          ref
                              .read(freestyleProvider.notifier)
                              .setItemOpacityLive(id, v);
                        },
                        onChangeEnd: (v) => ref
                            .read(freestyleProvider.notifier)
                            .setItemOpacity(id, v),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.blur_on_rounded,
                      color: Colors.white54,
                      size: 16,
                    ),
                    Expanded(
                      child: Slider(
                        value: edgeFeather,
                        min: 0,
                        max: 24,
                        onChanged: (v) {
                          setSheetState(() => edgeFeather = v);
                          ref
                              .read(freestyleProvider.notifier)
                              .setItemEdgeFeatherLive(id, v);
                        },
                        onChangeEnd: (v) => ref
                            .read(freestyleProvider.notifier)
                            .setItemEdgeFeather(id, v),
                      ),
                    ),
                    Text(
                      '${edgeFeather.round()}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFreestyleBottomBar(EditorHomeTheme home) {
    Widget button(
      IconData icon,
      String label, {
      required bool active,
      required VoidCallback onTap,
    }) {
      return SizedBox(
        width: 76,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: active ? home.actionCollageColor : Colors.white70,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? home.actionCollageColor : Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    void toggle(_FreestyleTool tool) {
      setState(() {
        _freestyleTool = _freestyleTool == tool ? _FreestyleTool.none : tool;
      });
    }

    return Container(
      color: Colors.black,
      // Same "fade isn't visible on black, use a chevron badge" fix as the
      // grid collage's own scrollable toolbar.
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                button(
                  Icons.add_photo_alternate_outlined,
                  // AI Blend frames this as adding a BLEND LAYER on top of
                  // the locked background, not another equal floating
                  // photo — different label makes the distinction visible,
                  // even though it's the same addImages() underneath.
                  _mode == CollageMode.aiBlend ? 'Add Layer' : 'Add',
                  active: false,
                  onTap: () => unawaited(_addFreestyleImages()),
                ),
                if (_mode == CollageMode.aiBlend)
                  button(
                    Icons.wallpaper_rounded,
                    'Background',
                    active: false,
                    onTap: () => unawaited(_replaceAiBlendBackground()),
                  ),
                button(
                  Icons.aspect_ratio,
                  'Canvas',
                  active: _freestyleTool == _FreestyleTool.ratio,
                  onTap: () => toggle(_FreestyleTool.ratio),
                ),
                // The canvas-color Background tool never actually shows in
                // AI Blend — the locked base photo always covers the full
                // canvas — so it's replaced by the image-based Background
                // button above instead of appearing twice under the same
                // label.
                if (_mode != CollageMode.aiBlend)
                  button(
                    Icons.format_color_fill_rounded,
                    'Background',
                    active: _freestyleTool == _FreestyleTool.background,
                    onTap: () => toggle(_FreestyleTool.background),
                  ),
                button(
                  Icons.style_outlined,
                  'Theme',
                  active: _freestyleTool == _FreestyleTool.theme,
                  onTap: () => toggle(_FreestyleTool.theme),
                ),
                button(
                  Icons.border_outer_rounded,
                  'Border',
                  active: _freestyleTool == _FreestyleTool.border,
                  onTap: () => toggle(_FreestyleTool.border),
                ),
                button(
                  Icons.emoji_emotions_outlined,
                  'Sticker',
                  active: _freestyleTool == _FreestyleTool.sticker,
                  onTap: () => toggle(_FreestyleTool.sticker),
                ),
                button(
                  Icons.text_fields,
                  'Text',
                  active: _freestyleTool == _FreestyleTool.text,
                  onTap: () {
                    setState(() => _freestyleTool = _FreestyleTool.none);
                    unawaited(_addOverlayText());
                  },
                ),
                button(
                  Icons.filter_vintage_outlined,
                  'Filter',
                  active: _freestyleTool == _FreestyleTool.filter,
                  onTap: () => toggle(_FreestyleTool.filter),
                ),
                button(
                  Icons.brush_outlined,
                  'Doodle',
                  active: _freestyleTool == _FreestyleTool.doodle,
                  onTap: () => toggle(_FreestyleTool.doodle),
                ),
                const SizedBox(width: 36),
              ],
            ),
          ),
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Separate option panel shown above the bottom bar for the active
  /// canvas-level tool — same "tap a button, get its own dedicated panel"
  /// pattern as the grid collage's `_buildToolPanel`, just for Freestyle's
  /// own tools (Background/Ratio) instead of being folded into one row.
  Widget _buildFreestyleToolPanel(
    FreestyleProject project,
    EditorHomeTheme home,
  ) {
    switch (_freestyleTool) {
      case _FreestyleTool.none:
        return const SizedBox.shrink();
      case _FreestyleTool.background:
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final argb in _kBackgroundSwatches)
                GestureDetector(
                  onTap: () => ref
                      .read(freestyleProvider.notifier)
                      .setBackgroundColor(argb),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(argb),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: argb == project.backgroundColor
                            ? home.actionCollageColor
                            : Colors.white24,
                        width: argb == project.backgroundColor ? 2 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      case _FreestyleTool.theme:
        return _buildThemeChips(
          home,
          onPick: (theme) =>
              ref.read(freestyleProvider.notifier).applyTheme(theme),
        );
      case _FreestyleTool.ratio:
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final ratio in kCollageCanvasRatios)
                GestureDetector(
                  onTap: () => ref
                      .read(freestyleProvider.notifier)
                      .setCanvasRatio(ratio.ratio),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: ratio.ratio == project.canvasRatio
                            ? home.actionCollageColor
                            : Colors.white24,
                        width: ratio.ratio == project.canvasRatio ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      ratio.label,
                      style: TextStyle(
                        color: ratio.ratio == project.canvasRatio
                            ? home.actionCollageColor
                            : Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      case _FreestyleTool.border:
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in _kFreestyleBorderColors)
                GestureDetector(
                  onTap: () => ref
                      .read(freestyleProvider.notifier)
                      .setCanvasBorder(clear: c == null, color: c, width: 16),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c == null ? Colors.transparent : Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c == project.borderColor
                            ? home.actionCollageColor
                            : Colors.white24,
                        width: c == project.borderColor ? 2 : 1,
                      ),
                    ),
                    child: c == null
                        ? const Icon(
                            Icons.block,
                            color: Colors.white54,
                            size: 18,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        );
      case _FreestyleTool.filter:
        return EditorFilterPanel(
          state: project.filter,
          onChanged: (next) =>
              ref.read(freestyleProvider.notifier).updateFilter(next),
          onConfirm: () => setState(() => _freestyleTool = _FreestyleTool.none),
        );
      case _FreestyleTool.sticker:
        return EditorEmojiBrowser(
          stickers: kEmojiStickers,
          recentlyUsed: const [],
          onStickerSelected: (sticker) => _addOverlayEmoji(sticker.source),
        );
      case _FreestyleTool.text:
        // No panel of its own — Text opens the composer dialog directly
        // (see the toolbar button) and immediately drops back to `none`.
        return const SizedBox.shrink();
      case _FreestyleTool.doodle:
        return _buildDoodlePanel(home);
    }
  }

  /// Mirrors `_buildOverlayTextStylePanel` but for the Freestyle canvas's
  /// own text overlay (FreestyleProject.textLayers / freestyleProvider)
  /// instead of the grid collage's.
  Widget _buildFreestyleOverlayTextStylePanel(FreestyleProject project) {
    final selectedId = _selectedOverlayTextId;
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
      ref.read(freestyleProvider.notifier).updateText(next);
    }

    return EditorTextStylePanel(
      layer: selected,
      onConfirm: () => setState(() => _selectedOverlayTextId = null),
      onBack: () => setState(() => _selectedOverlayTextId = null),
      onEditText: () => unawaited(_editOverlayText(selected)),
      onDelete: () {
        ref.read(freestyleProvider.notifier).removeText(selected.id);
        setState(() => _selectedOverlayTextId = null);
      },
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
    );
  }

  Widget _buildStitchScaffold(EditorHomeTheme home) {
    final project = ref.watch(stitchProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_selectedStitchIndex != null &&
        _selectedStitchIndex! >= project.imagePaths.length) {
      _selectedStitchIndex = null;
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_mode.label),
        actions: [
          IconButton(
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Reset',
            onPressed: _confirmReset,
          ),
          TextButton(
            onPressed: (!project.isEmpty && !_exporting) ? _exportStitch : null,
            child: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Save',
                    style: TextStyle(
                      color: project.isEmpty ? Colors.white38 : Colors.white,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildStitchCanvas(project, home)),
            if (_selectedStitchIndex != null)
              _buildStitchItemToolbar(project, home)
            else if (_stitchTool == _StitchTool.adjust)
              SizedBox(
                height: _kMinPanelHeight,
                child: _buildStitchAdjustPanel(project, home),
              )
            else if (_stitchTool == _StitchTool.blend)
              SizedBox(
                height: _kMinPanelHeight,
                child: _buildStitchBlendPanel(project, home),
              ),
            _buildStitchBottomBar(home),
          ],
        ),
      ),
    );
  }

  Widget _buildStitchCanvas(StitchProject project, EditorHomeTheme home) {
    final vertical = project.direction == StitchDirection.vertical;
    if (project.isEmpty) {
      return Center(
        child: Text(
          'Add photos to stitch them together',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
        ),
      );
    }
    const crossTile = 160.0;
    Widget background;
    switch (project.backgroundMode) {
      case StitchBackgroundMode.solid:
        background = Container(color: Color(project.backgroundColor));
      case StitchBackgroundMode.gradient:
        background = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(project.gradientColors[0]),
                Color(project.gradientColors[1]),
              ],
            ),
          ),
        );
      case StitchBackgroundMode.blur:
        background = Stack(
          fit: StackFit.expand,
          children: [
            // Blur the (downsized) image once instead of a BackdropFilter that
            // re-blurs the full-res backdrop on every scroll frame.
            RepaintBoundary(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                  child: Image.file(
                    File(project.imagePaths.first),
                    fit: BoxFit.cover,
                    cacheWidth: 400,
                  ),
                ),
              ),
            ),
            Container(color: Colors.black.withValues(alpha: 0.35)),
          ],
        );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: background),
        Padding(
          padding: EdgeInsets.all(project.outerMargin),
          child: ListView.separated(
            scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
            itemCount: project.imagePaths.length,
            separatorBuilder: (_, _) => SizedBox(
              width: vertical ? 0 : project.spacing,
              height: vertical ? project.spacing : 0,
            ),
            itemBuilder: (context, index) {
              final selected = _selectedStitchIndex == index;
              final tile = _StitchItemTile(
                imagePath: project.imagePaths[index],
                transform: index < project.transforms.length
                    ? project.transforms[index]
                    : CollageCellTransform.identity,
                filterId: index < project.filterIds.length
                    ? project.filterIds[index]
                    : null,
                width: vertical ? double.infinity : crossTile,
                height: vertical ? crossTile : double.infinity,
                selected: selected,
                cropMode: selected && _stitchCropMode,
                accent: home.actionCollageColor,
                onTap: () => setState(() {
                  _selectedStitchIndex = selected ? null : index;
                  _stitchTool = _StitchTool.none;
                  _stitchCropMode = false;
                }),
                onTransformChanged: (t) =>
                    ref.read(stitchProvider.notifier).setTransformAt(index, t),
              );
              return vertical
                  ? SizedBox(width: double.infinity, height: crossTile, child: tile)
                  : SizedBox(width: crossTile, height: double.infinity, child: tile);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStitchItemToolbar(StitchProject project, EditorHomeTheme home) {
    final index = _selectedStitchIndex!;
    final vertical = project.direction == StitchDirection.vertical;
    if (_stitchTool == _StitchTool.itemFilter) {
      return _buildStitchItemFilterPanel(project, home, index);
    }
    return Container(
      color: Colors.black,
      height: 64,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            _CellToolButton(
              icon: vertical ? Icons.arrow_upward : Icons.arrow_back,
              label: 'Move up',
              onTap: index > 0
                  ? () {
                      ref.read(stitchProvider.notifier).swap(index, index - 1);
                      setState(() => _selectedStitchIndex = index - 1);
                    }
                  : () {},
            ),
            _CellToolButton(
              icon: vertical ? Icons.arrow_downward : Icons.arrow_forward,
              label: 'Move down',
              onTap: index < project.imagePaths.length - 1
                  ? () {
                      ref.read(stitchProvider.notifier).swap(index, index + 1);
                      setState(() => _selectedStitchIndex = index + 1);
                    }
                  : () {},
            ),
            _CellToolButton(
              icon: Icons.crop,
              label: 'Crop',
              active: _stitchCropMode,
              accent: home.actionCollageColor,
              onTap: () => setState(() => _stitchCropMode = !_stitchCropMode),
            ),
            _CellToolButton(
              icon: Icons.rotate_right,
              label: 'Rotate',
              onTap: () {
                final t = project.transforms[index];
                ref
                    .read(stitchProvider.notifier)
                    .setTransformAt(index, t.rotatedClockwise());
              },
            ),
            _CellToolButton(
              icon: Icons.flip,
              label: 'Flip H',
              onTap: () {
                final t = project.transforms[index];
                ref
                    .read(stitchProvider.notifier)
                    .setTransformAt(index, t.copyWith(flipH: !t.flipH));
              },
            ),
            _CellToolButton(
              icon: Icons.image_outlined,
              label: 'Replace',
              onTap: () => unawaited(_replaceStitchImage(index)),
            ),
            _CellToolButton(
              icon: Icons.filter_vintage_outlined,
              label: 'Filter',
              active: project.filterIds.length > index &&
                  project.filterIds[index] != null,
              accent: home.actionCollageColor,
              onTap: () =>
                  setState(() => _stitchTool = _StitchTool.itemFilter),
            ),
            _CellToolButton(
              icon: Icons.delete_outline,
              label: 'Delete',
              onTap: () {
                ref.read(stitchProvider.notifier).removeAt(index);
                setState(() {
                  _selectedStitchIndex = null;
                  _stitchCropMode = false;
                });
              },
            ),
            _CellToolButton(
              icon: Icons.close,
              label: 'Done',
              onTap: () => setState(() {
                _selectedStitchIndex = null;
                _stitchCropMode = false;
              }),
            ),
          ],
        ),
      ),
    );
  }

  /// Quick filter-preset strip for the selected stitch item — swatches,
  /// not the full Adjust-sliders panel, matching the "quick option" tone
  /// of the rest of this toolbar.
  Widget _buildStitchItemFilterPanel(
    StitchProject project,
    EditorHomeTheme home,
    int index,
  ) {
    final currentId = index < project.filterIds.length
        ? project.filterIds[index]
        : null;
    return Container(
      color: Colors.black,
      height: 112,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAdjustPanelHeader(
            'Filter',
            home.actionCollageColor,
            () => setState(() => _stitchTool = _StitchTool.none),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: FilterCatalog.filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final spec = FilterCatalog.filters[i];
                final filterId = spec.id == 'original' ? null : spec.id;
                final selected = currentId == filterId;
                return GestureDetector(
                  onTap: () => ref
                      .read(stitchProvider.notifier)
                      .setFilterAt(index, filterId),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: spec.thumbnail,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? home.actionCollageColor
                                : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        spec.name,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                        ),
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

  Widget _buildStitchAdjustPanel(StitchProject project, EditorHomeTheme home) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAdjustPanelHeader(
            'Adjust',
            home.actionCollageColor,
            () => setState(() => _stitchTool = _StitchTool.none),
          ),
          Row(
            children: [
              const Icon(Icons.border_all, color: Colors.white70, size: 16),
              const SizedBox(width: 6),
              const Text(
                'Gap',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
              Expanded(
                child: Slider(
                  value: project.spacing,
                  min: 0,
                  max: 40,
                  activeColor: home.actionCollageColor,
                  onChanged: (v) =>
                      ref.read(stitchProvider.notifier).setSpacing(v),
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Icon(
                Icons.crop_free_outlined,
                color: Colors.white70,
                size: 16,
              ),
              const SizedBox(width: 6),
              const Text(
                'Margin',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
              Expanded(
                child: Slider(
                  value: project.outerMargin,
                  min: 0,
                  max: 60,
                  activeColor: home.actionCollageColor,
                  onChanged: (v) =>
                      ref.read(stitchProvider.notifier).setOuterMargin(v),
                ),
              ),
            ],
          ),
          Row(
            children: [
              for (final mode in StitchBackgroundMode.values)
                Expanded(
                  child: GestureDetector(
                    onTap: () => ref
                        .read(stitchProvider.notifier)
                        .setBackgroundMode(mode),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: project.backgroundMode == mode
                            ? home.actionCollageColor.withValues(alpha: 0.2)
                            : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: project.backgroundMode == mode
                              ? home.actionCollageColor
                              : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        switch (mode) {
                          StitchBackgroundMode.solid => 'Solid',
                          StitchBackgroundMode.gradient => 'Gradient',
                          StitchBackgroundMode.blur => 'Blur',
                        },
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: project.backgroundMode == mode
                              ? home.actionCollageColor
                              : Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (project.backgroundMode == StitchBackgroundMode.solid)
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _kBackgroundSwatches.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final argb = _kBackgroundSwatches[index];
                  final selected = argb == project.backgroundColor;
                  return GestureDetector(
                    onTap: () => ref
                        .read(stitchProvider.notifier)
                        .setBackgroundColor(argb),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? home.actionCollageColor
                              : Colors.white24,
                          width: selected ? 2 : 1,
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else if (project.backgroundMode == StitchBackgroundMode.gradient)
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _kBackgroundSwatches.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final argb = _kBackgroundSwatches[index];
                  // Pairs each swatch with the NEXT one in the palette as
                  // the gradient's second stop — a quick one-tap pick
                  // instead of two separate pickers for start/end.
                  final nextArgb = _kBackgroundSwatches[
                      (index + 1) % _kBackgroundSwatches.length];
                  final selected =
                      project.gradientColors.length == 2 &&
                      project.gradientColors[0] == argb &&
                      project.gradientColors[1] == nextArgb;
                  return GestureDetector(
                    onTap: () => ref
                        .read(stitchProvider.notifier)
                        .setGradientColors(argb, nextArgb),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(argb), Color(nextArgb)],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? home.actionCollageColor
                              : Colors.white24,
                          width: selected ? 2 : 1,
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else
            const Text(
              'Uses the first photo, blurred, as the backdrop.',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
        ],
      ),
    );
  }

  Widget _buildStitchBottomBar(EditorHomeTheme home) {
    final project = ref.watch(stitchProvider);
    final vertical = project?.direction != StitchDirection.horizontal;

    Widget button(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool active = false,
    }) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: active ? home.actionCollageColor : Colors.white70,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? home.actionCollageColor : Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Row(
        children: [
          button(
            Icons.add_photo_alternate_outlined,
            'Add photos',
            () => unawaited(_addStitchImages()),
          ),
          button(
            vertical ? Icons.view_agenda_outlined : Icons.view_week_outlined,
            vertical ? 'Vertical' : 'Horizontal',
            () => ref
                .read(stitchProvider.notifier)
                .setDirection(
                  vertical
                      ? StitchDirection.horizontal
                      : StitchDirection.vertical,
                ),
          ),
          button(
            Icons.tune,
            'Adjust',
            () => setState(() {
              _stitchTool = _stitchTool == _StitchTool.adjust
                  ? _StitchTool.none
                  : _StitchTool.adjust;
              _selectedStitchIndex = null;
            }),
            active: _stitchTool == _StitchTool.adjust,
          ),
          button(
            Icons.auto_awesome_motion,
            'Blend',
            () => setState(() {
              _stitchTool = _stitchTool == _StitchTool.blend
                  ? _StitchTool.none
                  : _StitchTool.blend;
              _selectedStitchIndex = null;
            }),
            active: _stitchTool == _StitchTool.blend,
          ),
          button(
            Icons.swap_vert,
            'Reorder',
            (project?.imagePaths.length ?? 0) < 2
                ? () {}
                : () => unawaited(_showStitchReorderSheet()),
          ),
        ],
      ),
    );
  }

  Widget _buildStitchBlendPanel(StitchProject project, EditorHomeTheme home) {
    const presets = <(StitchBlendPreset, String, List<Color>)>[
      (StitchBlendPreset.basic, 'BASIC', [Color(0xFFFFFFFF), Color(0xFFE5E5E5)]),
      (StitchBlendPreset.comic, 'COMIC', [Color(0xFF111111), Color(0xFF444444)]),
      (StitchBlendPreset.rgb, 'RGB', [Color(0xFFFF0040), Color(0xFF00E5FF)]),
      (StitchBlendPreset.heart, 'HEART', [Color(0xFFFF6B9D), Color(0xFFFFC2D1)]),
      (StitchBlendPreset.star01, 'STAR 01', [Color(0xFFFFD700), Color(0xFFFF8C00)]),
      (StitchBlendPreset.star02, 'STAR 02', [Color(0xFF7C3AED), Color(0xFF22D3EE)]),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAdjustPanelHeader(
            'Blend',
            home.actionCollageColor,
            () => setState(() => _stitchTool = _StitchTool.none),
          ),
          Row(
            children: [
              const Icon(Icons.tonality, color: Colors.white70, size: 16),
              const SizedBox(width: 6),
              const Text(
                'Intensity',
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
              Expanded(
                child: Slider(
                  value: project.blendIntensity,
                  min: 0,
                  max: 1,
                  activeColor: home.actionCollageColor,
                  onChanged: (v) =>
                      ref.read(stitchProvider.notifier).setBlendIntensity(v),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: presets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final (preset, label, colors) = presets[index];
                final selected = project.blendPreset == preset;
                return GestureDetector(
                  onTap: () =>
                      ref.read(stitchProvider.notifier).setBlendPreset(preset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: colors),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected
                                ? home.actionCollageColor
                                : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: TextStyle(
                          color: selected
                              ? home.actionCollageColor
                              : Colors.white70,
                          fontSize: 10,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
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

  Widget _buildCanvas(CollageProject project, EditorHomeTheme home) {
    final look = project.filter.toPreviewLook(
      filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
    );
    // Doodle gets exclusive touch while its tool is active — cells and the
    // text/sticker overlay stop intercepting touches so a stroke drawn
    // over them isn't swallowed by their own drag/tap gestures.
    final doodleActive = _tool == _CollageTool.doodle;

    return Center(
      child: AspectRatio(
        aspectRatio: project.canvasRatio,
        child: Container(
          margin: const EdgeInsets.all(12),
          color: Color(project.backgroundColor),
          child: _OptionalColorFilter(
            matrix: look.colorMatrix(),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final canvasSize = Size(w, h);
                return GestureDetector(
                  // Tapping empty canvas space (not caught by any cell/
                  // text/sticker's own tap handler) deselects everything —
                  // same behavior as the freestyle canvas's own empty-tap
                  // handler.
                  onTap: () => setState(() {
                    _selectedCell = null;
                    _swapSourceCell = null;
                    _selectedOverlayTextId = null;
                    _selectedOverlayStickerId = null;
                  }),
                  child: Stack(
                  key: _collageCanvasKey,
                  children: [
                    IgnorePointer(
                      ignoring: doodleActive,
                      child: Stack(
                        children: [
                          for (var i = 0; i < project.layout.cells.length; i++)
                            _CollageCellTile(
                              index: i,
                              allCells: project.layout.cells,
                              canvasKey: _collageCanvasKey,
                              cell: project.layout.cells[i],
                              width: w,
                              height: h,
                              spacing: project.spacing,
                              outerSpacing: project.outerSpacing,
                              cornerRadius: project.cornerRadius,
                              imagePath: project.imagePaths[i],
                              transform: project.transforms[i],
                              cellFilter: project.cellFilterAt(i),
                              accent: home.actionCollageColor,
                              selected: _selectedCell == i,
                              swapPending: _swapSourceCell == i,
                              isDragHoverTarget: _dragHoverTarget == i,
                              onTap: () =>
                                  _onCellTap(i, project.imagePaths[i] != null),
                              onTransformChanged: (t) => ref
                                  .read(collageProvider.notifier)
                                  .setTransformAt(i, t),
                              onDragHover: (target) =>
                                  setState(() => _dragHoverTarget = target),
                              onSwapTo: (target) {
                                ref
                                    .read(collageProvider.notifier)
                                    .swapCells(i, target);
                                setState(() => _dragHoverTarget = null);
                              },
                            ),
                        ],
                      ),
                    ),
                    // Doodle layer — only takes gestures while its tool is
                    // open; passes through to the cells underneath
                    // otherwise.
                    IgnorePointer(
                      ignoring: !doodleActive,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (details) => _startOverlayDoodleStroke(
                          details.localPosition.dx / w,
                          details.localPosition.dy / h,
                        ),
                        onPanUpdate: (details) => _continueOverlayDoodleStroke(
                          details.localPosition.dx / w,
                          details.localPosition.dy / h,
                        ),
                        child: CustomPaint(
                          size: canvasSize,
                          painter: _CollageDoodlePainter(project.doodleStrokes),
                        ),
                      ),
                    ),
                    for (final layer in project.stickerLayers)
                      IgnorePointer(
                        ignoring: doodleActive,
                        child: TransformableStickerLayer(
                          key: ValueKey('overlay-sticker-${layer.id}'),
                          layer: layer,
                          canvasSize: canvasSize,
                          canvasKey: _collageCanvasKey,
                          isSelected: _selectedOverlayStickerId == layer.id,
                          onTap: () => setState(
                            () => _selectedOverlayStickerId = layer.id,
                          ),
                          onUpdateLayer: (updated) => ref
                              .read(collageProvider.notifier)
                              .updateOverlaySticker(updated),
                          playbackPositionMs:
                              layer.timelineStartMs +
                              layer.inAnimationDurationMs,
                        ),
                      ),
                    for (final layer in project.textLayers)
                      IgnorePointer(
                        ignoring: doodleActive,
                        child: TransformableTextLayer(
                          key: ValueKey('overlay-text-${layer.id}'),
                          // While this exact layer is being edited, show
                          // the composer's live keystrokes instead of the
                          // still-unconfirmed old text underneath it.
                          layer: _liveTextPreview?.id == layer.id
                              ? layer.copyWith(text: _liveTextPreview!.text)
                              : layer,
                          canvasSize: canvasSize,
                          canvasKey: _collageCanvasKey,
                          isSelected:
                              !_textComposerOpen &&
                              _selectedOverlayTextId == layer.id,
                          onTap: () =>
                              setState(() => _selectedOverlayTextId = layer.id),
                          onDelete: () {
                            ref
                                .read(collageProvider.notifier)
                                .removeText(layer.id);
                            setState(() {
                              if (_selectedOverlayTextId == layer.id) {
                                _selectedOverlayTextId = null;
                              }
                            });
                          },
                          onUpdateLayer: (updated) => ref
                              .read(collageProvider.notifier)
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
                              color: _parseOverlayHexColor(
                                _liveTextPreview!.color,
                              ),
                              fontSize: _liveTextPreview!.fontSize.toDouble(),
                            ),
                          ),
                        ),
                      ),
                  ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCellToolbar(CollageProject project, EditorHomeTheme home) {
    final index = _selectedCell!;
    return Container(
      color: Colors.black,
      height: 64,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            _CellToolButton(
              icon: Icons.rotate_right,
              label: 'Rotate',
              onTap: () =>
                  ref.read(collageProvider.notifier).rotateCell(index),
            ),
            _CellToolButton(
              icon: Icons.flip,
              label: 'Flip H',
              onTap: () =>
                  ref.read(collageProvider.notifier).flipCellH(index),
            ),
            _CellToolButton(
              icon: Icons.flip,
              label: 'Flip V',
              iconTurns: 1,
              onTap: () =>
                  ref.read(collageProvider.notifier).flipCellV(index),
            ),
            _CellToolButton(
              icon: Icons.face_retouching_natural,
              label: project.transforms[index].userAdjusted
                  ? 'Reset Fit'
                  : 'Auto Fit',
              active: !project.transforms[index].userAdjusted,
              accent: home.actionCollageColor,
              onTap: () =>
                  unawaited(ref.read(collageProvider.notifier).autoCenterFace(index)),
            ),
            _CellToolButton(
              icon: Icons.filter_vintage_outlined,
              label: 'Filter',
              active: project.cellFilterAt(index) != ClipFilterState.identity,
              accent: home.actionCollageColor,
              onTap: () => setState(() => _editingCellFilter = true),
            ),
            _CellToolButton(
              icon: Icons.swap_horiz,
              label: _swapSourceCell == index ? 'Tap target' : 'Swap',
              active: _swapSourceCell == index,
              accent: home.actionCollageColor,
              onTap: () => setState(
                () =>
                    _swapSourceCell = _swapSourceCell == index ? null : index,
              ),
            ),
            _CellToolButton(
              icon: Icons.image_outlined,
              label: 'Replace',
              onTap: () => unawaited(_pickImageFor(index)),
            ),
            _CellToolButton(
              icon: Icons.delete_outline,
              label: 'Delete',
              onTap: () {
                ref.read(collageProvider.notifier).removeImageAt(index);
                setState(() {
                  _selectedCell = null;
                  _swapSourceCell = null;
                });
              },
            ),
            _CellToolButton(
              icon: Icons.close,
              label: 'Done',
              onTap: () => setState(() {
                _selectedCell = null;
                _swapSourceCell = null;
                _editingCellFilter = false;
              }),
            ),
          ],
        ),
      ),
    );
  }

  /// Font/color/bold/italic/underline/stroke/shadow/alignment for the
  /// selected text overlay — same [EditorTextStylePanel] the photo editor
  /// uses, reused as-is, so collage text isn't limited to just move/pinch
  /// and raw content edits the way it was before.
  Widget _buildOverlayTextStylePanel(CollageProject project) {
    final selectedId = _selectedOverlayTextId;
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
      ref.read(collageProvider.notifier).updateText(next);
    }

    return EditorTextStylePanel(
      layer: selected,
      onConfirm: () => setState(() => _selectedOverlayTextId = null),
      onBack: () => setState(() => _selectedOverlayTextId = null),
      onEditText: () => unawaited(_editOverlayText(selected)),
      onDelete: () {
        ref.read(collageProvider.notifier).removeText(selected.id);
        setState(() => _selectedOverlayTextId = null);
      },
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
    );
  }

  Widget _buildToolPanel(CollageProject project, EditorHomeTheme home) {
    switch (_tool) {
      case _CollageTool.gallery:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildAdjustPanelHeader(
              'Gallery (${project.imagePaths.where((p) => p != null).length}/20)',
              home.actionCollageColor,
              () => setState(() => _tool = _CollageTool.none),
            ),
            Expanded(
              child: AlbumGalleryPanel(
                filter: AlbumMediaFilter.photo,
                onVideoSelected: (_) {},
                onPhotoSelected: (asset) => unawaited(_addGalleryAsset(asset)),
              ),
            ),
          ],
        );
      case _CollageTool.filter:
        return EditorFilterPanel(
          state: project.filter,
          onChanged: (next) =>
              ref.read(collageProvider.notifier).updateFilter(next),
          onConfirm: () => setState(() => _tool = _CollageTool.none),
        );
      case _CollageTool.sticker:
        return EditorEmojiBrowser(
          stickers: kEmojiStickers,
          recentlyUsed: const [],
          onStickerSelected: (sticker) => _addOverlayEmoji(sticker.source),
        );
      case _CollageTool.doodle:
        return _buildDoodlePanel(home);
      case _CollageTool.text:
        // No panel of its own — Text opens the composer dialog directly
        // (see the toolbar button) and immediately drops back to `none`.
        return const SizedBox.shrink();
      case _CollageTool.theme:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildAdjustPanelHeader(
                'Theme',
                home.actionCollageColor,
                () => setState(() => _tool = _CollageTool.none),
              ),
              Expanded(
                child: _buildThemeChips(
                  home,
                  onPick: (theme) =>
                      ref.read(collageProvider.notifier).applyTheme(theme),
                ),
              ),
            ],
          ),
        );
      case _CollageTool.layout:
        // Dynamically filter layouts to the active photo count (1, 2, 3, 4, 5+)
        // so adding or deleting photos immediately updates available frames.
        final filledCount = project.imagePaths.where((p) => p != null).length;
        final targetCount =
            filledCount > 0 ? filledCount : project.layout.cellCount;
        final matchingLayouts = collageLayoutsForCount(targetCount);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildAdjustPanelHeader(
                'Layout',
                home.actionCollageColor,
                () => setState(() => _tool = _CollageTool.none),
                extraAction: project.imagePaths.any((p) => p != null)
                    ? TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        onPressed: () async {
                          final changed = await ref
                              .read(collageProvider.notifier)
                              .suggestLayout();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                changed
                                    ? 'Switched to a better-fitting layout.'
                                    : 'Current layout already fits best.',
                              ),
                            ),
                          );
                        },
                        icon: Icon(
                          Icons.auto_awesome,
                          color: home.actionCollageColor,
                          size: 16,
                        ),
                        label: Text(
                          'Suggest',
                          style: TextStyle(
                            color: home.actionCollageColor,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 56,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: matchingLayouts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final layout = matchingLayouts[index];
                    final selected = layout.id == project.layout.id;
                    return GestureDetector(
                      onTap: () =>
                          ref.read(collageProvider.notifier).setLayout(layout),
                      child: Container(
                        width: 56,
                        height: 56,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? home.actionCollageColor
                                : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: _LayoutThumbnail(layout: layout),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      case _CollageTool.ratio:
        return Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final ratio in kCollageCanvasRatios)
                GestureDetector(
                  onTap: () => ref
                      .read(collageProvider.notifier)
                      .setCanvasRatio(ratio.ratio),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: ratio.ratio == project.canvasRatio
                            ? home.actionCollageColor
                            : Colors.white24,
                        width: ratio.ratio == project.canvasRatio ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      ratio.label,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        );
      case _CollageTool.adjust:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildAdjustPanelHeader(
                'Adjust',
                home.actionCollageColor,
                () => setState(() => _tool = _CollageTool.none),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _CornerToggleButton(
                    label: 'Square',
                    icon: Icons.crop_square,
                    selected: project.cornerRadius == 0,
                    accent: home.actionCollageColor,
                    onTap: () =>
                        ref.read(collageProvider.notifier).setCornerRadius(0),
                  ),
                  const SizedBox(width: 10),
                  _CornerToggleButton(
                    label: 'Curve',
                    icon: Icons.rounded_corner,
                    selected: project.cornerRadius > 0,
                    accent: home.actionCollageColor,
                    onTap: () => ref
                        .read(collageProvider.notifier)
                        .setCornerRadius(
                          project.cornerRadius > 0 ? project.cornerRadius : 20,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _buildSliderRow(
                // Inner border — gap BETWEEN photos.
                icon: Icons.border_all,
                value: project.spacing,
                max: 40,
                onChanged: (v) =>
                    ref.read(collageProvider.notifier).setSpacing(v),
                color: home.actionCollageColor,
              ),
              _buildSliderRow(
                // Outer border — margin from the canvas edge to the grid,
                // independent of the inner gap above.
                icon: Icons.crop_free,
                value: project.outerSpacing,
                max: 80,
                onChanged: (v) =>
                    ref.read(collageProvider.notifier).setOuterSpacing(v),
                color: home.actionCollageColor,
              ),
              _buildSliderRow(
                icon: Icons.rounded_corner,
                value: project.cornerRadius,
                max: 60,
                onChanged: (v) =>
                    ref.read(collageProvider.notifier).setCornerRadius(v),
                color: home.actionCollageColor,
              ),
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _kBackgroundSwatches.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final argb = _kBackgroundSwatches[index];
                    final selected = argb == project.backgroundColor;
                    return GestureDetector(
                      onTap: () => ref
                          .read(collageProvider.notifier)
                          .setBackgroundColor(argb),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(argb),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? home.actionCollageColor
                                : Colors.white24,
                            width: selected ? 2 : 1,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      case _CollageTool.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildDoodlePanel(EditorHomeTheme home) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAdjustPanelHeader(
            'Doodle',
            home.actionCollageColor,
            () => setState(() {
              _tool = _CollageTool.none;
              _freestyleTool = _FreestyleTool.none;
            }),
          ),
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
          IgnorePointer(
            ignoring: _doodleEraser,
            child: Opacity(
              opacity: _doodleEraser ? 0.35 : 1.0,
              child: SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _kCollageDoodleColors.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final argb = _kCollageDoodleColors[index];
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
                onPressed: () => _mode == CollageMode.freestyle
                    ? ref
                          .read(freestyleProvider.notifier)
                          .undoLastDoodleStroke()
                    : ref.read(collageProvider.notifier).undoLastDoodleStroke(),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.white70),
                tooltip: 'Clear',
                onPressed: () => _mode == CollageMode.freestyle
                    ? ref.read(freestyleProvider.notifier).clearDoodle()
                    : ref.read(collageProvider.notifier).clearDoodle(),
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
          color: selected ? Colors.white.withValues(alpha: 0.12) : null,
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

  Widget _buildThemeChips(
    EditorHomeTheme home, {
    required ValueChanged<CollageThemeSpec> onPick,
  }) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      itemCount: CollageThemeCatalog.themes.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) {
        final theme = CollageThemeCatalog.themes[index];
        return GestureDetector(
          onTap: () => onPick(theme),
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Color(theme.backgroundColor),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: home.actionCollageColor),
                  ),
                  child: Center(
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius:
                            BorderRadius.circular(theme.cornerRadius / 4),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  theme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: home.actionCollageColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAdjustPanelHeader(
    String title,
    Color accent,
    VoidCallback onDone, {
    Widget? extraAction,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          const Spacer(),
          if (extraAction != null) ...[
            extraAction,
            const SizedBox(width: 4),
          ],
          TextButton.icon(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            onPressed: onDone,
            icon: Icon(Icons.check, color: accent, size: 18),
            label: Text('OK', style: TextStyle(color: accent, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildSliderRow({
    required IconData icon,
    required double value,
    required double max,
    required ValueChanged<double> onChanged,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, color: Colors.white54, size: 16),
        Expanded(
          child: Slider(
            value: value,
            min: 0,
            max: max,
            activeColor: color,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomToolbar(EditorHomeTheme home) {
    Widget button(
      IconData icon,
      String label, {
      required bool active,
      required VoidCallback onTap,
    }) {
      return SizedBox(
        width: 72,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: active ? home.actionCollageColor : Colors.white70,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? home.actionCollageColor : Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    void toggle(_CollageTool tool) {
      final active = _tool == tool;
      setState(() {
        _tool = active ? _CollageTool.none : tool;
        _selectedCell = null;
        _swapSourceCell = null;
        _selectedOverlayTextId = null;
        _selectedOverlayStickerId = null;
      });
    }

    return Container(
      color: Colors.black,
      // Fades the right edge so it's visually obvious more tools sit
      // off-screen — without this there's no hint the row even scrolls.
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                button(
                  Icons.photo_library_outlined,
                  'Gallery',
                  active: _tool == _CollageTool.gallery,
                  onTap: () => toggle(_CollageTool.gallery),
                ),
                button(
                  Icons.grid_view_rounded,
                  'Layout',
                  active: _tool == _CollageTool.layout,
                  onTap: () => toggle(_CollageTool.layout),
                ),
                button(
                  Icons.style_outlined,
                  'Theme',
                  active: _tool == _CollageTool.theme,
                  onTap: () => toggle(_CollageTool.theme),
                ),
                button(
                  Icons.auto_awesome_mosaic_outlined,
                  'Smart Order',
                  active: false,
                  onTap: () => unawaited(_suggestContentOrder()),
                ),
                button(
                  Icons.palette_outlined,
                  'Harmonize',
                  active: false,
                  onTap: () => unawaited(_harmonizeColors()),
                ),
                button(
                  Icons.subtitles_outlined,
                  'Captions',
                  active: false,
                  onTap: () => unawaited(_addSmartCaptions()),
                ),
                if (ref
                        .watch(collageProvider)
                        ?.textLayers
                        .any((l) => l.isCaption) ??
                    false)
                  button(
                    Icons.subtitles_off_outlined,
                    'Clear Captions',
                    active: false,
                    onTap: () {
                      final removed =
                          ref.read(collageProvider.notifier).clearCaptions();
                      setState(() => _selectedOverlayTextId = null);
                      if (removed > 0 && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$removed captions removed.'),
                          ),
                        );
                      }
                    },
                  ),
                button(
                  Icons.auto_stories_outlined,
                  'AI Story',
                  active: false,
                  onTap: () => unawaited(_addAiStory()),
                ),
                button(
                  Icons.tune,
                  'Adjust',
                  active: _tool == _CollageTool.adjust,
                  onTap: () => toggle(_CollageTool.adjust),
                ),
                button(
                  Icons.aspect_ratio,
                  'Ratio',
                  active: _tool == _CollageTool.ratio,
                  onTap: () => toggle(_CollageTool.ratio),
                ),
                // Same tools the photo editor offers, reused as-is here for a
                // filter/text/sticker/doodle overlay drawn over the WHOLE grid.
                button(
                  Icons.filter_vintage_outlined,
                  'Filter',
                  active: _tool == _CollageTool.filter,
                  onTap: () => toggle(_CollageTool.filter),
                ),
                button(
                  Icons.text_fields,
                  'Text',
                  active: _tool == _CollageTool.text,
                  onTap: () {
                    setState(() {
                      _selectedCell = null;
                      _swapSourceCell = null;
                    });
                    unawaited(_addOverlayText());
                  },
                ),
                button(
                  Icons.emoji_emotions_outlined,
                  'Sticker',
                  active: _tool == _CollageTool.sticker,
                  onTap: () => toggle(_CollageTool.sticker),
                ),
                button(
                  Icons.brush_outlined,
                  'Doodle',
                  active: _tool == _CollageTool.doodle,
                  onTap: () => toggle(_CollageTool.doodle),
                ),
                // Reserved empty space so the "scroll for more" chevron
                // badge below never sits on top of the last real button —
                // still visible here even once scrolled all the way.
                const SizedBox(width: 36),
              ],
            ),
          ),
          // A fade to black here is invisible — the toolbar itself is
          // already pure black — so the "more tools this way" hint is an
          // actual chevron badge instead, impossible to miss regardless of
          // background.
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerToggleButton extends StatelessWidget {
  const _CornerToggleButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? accent : Colors.white24,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? accent : Colors.white70),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? accent : Colors.white70,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single freely-positioned photo on the freestyle canvas — drag to move,
/// pinch to resize, two-finger twist to rotate.
class _FreestyleItemTile extends StatefulWidget {
  const _FreestyleItemTile({
    required super.key,
    required this.item,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.minSide,
    required this.accent,
    required this.selected,
    required this.onTap,
    required this.onDragStart,
    required this.onChanged,
    required this.onDelete,
    required this.canvasKey,
    this.onGestureEnd,
    this.cropMode = false,
    this.onCropChanged,
    this.cutoutMode = false,
    this.eraseWidth = 40.0,
    this.onEraseStart,
    this.onErasePoint,
  });

  final FreestyleItem item;
  final double canvasWidth;
  final double canvasHeight;
  final double minSide;

  /// Key on the ancestor canvas Stack — the resize/rotate handle converts
  /// its drag's GLOBAL position into this Stack's local space via it (same
  /// `globalToLocal` pattern as TransformableTextLayer/StickerLayer),
  /// instead of mixing global screen coordinates with the item's
  /// canvas-local center, which is what made the handle feel broken/dead.
  final GlobalKey canvasKey;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  /// Fired once at the start of a move/resize/rotate gesture, before the
  /// first [onChanged] tick — lets the host record a single undo step for
  /// the whole gesture instead of one per frame.
  final VoidCallback onDragStart;

  /// Fired when the move/crop/erase scale gesture ends or is cancelled.
  final VoidCallback? onGestureEnd;

  /// Reports the item's new (cx, cy, sizeFraction, rotation).
  final void Function(
    double cx,
    double cy,
    double sizeFraction,
    double rotation,
  )
  onChanged;

  /// Fired by the selected-state corner "X" button.
  final VoidCallback onDelete;

  /// While true, the body gesture pans/zooms the crop (see
  /// [onCropChanged]) instead of moving/resizing the item — entered via
  /// the Crop tool in the contextual toolbar.
  final bool cropMode;

  /// Reports the item's new (cropZoom, cropPanX, cropPanY).
  final void Function(double zoom, double panX, double panY)? onCropChanged;

  /// While true, the body gesture draws an eraser stroke (manual
  /// background removal — see [FreestyleItem.eraseStrokes]) instead of
  /// moving the item — entered via the Cutout tool.
  final bool cutoutMode;
  final double eraseWidth;

  /// Fired once at the start of an erase stroke (records one undo step
  /// for the whole stroke, same pattern as [onDragStart]).
  final VoidCallback? onEraseStart;

  /// Reports a new point (normalized 0..1 against the item's own box,
  /// top-left origin) to append to the in-progress erase stroke.
  final void Function(double x, double y)? onErasePoint;

  @override
  State<_FreestyleItemTile> createState() => _FreestyleItemTileState();
}

class _FreestyleItemTileState extends State<_FreestyleItemTile> {
  FreestyleItem? _moveGestureBase;
  Offset _moveStartFocal = Offset.zero;
  FreestyleItem? _cropGestureBase;
  Offset _cropPanAccum = Offset.zero;

  /// Converts a GLOBAL point into [widget.canvasKey]'s own local
  /// coordinate space — same helper as TransformableTextLayer/
  /// StickerLayer. Falls back to the raw global point if the canvas
  /// hasn't been laid out yet.
  Offset _resolveLocalPoint(Offset global) {
    final renderObject = widget.canvasKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return global;
    return renderObject.globalToLocal(global);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    // boxW/boxH — a real crop ratio (item.cropAspect) reshapes the box
    // into a rectangle instead of forcing it square, matching InShot's
    // actual crop rectangle instead of a pan/zoom-only square.
    final boxW = item.sizeFraction * widget.minSide;
    final boxH = item.cropAspect != null ? boxW / item.cropAspect! : boxW;
    // Corner handles sit just outside the image box so they stay reachable
    // even when the box is small.
    const handleSize = 28.0;
    // Each handle's actual touch target is bigger than its visible circle
    // (see _kHandleHitSize below) so it's easy to land on first touch.

    final flipTransform = Matrix4.diagonal3Values(
      item.flipH ? -1.0 : 1.0,
      item.flipV ? -1.0 : 1.0,
      1.0,
    );

    // Crop uses the exact same "scale + fractional-translate, clipped"
    // trick as the grid collage's cell crop (see _CollageCellTile) instead
    // of a different implementation — only the inputs (cropZoom/
    // cropPanX/cropPanY) are freestyle-item-specific. Cutout (manual
    // eraser) needs the real decoded image to punch transparent holes in,
    // so items with erase strokes take a different, heavier render path —
    // everything else stays on the cheap Image.file widget path.
    final imageContent = item.eraseStrokes.isNotEmpty
        ? _FreestyleCutoutCanvas(item: item, boxW: boxW, boxH: boxH)
        : item.cropEnabled
        ? ClipRect(
            child: Transform.scale(
              scale: item.cropZoom,
              child: FractionalTranslation(
                translation: Offset(
                  item.cropPanX * (1 - 1 / item.cropZoom) / 2,
                  item.cropPanY * (1 - 1 / item.cropZoom) / 2,
                ),
                child: Image.file(
                  File(item.imagePath),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  // Zoomed crops need proportionally more source pixels.
                  cacheWidth: (1200 * item.cropZoom).round().clamp(1200, 4096),
                ),
              ),
            ),
          )
        : Image.file(
            File(item.imagePath),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            cacheWidth: 1200,
          );
    // AI Blend's own per-item opacity + blend mode (stays at the
    // defaults — invisible — in plain Freestyle): both now preview live
    // against whatever's painted beneath (earlier items/canvas), via the
    // same cheap saveLayer-on-paint technique the sticker layer's own
    // blend modes already use — not an export-only effect.
    final featheredContent = item.edgeFeather > 0
        ? ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: item.edgeFeather,
              sigmaY: item.edgeFeather,
            ),
            child: imageContent,
          )
        : imageContent;
    final opacityContent = item.opacity >= 1.0
        ? featheredContent
        : Opacity(opacity: item.opacity, child: featheredContent);
    final blendedContent = item.blendMode == BlendMode.srcOver
        ? opacityContent
        : BlendCompositeLayer(blendMode: item.blendMode, child: opacityContent);

    return Positioned(
      left: item.cx * widget.canvasWidth - boxW / 2,
      top: item.cy * widget.canvasHeight - boxH / 2,
      width: boxW,
      height: boxH,
      child: Transform.rotate(
        angle: item.rotation,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (item.outlineColor != null)
              Positioned(
                left: -item.outlineWidth / 2,
                top: -item.outlineWidth / 2,
                right: -item.outlineWidth / 2,
                bottom: -item.outlineWidth / 2,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(color: Color(item.outlineColor!)),
                  ),
                ),
              ),
            // Body — tap to select; drag to move freely (including
            // partially off-canvas; no boundation, same as every other
            // draggable layer in this app) — or, in crop mode, drag/pinch
            // to pan/zoom the crop instead.
            GestureDetector(
              onTap: widget.onTap,
              onScaleStart: widget.cutoutMode
                  ? (details) {
                      widget.onEraseStart?.call();
                      widget.onErasePoint?.call(
                        details.localFocalPoint.dx / boxW,
                        details.localFocalPoint.dy / boxH,
                      );
                    }
                  : widget.cropMode
                  ? (_) {
                      widget.onDragStart();
                      _cropGestureBase = item;
                      _cropPanAccum = Offset.zero;
                    }
                  : (details) {
                      widget.onDragStart();
                      _moveGestureBase = item;
                      _moveStartFocal = _resolveLocalPoint(details.focalPoint);
                    },
              onScaleUpdate: widget.cutoutMode
                  ? (details) {
                      widget.onErasePoint?.call(
                        details.localFocalPoint.dx / boxW,
                        details.localFocalPoint.dy / boxH,
                      );
                    }
                  : widget.cropMode
                  ? (details) {
                      final base = _cropGestureBase ?? item;
                      _cropPanAccum += details.focalPointDelta;
                      final nextZoom = base.cropZoom * details.scale;
                      final nextPanX =
                          base.cropPanX + _cropPanAccum.dx / (boxW / 2);
                      final nextPanY =
                          base.cropPanY + _cropPanAccum.dy / (boxH / 2);
                      widget.onCropChanged?.call(nextZoom, nextPanX, nextPanY);
                    }
                  : (details) {
                      // Single finger drags to move; a second finger pinches
                      // to resize and twists to rotate — same combined
                      // gesture InShot (and every other photo editor) uses,
                      // and the same fixed-base + canvas-space-delta +
                      // cumulative scale/rotation pattern as
                      // TransformableStickerLayer, reused here instead of
                      // reimplemented. `details.scale`/`details.rotation`
                      // are cumulative since gesture start, so they're
                      // applied directly to the gesture's start values, not
                      // accumulated per tick.
                      final base = _moveGestureBase ?? item;
                      final current = _resolveLocalPoint(details.focalPoint);
                      final delta = current - _moveStartFocal;
                      final nextCx = base.cx + delta.dx / widget.canvasWidth;
                      final nextCy = base.cy + delta.dy / widget.canvasHeight;
                      final nextSize = (base.sizeFraction * details.scale)
                          .clamp(0.08, 2.5);
                      final nextRotation = base.rotation + details.rotation;
                      widget.onChanged(nextCx, nextCy, nextSize, nextRotation);
                    },
              onScaleEnd: (_) {
                _moveGestureBase = null;
                _cropGestureBase = null;
                widget.onGestureEnd?.call();
              },
              child: Container(
                // Explicit box size — a Stack only gives non-positioned
                // children LOOSE constraints, so without this, Image's own
                // BoxFit.contain sizing shrinks the Container to the
                // image's own aspect ratio instead of filling the box.
                // That left the selection border and resize/delete handles
                // (positioned relative to the full box) visually detached
                // from the actually-drawn, smaller image — the root cause
                // of the handle feeling broken/dead.
                width: boxW,
                height: boxH,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: widget.selected ? widget.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Transform(
                  alignment: Alignment.center,
                  transform: flipTransform,
                  child: blendedContent,
                ),
              ),
            ),
            if (item.borderColor != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(item.borderRoundness),
                      border: Border.all(
                        color: Color(item.borderColor!),
                        width: item.borderWidth,
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.selected && !widget.cropMode && !widget.cutoutMode) ...[
              // Close/delete — top-left corner. Hit area (hitSize) is
              // bigger than the visible circle (handleSize) and
              // HitTestBehavior.opaque covers that whole invisible padded
              // square — a 28px visual target was too small/precise to
              // land reliably, which is what made it feel like it needed
              // a long press (really just repeated mis-taps before
              // landing on the exact circle).
              Positioned(
                left: -_kHandleHitSize / 2,
                top: -_kHandleHitSize / 2,
                width: _kHandleHitSize,
                height: _kHandleHitSize,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onDelete,
                  child: Center(
                    child: Container(
                      width: handleSize,
                      height: handleSize,
                      decoration: const BoxDecoration(
                        color: Colors.black87,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),
              // Resize/rotate handle was removed — pinch-to-zoom/rotate
              // directly on the photo (see the body GestureDetector's
              // onScaleUpdate above) already does this reliably; the
              // corner handle was finicky to land on and redundant with
              // that gesture.
            ],
          ],
        ),
      ),
    );
  }
}

/// Renders a freestyle item that has Cutout (manual eraser) strokes —
/// unlike the plain `Image.file` path used by untouched items, this needs
/// the actual decoded `ui.Image` so a `CustomPainter` can punch
/// transparent holes in it via `BlendMode.clear`, same trick as the photo
/// editor's doodle eraser. Kept as its own widget so items with no erase
/// strokes never pay this decode cost.
class _FreestyleCutoutCanvas extends StatefulWidget {
  const _FreestyleCutoutCanvas({
    required this.item,
    required this.boxW,
    required this.boxH,
  });

  final FreestyleItem item;
  final double boxW;
  final double boxH;

  @override
  State<_FreestyleCutoutCanvas> createState() => _FreestyleCutoutCanvasState();
}

/// Applies a 4x5 color matrix only when it isn't the identity, so neutral
/// looks skip the offscreen filter pass entirely.
class _OptionalColorFilter extends StatelessWidget {
  const _OptionalColorFilter({required this.matrix, required this.child});

  final List<double> matrix;
  final Widget child;

  static const _identity = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  @override
  Widget build(BuildContext context) {
    var neutral = matrix.length == 20;
    for (var i = 0; neutral && i < 20; i++) {
      if ((matrix[i] - _identity[i]).abs() > 1e-6) neutral = false;
    }
    if (neutral) return child;
    return ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: child);
  }
}

class _FreestyleCutoutCanvasState extends State<_FreestyleCutoutCanvas> {
  ui.Image? _image;
  String? _loadedPath;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _FreestyleCutoutCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.imagePath != widget.item.imagePath) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  Future<void> _load() async {
    final path = widget.item.imagePath;
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    final previous = _image;
    setState(() {
      _image = frame.image;
      _loadedPath = path;
    });
    previous?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null || _loadedPath != widget.item.imagePath) {
      // Original photo shows while the decode is in flight instead of a
      // blank flash.
      return Image.file(File(widget.item.imagePath), fit: BoxFit.contain);
    }
    return CustomPaint(
      size: Size(widget.boxW, widget.boxH),
      painter: _FreestyleCutoutPainter(image: image, item: widget.item),
    );
  }
}

class _FreestyleCutoutPainter extends CustomPainter {
  _FreestyleCutoutPainter({required this.image, required this.item});

  final ui.Image image;
  final FreestyleItem item;

  @override
  void paint(Canvas canvas, Size size) {
    final boxW = size.width;
    final boxH = size.height;
    final ui.Rect destRect;
    final ui.Rect srcRect;
    if (item.cropEnabled) {
      destRect = Rect.fromLTWH(0, 0, boxW, boxH);
      srcRect = coverFitSrcRect(
        imageWidth: image.width.toDouble(),
        imageHeight: image.height.toDouble(),
        destAspect: boxW / boxH,
        zoom: item.cropZoom,
        panX: item.cropPanX,
        panY: item.cropPanY,
      );
    } else {
      final aspect = image.width / image.height;
      final boxAspect = boxW / boxH;
      final destW = aspect >= boxAspect ? boxW : boxH * aspect;
      final destH = aspect >= boxAspect ? boxW / aspect : boxH;
      destRect = Rect.fromCenter(
        center: Offset(boxW / 2, boxH / 2),
        width: destW,
        height: destH,
      );
      srcRect = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
    }

    canvas.saveLayer(Rect.fromLTWH(0, 0, boxW, boxH), Paint());
    canvas.drawImageRect(image, srcRect, destRect, Paint());
    final scaleX = boxW / 1000.0;
    final scaleY = boxH / 1000.0;
    final strokeScale = math.min(scaleX, scaleY);
    for (final stroke in item.eraseStrokes) {
      if (stroke.points.length < 2) continue;
      final path = Path()
        ..moveTo(stroke.points.first.x * boxW, stroke.points.first.y * boxH);
      for (final point in stroke.points.skip(1)) {
        path.lineTo(point.x * boxW, point.y * boxH);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke.strokeWidth * strokeScale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          // Feathering — blurs the erased shape's own alpha before it
          // clears, so the cutout edge fades out instead of a hard line.
          ..maskFilter = item.eraseFeather > 0
              ? MaskFilter.blur(
                  BlurStyle.normal,
                  item.eraseFeather * strokeScale,
                )
              : null,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FreestyleCutoutPainter oldDelegate) =>
      !identical(oldDelegate.item, item) || oldDelegate.image != image;
}

/// One ratio preset pill in the Crop tool's ratio row.
class _FreestyleRatioChip extends StatelessWidget {
  const _FreestyleRatioChip({
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? accent : Colors.white24,
            width: active ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? accent : Colors.white70,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

/// Compact horizontal thumbnail strip shown below the canvas whenever a
/// collage (grid, freestyle, or AI Blend) has more than one photo — lets
/// the user tap a thumbnail to select that exact cell/item directly,
/// instead of having to tap it on the canvas where overlapping/stacked
/// items make picking the right one error-prone and can accidentally
/// trigger a move/drag gesture instead of a plain selection.
class _ImageThumbnailCarousel extends StatelessWidget {
  const _ImageThumbnailCarousel({
    required this.count,
    required this.thumbnailBuilder,
    required this.isSelected,
    required this.onSelect,
    required this.accent,
  });

  final int count;
  final Widget Function(int index) thumbnailBuilder;
  final bool Function(int index) isSelected;
  final void Function(int index) onSelect;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      color: Colors.black,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final selected = isSelected(index);
          return GestureDetector(
            onTap: () => onSelect(index),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected ? accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: thumbnailBuilder(index),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// AI Blend's compact selection quick-menu — Delete/Duplicate/Bring
/// forward/Send backward in one popup instead of four more buttons
/// competing for space in the primary toolbar row.
class _AiBlendQuickMenuButton extends StatelessWidget {
  const _AiBlendQuickMenuButton({
    required this.onDuplicate,
    required this.onBringForward,
    required this.onSendBackward,
    required this.onDelete,
  });

  final VoidCallback onDuplicate;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More',
      color: const Color(0xFF1C1C1E),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: onDuplicate,
          child: const _AiBlendQuickMenuRow(
            icon: Icons.content_copy_rounded,
            label: 'Duplicate',
          ),
        ),
        PopupMenuItem(
          value: onBringForward,
          child: const _AiBlendQuickMenuRow(
            icon: Icons.flip_to_front_rounded,
            label: 'Bring Forward',
          ),
        ),
        PopupMenuItem(
          value: onSendBackward,
          child: const _AiBlendQuickMenuRow(
            icon: Icons.flip_to_back_rounded,
            label: 'Send Backward',
          ),
        ),
        PopupMenuItem(
          value: onDelete,
          child: const _AiBlendQuickMenuRow(
            icon: Icons.delete_outline,
            label: 'Delete',
            color: Colors.redAccent,
          ),
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.more_horiz_rounded, color: Colors.white70, size: 20),
            SizedBox(height: 4),
            Text('More', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _AiBlendQuickMenuRow extends StatelessWidget {
  const _AiBlendQuickMenuRow({
    required this.icon,
    required this.label,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

class _CellToolButton extends StatelessWidget {
  const _CellToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconTurns = 0,
    this.active = false,
    this.accent,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int iconTurns;
  final bool active;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = active ? (accent ?? Colors.white) : Colors.white70;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        // Fixed width + centered column — every button in the row now
        // takes the same footprint regardless of its label's length, so
        // icons line up consistently and labels never crowd their
        // neighbor (same approach the canvas-level toolbar's own
        // buttons already use). A faint background box (brighter when
        // active) makes the actual tappable area visible at a glance
        // instead of just a floating icon with no boundary.
        width: 64,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? (accent ?? Colors.white).withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RotatedBox(
              quarterTurns: iconTurns,
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// One block in the stitch strip — fixed-size rect (sized by its own
/// natural aspect ratio at the common cross-side, same as the exporter),
/// selectable, with a pan/zoom crop gesture (active only while
/// [cropMode] is on) using exactly [_CollageCellTile]'s own reframe math
/// so live preview matches the exported crop pixel-for-pixel, plus an
/// optional filter preset color wash.
class _StitchItemTile extends StatefulWidget {
  const _StitchItemTile({
    required this.imagePath,
    required this.transform,
    required this.filterId,
    required this.width,
    required this.height,
    required this.selected,
    required this.cropMode,
    required this.accent,
    required this.onTap,
    required this.onTransformChanged,
  });

  final String imagePath;
  final CollageCellTransform transform;
  final String? filterId;
  final double width;
  final double height;
  final bool selected;
  final bool cropMode;
  final Color accent;
  final VoidCallback onTap;
  final ValueChanged<CollageCellTransform> onTransformChanged;

  @override
  State<_StitchItemTile> createState() => _StitchItemTileState();
}

class _StitchItemTileState extends State<_StitchItemTile> {
  CollageCellTransform? _initialTransform;
  Offset _panAccumPx = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final transform = widget.transform;
    Widget image = Transform.rotate(
      angle: transform.quarterTurns * 1.5707963267948966,
      child: Transform.scale(
        scaleX: (transform.flipH ? -1.0 : 1.0) * transform.scale,
        scaleY: (transform.flipV ? -1.0 : 1.0) * transform.scale,
        child: FractionalTranslation(
          translation: Offset(
            transform.panX * (1 - 1 / transform.scale) / 2,
            transform.panY * (1 - 1 / transform.scale) / 2,
          ),
          // cover, not contain — same fill-the-tile look the stitch
          // strip always had; crop's pinch/pan still works the same way
          // on top of it.
          child: Image.file(
            File(widget.imagePath),
            fit: BoxFit.cover,
            cacheWidth: 1200,
          ),
        ),
      ),
    );
    if (widget.filterId != null) {
      final look = ClipFilterState(filterId: widget.filterId!).toPreviewLook(
        filterPresetName: FilterCatalog.presetNameForId(widget.filterId!),
      );
      image = _OptionalColorFilter(
        matrix: look.colorMatrix(),
        child: image,
      );
    }
    return GestureDetector(
      onTap: widget.onTap,
      onScaleStart: widget.cropMode
          ? (_) {
              _initialTransform = widget.transform;
              _panAccumPx = Offset.zero;
            }
          : null,
      onScaleUpdate: widget.cropMode
          ? (details) {
              _panAccumPx += details.focalPointDelta;
              final base = _initialTransform ?? widget.transform;
              // Normalize by the tile's own fixed cross-axis size, not its
              // (possibly infinite, main-axis-stretching) layout width/
              // height — this is purely a drag-sensitivity denominator,
              // not a real layout constraint.
              final normW = widget.width.isFinite ? widget.width : widget.height;
              final normH = widget.height.isFinite ? widget.height : widget.width;
              widget.onTransformChanged(
                base.copyWith(
                  scale: base.scale * details.scale,
                  panX: base.panX + _panAccumPx.dx / (normW / 2),
                  panY: base.panY + _panAccumPx.dy / (normH / 2),
                ),
              );
            }
          : null,
      onScaleEnd: widget.cropMode
          ? (_) {
              _initialTransform = null;
              _panAccumPx = Offset.zero;
            }
          : null,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          border: Border.all(
            color: widget.selected ? widget.accent : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.hardEdge,
        child: image,
      ),
    );
  }
}

class _CollageCellTile extends StatefulWidget {
  const _CollageCellTile({
    required this.index,
    required this.allCells,
    required this.canvasKey,
    required this.cell,
    required this.width,
    required this.height,
    required this.spacing,
    required this.outerSpacing,
    required this.cornerRadius,
    required this.imagePath,
    required this.transform,
    required this.cellFilter,
    required this.accent,
    required this.selected,
    required this.swapPending,
    required this.isDragHoverTarget,
    required this.onTap,
    required this.onTransformChanged,
    required this.onDragHover,
    required this.onSwapTo,
  });

  /// This cell's own index, and every cell in the layout — needed to
  /// hit-test a drag position against each OTHER cell's rect (see
  /// [_CollageCellTileState._cellUnderFinger]).
  final int index;
  final List<CollageCell> allCells;

  /// Key on the ancestor canvas Stack, so a drag's GLOBAL focal point can
  /// be converted into that Stack's own local (0..width, 0..height) space
  /// via its RenderBox — the same pattern used for the photo/video editors'
  /// text/sticker drag (see TransformableTextLayer/StickerLayer).
  final GlobalKey canvasKey;

  final CollageCell cell;
  final double width;
  final double height;
  final double spacing;

  /// Margin from the canvas edge to the grid itself — independent of
  /// [spacing] (the gap BETWEEN cells), so inner/outer borders can differ.
  final double outerSpacing;
  final double cornerRadius;
  final String? imagePath;
  final CollageCellTransform transform;
  final ClipFilterState cellFilter;
  final Color accent;
  final bool selected;
  final bool swapPending;

  /// True while another cell's photo is being drag-swapped onto THIS one.
  final bool isDragHoverTarget;
  final VoidCallback onTap;
  final ValueChanged<CollageCellTransform> onTransformChanged;

  /// Fires as a drag crosses into (or leaves) another cell's rect, so the
  /// parent can highlight that cell as the pending drop target.
  final ValueChanged<int?> onDragHover;

  /// Fires on release when the drag ended over a different cell — the
  /// parent swaps this cell's photo with the target's.
  final ValueChanged<int> onSwapTo;

  @override
  State<_CollageCellTile> createState() => _CollageCellTileState();
}

class _CollageCellTileState extends State<_CollageCellTile> {
  // Fixed for the WHOLE gesture — `details.scale` is already cumulative
  // from gesture start, so this only needs setting once. `focalPointDelta`
  // is a PER-TICK delta though, so pan is tracked via a separate running
  // accumulator ([_panAccumPx]) instead of being derived from this base
  // each tick — that used to throw away every earlier tick's movement.
  CollageCellTransform? _initialTransform;
  Offset _panAccumPx = Offset.zero;
  Offset _dragAccum = Offset.zero;
  bool _dragMode = false;
  int? _hoverTarget;

  /// Drag distance (in logical px) a single-finger gesture must cross
  /// before it commits to "pick up and swap" instead of "reframe the
  /// photo in place" — small nudges still reframe, like before.
  static const _dragSwapThreshold = 32.0;

  /// Which OTHER cell (if any) the finger is currently over, in the
  /// canvas's own local coordinate space.
  int? _cellUnderFinger(Offset globalPosition) {
    final renderObject = widget.canvasKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final local = renderObject.globalToLocal(globalPosition);
    final nx = (local.dx / widget.width).clamp(0.0, 1.0);
    final ny = (local.dy / widget.height).clamp(0.0, 1.0);
    for (var j = 0; j < widget.allCells.length; j++) {
      if (j == widget.index) continue;
      final c = widget.allCells[j];
      if (nx >= c.x &&
          nx <= c.x + c.width &&
          ny >= c.y &&
          ny <= c.y + c.height) {
        return j;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final outer = widget.outerSpacing;
    final gridWidth = widget.width - outer * 2;
    final gridHeight = widget.height - outer * 2;
    final half = widget.spacing / 2;
    final cellW = (widget.cell.width * gridWidth - widget.spacing).clamp(
      0.0,
      gridWidth,
    );
    final cellH = (widget.cell.height * gridHeight - widget.spacing).clamp(
      0.0,
      gridHeight,
    );
    final transform = widget.transform;
    final borderColor = widget.isDragHoverTarget
        ? Colors.greenAccent
        : widget.swapPending
        ? Colors.amber
        : widget.selected
        ? widget.accent
        : Colors.transparent;

    return Positioned(
      left: outer + widget.cell.x * gridWidth + half,
      top: outer + widget.cell.y * gridHeight + half,
      width: cellW,
      height: cellH,
      child: GestureDetector(
        onTap: widget.onTap,
        onScaleStart: widget.imagePath == null
            ? null
            : (_) {
                _initialTransform = widget.transform;
                _panAccumPx = Offset.zero;
                _dragAccum = Offset.zero;
                _dragMode = false;
                _hoverTarget = null;
              },
        onScaleUpdate: widget.imagePath == null
            ? null
            : (details) {
                // Reframing (pan/zoom) ALWAYS keeps applying, unlimited,
                // for the whole gesture — it used to stop dead the moment
                // drag-to-swap armed, which is exactly what made dragging
                // feel like it hit a wall after a small distance. Swap is
                // now layered on top: once a clean single-finger drag
                // crosses the threshold, it ALSO starts hover-tracking a
                // drop target; on release, landing on one swaps and
                // discards this gesture's reframe (the drag's intent was
                // "move the photo", not "crop"), otherwise the reframe
                // from the whole drag is kept.
                _panAccumPx += details.focalPointDelta;
                if (!_dragMode && details.pointerCount == 1) {
                  _dragAccum += details.focalPointDelta;
                  if (_dragAccum.distance > _dragSwapThreshold) {
                    setState(() => _dragMode = true);
                  }
                }
                if (_dragMode) {
                  final hover = _cellUnderFinger(details.focalPoint);
                  if (hover != _hoverTarget) {
                    _hoverTarget = hover;
                    widget.onDragHover(hover);
                  }
                }
                final base = _initialTransform ?? widget.transform;
                final nextScale = (base.scale * details.scale).clamp(1.0, 6.0);
                double nextPanX = base.panX;
                double nextPanY = base.panY;
                if (nextScale > 1.001) {
                  // Track finger 1:1 in cell pixels while keeping the image
                  // anchored cleanly as pinch scale changes (matches
                  // FractionalTranslation & exportCollageProject math).
                  final baseShiftX = base.panX * (base.scale - 1) / 2 * cellW;
                  final baseShiftY = base.panY * (base.scale - 1) / 2 * cellH;
                  final nextDenomX = (nextScale - 1) / 2 * cellW;
                  final nextDenomY = (nextScale - 1) / 2 * cellH;
                  nextPanX = nextDenomX == 0
                      ? 0.0
                      : (baseShiftX + _panAccumPx.dx) / nextDenomX;
                  nextPanY = nextDenomY == 0
                      ? 0.0
                      : (baseShiftY + _panAccumPx.dy) / nextDenomY;
                }
                final next = base.copyWith(
                  scale: nextScale,
                  panX: nextPanX,
                  panY: nextPanY,
                  userAdjusted: true,
                );
                widget.onTransformChanged(next);
              },
        onScaleEnd: widget.imagePath == null
            ? null
            : (_) {
                final target = _hoverTarget;
                if (_dragMode) setState(() => _dragMode = false);
                if (target != null) {
                  // Swap was the intent — the reframe this gesture applied
                  // was just visual feedback while "carrying" the photo;
                  // undo it before swapping so the destination cell gets
                  // the source's ORIGINAL framing, not a half-dragged one.
                  final original = _initialTransform;
                  if (original != null) widget.onTransformChanged(original);
                  widget.onSwapTo(target);
                } else {
                  widget.onDragHover(null);
                }
                _hoverTarget = null;
                _dragAccum = Offset.zero;
                _panAccumPx = Offset.zero;
                _initialTransform = null;
              },
        child: Opacity(
          // Lifted look while mid-drag-swap, so it reads as "picked up"
          // rather than looking stuck/unresponsive.
          opacity: _dragMode ? 0.6 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.cornerRadius),
              border: Border.all(color: borderColor, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: widget.imagePath == null
                ? Icon(Icons.add_photo_alternate_outlined, color: widget.accent)
                : Transform.rotate(
                    angle: transform.quarterTurns * 1.5707963267948966,
                    child: Transform.scale(
                      scaleX: (transform.flipH ? -1.0 : 1.0) * transform.scale,
                      scaleY: (transform.flipV ? -1.0 : 1.0) * transform.scale,
                      child: FractionalTranslation(
                        translation: Offset(
                          transform.panX * (1 - 1 / transform.scale) / 2,
                          transform.panY * (1 - 1 / transform.scale) / 2,
                        ),
                        // contain, not cover — never auto-crops. The whole
                        // photo shows (letterboxed) the moment it's placed;
                        // zooming/panning in to crop is entirely up to the
                        // user via pinch/drag, never forced automatically.
                        child: _OptionalColorFilter(
                          matrix: widget.cellFilter
                              .toPreviewLook(
                                filterPresetName:
                                    FilterCatalog.presetNameForId(
                                  widget.cellFilter.filterId,
                                ),
                              )
                              .colorMatrix(),
                          child: Image.file(
                            File(widget.imagePath!),
                            fit: BoxFit.contain,
                            cacheWidth: 1200,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Live doodle preview for the whole-collage overlay — same drawing/eraser
/// logic as the photo editor's `_paintDoodle` (photo_compositor.dart):
/// strokes are grouped into one layer so an eraser stroke's
/// `BlendMode.clear` only punches through earlier INK in this doodle
/// layer, never the grid photos underneath.
class _AlignmentGuidePainter extends CustomPainter {
  _AlignmentGuidePainter({
    required this.showVertical,
    required this.showHorizontal,
    required this.color,
  });

  final bool showVertical;
  final bool showHorizontal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..strokeWidth = 1.25;
    if (showVertical) {
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        paint,
      );
    }
    if (showHorizontal) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AlignmentGuidePainter oldDelegate) =>
      oldDelegate.showVertical != showVertical ||
      oldDelegate.showHorizontal != showHorizontal ||
      oldDelegate.color != color;
}

class _CollageDoodlePainter extends CustomPainter {
  const _CollageDoodlePainter(this.strokes);

  final List<DoodleStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    if (strokes.isEmpty) return;
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final stroke in strokes) {
      if (stroke.points.length < 2) continue;
      final path = Path()
        ..moveTo(
          stroke.points.first.x * size.width,
          stroke.points.first.y * size.height,
        );
      for (final point in stroke.points.skip(1)) {
        path.lineTo(point.x * size.width, point.y * size.height);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke.isEraser
              ? const Color(0xFFFFFFFF)
              : Color(stroke.colorArgb)
          ..blendMode = stroke.isEraser ? BlendMode.clear : BlendMode.srcOver
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke.strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CollageDoodlePainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}

class _LayoutThumbnail extends StatelessWidget {
  const _LayoutThumbnail({required this.layout});

  final CollageLayout layout;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.maxWidth;
        return Stack(
          children: [
            for (final cell in layout.cells)
              Positioned(
                left: cell.x * size + 1,
                top: cell.y * size + 1,
                width: (cell.width * size - 2).clamp(0.0, size),
                height: (cell.height * size - 2).clamp(0.0, size),
                child: Container(color: Colors.white24),
              ),
          ],
        );
      },
    );
  }
}

/// Parses a `#RRGGBB`/`#AARRGGBB` hex string — same helper
/// `photo_editor_screen.dart` uses for its own text layer color.
Color _parseOverlayHexColor(String hex) {
  var value = hex.replaceAll('#', '');
  if (value.length == 6) value = 'FF$value';
  return Color(int.parse(value, radix: 16));
}
