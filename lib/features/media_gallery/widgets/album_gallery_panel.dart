// ALBUM tab — device gallery with VIDEO / PHOTO / ALL filters.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_button.dart';
import '../constants/media_gallery_constants.dart';
import 'gallery_chrome.dart';

/// Device album grid filtered by [filter].
/// Thumbnail bytes by asset id + size, bounded (LRU). Reusing the same
/// `Uint8List` lets Flutter's image cache hit when tiles scroll back into view.
final Map<String, Future<Uint8List?>> _thumbCache = <String, Future<Uint8List?>>{};
const int _thumbCacheMax = 300;

Future<Uint8List?> _cachedThumb(AssetEntity entity, ThumbnailSize size) {
  final key = '${entity.id}_${size.width}x${size.height}';
  final future = _thumbCache.remove(key) ?? entity.thumbnailDataWithSize(size);
  _thumbCache[key] = future;
  while (_thumbCache.length > _thumbCacheMax) {
    _thumbCache.remove(_thumbCache.keys.first);
  }
  return future;
}

class AlbumGalleryPanel extends ConsumerStatefulWidget {
  const AlbumGalleryPanel({
    super.key,
    required this.filter,
    required this.onVideoSelected,
    this.onPhotoSelected,
    this.onSystemVideoPicked,
    this.onPhotoToggled,
    this.selectionNumberOf,
  }) : assert(
         onPhotoSelected != null || onPhotoToggled != null,
         'Pass onPhotoSelected for single-select, or onPhotoToggled '
         '(+ optionally selectionNumberOf) for multi-select.',
       );

  final AlbumMediaFilter filter;
  final ValueChanged<AssetEntity> onVideoSelected;

  /// Single-select tap handler — fires once per tap.
  final ValueChanged<AssetEntity>? onPhotoSelected;

  /// Fallback when full album access is denied — system Photo Picker path.
  final void Function(String path, String displayName)? onSystemVideoPicked;

  /// Multi-select mode switch: when set, every photo tap calls this
  /// instead of [onPhotoSelected], so the caller can toggle the asset
  /// in/out of its own selection set.
  final ValueChanged<AssetEntity>? onPhotoToggled;

  /// In multi-select mode, the 1-based selection order to badge a tile
  /// with (null = not selected). Ignored when [onPhotoToggled] is null.
  final int? Function(AssetEntity asset)? selectionNumberOf;

  @override
  ConsumerState<AlbumGalleryPanel> createState() => _AlbumGalleryPanelState();
}

