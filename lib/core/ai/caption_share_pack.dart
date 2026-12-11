// Structured social copy generated from a video transcript.

/// Title, description and hashtags ready to paste under a Reel / Short.
class CaptionSharePack {
  /// Creates a [CaptionSharePack].
  const CaptionSharePack({
    required this.title,
    required this.description,
    required this.hashtags,
    this.hook = '',
    this.cta = '',
  });

  /// Parses model JSON into a pack (missing fields become empty).
  factory CaptionSharePack.fromJson(Map<String, dynamic> json) {
    final rawTags = json['hashtags'];
    final tags = <String>[];
    if (rawTags is List) {
      for (final tag in rawTags) {
        final text = tag.toString().trim();
        if (text.isEmpty) continue;
        tags.add(text.startsWith('#') ? text : '#$text');
      }
    } else if (rawTags is String && rawTags.trim().isNotEmpty) {
      for (final part in rawTags.split(RegExp(r'[\s,]+'))) {
        final text = part.trim();
        if (text.isEmpty) continue;
        tags.add(text.startsWith('#') ? text : '#$text');
      }
    }
    return CaptionSharePack(
      title: _stringField(json['title']),
      description: _stringField(json['description']),
      hashtags: tags,
      hook: _stringField(json['hook']),
      cta: _stringField(json['cta']),
    );
  }

  static String _stringField(Object? value) {
    if (value == null) return '';
    return value.toString().trim();
  }

  /// Short catchy title (≤ ~60 chars).
  final String title;

  /// 1–2 sentence post description.
  final String description;

  /// Hashtags including leading `#`.
  final List<String> hashtags;

  /// Opening hook line for on-screen text.
  final String hook;

  /// Closing call-to-action.
  final String cta;

  /// Flat string for clipboard / TTS.
  String get clipboardText {
    final buffer = StringBuffer();
    if (title.isNotEmpty) buffer.writeln(title);
    if (description.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.writeln(description);
    }
    if (hashtags.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.write(hashtags.join(' '));
    }
    return buffer.toString().trim();
  }

  /// Preferred narration script for TTS.
  String get voiceScript {
    final parts = <String>[
      if (hook.isNotEmpty) hook,
      if (description.isNotEmpty) description,
      if (cta.isNotEmpty) cta,
    ];
    if (parts.isNotEmpty) return parts.join(' ');
    if (title.isNotEmpty) return title;
    return clipboardText;
  }
}
