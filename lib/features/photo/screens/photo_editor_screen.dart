// Photo editor — single-image canvas reusing the video editor's filter,
// text and sticker tools (ClipFilterState / TextLayer / StickerLayer are
// media-agnostic, so the same panels work here unchanged).

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

import '../../editor/widgets/editor_emoji_browser.dart';
import '../../editor/widgets/editor_filter_panel.dart';
import '../../editor/widgets/editor_text_input_dialog.dart';
import '../../editor/widgets/editor_text_style_panel.dart';
import '../../projects/data/emoji_catalog.dart';
import '../../projects/models/filter_catalog.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../models/photo_project.dart';
import '../providers/photo_editor_provider.dart';
import '../utils/photo_exporter.dart';

enum _PhotoTool { none, filter, text, sticker }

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

class _PhotoEditorScreenState extends ConsumerState<PhotoEditorScreen> {
  _PhotoTool _tool = _PhotoTool.none;
  String? _selectedTextId;
  String? _selectedStickerId;
  bool _exporting = false;

  /// Fraction of available body height the tool panel occupies; the drag
  /// handle lets the user pull it up to reveal more sliders/options.
  double _panelHeightFraction = 0.30;

  void _setTool(_PhotoTool tool) {
    setState(() {
      _tool = _tool == tool ? _PhotoTool.none : tool;
      _selectedTextId = null;
      _selectedStickerId = null;
    });
  }

  Future<void> _addText() async {
    final result = await showEditorTextInputDialog(context: context);
    if (result == null || !result.confirmed || result.text.trim().isEmpty) {
      return;
    }
    final layer = TextLayer(
      id: TextLayer.newId(),
      text: result.text.trim(),
      timelineStartMs: 0,
    );
    ref.read(photoEditorProvider.notifier).addText(layer);
    setState(() {
      _selectedTextId = layer.id;
      _tool = _PhotoTool.none;
    });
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

  Future<void> _export() async {
    final project = ref.read(photoEditorProvider);
    if (project == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await exportPhotoProject(project);
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) {
        final granted = await Gal.requestAccess();
        if (!granted) throw StateError('Gallery access denied');
      }
      await Gal.putImage(path);
      if (!mounted) return;
      ref.read(photoEditorProvider.notifier).clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to gallery')),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save photo')),
      );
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

    return Scaffold(
      backgroundColor: Colors.black,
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
            onPressed: _exporting ? null : _export,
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
            final panelCeiling = math.max(_kMinPanelHeight, maxPanelHeight);
            final panelHeight =
                (_panelHeightFraction * constraints.maxHeight)
                    .clamp(_kMinPanelHeight, panelCeiling)
                    .toDouble();
            final showTextPanel = _selectedTextId != null;
            final showPanel = showTextPanel || _tool != _PhotoTool.none;

            void onHandleDrag(DragUpdateDetails details) {
              setState(() {
                final deltaFraction =
                    -details.delta.dy / constraints.maxHeight;
                _panelHeightFraction =
                    (_panelHeightFraction + deltaFraction).clamp(0.0, 0.78);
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
    );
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

  Widget _buildCanvas(PhotoProject project) {
    return Center(
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColorFiltered(
                colorFilter: ColorFilter.matrix(
                  project.filter
                      .toPreviewLook(
                        filterPresetName: FilterCatalog.presetNameForId(
                          project.filter.filterId,
                        ),
                      )
                      .colorMatrix(),
                ),
                child: Image.file(
                  File(project.imagePath),
                  fit: BoxFit.contain,
                ),
              ),
              for (final layer in project.textLayers)
                _DraggableOverlay(
                  x: layer.x,
                  y: layer.y,
                  selected: layer.id == _selectedTextId,
                  onTap: () => setState(() => _selectedTextId = layer.id),
                  onMoved: (x, y) => ref
                      .read(photoEditorProvider.notifier)
                      .updateText(layer.copyWith(x: x, y: y)),
                  child: Text(
                    layer.text,
                    style: TextStyle(
                      color: _parseHexColor(layer.color),
                      fontSize: layer.fontSize.toDouble(),
                      fontWeight:
                          layer.bold ? FontWeight.bold : FontWeight.normal,
                      fontStyle:
                          layer.italic ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ),
              for (final layer in project.stickerLayers)
                _DraggableOverlay(
                  x: layer.x,
                  y: layer.y,
                  selected: layer.id == _selectedStickerId,
                  onTap: () => setState(() => _selectedStickerId = layer.id),
                  onMoved: (x, y) => ref
                      .read(photoEditorProvider.notifier)
                      .updateSticker(layer.copyWith(x: x, y: y)),
                  child: Text(
                    layer.glyph ?? '',
                    style: TextStyle(fontSize: 48 * layer.scale),
                  ),
                ),
            ],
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
        onBackgroundColor: (v) =>
            update(selected.copyWith(backgroundColor: v)),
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
      case _PhotoTool.text:
      case _PhotoTool.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildToolBar() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: _ToolBarButton(
              icon: Icons.tune,
              label: 'Filter',
              active: _tool == _PhotoTool.filter,
              onTap: () => _setTool(_PhotoTool.filter),
            ),
          ),
          Expanded(
            child: _ToolBarButton(
              icon: Icons.text_fields,
              label: 'Text',
              active: _tool == _PhotoTool.text,
              onTap: _addText,
            ),
          ),
          Expanded(
            child: _ToolBarButton(
              icon: Icons.emoji_emotions_outlined,
              label: 'Sticker',
              active: _tool == _PhotoTool.sticker,
              onTap: () => _setTool(_PhotoTool.sticker),
            ),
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
class _DraggableOverlay extends StatelessWidget {
  const _DraggableOverlay({
    required this.x,
    required this.y,
    required this.child,
    required this.onMoved,
    required this.onTap,
    required this.selected,
  });

  final double x;
  final double y;
  final Widget child;
  final void Function(double x, double y) onMoved;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final left = (x + 1) / 2 * constraints.maxWidth;
        final top = (y + 1) / 2 * constraints.maxHeight;
        return Positioned(
          left: left - 40,
          top: top - 20,
          child: GestureDetector(
            onTap: onTap,
            onPanUpdate: (details) {
              final newLeft = (left + details.delta.dx)
                  .clamp(0.0, constraints.maxWidth);
              final newTop = (top + details.delta.dy)
                  .clamp(0.0, constraints.maxHeight);
              onMoved(
                (newLeft / constraints.maxWidth) * 2 - 1,
                (newTop / constraints.maxHeight) * 2 - 1,
              );
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: selected
                  ? BoxDecoration(
                      border: Border.all(color: Colors.white, width: 1),
                    )
                  : null,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