class _AlbumGalleryPanelState extends ConsumerState<AlbumGalleryPanel>
    with WidgetsBindingObserver {
  static const _pageSize = 80;

  List<AssetEntity> _assets = [];
  AssetPathEntity? _album;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _limitedAccess = false;
  String? _error;
  bool _permanentlyDenied = false;
  bool _pickingSystem = false;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PhotoManager.addChangeCallback(_onLibraryChanged);
    unawaited(PhotoManager.startChangeNotify());
    unawaited(_loadAssets());
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    PhotoManager.removeChangeCallback(_onLibraryChanged);
    unawaited(PhotoManager.stopChangeNotify());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only refetch when the user may have changed Photos access in Settings
    // (error or empty state). Otherwise keep loaded pages and scroll position,
    // and don't re-run the permission flow here.
    if (state == AppLifecycleState.resumed &&
        (_error != null || _assets.isEmpty)) {
      unawaited(
        _loadAssets(
          showSpinner: true,
          clearCache: true,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(AlbumGalleryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter) {
      unawaited(_loadAssets());
    }
  }

  void _onLibraryChanged(MethodCall _) {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) unawaited(_loadAssets(showSpinner: false));
    });
  }

  /// Soft gallery filter — avoid exotic constraints that crash some OEM MediaStores.
  FilterOptionGroup get _mediaFilter {
    return FilterOptionGroup(
      imageOption: const FilterOption(
        sizeConstraint: SizeConstraint(ignoreSize: true),
      ),
      videoOption: const FilterOption(
        sizeConstraint: SizeConstraint(ignoreSize: true),
        durationConstraint: DurationConstraint(allowNullable: true),
      ),
      orders: const [OrderOption(type: OrderOptionType.createDate, asc: false)],
    );
  }

  Future<bool> _ensurePermissions() async {
    final includeVideo = widget.filter != AlbumMediaFilter.photo;
    final includePhoto = widget.filter != AlbumMediaFilter.video;

    // Soft OS prompt via permission_handler. Do NOT hard-fail here —
    // Settings can show Allow while this plugin still reports denied, and
    // PhotoManager is what actually unlocks the MediaStore.
    try {
      await ref
          .read(permissionServiceProvider)
          .requestAlbumGalleryPermission(
            includeVideo: includeVideo,
            includePhoto: includePhoto,
          );
    } catch (_) {}

    final photoState = await PhotoManager.requestPermissionExtend(
      requestOption: PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: _requestType,
          mediaLocation: false,
        ),
      ),
    );

    // isAuth = full access. hasAccess also covers Android 14 / iOS limited.
    if (photoState.hasAccess) {
      _limitedAccess = photoState.isLimited;
      _error = null;
      _permanentlyDenied = false;
      return true;
    }

    _limitedAccess = false;
    _permanentlyDenied =
        photoState == PermissionState.restricted ||
        photoState == PermissionState.denied;
    _error = _permanentlyDenied
        ? 'Gallery access is turned off. Open Settings to allow it, or pick videos below.'
        : 'Gallery permission is needed to browse your album. You can still pick videos below.';
    return false;
  }

  /// Bumped per load so a slower, older load (e.g. the previous filter) can't
  /// overwrite results from the newest one.
  int _loadGen = 0;

  Future<void> _loadAssets({
    bool showSpinner = true,
    bool clearCache = false,
  }) async {
    final gen = ++_loadGen;
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _permanentlyDenied = false;
        _hasMore = false;
        _loadingMore = false;
      });
    } else if (mounted) {
      setState(() {
        _error = null;
        _permanentlyDenied = false;
      });
    }

    final granted = await _ensurePermissions();
    if (!granted) {
      if (mounted) {
        setState(() {
          _loading = false;
          _album = null;
          _assets = [];
          _hasMore = false;
        });
      }
      return;
    }

    try {
      // Only after Settings / permission changes — not on every page load.
      if (clearCache) {
        try {
          await PhotoManager.clearFileCache();
        } catch (_) {}
      }

      final page = await _fetchFirstPage();
      if (!mounted || gen != _loadGen) return;

      if (page.assets.isEmpty && _limitedAccess) {
        setState(() {
          _album = page.album;
          _assets = const [];
          _hasMore = false;
          _loading = false;
          _error = null;
        });
        return;
      }

      setState(() {
        _album = page.album;
        _assets = page.assets;
        _hasMore = page.assets.length >= _pageSize;
        _loading = false;
        _error = null;
        _permanentlyDenied = false;
      });
    } catch (error, stack) {
      debugPrint('AlbumGalleryPanel load failed: $error\n$stack');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _album = null;
        _assets = [];
        _hasMore = false;
        // Keep system-picker fallback available; retry after Settings return.
        _error =
            'Could not load gallery. Tap Allow / Retry, or Pick videos below.';
        _permanentlyDenied = false;
      });
    }
  }

  Future<({AssetPathEntity? album, List<AssetEntity> assets})>
  _fetchFirstPage() async {
    // Prefer filtered "All" album; fall back to unfiltered list on OEM quirks.
    var paths = await PhotoManager.getAssetPathList(
      type: _requestType,
      onlyAll: true,
      filterOption: _mediaFilter,
    );
    if (paths.isEmpty) {
      paths = await PhotoManager.getAssetPathList(
        type: _requestType,
        onlyAll: false,
        hasAll: true,
        filterOption: _mediaFilter,
      );
    }
    if (paths.isEmpty) {
      paths = await PhotoManager.getAssetPathList(
        type: _requestType,
        onlyAll: false,
        hasAll: true,
      );
    }
    if (paths.isEmpty) {
      return (album: null, assets: const <AssetEntity>[]);
    }

    final album = paths.firstWhere(
      (path) => path.isAll,
      orElse: () => paths.first,
    );
    final assets = await album.getAssetListPaged(page: 0, size: _pageSize);
    return (album: album, assets: assets);
  }

  Future<void> _loadMore() async {
    final album = _album;
    if (album == null || _loading || _loadingMore || !_hasMore) return;

    setState(() => _loadingMore = true);
    try {
      final pageIndex = _assets.length ~/ _pageSize;
      final page = await album.getAssetListPaged(
        page: pageIndex,
        size: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        if (page.isEmpty) {
          _hasMore = false;
        } else {
          final seen = _assets.map((asset) => asset.id).toSet();
          final fresh = page.where((asset) => seen.add(asset.id)).toList();
          _assets = [..._assets, ...fresh];
          _hasMore = page.length >= _pageSize;
        }
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingMore = false;
          _hasMore = false;
        });
      }
    }
  }

  Future<void> _openSettings() async {
    await const PermissionService().openAppSettingsPage();
  }

  Future<void> _pickViaSystemPicker() async {
    final onPicked = widget.onSystemVideoPicked;
    if (onPicked == null || _pickingSystem) return;
    setState(() => _pickingSystem = true);
    try {
      await ref
          .read(permissionServiceProvider)
          .prepareSystemMediaPicker(
            includeVideo: true,
            includePhoto: widget.filter != AlbumMediaFilter.video,
          );
      final picker = ImagePicker();
      final files = await picker.pickMultipleMedia(requestFullMetadata: false);
      if (!mounted) return;
      final videos = files.where(_isVideoXFile).toList();
      if (videos.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select at least one video.')),
        );
        return;
      }
      final first = videos.first;
      onPicked(first.path, first.name);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the system media picker.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingSystem = false);
    }
  }

  bool _isVideoXFile(XFile file) {
    final mime = file.mimeType?.toLowerCase();
    if (mime != null && mime.startsWith('video/')) return true;
    const exts = {'.mp4', '.mov', '.m4v', '.avi', '.mkv', '.webm', '.3gp'};
    return exts.contains(p.extension(file.path).toLowerCase());
  }

  Future<void> _manageLimitedSelection() async {
    await PhotoManager.presentLimited(type: _requestType);
    if (mounted) {
      await _loadAssets(showSpinner: false, clearCache: true);
    }
  }

  RequestType get _requestType {
    switch (widget.filter) {
      case AlbumMediaFilter.video:
        return RequestType.video;
      case AlbumMediaFilter.photo:
        return RequestType.image;
      case AlbumMediaFilter.all:
        return RequestType.common;
    }
  }

  void _onTap(AssetEntity asset) {
    if (asset.type == AssetType.video) {
      widget.onVideoSelected(asset);
    } else if (asset.type == AssetType.image) {
      final toggle = widget.onPhotoToggled;
      if (toggle != null) {
        toggle(asset);
      } else {
        widget.onPhotoSelected!(asset);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: home.linkTextColor),
      );
    }
    if (_error != null) {
      return _PermissionPrompt(
        message: _error!,
        permanentlyDenied: _permanentlyDenied,
        picking: _pickingSystem,
        showSystemPicker:
            widget.onSystemVideoPicked != null &&
            widget.filter != AlbumMediaFilter.photo,
        onRetry: () => unawaited(_loadAssets(clearCache: true)),
        onOpenSettings: () => unawaited(_openSettings()),
        onPickFiles: () => unawaited(_pickViaSystemPicker()),
      );
    }
    if (_assets.isEmpty) {
      return Column(
        children: [
          if (_limitedAccess)
            _LimitedAccessBanner(
              onManage: () => unawaited(_manageLimitedSelection()),
            ),
          Expanded(
            child: Center(
              child: Text(
                _limitedAccess
                    ? 'No selected media yet. Tap Manage to add photos or videos.'
                    : 'No media found',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: home.actionLabelColor.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (_limitedAccess)
          _LimitedAccessBanner(
            onManage: () => unawaited(_manageLimitedSelection()),
          ),
        Expanded(
          child: GalleryMediaGrid(
            itemCount: _assets.length,
            onEndReached: () => unawaited(_loadMore()),
            itemBuilder: (context, index) {
              final asset = _assets[index];
              final selectionNumber = widget.onPhotoToggled == null
                  ? null
                  : widget.selectionNumberOf?.call(asset);
              return GestureDetector(
                onTap: () => _onTap(asset),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(GalleryLayout.tileRadius),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GalleryAssetThumbnail(
                        entity: asset,
                        thumbnailSize: const ThumbnailSize.square(300),
                        fit: BoxFit.cover,
                      ),
                      if (asset.type == AssetType.video)
                        Positioned(
                          left: 6,
                          bottom: 6,
                          child: GalleryDurationBadge(
                            label: _formatDuration(asset.duration),
                          ),
                        ),
                      if (selectionNumber != null)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: home.linkTextColor,
                                width: 3,
                              ),
                            ),
                          ),
                        ),
                      if (widget.onPhotoToggled != null)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selectionNumber != null
                                  ? home.linkTextColor
                                  : Colors.black.withValues(alpha: 0.35),
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                            child: selectionNumber != null
                                ? Text(
                                    '$selectionNumber',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (_loadingMore)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: home.linkTextColor,
              ),
            ),
          ),
      ],
    );
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (m > 0) {
      return '$m:${s.toString().padLeft(2, '0')}';
    }
    return ':${s.toString().padLeft(2, '0')}';
  }
}

