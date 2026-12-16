// InShot-style collage entry picker — Gallery / Layout / Border tabs with a
// live preview, shown BEFORE the real collage editor opens. Lets the user
// pick 1-20 photos and see the layout (auto-matched to how many they've
// picked so far, or manually overridden) and border update live, instead
// of landing in the editor with an empty grid and no border/layout chosen.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../media_gallery/constants/media_gallery_constants.dart';
import '../../media_gallery/widgets/album_gallery_panel.dart';
import '../models/collage_layout.dart';
import '../models/collage_project.dart';
import '../providers/collage_provider.dart';

enum _CollageGalleryTab { gallery, layout, border }

const _kMaxCollagePhotos = 20;

const _kBorderColors = <int>[
  0xFFFFFFFF,
  0xFF000000,
  0xFFEF4444,
  0xFF38BDF8,
  0xFF34D399,
  0xFFFBBF24,
];

/// A single full-canvas cell — used when exactly 1 photo is selected, since
/// a 1-cell "collage" has no real layout choice and so isn't one of the
/// hand-designed/generated entries in [kCollageLayouts].
const _kSingleCellLayout = CollageLayout(
  id: '1',
  label: '1',
  cells: [CollageCell(0, 0, 1, 1)],
);

class CollageGalleryScreen extends ConsumerStatefulWidget {
  const CollageGalleryScreen({super.key});

  @override
  ConsumerState<CollageGalleryScreen> createState() =>
      _CollageGalleryScreenState();
}

class _CollageGalleryScreenState extends ConsumerState<CollageGalleryScreen> {
  _CollageGalleryTab _tab = _CollageGalleryTab.gallery;
  final List<AssetEntity> _selected = [];
  CollageLayout? _layoutOverride;
  double _spacing = 8;
  double _outerSpacing = 0;
  double _cornerRadius = 0;
  int _backgroundColor = 0xFFFFFFFF;
  bool _busy = false;

  /// Per-photo crop/zoom reframe, keyed by asset id (not by index — index
  /// shifts as photos are added/removed, but an asset's own reframe should
  /// survive that). Mirrors CollageProject's own per-cell
  /// [CollageCellTransform], applied to the real project on confirm.
  final Map<String, CollageCellTransform> _transforms = {};

  CollageCellTransform _transformFor(AssetEntity asset) =>
      _transforms[asset.id] ?? CollageCellTransform.identity;

  List<CollageLayout> get _layoutOptions => kCollageLayouts
      .where((l) => l.cellCount == _selected.length)
      .toList(growable: false);

  CollageLayout get _effectiveLayout {
    final override = _layoutOverride;
    if (override != null && override.cellCount == _selected.length) {
      return override;
    }
    final options = _layoutOptions;
    if (options.isNotEmpty) return options.first;
    return _kSingleCellLayout;
  }

