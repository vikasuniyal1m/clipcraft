// Local editor project document (timeline graph stored as JSON on disk).

import 'audio_track.dart';
import 'canvas_preset.dart';
import 'video_clip.dart';

/// Canvas size and background for export composition.
class ProjectCanvas {
  /// Creates a [ProjectCanvas] for [preset].
  const ProjectCanvas({
    required this.preset,
    required this.width,
    required this.height,
    this.backgroundColor = '#000000',
    this.contentScale = 0,
    this.contentOffsetX = 0,
    this.contentOffsetY = 0,
  });

  /// Builds canvas dimensions from a [CanvasPreset].
  factory ProjectCanvas.fromPreset(CanvasPreset preset) {
    return ProjectCanvas(
      preset: preset,
      width: preset.width,
      height: preset.height,
    );
  }

  /// Parses canvas from project JSON `canvas` object.
  factory ProjectCanvas.fromJson(Map<String, dynamic> json) {
    final preset = CanvasPresetX.fromStorageKey(json['aspectRatio'] as String?);
    final rawScale = json['contentScale'];
    final scale = rawScale is int
        ? rawScale
        : rawScale is num
            ? rawScale.round()
            : 0;
    return ProjectCanvas(
      preset: preset,
      width: json['width'] as int? ?? preset.width,
      height: json['height'] as int? ?? preset.height,
      backgroundColor: json['backgroundColor'] as String? ?? '#000000',
      contentScale: scale.clamp(-50, 50),
      contentOffsetX: (json['contentOffsetX'] as num?)?.toDouble() ?? 0,
      contentOffsetY: (json['contentOffsetY'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Aspect preset used for the composition frame.
  final CanvasPreset preset;

  /// Export width in pixels.
  final int width;

  /// Export height in pixels.
  final int height;

  /// Hex background behind letterboxed video (e.g. `#000000`).
  final String backgroundColor;

  /// InShot-style size slider (−50 … +50). `0` = default fit.
  final int contentScale;

  /// Horizontal pan of media inside the canvas (−1 … +1).
  final double contentOffsetX;

  /// Vertical pan of media inside the canvas (−1 … +1).
  final double contentOffsetY;

  /// Preview / layout scale factor derived from [contentScale].
  double get previewScale {
    // −50 → 0.7×, 0 → 1.0×, +50 → 1.4×
    return 1.0 + (contentScale / 50.0) * 0.4;
  }

  /// Serializes to project JSON.
  Map<String, dynamic> toJson() {
    return {
      'aspectRatio': preset.storageKey,
      'width': width,
      'height': height,
      'backgroundColor': backgroundColor,
      'contentScale': contentScale,
      'contentOffsetX': contentOffsetX,
      'contentOffsetY': contentOffsetY,
    };
  }

  /// Copy with optional overrides.
  ProjectCanvas copyWith({
    CanvasPreset? preset,
    int? width,
    int? height,
    String? backgroundColor,
    int? contentScale,
    double? contentOffsetX,
    double? contentOffsetY,
  }) {
    final nextPreset = preset ?? this.preset;
    return ProjectCanvas(
      preset: nextPreset,
      width: width ?? (preset != null ? nextPreset.width : this.width),
      height: height ?? (preset != null ? nextPreset.height : this.height),
      backgroundColor: backgroundColor ?? this.backgroundColor,
      contentScale: (contentScale ?? this.contentScale).clamp(-50, 50),
      contentOffsetX:
          (contentOffsetX ?? this.contentOffsetX).clamp(-1.0, 1.0),
      contentOffsetY:
          (contentOffsetY ?? this.contentOffsetY).clamp(-1.0, 1.0),
    );
  }
}

/// A saved video editing project (local draft).
class EditorProject {
  /// Creates an [EditorProject].
  const EditorProject({
    required this.id,
    required this.name,
    required this.canvas,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.videoClips = const [],
    this.audioTracks = const [],
  });

  /// Builds a new empty project with generated [id] and timestamps.
  factory EditorProject.create({
    required String id,
    required String name,
    required CanvasPreset canvasPreset,
  }) {
    final now = DateTime.now().toUtc();
    return EditorProject(
      id: id,
      name: name,
      canvas: ProjectCanvas.fromPreset(canvasPreset),
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Parses a project from on-disk JSON.
  factory EditorProject.fromJson(Map<String, dynamic> json) {
    final tracks = json['videoTracks'] as List<dynamic>? ?? const [];
    final clipsJson = tracks.isNotEmpty
        ? (tracks.first as Map<String, dynamic>)['clips'] as List<dynamic>? ??
            const []
        : const [];

    final audioRaw = json['audioTracks'] as List<dynamic>? ?? const [];
    final audioJson = <Map<String, dynamic>>[];
    for (final item in audioRaw) {
      if (item is Map) {
        // Flat track OR { id, clips: [...] } container.
        if (item.containsKey('sourcePath')) {
          audioJson.add(Map<String, dynamic>.from(item));
        } else {
          final clips = item['clips'] as List<dynamic>? ?? const [];
          for (final clip in clips) {
            if (clip is Map) {
              audioJson.add(Map<String, dynamic>.from(clip));
            }
          }
        }
      }
    }

    return EditorProject(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Untitled',
      canvas: ProjectCanvas.fromJson(
        Map<String, dynamic>.from(json['canvas'] as Map? ?? const {}),
      ),
      createdAt: _parseDateTime(json['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _parseDateTime(json['updatedAt']) ?? DateTime.now().toUtc(),
      version: json['version'] as int? ?? 1,
      videoClips: clipsJson
          .map(
            (item) => VideoClip.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      audioTracks: audioJson.map(AudioTrack.fromJson).toList(),
    );
  }

  /// Stable project id (UUID-style string).
  final String id;

  /// User-visible project title.
  final String name;

  /// Canvas / aspect configuration.
  final ProjectCanvas canvas;

  /// Creation time (UTC).
  final DateTime createdAt;

  /// Last save time (UTC).
  final DateTime updatedAt;

  /// Schema version for future migrations.
  final int version;

  /// Imported clips on the primary video track.
  final List<VideoClip> videoClips;

  /// Music / BGM clips on the audio track.
  final List<AudioTrack> audioTracks;

  /// Total visible timeline length in milliseconds.
  int get timelineDurationMs {
    var maxMs = 0;
    for (final clip in videoClips) {
      final end = clip.timelineStartMs + clip.visibleDurationMs;
      if (end > maxMs) maxMs = end;
    }
    for (final track in audioTracks) {
      final end = track.timelineStartMs + track.visibleDurationMs;
      if (end > maxMs) maxMs = end;
    }
    return maxMs;
  }

  /// Serializes to JSON for local persistence.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'canvas': canvas.toJson(),
      'videoTracks': [
        {
          'id': 'track-v1',
          'clips': videoClips.map((clip) => clip.toJson()).toList(),
        },
      ],
      'audioTracks': [
        {
          'id': 'track-a1',
          'clips': audioTracks.map((track) => track.toJson()).toList(),
        },
      ],
      'textLayers': const [],
      'stickerLayers': const [],
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'version': version,
    };
  }

  /// Returns a copy with optional field overrides.
  EditorProject copyWith({
    String? name,
    ProjectCanvas? canvas,
    DateTime? updatedAt,
    List<VideoClip>? videoClips,
    List<AudioTrack>? audioTracks,
  }) {
    return EditorProject(
      id: id,
      name: name ?? this.name,
      canvas: canvas ?? this.canvas,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version,
      videoClips: videoClips ?? this.videoClips,
      audioTracks: audioTracks ?? this.audioTracks,
    );
  }

  static DateTime? _parseDateTime(Object? value) {
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
