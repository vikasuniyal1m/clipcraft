// MATERIAL tab — categories, CLIPS search/filters, filled pack grids.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../constants/media_gallery_constants.dart';
import 'gallery_chrome.dart';

/// Stock material browser (CLIPS, INTRO, OUTRO, …).
class MaterialGalleryPanel extends StatefulWidget {
  const MaterialGalleryPanel({
    super.key,
    required this.onClipSelected,
  });

  final ValueChanged<MaterialClipItem> onClipSelected;

  @override
  State<MaterialGalleryPanel> createState() => _MaterialGalleryPanelState();
}

class _MaterialGalleryPanelState extends State<MaterialGalleryPanel> {
  int _categoryIndex = 0;
  int _filterIndex = 0;
  String? _selectedClipId;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  MaterialCategory get _category => MaterialCategories.items[_categoryIndex];

  bool get _isClips => _category.id == 'clips';

  List<MaterialClipItem> get _visibleItems {
    return MockMaterialClips.forCategory(
      _category.id,
      filterId: _isClips ? ClipsFilters.items[_filterIndex].id : null,
      query: _isClips ? _searchController.text : '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GalleryCategoryBar<MaterialCategory>(
          items: MaterialCategories.items,
          selectedIndex: _categoryIndex,
          labelOf: (c) => c.label,
          onSelected: (index) {
            setState(() {
              _categoryIndex = index;
              _selectedClipId = null;
              _searchController.clear();
              _filterIndex = 0;
            });
          },
        ),
        if (_isClips) ...[
          const SizedBox(height: 4),
          GallerySearchBar(
            controller: _searchController,
            hintText: 'Search trending clips, memes…',
            onChanged: (_) => setState(() {}),
            onClear: () {
              _searchController.clear();
              setState(() {});
            },
          ),
          const SizedBox(height: 14),
          GalleryFilterChipBar(
            labels: ClipsFilters.labels,
            selectedIndex: _filterIndex,
            onSelected: (index) {
              setState(() {
                _filterIndex = index;
                _searchController.clear();
              });
            },
          ),
          const SizedBox(height: 14),
        ] else
          const SizedBox(height: 8),
        Expanded(child: _buildGrid(home)),
      ],
    );
  }

  Widget _buildGrid(EditorHomeTheme home) {
    final items = _visibleItems;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Nothing here yet — try another filter',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: home.actionLabelColor.withValues(alpha: 0.75),
                ),
          ),
        ),
      );
    }

    return GalleryMediaGrid(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return GalleryNetworkClipTile(
          item: item,
          selected: item.id == _selectedClipId,
          onTap: () {
            setState(() => _selectedClipId = item.id);
            widget.onClipSelected(item);
          },
        );
      },
    );
  }
}
