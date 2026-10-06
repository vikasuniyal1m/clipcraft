// Collage editor — pick a grid layout + canvas ratio, tap an empty cell to
// add a photo, pinch/drag a filled cell to zoom/pan, select a filled cell
// to rotate/flip/swap/replace it, adjust spacing/corners/background, then
// save the composited result to the gallery.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../models/collage_layout.dart';
import '../models/collage_mode.dart';
import '../models/collage_project.dart';
import '../models/ai_blend_project.dart';
import '../models/freestyle_project.dart';
import '../models/stitch_project.dart';
import '../providers/ai_blend_provider.dart';
import '../providers/collage_provider.dart';
import '../providers/freestyle_provider.dart';
import '../providers/stitch_provider.dart';
import '../utils/ai_blend_exporter.dart';
import '../utils/collage_exporter.dart';
import '../utils/freestyle_exporter.dart';
import '../utils/stitch_exporter.dart';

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

enum _CollageTool { none, layout, adjust, ratio }

enum _StitchTool { none, adjust }

enum _AiBlendTool { none, adjust }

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

class _CollageEditorScreenState extends ConsumerState<CollageEditorScreen> {
  bool _exporting = false;
  _CollageTool _tool = _CollageTool.none;
  int? _selectedCell;
  int? _swapSourceCell;
  late CollageMode _mode;
  int? _selectedFreestyleId;
  int? _selectedStitchIndex;
  _StitchTool _stitchTool = _StitchTool.none;
  _AiBlendTool _aiBlendTool = _AiBlendTool.none;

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
        if (ref.read(freestyleProvider) == null) {
          ref.read(freestyleProvider.notifier).start();
        }
      case CollageMode.stitch:
        if (ref.read(stitchProvider) == null) {
          ref.read(stitchProvider.notifier).start();
        }
      case CollageMode.aiBlend:
        if (ref.read(aiBlendProvider) == null) {
          ref.read(aiBlendProvider.notifier).start();
        }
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
      _selectedStitchIndex = null;
      _tool = _CollageTool.none;
      _stitchTool = _StitchTool.none;
      _aiBlendTool = _AiBlendTool.none;
    });
    switch (_mode) {
      case CollageMode.grid:
        ref.read(collageProvider.notifier).start(kCollageLayouts.first);
      case CollageMode.freestyle:
        ref.read(freestyleProvider.notifier).start();
      case CollageMode.stitch:
        ref.read(stitchProvider.notifier).start();
      case CollageMode.aiBlend:
        ref.read(aiBlendProvider.notifier).start();
    }
  }

  Future<void> _pickAiBlendImageFor(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(aiBlendProvider.notifier).setImageAt(index, picked.path);
  }

  Future<void> _exportAiBlend() async {
    final project = ref.read(aiBlendProvider);
    if (project == null || !project.isComplete || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportAiBlendProject(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      if (!mounted) return;
      ref.read(aiBlendProvider.notifier).clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collage saved to gallery')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save collage')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _addStitchImages() async {
    final picked = await ImagePicker().pickMultiImage();
    if (!mounted || picked.isEmpty) return;
    ref.read(stitchProvider.notifier).addImages(picked.map((p) => p.path).toList());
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collage saved to gallery')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save collage')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _addFreestyleImages() async {
    final picked = await ImagePicker().pickMultiImage();
    if (!mounted || picked.isEmpty) return;
    ref.read(freestyleProvider.notifier).addImages(picked.map((p) => p.path).toList());
  }

  Future<void> _exportFreestyle() async {
    final project = ref.read(freestyleProvider);
    if (project == null || project.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportFreestyleProject(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      if (!mounted) return;
      ref.read(freestyleProvider.notifier).clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collage saved to gallery')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save collage')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _pickImageFor(int index) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(collageProvider.notifier).setImageAt(index, picked.path);
    setState(() => _selectedCell = index);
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
      });
      return;
    }
    setState(() {
      _swapSourceCell = null;
      _selectedCell = _selectedCell == index ? null : index;
    });
  }

  Future<void> _export() async {
    final project = ref.read(collageProvider);
    if (project == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportCollageProject(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      if (!mounted) return;
      ref.read(collageProvider.notifier).clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collage saved to gallery')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save collage')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    if (_mode == CollageMode.freestyle) {
      return _buildFreestyleScaffold(home);
    }
    if (_mode == CollageMode.stitch) {
      return _buildStitchScaffold(home);
    }
    if (_mode == CollageMode.aiBlend) {
      return _buildAiBlendScaffold(home);
    }

    final project = ref.watch(collageProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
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
            icon: const Icon(Icons.restart_alt),
            tooltip: 'Reset',
            onPressed: _confirmReset,
          ),
          TextButton(
            onPressed: (project.isComplete && !_exporting) ? _export : null,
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
                      color: project.isComplete
                          ? Colors.white
                          : Colors.white38,
                    ),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final panelHeight =
                (constraints.maxHeight * 0.24).clamp(_kMinPanelHeight, 220.0);
            return Column(
              children: [
                Expanded(child: _buildCanvas(project, home)),
                if (_selectedCell != null)
                  _buildCellToolbar(project, home)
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
            onPressed:
                (!project.isEmpty && !_exporting) ? _exportFreestyle : null,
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
            Expanded(child: _buildFreestyleCanvas(project, home)),
            if (_selectedFreestyleId != null)
              _buildFreestyleItemToolbar(home)
            else
              _buildFreestyleBottomBar(home),
          ],
        ),
      ),
    );
  }

  Widget _buildFreestyleCanvas(FreestyleProject project, EditorHomeTheme home) {
    return Center(
      child: AspectRatio(
        aspectRatio: project.canvasRatio,
        child: Container(
          margin: const EdgeInsets.all(12),
          color: Color(project.backgroundColor),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final minSide = w < h ? w : h;
              final sorted = [...project.items]
                ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
              return GestureDetector(
                onTap: () => setState(() => _selectedFreestyleId = null),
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
                        accent: home.actionCollageColor,
                        selected: _selectedFreestyleId == item.id,
                        onTap: () => setState(() {
                          _selectedFreestyleId = item.id;
                          ref.read(freestyleProvider.notifier).bringToFront(item.id);
                        }),
                        onChanged: (cx, cy, size, rotation) => ref
                            .read(freestyleProvider.notifier)
                            .updateItemTransform(
                              item.id,
                              cx: cx,
                              cy: cy,
                              sizeFraction: size,
                              rotation: rotation,
                            ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFreestyleItemToolbar(EditorHomeTheme home) {
    final id = _selectedFreestyleId!;
    return Container(
      color: Colors.black,
      height: 64,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _CellToolButton(
            icon: Icons.flip_to_front,
            label: 'Front',
            onTap: () => ref.read(freestyleProvider.notifier).bringToFront(id),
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
        ],
      ),
    );
  }

  Widget _buildFreestyleBottomBar(EditorHomeTheme home) {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => unawaited(_addFreestyleImages()),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_photo_alternate_outlined, color: home.actionCollageColor),
                  const SizedBox(height: 4),
                  Text(
                    'Add photos',
                    style: TextStyle(color: home.actionCollageColor, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _kBackgroundSwatches.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final argb = _kBackgroundSwatches[index];
                  final project = ref.watch(freestyleProvider);
                  final selected = project != null && argb == project.backgroundColor;
                  return GestureDetector(
                    onTap: () =>
                        ref.read(freestyleProvider.notifier).setBackgroundColor(argb),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? home.actionCollageColor : Colors.white24,
                          width: selected ? 2 : 1,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStitchScaffold(EditorHomeTheme home) {
    final project = ref.watch(stitchProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_selectedStitchIndex != null && _selectedStitchIndex! >= project.imagePaths.length) {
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
              SizedBox(height: _kMinPanelHeight, child: _buildStitchAdjustPanel(project, home)),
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
    return Container(
      color: Color(project.backgroundColor),
      padding: const EdgeInsets.all(12),
      child: ListView.separated(
        scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
        itemCount: project.imagePaths.length,
        separatorBuilder: (_, _) => SizedBox(
          width: vertical ? 0 : project.spacing,
          height: vertical ? project.spacing : 0,
        ),
        itemBuilder: (context, index) {
          final selected = _selectedStitchIndex == index;
          final image = Image.file(File(project.imagePaths[index]), fit: BoxFit.cover);
          return GestureDetector(
            onTap: () => setState(() {
              _selectedStitchIndex = selected ? null : index;
              _stitchTool = _StitchTool.none;
            }),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: selected ? home.actionCollageColor : Colors.transparent,
                  width: 2,
                ),
              ),
              child: vertical
                  ? SizedBox(width: double.infinity, height: 160, child: image)
                  : SizedBox(width: 160, height: double.infinity, child: image),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStitchItemToolbar(StitchProject project, EditorHomeTheme home) {
    final index = _selectedStitchIndex!;
    final vertical = project.direction == StitchDirection.vertical;
    return Container(
      color: Colors.black,
      height: 64,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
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
            icon: Icons.delete_outline,
            label: 'Delete',
            onTap: () {
              ref.read(stitchProvider.notifier).removeAt(index);
              setState(() => _selectedStitchIndex = null);
            },
          ),
          _CellToolButton(
            icon: Icons.close,
            label: 'Done',
            onTap: () => setState(() => _selectedStitchIndex = null),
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
          _buildSliderRow(
            icon: Icons.border_all,
            value: project.spacing,
            max: 40,
            onChanged: (v) => ref.read(stitchProvider.notifier).setSpacing(v),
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
                  onTap: () => ref.read(stitchProvider.notifier).setBackgroundColor(argb),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(argb),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? home.actionCollageColor : Colors.white24,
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
  }

  Widget _buildStitchBottomBar(EditorHomeTheme home) {
    final project = ref.watch(stitchProvider);
    final vertical = project?.direction != StitchDirection.horizontal;

    Widget button(IconData icon, String label, VoidCallback onTap, {bool active = false}) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: active ? home.actionCollageColor : Colors.white70),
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
            () => ref.read(stitchProvider.notifier).setDirection(
                  vertical ? StitchDirection.horizontal : StitchDirection.vertical,
                ),
          ),
          button(
            Icons.tune,
            'Adjust',
            () => setState(() {
              _stitchTool = _stitchTool == _StitchTool.adjust ? _StitchTool.none : _StitchTool.adjust;
              _selectedStitchIndex = null;
            }),
            active: _stitchTool == _StitchTool.adjust,
          ),
        ],
      ),
    );
  }

  Widget _buildAiBlendScaffold(EditorHomeTheme home) {
    final project = ref.watch(aiBlendProvider);
    if (project == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
            onPressed: (project.isComplete && !_exporting) ? _exportAiBlend : null,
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
        child: Column(
          children: [
            Expanded(child: _buildAiBlendCanvas(project, home)),
            if (_aiBlendTool == _AiBlendTool.adjust)
              SizedBox(height: _kMinPanelHeight, child: _buildAiBlendAdjustPanel(project, home)),
            _buildAiBlendBottomBar(project, home),
          ],
        ),
      ),
    );
  }

  Widget _buildAiBlendCanvas(AiBlendProject project, EditorHomeTheme home) {
    final base = project.imagePaths[0];
    final top = project.imagePaths[1];
    final horizontal = project.direction == BlendDirection.horizontal;

    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          margin: const EdgeInsets.all(12),
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (base == null)
                _AiBlendPickTile(label: 'Photo 1', onTap: () => _pickAiBlendImageFor(0))
              else
                Image.file(File(base), fit: BoxFit.cover),
              if (base != null)
                if (top == null)
                  _AiBlendPickTile(label: 'Photo 2', onTap: () => _pickAiBlendImageFor(1))
                else
                  ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) {
                      final mainSide = horizontal ? rect.width : rect.height;
                      final featherWidth = project.feather * mainSide;
                      final center = mainSide / 2;
                      final start = center - featherWidth / 2;
                      final end = center + featherWidth / 2;
                      return ui.Gradient.linear(
                        horizontal ? Offset(start, 0) : Offset(0, start),
                        horizontal ? Offset(end, 0) : Offset(0, end),
                        const [Color(0x00000000), Color(0xFF000000)],
                      );
                    },
                    child: Image.file(File(top), fit: BoxFit.cover),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiBlendAdjustPanel(AiBlendProject project, EditorHomeTheme home) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAdjustPanelHeader(
            'Feather',
            home.actionCollageColor,
            () => setState(() => _aiBlendTool = _AiBlendTool.none),
          ),
          _buildSliderRow(
            icon: Icons.blur_on,
            value: project.feather,
            max: 1.0,
            onChanged: (v) => ref.read(aiBlendProvider.notifier).setFeather(v),
            color: home.actionCollageColor,
          ),
        ],
      ),
    );
  }

  Widget _buildAiBlendBottomBar(AiBlendProject project, EditorHomeTheme home) {
    final horizontal = project.direction == BlendDirection.horizontal;

    Widget button(IconData icon, String label, VoidCallback onTap, {bool active = false}) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: active ? home.actionCollageColor : Colors.white70),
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
            horizontal ? Icons.view_week_outlined : Icons.view_agenda_outlined,
            horizontal ? 'Horizontal' : 'Vertical',
            () => ref.read(aiBlendProvider.notifier).setDirection(
                  horizontal ? BlendDirection.vertical : BlendDirection.horizontal,
                ),
          ),
          button(
            Icons.tune,
            'Feather',
            () => setState(
              () => _aiBlendTool =
                  _aiBlendTool == _AiBlendTool.adjust ? _AiBlendTool.none : _AiBlendTool.adjust,
            ),
            active: _aiBlendTool == _AiBlendTool.adjust,
          ),
        ],
      ),
    );
  }

  Widget _buildCanvas(CollageProject project, EditorHomeTheme home) {
    return Center(
      child: AspectRatio(
        aspectRatio: project.canvasRatio,
        child: Container(
          margin: const EdgeInsets.all(12),
          color: Color(project.backgroundColor),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              return Stack(
                children: [
                  for (var i = 0; i < project.layout.cells.length; i++)
                    _CollageCellTile(
                      cell: project.layout.cells[i],
                      width: w,
                      height: h,
                      spacing: project.spacing,
                      cornerRadius: project.cornerRadius,
                      imagePath: project.imagePaths[i],
                      transform: project.transforms[i],
                      accent: home.actionCollageColor,
                      selected: _selectedCell == i,
                      swapPending: _swapSourceCell == i,
                      onTap: () =>
                          _onCellTap(i, project.imagePaths[i] != null),
                      onTransformChanged: (t) => ref
                          .read(collageProvider.notifier)
                          .setTransformAt(i, t),
                    ),
                ],
              );
            },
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _CellToolButton(
            icon: Icons.rotate_right,
            label: 'Rotate',
            onTap: () => ref.read(collageProvider.notifier).rotateCell(index),
          ),
          _CellToolButton(
            icon: Icons.flip,
            label: 'Flip H',
            onTap: () => ref.read(collageProvider.notifier).flipCellH(index),
          ),
          _CellToolButton(
            icon: Icons.flip,
            label: 'Flip V',
            iconTurns: 1,
            onTap: () => ref.read(collageProvider.notifier).flipCellV(index),
          ),
          _CellToolButton(
            icon: Icons.swap_horiz,
            label: _swapSourceCell == index ? 'Tap target' : 'Swap',
            active: _swapSourceCell == index,
            accent: home.actionCollageColor,
            onTap: () => setState(
              () => _swapSourceCell = _swapSourceCell == index ? null : index,
            ),
          ),
          _CellToolButton(
            icon: Icons.image_outlined,
            label: 'Replace',
            onTap: () => unawaited(_pickImageFor(index)),
          ),
          _CellToolButton(
            icon: Icons.close,
            label: 'Done',
            onTap: () => setState(() {
              _selectedCell = null;
              _swapSourceCell = null;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildToolPanel(CollageProject project, EditorHomeTheme home) {
    switch (_tool) {
      case _CollageTool.layout:
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          itemCount: kCollageLayouts.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final layout = kCollageLayouts[index];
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
                    color: selected ? home.actionCollageColor : Colors.white24,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: _LayoutThumbnail(layout: layout),
              ),
            );
          },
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
                        .setCornerRadius(project.cornerRadius > 0 ? project.cornerRadius : 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _buildSliderRow(
                icon: Icons.border_all,
                value: project.spacing,
                max: 40,
                onChanged: (v) =>
                    ref.read(collageProvider.notifier).setSpacing(v),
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

  Widget _buildAdjustPanelHeader(String title, Color accent, VoidCallback onDone) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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
            onPressed: onDone,
            icon: Icon(Icons.check, color: accent),
            label: Text('OK', style: TextStyle(color: accent)),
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
    Widget button(_CollageTool tool, IconData icon, String label) {
      final active = _tool == tool;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() {
            _tool = active ? _CollageTool.none : tool;
            _selectedCell = null;
            _swapSourceCell = null;
          }),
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
          button(_CollageTool.layout, Icons.grid_view_rounded, 'Layout'),
          button(_CollageTool.adjust, Icons.tune, 'Adjust'),
          button(_CollageTool.ratio, Icons.aspect_ratio, 'Ratio'),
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
    required this.onChanged,
  });

  final FreestyleItem item;
  final double canvasWidth;
  final double canvasHeight;
  final double minSide;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  /// Reports the item's new (cx, cy, sizeFraction, rotation).
  final void Function(double cx, double cy, double sizeFraction, double rotation) onChanged;

  @override
  State<_FreestyleItemTile> createState() => _FreestyleItemTileState();
}

class _FreestyleItemTileState extends State<_FreestyleItemTile> {
  FreestyleItem? _gestureBase;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final box = item.sizeFraction * widget.minSide;

    return Positioned(
      left: item.cx * widget.canvasWidth - box / 2,
      top: item.cy * widget.canvasHeight - box / 2,
      width: box,
      height: box,
      child: GestureDetector(
        onTap: widget.onTap,
        onScaleStart: (_) => _gestureBase = item,
        onScaleUpdate: (details) {
          final base = _gestureBase ?? item;
          final nextCx = (base.cx + details.focalPointDelta.dx / widget.canvasWidth)
              .clamp(0.0, 1.0);
          final nextCy = (base.cy + details.focalPointDelta.dy / widget.canvasHeight)
              .clamp(0.0, 1.0);
          final nextSize = (base.sizeFraction * details.scale).clamp(0.08, 1.5);
          final nextRotation = base.rotation + details.rotation;
          widget.onChanged(nextCx, nextCy, nextSize, nextRotation);
          _gestureBase = base.copyWith(
            cx: nextCx,
            cy: nextCy,
            sizeFraction: nextSize,
            rotation: nextRotation,
          );
        },
        child: Transform.rotate(
          angle: item.rotation,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: widget.selected ? widget.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: Image.file(File(item.imagePath), fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

class _AiBlendPickTile extends StatelessWidget {
  const _AiBlendPickTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: const Color(0xFF1C1C1E),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_photo_alternate_outlined, color: Colors.white70, size: 32),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RotatedBox(quarterTurns: iconTurns, child: Icon(icon, color: color, size: 20)),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _CollageCellTile extends StatefulWidget {
  const _CollageCellTile({
    required this.cell,
    required this.width,
    required this.height,
    required this.spacing,
    required this.cornerRadius,
    required this.imagePath,
    required this.transform,
    required this.accent,
    required this.selected,
    required this.swapPending,
    required this.onTap,
    required this.onTransformChanged,
  });

  final CollageCell cell;
  final double width;
  final double height;
  final double spacing;
  final double cornerRadius;
  final String? imagePath;
  final CollageCellTransform transform;
  final Color accent;
  final bool selected;
  final bool swapPending;
  final VoidCallback onTap;
  final ValueChanged<CollageCellTransform> onTransformChanged;

  @override
  State<_CollageCellTile> createState() => _CollageCellTileState();
}

class _CollageCellTileState extends State<_CollageCellTile> {
  CollageCellTransform? _gestureBase;

  @override
  Widget build(BuildContext context) {
    final half = widget.spacing / 2;
    final cellW =
        (widget.cell.width * widget.width - widget.spacing).clamp(0.0, widget.width);
    final cellH =
        (widget.cell.height * widget.height - widget.spacing).clamp(0.0, widget.height);
    final transform = widget.transform;
    final borderColor = widget.swapPending
        ? Colors.amber
        : widget.selected
            ? widget.accent
            : Colors.transparent;

    return Positioned(
      left: widget.cell.x * widget.width + half,
      top: widget.cell.y * widget.height + half,
      width: cellW,
      height: cellH,
      child: GestureDetector(
        onTap: widget.onTap,
        onScaleStart: widget.imagePath == null
            ? null
            : (_) => _gestureBase = widget.transform,
        onScaleUpdate: widget.imagePath == null
            ? null
            : (details) {
                final base = _gestureBase ?? widget.transform;
                final next = base.copyWith(
                  scale: base.scale * details.scale,
                  panX: base.panX + details.focalPointDelta.dx / (cellW / 2),
                  panY: base.panY + details.focalPointDelta.dy / (cellH / 2),
                );
                widget.onTransformChanged(next);
              },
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
                      child: Image.file(
                        File(widget.imagePath!),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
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
