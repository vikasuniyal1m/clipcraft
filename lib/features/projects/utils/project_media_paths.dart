// Converts sandbox media paths between absolute (runtime) and relative (on disk).

import 'package:path/path.dart' as p;

/// Path keys stored in project JSON that point at sandbox media files.
const _mediaPathKeys = {
  'sourcePath',
  'thumbnailPath',
  'coverThumbnailPath',
  'reversedCachePath',
  'privacyBlurCachePath',
  'lutPath',
  'fillImagePath',
  'personCutoutCachePath',
  'magicEraseCachePath',
  'nestedProjectPath',
};

/// Relativizes or resolves media paths inside project JSON documents.
abstract final class ProjectMediaPaths {
  static bool _isRemoteOrAssetPath(String path) {
    final lower = path.toLowerCase();
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('assets/');
  }

  /// Stores [absolute] relative to [documentsRoot] when possible.
  static String toStoredPath(String absolute, String documentsRoot) {
    if (absolute.isEmpty || _isRemoteOrAssetPath(absolute)) return absolute;
    final normalized = p.normalize(absolute);
    final root = p.normalize(documentsRoot);
    if (p.isWithin(root, normalized) || normalized == root) {
      return p.relative(normalized, from: root);
    }
    return absolute;
  }

  /// Resolves [stored] against [documentsRoot]; keeps legacy absolute paths.
  static String toAbsolutePath(String stored, String documentsRoot) {
    if (stored.isEmpty || _isRemoteOrAssetPath(stored)) return stored;
    if (p.isAbsolute(stored)) return stored;
    return p.normalize(p.join(documentsRoot, stored));
  }

  /// Rewrites media paths in [json] to be relative to [documentsRoot].
  static Map<String, dynamic> relativizeJson(
    Map<String, dynamic> json,
    String documentsRoot,
  ) {
    return _mapJson(json, (path) => toStoredPath(path, documentsRoot));
  }

  /// Rewrites media paths in [json] to absolute sandbox paths.
  static Map<String, dynamic> absolutizeJson(
    Map<String, dynamic> json,
    String documentsRoot,
  ) {
    return _mapJson(json, (path) => toAbsolutePath(path, documentsRoot));
  }

  /// Rewrites project-scoped media paths from [fromProjectId] to [toProjectId]
  /// across known sandbox folders (`editor_media`, `editor_thumbs`,
  /// `editor_covers`, `editor_freeze`, `editor_reverse`).
  static Map<String, dynamic> rewriteProjectIdInJson(
    Map<String, dynamic> json, {
    required String fromProjectId,
    required String toProjectId,
    required List<String> folders,
  }) {
    return _mapJson(json, (path) {
      if (path.isEmpty || _isRemoteOrAssetPath(path)) return path;
      var updated = path;
      for (final folder in folders) {
        final fromSeg = p.join(folder, fromProjectId);
        final toSeg = p.join(folder, toProjectId);
        if (updated.contains(fromSeg)) {
          updated = updated.replaceAll(fromSeg, toSeg);
        }
      }
      return updated;
    });
  }

  static Map<String, dynamic> _mapJson(
    Map<String, dynamic> json,
    String Function(String path) transform,
  ) {
    final out = <String, dynamic>{};
    for (final entry in json.entries) {
      final value = entry.value;
      if (_mediaPathKeys.contains(entry.key) && value is String) {
        out[entry.key] = transform(value);
      } else if (value is Map) {
        out[entry.key] = _mapJson(
          Map<String, dynamic>.from(value),
          transform,
        );
      } else if (value is List) {
        out[entry.key] = _mapList(value, transform);
      } else {
        out[entry.key] = value;
      }
    }
    return out;
  }

  static List<dynamic> _mapList(
    List<dynamic> list,
    String Function(String path) transform,
  ) {
    return [
      for (final item in list)
        if (item is Map)
          _mapJson(Map<String, dynamic>.from(item), transform)
        else
          item,
    ];
  }
}
