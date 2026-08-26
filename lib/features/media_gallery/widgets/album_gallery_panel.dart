// ALBUM tab — device gallery with VIDEO / PHOTO / ALL filters.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../../core/api/api_result.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_button.dart';
import '../constants/media_gallery_constants.dart';
import 'gallery_chrome.dart';

/// Device album grid filtered by [filter].
class AlbumGalleryPanel extends ConsumerStatefulWidget {
  const AlbumGalleryPanel({
    super.key,
    required this.filter,
    required this.onVideoSelected,
    required this.onPhotoSelected,
  });

  final AlbumMediaFilter filter;
  final ValueChanged<AssetEntity> onVideoSelected;
  final ValueChanged<AssetEntity> onPhotoSelected;

  @override
  ConsumerState<AlbumGalleryPanel> createState() => _AlbumGalleryPanelState();
}

class _AlbumGalleryPanelState extends ConsumerState<AlbumGalleryPanel> {
  static const _pageSize = 80;

  List<AssetEntity> _assets = [];
  AssetPathEntity? _album;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _limitedAccess = false;
  String? _error;
  bool _permanentlyDenied = false;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    PhotoManager.addChangeCallback(_onLibraryChanged);
    unawaited(PhotoManager.startChangeNotify());
    unawaited(_loadAssets());
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    PhotoManager.removeChangeCallback(_onLibraryChanged);
    unawaited(PhotoManager.stopChangeNotify());
    super.dispose();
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

  /// No size / duration / date caps — fetch every image and video the OS allows.
  FilterOptionGroup get _mediaFilter {
    const unconstrainedVideo = FilterOption(
      sizeConstraint: SizeConstraint(ignoreSize: true),
      durationConstraint: DurationConstraint(
        min: Duration.zero,
        max: Duration(days: 365 * 20),
        allowNullable: true,
      ),
    );
    return FilterOptionGroup(
      imageOption: const FilterOption(
        sizeConstraint: SizeConstraint(ignoreSize: true),
      ),
      videoOption: unconstrainedVideo,
      createTimeCond: DateTimeCond(
        min: DateTime.fromMillisecondsSinceEpoch(0),
        max: DateTime.now().add(const Duration(days: 1)),
        ignore: true,
      ),
      orders: const [
        OrderOption(type: OrderOptionType.createDate, asc: false),
      ],
    );
  }

  Future<bool> _ensurePermissions() async {
    final includeVideo = widget.filter != AlbumMediaFilter.photo;
    final includePhoto = widget.filter != AlbumMediaFilter.video;

    final result = await ref
        .read(permissionServiceProvider)
        .requestAlbumGalleryPermission(
          includeVideo: includeVideo,
          includePhoto: includePhoto,
        );

    switch (result) {
      case Failure(:final message, :final code):
        _permanentlyDenied = code == 'PERMISSION_PERMANENTLY_DENIED';
        _error = message;
        _limitedAccess = false;
        return false;
      case Success(:final data) when !data:
        _permanentlyDenied = false;
        _limitedAccess = false;
        _error = 'Gallery permission is required to browse your album.';
        return false;
      case Success():
        break;
    }

    final photoState = await PhotoManager.requestPermissionExtend(
      requestOption: PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: _requestType,
          mediaLocation: false,
        ),
      ),
    );

    // isAuth is full access only. Android 14 / iOS "Select photos" is
    // limited — that still lets PhotoManager list the chosen items.
    if (!photoState.hasAccess) {
      _permanentlyDenied = photoState == PermissionState.restricted;
      _limitedAccess = false;
      _error = 'Gallery permission is required to browse your album.';
      return false;
    }

    _limitedAccess = photoState.isLimited;
    _error = null;
    _permanentlyDenied = false;
    return true;
  }

  Future<void> _loadAssets({bool showSpinner = true}) async {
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
      final paths = await PhotoManager.getAssetPathList(
        type: _requestType,
        onlyAll: true,
        filterOption: _mediaFilter,
      );
      if (paths.isEmpty) {
        if (mounted) {
          setState(() {
            _album = null;
            _assets = [];
            _hasMore = false;
            _loading = false;
          });
        }
        return;
      }

      final album = paths.firstWhere(
        (path) => path.isAll,
        orElse: () => paths.first,
      );
      final page = await album.getAssetListPaged(page: 0, size: _pageSize);
      if (mounted) {
        setState(() {
          _album = album;
          _assets = page;
          _hasMore = page.length >= _pageSize;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _album = null;
          _assets = [];
          _hasMore = false;
          _error = 'Could not load gallery.';
        });
      }
    }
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

  Future<void> _manageLimitedSelection() async {
    await PhotoManager.presentLimited(type: _requestType);
    if (mounted) await _loadAssets(showSpinner: false);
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
      widget.onPhotoSelected(asset);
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
        onRetry: () => unawaited(_loadAssets()),
        onOpenSettings: () => unawaited(_openSettings()),
      );
    }
    if (_assets.isEmpty) {
      return Column(
        children: [
          if (_limitedAccess) _LimitedAccessBanner(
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
    required this.onRetry,
    required this.onOpenSettings,
  });

  final String message;
  final bool permanentlyDenied;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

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
            const SizedBox(height: 20),
            CustomButton(
              label:
                  permanentlyDenied ? 'Open Settings' : 'Allow gallery access',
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
class GalleryAssetThumbnail extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return FutureBuilder<Widget?>(
      future: _buildImage(),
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
    if (isOriginal) {
      final file = await entity.originFile;
      if (file == null) return null;
      return Image.file(file, fit: fit);
    }
    final data = await entity.thumbnailDataWithSize(thumbnailSize);
    if (data == null) return null;
    return Image.memory(data, fit: fit);
  }
}