  void _toggleAsset(AssetEntity asset) {
    setState(() {
      final existingIndex = _selected.indexWhere((a) => a.id == asset.id);
      if (existingIndex != -1) {
        _selected.removeAt(existingIndex);
      } else if (_selected.length < _kMaxCollagePhotos) {
        _selected.add(asset);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can select up to 20 photos.')),
        );
        return;
      }
      // A manual layout pick only makes sense for the count it was picked
      // for — once the selected count moves on, go back to auto-matching
      // it instead of silently keeping a layout with the wrong cell count.
      if (_layoutOverride != null &&
          _layoutOverride!.cellCount != _selected.length) {
        _layoutOverride = null;
      }
    });
  }

  int? _selectionNumberOf(AssetEntity asset) {
    final index = _selected.indexWhere((a) => a.id == asset.id);
    return index == -1 ? null : index + 1;
  }

  Future<void> _confirm() async {
    if (_selected.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final layout = _effectiveLayout;
      final notifier = ref.read(collageProvider.notifier);
      notifier.start(layout);
      notifier.setSpacing(_spacing);
      notifier.setOuterSpacing(_outerSpacing);
      notifier.setCornerRadius(_cornerRadius);
      notifier.setBackgroundColor(_backgroundColor);
      for (var i = 0; i < _selected.length && i < layout.cellCount; i++) {
        final asset = _selected[i];
        final file = await asset.file;
        if (file == null) continue;
        notifier.setImageAt(i, file.path);
        final manualTransform = _transforms[asset.id];
        if (manualTransform != null) {
          notifier.setTransformAt(
            i,
            manualTransform.copyWith(userAdjusted: true),
          );
        }
      }
      if (!mounted) return;
      context.pushReplacement(AppRoutes.collageEditor);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: _selected.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Choose 1-20 photos to create beautiful collage.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 18,
                          ),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: _CollagePreview(
                            layout: _effectiveLayout,
                            selected: _selected,
                            spacing: _spacing,
                            outerSpacing: _outerSpacing,
                            cornerRadius: _cornerRadius,
                            backgroundColor: _backgroundColor,
                            transformOf: _transformFor,
                            onTransformChanged: (asset, t) =>
                                setState(() => _transforms[asset.id] = t),
                          ),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Select 1-20 photos (${_selected.length})',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.65)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _TabLabel(
                        label: 'Gallery',
                        selected: _tab == _CollageGalleryTab.gallery,
                        onTap: () =>
                            setState(() => _tab = _CollageGalleryTab.gallery),
                      ),
                      const SizedBox(width: 28),
                      _TabLabel(
                        label: 'Layout',
                        selected: _tab == _CollageGalleryTab.layout,
                        onTap: () =>
                            setState(() => _tab = _CollageGalleryTab.layout),
                      ),
                      const SizedBox(width: 28),
                      _TabLabel(
                        label: 'Border',
                        selected: _tab == _CollageGalleryTab.border,
                        onTap: () =>
                            setState(() => _tab = _CollageGalleryTab.border),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _selected.isEmpty || _busy
                      ? null
                      : () => unawaited(_confirm()),
                  icon: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          Icons.check_rounded,
                          color: _selected.isEmpty
                              ? Colors.white24
                              : home.linkTextColor,
                        ),
                ),
              ],
            ),
            Expanded(
              flex: 6,
              child: switch (_tab) {
                _CollageGalleryTab.gallery => AlbumGalleryPanel(
                  filter: AlbumMediaFilter.photo,
                  onVideoSelected: (_) {},
                  onPhotoToggled: _toggleAsset,
                  selectionNumberOf: _selectionNumberOf,
                ),
                _CollageGalleryTab.layout => _LayoutTab(
                  options: _layoutOptions,
                  selectedId: _effectiveLayout.id,
                  selectedCount: _selected.length,
                  onSelected: (layout) =>
                      setState(() => _layoutOverride = layout),
                ),
                _CollageGalleryTab.border => _BorderTab(
                  spacing: _spacing,
                  outerSpacing: _outerSpacing,
                  cornerRadius: _cornerRadius,
                  backgroundColor: _backgroundColor,
                  onSpacing: (v) => setState(() => _spacing = v),
                  onOuterSpacing: (v) => setState(() => _outerSpacing = v),
                  onCornerRadius: (v) => setState(() => _cornerRadius = v),
                  onColor: (c) => setState(() => _backgroundColor = c),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white54,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            fontSize: 16,
          ),
        ),
      ),
    );
  }
}

/// Live collage preview — cells show the selected photo in that slot (in
/// pick order, drag/pinch to reframe), or a placeholder icon for an empty
/// one; [spacing]/[backgroundColor]/[cornerRadius] mirror [CollageProject]'s
/// own fields so what's shown here is exactly what the editor opens with.
class _CollagePreview extends StatelessWidget {
  const _CollagePreview({
    required this.layout,
    required this.selected,
    required this.spacing,
    required this.outerSpacing,
    required this.cornerRadius,
    required this.backgroundColor,
    required this.transformOf,
    required this.onTransformChanged,
  });

