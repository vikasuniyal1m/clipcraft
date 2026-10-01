// Collage editor — pick a grid layout + canvas ratio, tap an empty cell to
// add a photo, pinch/drag a filled cell to zoom/pan, select a filled cell
// to rotate/flip/swap/replace it, adjust spacing/corners/background, then
// save the composited result to the gallery.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../models/collage_layout.dart';
import '../models/collage_project.dart';
import '../providers/collage_provider.dart';
import '../utils/collage_exporter.dart';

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

/// Floor height for the Adjust tool panel (3 sliders need real room; same
/// "raise the floor" fix used for the Filter→Curve panel's overflow).
const _kMinPanelHeight = 170.0;

/// Full-screen collage editor.
class CollageEditorScreen extends ConsumerStatefulWidget {
  const CollageEditorScreen({super.key});

  @override
  ConsumerState<CollageEditorScreen> createState() =>
      _CollageEditorScreenState();
}

class _CollageEditorScreenState extends ConsumerState<CollageEditorScreen> {
  bool _exporting = false;
  _CollageTool _tool = _CollageTool.none;
  int? _selectedCell;
  int? _swapSourceCell;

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
        title: const Text('Collage'),
        actions: [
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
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
                  const SizedBox(height: 4),
                  Text(
                    layout.label,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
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
