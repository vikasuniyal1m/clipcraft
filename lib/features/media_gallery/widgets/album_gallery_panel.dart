// ALBUM tab — device gallery with VIDEO / PHOTO / ALL filters.

import 'package:flutter/material.dart';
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
  List<AssetEntity> _assets = [];
  bool _loading = true;
  String? _error;
  bool _permanentlyDenied = false;

  @override
  void initState() {
    super.initState();
    _loadAssets();
  }

  @override
  void didUpdateWidget(AlbumGalleryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter) {
      _loadAssets();
    }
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
        return false;
      case Success(:final data) when !data:
        _permanentlyDenied = false;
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

    if (!photoState.isAuth) {
      _permanentlyDenied = photoState == PermissionState.denied ||
          photoState == PermissionState.restricted;
      _error = 'Gallery permission is required to browse your album.';
      return false;
    }

    _error = null;
    _permanentlyDenied = false;
    return true;
  }

  Future<void> _loadAssets() async {
    setState(() {
      _loading = true;
      _error = null;
      _permanentlyDenied = false;
    });

    final granted = await _ensurePermissions();
    if (!granted) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }

    try {
      final paths = await PhotoManager.getAssetPathList(
        type: _requestType,
        onlyAll: true,
      );
      if (paths.isEmpty) {
        if (mounted) {
          setState(() {
            _assets = [];
            _loading = false;
          });
        }
        return;
      }
      final page = await paths.first.getAssetListPaged(page: 0, size: 200);
      if (mounted) {
        setState(() {
          _assets = page;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load gallery.';
        });
      }
    }
  }

  Future<void> _openSettings() async {
    await const PermissionService().openAppSettingsPage();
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
        onRetry: _loadAssets,
        onOpenSettings: _openSettings,
      );
    }
    if (_assets.isEmpty) {
      return Center(
        child: Text(
          'No media found',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: home.actionLabelColor.withValues(alpha: 0.7),
              ),
        ),
      );
    }

    return GalleryMediaGrid(
      itemCount: _assets.length,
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