  final CollageLayout layout;
  final List<AssetEntity> selected;
  final double spacing;
  final double outerSpacing;
  final double cornerRadius;
  final int backgroundColor;
  final CollageCellTransform Function(AssetEntity asset) transformOf;
  final void Function(AssetEntity asset, CollageCellTransform transform)
  onTransformChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.maxWidth;
        // Scaled down from CollageProject's "output pixels" convention so
        // a user-chosen spacing/radius still reads proportionally in this
        // small preview instead of swallowing it at full pixel value.
        final gap = (spacing * size / 1000).clamp(0.0, size * 0.06);
        final outer = (outerSpacing * size / 1000).clamp(0.0, size * 0.12);
        final gridSize = size - outer * 2;
        final radius = (cornerRadius * size / 1000).clamp(0.0, size * 0.25);
        return Container(
          decoration: BoxDecoration(color: Color(backgroundColor)),
          child: Stack(
            children: [
              for (var i = 0; i < layout.cells.length; i++)
                Builder(
                  builder: (context) {
                    final cell = layout.cells[i];
                    final cellW = (cell.width * gridSize - gap).clamp(
                      0.0,
                      gridSize,
                    );
                    final cellH = (cell.height * gridSize - gap).clamp(
                      0.0,
                      gridSize,
                    );
                    return Positioned(
                      left: outer + cell.x * gridSize + gap / 2,
                      top: outer + cell.y * gridSize + gap / 2,
                      width: cellW,
                      height: cellH,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: i < selected.length
                            ? _PreviewCellTile(
                                key: ValueKey('preview-${selected[i].id}'),
                                asset: selected[i],
                                transform: transformOf(selected[i]),
                                onTransformChanged: (t) =>
                                    onTransformChanged(selected[i], t),
                              )
                            : ColoredBox(
                                color: Colors.white.withValues(alpha: 0.08),
                                child: Icon(
                                  Icons.image_outlined,
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One cell's photo in the preview — drag to pan, pinch to zoom, same
/// crop/reframe math as the real editor's own cell tile
/// (_CollageCellTile in collage_editor_screen.dart), so what's framed here
/// is exactly what the editor (and the final export) will show.
class _PreviewCellTile extends StatefulWidget {
  const _PreviewCellTile({
    super.key,
    required this.asset,
    required this.transform,
    required this.onTransformChanged,
  });

  final AssetEntity asset;
  final CollageCellTransform transform;
  final ValueChanged<CollageCellTransform> onTransformChanged;

  @override
  State<_PreviewCellTile> createState() => _PreviewCellTileState();
}

class _PreviewCellTileState extends State<_PreviewCellTile> {
  // Fixed for the WHOLE gesture (set once at onScaleStart) — `details.scale`
  // is already cumulative from gesture start, so re-deriving this base from
  // the latest `widget.transform` each tick would be fine for scale, but
  // `details.focalPointDelta` is a PER-TICK delta, not cumulative. Basing
  // the pan math on a base that never updates mid-gesture meant every tick
  // computed "start pan + just this one tick's delta", throwing away every
  // earlier tick instead of summing them — the actual cause of drag
  // feeling like it stalled after a small distance.
  CollageCellTransform? _initialTransform;
  Offset _panAccumPx = Offset.zero;

  /// Live transform while a gesture is in flight. Kept local so each drag
  /// tick rebuilds only this tile, not the whole gallery screen; the parent
  /// is told once, when the gesture ends.
  CollageCellTransform? _live;

  @override
  Widget build(BuildContext context) {
    final transform = _live ?? widget.transform;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = constraints.maxWidth;
        final cellH = constraints.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) {
            _initialTransform = _live ?? widget.transform;
            _panAccumPx = Offset.zero;
          },
          onScaleUpdate: (details) {
            final base = _initialTransform ?? widget.transform;
            _panAccumPx += details.focalPointDelta;
            final next = base.copyWith(
              scale: base.scale * details.scale,
              panX: base.panX + _panAccumPx.dx / (cellW / 2),
              panY: base.panY + _panAccumPx.dy / (cellH / 2),
            );
            setState(() => _live = next);
          },
          onScaleEnd: (_) {
            final committed = _live;
            if (committed == null) return;
            setState(() => _live = null);
            widget.onTransformChanged(committed);
          },
          child: Transform.scale(
            scale: transform.scale,
            child: FractionalTranslation(
              translation: Offset(
                transform.panX * (1 - 1 / transform.scale) / 2,
                transform.panY * (1 - 1 / transform.scale) / 2,
              ),
              // contain, not cover — matches the real editor: the whole
              // photo shows uncropped by default, zoom/crop is up to the
              // user.
              child: GalleryAssetThumbnail(
                entity: widget.asset,
                thumbnailSize: const ThumbnailSize.square(400),
                fit: BoxFit.contain,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Layout options for the CURRENT selected count — InShot shows several
/// hand-designed variants for small counts (2-9) and one auto-grid for
/// 10-20 (see [kCollageLayouts]/[_evenGridLayout] in collage_layout.dart).
class _LayoutTab extends StatelessWidget {
  const _LayoutTab({
    required this.options,
    required this.selectedId,
    required this.selectedCount,
    required this.onSelected,
  });

  final List<CollageLayout> options;
  final String selectedId;
  final int selectedCount;
  final ValueChanged<CollageLayout> onSelected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    if (selectedCount == 0) {
      return Center(
        child: Text(
          'Pick photos in the Gallery tab first —\nlayouts match how many you\'ve chosen.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
        ),
      );
    }
    if (options.isEmpty) {
      // Only ever true for a single selected photo — no real layout choice.
      return Center(
        child: Text(
          'A single photo fills the whole canvas.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: options.length,
      itemBuilder: (context, index) {
        final layout = options[index];
        final selected = layout.id == selectedId;
        return GestureDetector(
          onTap: () => onSelected(layout),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1E),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? home.linkTextColor : Colors.white24,
                width: selected ? 2 : 1,
              ),
            ),
            child: _LayoutThumbnail(layout: layout),
          ),
        );
      },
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

/// Border controls — spacing (gap between cells), corner radius, and the
/// color shown through the gaps. Same fields [CollageProject] already
/// exposes in the real editor; picking them here just means they're
/// already set, instead of defaulting to a plain white 8px gap.
class _BorderTab extends StatelessWidget {
  const _BorderTab({
    required this.spacing,
    required this.outerSpacing,
    required this.cornerRadius,
    required this.backgroundColor,
    required this.onSpacing,
    required this.onOuterSpacing,
    required this.onCornerRadius,
    required this.onColor,
  });

  final double spacing;
  final double outerSpacing;
  final double cornerRadius;
  final int backgroundColor;
  final ValueChanged<double> onSpacing;
  final ValueChanged<double> onOuterSpacing;
  final ValueChanged<double> onCornerRadius;
  final ValueChanged<int> onColor;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Border color',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _kBorderColors.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final argb = _kBorderColors[index];
              final selected = argb == backgroundColor;
              return GestureDetector(
                onTap: () => onColor(argb),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Color(argb),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? home.linkTextColor : Colors.white24,
                      width: selected ? 2 : 1,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Icon(
              Icons.border_all_rounded,
              color: Colors.white.withValues(alpha: 0.6),
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'Inner border (between photos)',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
          ],
        ),
        Slider(value: spacing, min: 0, max: 40, onChanged: onSpacing),
        Row(
          children: [
            Icon(
              Icons.crop_free_rounded,
              color: Colors.white.withValues(alpha: 0.6),
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'Outer border (around the collage)',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
          ],
        ),
        Slider(value: outerSpacing, min: 0, max: 80, onChanged: onOuterSpacing),
        Row(
          children: [
            Icon(
              Icons.rounded_corner_rounded,
              color: Colors.white.withValues(alpha: 0.6),
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              'Corner radius',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
          ],
        ),
        Slider(value: cornerRadius, min: 0, max: 60, onChanged: onCornerRadius),
      ],
    );
  }
}
