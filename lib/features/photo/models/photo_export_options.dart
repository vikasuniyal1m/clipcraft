/// Gallery export format / social canvas presets for still photos.

enum PhotoExportFormat { png, jpg, webp }

/// Target canvas framing before encode (letterbox / crop-to-fit).
enum PhotoSocialPreset {
  /// Keep editor canvas as-is.
  original,

  /// 1:1 Instagram post.
  igPost,

  /// 4:5 Instagram feed portrait.
  igPortrait,

  /// 9:16 Stories / Reels still.
  igStory,
}

class PhotoExportOptions {
  const PhotoExportOptions({
    this.format = PhotoExportFormat.png,
    this.jpgQuality = 92,
    this.preset = PhotoSocialPreset.original,
  });

  final PhotoExportFormat format;
  final int jpgQuality;
  final PhotoSocialPreset preset;

  /// Width / height for [preset], or null for original.
  double? get targetAspect => switch (preset) {
        PhotoSocialPreset.original => null,
        PhotoSocialPreset.igPost => 1.0,
        PhotoSocialPreset.igPortrait => 4 / 5,
        PhotoSocialPreset.igStory => 9 / 16,
      };

  String get fileExtension => switch (format) {
        PhotoExportFormat.jpg => 'jpg',
        PhotoExportFormat.webp => 'webp',
        PhotoExportFormat.png => 'png',
      };
}