class _LimitedAccessBanner extends StatelessWidget {
  const _LimitedAccessBanner({required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    return Material(
      color: home.createCardColor.withValues(alpha: 0.92),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Showing selected media only. Manage access to add more.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: home.brandTextColor,
                ),
              ),
            ),
            TextButton(
              onPressed: onManage,
              child: Text(
                'Manage',
                style: TextStyle(
                  color: home.linkTextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionPrompt extends StatelessWidget {
  const _PermissionPrompt({
    required this.message,
    required this.permanentlyDenied,
    required this.picking,
    required this.showSystemPicker,
    required this.onRetry,
    required this.onOpenSettings,
    required this.onPickFiles,
  });

  final String message;
  final bool permanentlyDenied;
  final bool picking;
  final bool showSystemPicker;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;
  final VoidCallback onPickFiles;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: home.linkTextColor,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: home.brandTextColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              showSystemPicker
                  ? 'You can still pick videos with the system picker — full album browse needs gallery access.'
                  : 'Allow gallery access in Settings, then return here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: home.actionLabelColor.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 20),
            if (showSystemPicker) ...[
              CustomButton(
                label: picking ? 'Opening…' : 'Pick videos',
                onPressed: picking ? null : onPickFiles,
              ),
              const SizedBox(height: 10),
            ],
            CustomButton(
              label: permanentlyDenied
                  ? 'Open Settings'
                  : 'Allow gallery access',
              onPressed: permanentlyDenied ? onOpenSettings : onRetry,
            ),
            if (!permanentlyDenied) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onOpenSettings,
                child: Text(
                  'Open Settings',
                  style: TextStyle(color: home.linkTextColor),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Thumbnail widget for [AssetEntity].
class GalleryAssetThumbnail extends StatefulWidget {
  const GalleryAssetThumbnail({
    super.key,
    required this.entity,
    this.isOriginal = false,
    this.thumbnailSize = const ThumbnailSize.square(200),
    this.fit = BoxFit.cover,
  });

  final AssetEntity entity;
  final bool isOriginal;
  final ThumbnailSize thumbnailSize;
  final BoxFit fit;

  @override
  State<GalleryAssetThumbnail> createState() => _GalleryAssetThumbnailState();
}

class _GalleryAssetThumbnailState extends State<GalleryAssetThumbnail> {
  late Future<Widget?> _future;

  @override
  void initState() {
    super.initState();
    _future = _buildImage();
  }

  @override
  void didUpdateWidget(covariant GalleryAssetThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entity.id != widget.entity.id ||
        oldWidget.isOriginal != widget.isOriginal ||
        oldWidget.thumbnailSize.width != widget.thumbnailSize.width ||
        oldWidget.thumbnailSize.height != widget.thumbnailSize.height ||
        oldWidget.fit != widget.fit) {
      _future = _buildImage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return FutureBuilder<Widget?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          return snapshot.data!;
        }
        return ColoredBox(
          color: home.createCardColor,
          child: Icon(
            Icons.image_outlined,
            color: home.actionLabelColor.withValues(alpha: 0.35),
          ),
        );
      },
    );
  }

  Future<Widget?> _buildImage() async {
    // ~2x logical tile size — avoid View.of(context) from initState.
    final cacheWidth =
        (widget.thumbnailSize.width * 2).round().clamp(64, 512);
    if (widget.isOriginal) {
      final file = await widget.entity.originFile;
      if (file == null) return null;
      return Image.file(
        file,
        fit: widget.fit,
        cacheWidth: 1080,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
      );
    }
    final data = await _cachedThumb(widget.entity, widget.thumbnailSize);
    if (data == null) return null;
    return Image.memory(
      data,
      fit: widget.fit,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
    );
  }
}
