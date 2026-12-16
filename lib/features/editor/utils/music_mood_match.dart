// Maps project vibe → Featured Music category for mood match.

import '../../projects/models/editor_project.dart';
import '../models/featured_music_catalog.dart';

/// Suggests a Featured Music category from timeline signals.
String suggestMusicMoodCategory(EditorProject project) {
  final look = project.look;
  final effect = look.visualEffect?.toLowerCase() ?? '';
  final filter = look.filterPreset.toLowerCase();
  final hasVo = project.audioTracks.any((t) => t.lane == 1);
  final shortForm = project.timelineDurationMs > 0 &&
      project.timelineDurationMs <= 45000;

  if (effect.contains('shake') ||
      effect.contains('vibrate') ||
      effect.contains('thrill') ||
      effect.contains('beat')) {
    return 'Rock';
  }
  if (filter.contains('romance') ||
      filter.contains('warm') ||
      filter.contains('wedding')) {
    return 'Romance';
  }
  if (filter.contains('cinema') ||
      filter.contains('film') ||
      effect.contains('ken') ||
      effect.contains('slow_zoom')) {
    return 'Cinematic';
  }
  if (hasVo || filter.contains('soft') || filter.contains('fade')) {
    return 'Chill';
  }
  if (shortForm || filter.contains('vibrant') || filter.contains('pop')) {
    return 'Happy';
  }
  return 'Hot';
}

/// Songs in [category], falling back to Hot / full catalog.
List<FeaturedMusicSong> songsForMood(String category) {
  final hit =
      FeaturedMusicCatalog.songs.where((s) => s.category == category).toList();
  if (hit.isNotEmpty) return hit;
  final hot =
      FeaturedMusicCatalog.songs.where((s) => s.category == 'Hot').toList();
  return hot.isNotEmpty ? hot : FeaturedMusicCatalog.songs;
}
