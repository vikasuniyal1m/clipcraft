// Labels, category models, and mock data for Album + Material gallery.

import 'package:flutter/material.dart';

/// Top-level source: device album vs stock material library.
enum GallerySourceTab { album, material }

/// Album sub-filter.
enum AlbumMediaFilter { video, photo, all }

/// One Material library category (CLIPS, INTRO, …).
class MaterialCategory {
  const MaterialCategory({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;
}

/// Material category chips (horizontal scroll) — reuse across gallery UIs.
abstract final class MaterialCategories {
  static const items = <MaterialCategory>[
    MaterialCategory(
      id: 'clips',
      label: 'CLIPS',
      icon: Icons.gif_box_outlined,
    ),
    MaterialCategory(
      id: 'intro',
      label: 'INTRO',
      icon: Icons.movie_filter_outlined,
    ),
    MaterialCategory(
      id: 'outro',
      label: 'OUTRO',
      icon: Icons.flag_outlined,
    ),
    MaterialCategory(
      id: 'transition',
      label: 'TRANSITION',
      icon: Icons.swap_horiz_outlined,
    ),
    MaterialCategory(
      id: 'atmosphere',
      label: 'ATMOSPHERE',
      icon: Icons.waves_outlined,
    ),
    MaterialCategory(
      id: 'background',
      label: 'BACKGROUND',
      icon: Icons.wallpaper_outlined,
    ),
    MaterialCategory(
      id: 'social',
      label: 'SOCIAL',
      icon: Icons.share_outlined,
    ),
    MaterialCategory(
      id: 'green_screen',
      label: 'GREEN SCREEN',
      icon: Icons.filter_center_focus_outlined,
    ),
    MaterialCategory(
      id: 'empty_shot',
      label: 'EMPTY SHOT',
      icon: Icons.crop_free_outlined,
    ),
    MaterialCategory(
      id: 'picture_festival',
      label: 'PICTURE FESTIVAL',
      icon: Icons.celebration_outlined,
    ),
    MaterialCategory(
      id: 'with_shot',
      label: 'WITH SHOT',
      icon: Icons.photo_camera_outlined,
    ),
    MaterialCategory(
      id: 'back_clips',
      label: 'BACK CLIPS',
      icon: Icons.video_library_outlined,
    ),
  ];

  static List<String> get labels =>
      items.map((e) => e.label).toList(growable: false);
}

/// One CLIPS filter chip (Trending, Meme, …).
class ClipsFilter {
  const ClipsFilter({
    required this.id,
    required this.label,
  });

  final String id;
  final String label;
}

/// CLIPS filter chips (shown under GIPHY search).
abstract final class ClipsFilters {
  static const items = <ClipsFilter>[
    ClipsFilter(id: 'trending', label: 'Trending'),
    ClipsFilter(id: 'meme', label: 'Meme'),
    ClipsFilter(id: 'transitions', label: 'Transitions'),
    ClipsFilter(id: 'countdown', label: 'Countdown'),
    ClipsFilter(id: 'reaction', label: 'Reaction'),
    ClipsFilter(id: 'bye', label: 'BYE'),
    ClipsFilter(id: 'love', label: 'Love'),
    ClipsFilter(id: 'shocked', label: 'Shocked'),
    ClipsFilter(id: 'excited', label: 'Excited'),
    ClipsFilter(id: 'laughing', label: 'Laughing'),
    ClipsFilter(id: 'sorry', label: 'Sorry'),
  ];

  static List<String> get labels =>
      items.map((e) => e.label).toList(growable: false);
}

/// Placeholder clip / pack tile for Material grids (API later).
class MaterialClipItem {
  const MaterialClipItem({
    required this.id,
    required this.thumbnailUrl,
    required this.durationLabel,
    required this.categoryId,
    this.filterId = '',
    this.title = '',
    this.needsDownload = true,
  });

  final String id;
  final String thumbnailUrl;
  final String durationLabel;
  final String categoryId;
  final String filterId;
  final String title;
  final bool needsDownload;
}

/// Mock material library — replace with GIPHY / pack APIs later.
abstract final class MockMaterialClips {
  static const _g = 'https://media.giphy.com/media';

  static const all = <MaterialClipItem>[
    // —— CLIPS / Trending ——
    MaterialClipItem(
      id: 'tr1',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Cat wave',
    ),
    MaterialClipItem(
      id: 'tr2',
      thumbnailUrl: '$_g/26ufdipQqU2lhNA4g/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Dance',
    ),
    MaterialClipItem(
      id: 'tr3',
      thumbnailUrl: '$_g/l0MYt5jPR6QX5pnqM/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Yes nod',
    ),
    MaterialClipItem(
      id: 'tr4',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':04',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Clap',
    ),
    MaterialClipItem(
      id: 'tr5',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Party',
    ),
    MaterialClipItem(
      id: 'tr6',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'trending',
      title: 'Sparkle',
    ),

    // —— Meme ——
    MaterialClipItem(
      id: 'me1',
      thumbnailUrl: '$_g/JIX9tEAiOfLEAOEAss/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'meme',
      title: 'Typing cat',
    ),
    MaterialClipItem(
      id: 'me2',
      thumbnailUrl: '$_g/mlvseq9yvZhba/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'meme',
      title: ' deriv cat',
    ),
    MaterialClipItem(
      id: 'me3',
      thumbnailUrl: '$_g/VbnUQpnihPSIgILuDv/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'meme',
      title: 'Confused',
    ),
    MaterialClipItem(
      id: 'me4',
      thumbnailUrl: '$_g/d3mlE7uhX8KbJLIA/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'meme',
      title: 'This is fine',
    ),
    MaterialClipItem(
      id: 'me5',
      thumbnailUrl: '$_g/wIvQlOWihZNV6/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'meme',
      title: 'Facepalm',
    ),
    MaterialClipItem(
      id: 'me6',
      thumbnailUrl: '$_g/3oriO0OEd9QIDdllqo/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'meme',
      title: 'Deal with it',
    ),

    // —— Transitions ——
    MaterialClipItem(
      id: 'ts1',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Fade swipe',
    ),
    MaterialClipItem(
      id: 'ts2',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Zoom pop',
    ),
    MaterialClipItem(
      id: 'ts3',
      thumbnailUrl: '$_g/26BRuo6eRewS4nsIC/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Whoosh',
    ),
    MaterialClipItem(
      id: 'ts4',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Glitch cut',
    ),
    MaterialClipItem(
      id: 'ts5',
      thumbnailUrl: '$_g/3o6Zt4HU9qB8lNiFSs/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Spin wipe',
    ),
    MaterialClipItem(
      id: 'ts6',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'transitions',
      title: 'Flash',
    ),

    // —— Countdown ——
    MaterialClipItem(
      id: 'cd1',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':05',
      categoryId: 'clips',
      filterId: 'countdown',
      title: '3-2-1',
    ),
    MaterialClipItem(
      id: 'cd2',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':04',
      categoryId: 'clips',
      filterId: 'countdown',
      title: 'Go!',
    ),
    MaterialClipItem(
      id: 'cd3',
      thumbnailUrl: '$_g/l0MYC0LajbaPoEADu/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'countdown',
      title: 'Timer',
    ),
    MaterialClipItem(
      id: 'cd4',
      thumbnailUrl: '$_g/26BRuo6eRewS4nsIC/giphy.gif',
      durationLabel: ':05',
      categoryId: 'clips',
      filterId: 'countdown',
      title: 'Clock',
    ),
    MaterialClipItem(
      id: 'cd5',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'countdown',
      title: 'Ready',
    ),
    MaterialClipItem(
      id: 'cd6',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':04',
      categoryId: 'clips',
      filterId: 'countdown',
      title: 'Launch',
    ),

    // —— Reaction / Bye / Love / Shocked / Excited / Laughing / Sorry ——
    MaterialClipItem(
      id: 're1',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'reaction',
      title: 'Applause',
    ),
    MaterialClipItem(
      id: 're2',
      thumbnailUrl: '$_g/l0MYt5jPR6QX5pnqM/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'reaction',
      title: 'Agree',
    ),
    MaterialClipItem(
      id: 're3',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'reaction',
      title: 'Mind blown',
    ),
    MaterialClipItem(
      id: 'by1',
      thumbnailUrl: '$_g/26BRuo6eRewS4nsIC/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'bye',
      title: 'Bye wave',
    ),
    MaterialClipItem(
      id: 'by2',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'bye',
      title: 'See ya',
    ),
    MaterialClipItem(
      id: 'by3',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'bye',
      title: 'Mic drop',
    ),
    MaterialClipItem(
      id: 'lo1',
      thumbnailUrl: '$_g/13Co7DWhnie0yeQ/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'love',
      title: 'Heart eyes',
    ),
    MaterialClipItem(
      id: 'lo2',
      thumbnailUrl: '$_g/3oriO0OEd9QIDdllqo/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'love',
      title: 'Kiss',
    ),
    MaterialClipItem(
      id: 'lo3',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':01',
      categoryId: 'clips',
      filterId: 'love',
      title: 'XOXO',
    ),
    MaterialClipItem(
      id: 'sh1',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'shocked',
      title: 'Wow',
    ),
    MaterialClipItem(
      id: 'sh2',
      thumbnailUrl: '$_g/VbnUQpnihPSIgILuDv/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'shocked',
      title: 'Surprise',
    ),
    MaterialClipItem(
      id: 'sh3',
      thumbnailUrl: '$_g/d3mlE7uhX8KbJLIA/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'shocked',
      title: 'No way',
    ),
    MaterialClipItem(
      id: 'ex1',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'excited',
      title: 'Yay',
    ),
    MaterialClipItem(
      id: 'ex2',
      thumbnailUrl: '$_g/26ufdipQqU2lhNA4g/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'excited',
      title: 'Hype',
    ),
    MaterialClipItem(
      id: 'ex3',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'excited',
      title: 'Jump',
    ),
    MaterialClipItem(
      id: 'la1',
      thumbnailUrl: '$_g/3o6Zt4HU9qB8lNiFSs/giphy.gif',
      durationLabel: ':03',
      categoryId: 'clips',
      filterId: 'laughing',
      title: 'LOL',
    ),
    MaterialClipItem(
      id: 'la2',
      thumbnailUrl: '$_g/JIX9tEAiOfLEAOEAss/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'laughing',
      title: 'ROFL',
    ),
    MaterialClipItem(
      id: 'la3',
      thumbnailUrl: '$_g/mlvseq9yvZhba/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'laughing',
      title: 'Hehe',
    ),
    MaterialClipItem(
      id: 'so1',
      thumbnailUrl: '$_g/l0MYC0LajbaPoEADu/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'sorry',
      title: 'Sorry',
    ),
    MaterialClipItem(
      id: 'so2',
      thumbnailUrl: '$_g/wIvQlOWihZNV6/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'sorry',
      title: 'My bad',
    ),
    MaterialClipItem(
      id: 'so3',
      thumbnailUrl: '$_g/VbnUQpnihPSIgILuDv/giphy.gif',
      durationLabel: ':02',
      categoryId: 'clips',
      filterId: 'sorry',
      title: 'Oops',
    ),

    // —— INTRO ——
    MaterialClipItem(
      id: 'in1',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
      durationLabel: ':04',
      categoryId: 'intro',
      title: 'Neon open',
    ),
    MaterialClipItem(
      id: 'in2',
      thumbnailUrl: '$_g/3o6Zt6WGWefqgaguQY/giphy.gif',
      durationLabel: ':03',
      categoryId: 'intro',
      title: 'Logo slam',
    ),
    MaterialClipItem(
      id: 'in3',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':05',
      categoryId: 'intro',
      title: 'Glitch title',
    ),
    MaterialClipItem(
      id: 'in4',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':04',
      categoryId: 'intro',
      title: 'Soft reveal',
    ),
    MaterialClipItem(
      id: 'in5',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':03',
      categoryId: 'intro',
      title: 'Pop in',
    ),
    MaterialClipItem(
      id: 'in6',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':04',
      categoryId: 'intro',
      title: 'Cinematic',
    ),

    // —— OUTRO ——
    MaterialClipItem(
      id: 'ou1',
      thumbnailUrl: '$_g/26BRuo6eRewS4nsIC/giphy.gif',
      durationLabel: ':04',
      categoryId: 'outro',
      title: 'Subscribe end',
    ),
    MaterialClipItem(
      id: 'ou2',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':03',
      categoryId: 'outro',
      title: 'Thanks pack',
    ),
    MaterialClipItem(
      id: 'ou3',
      thumbnailUrl: '$_g/l0MYC0LajbaPoEADu/giphy.gif',
      durationLabel: ':05',
      categoryId: 'outro',
      title: 'Credits roll',
    ),
    MaterialClipItem(
      id: 'ou4',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':03',
      categoryId: 'outro',
      title: 'Follow CTA',
    ),
    MaterialClipItem(
      id: 'ou5',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':04',
      categoryId: 'outro',
      title: 'Soft fade',
    ),
    MaterialClipItem(
      id: 'ou6',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
      durationLabel: ':03',
      categoryId: 'outro',
      title: 'Bye pack',
    ),

    // —— TRANSITION category ——
    MaterialClipItem(
      id: 'tn1',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':01',
      categoryId: 'transition',
      title: 'Whip pan',
    ),
    MaterialClipItem(
      id: 'tn2',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':01',
      categoryId: 'transition',
      title: 'Match cut',
    ),
    MaterialClipItem(
      id: 'tn3',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':01',
      categoryId: 'transition',
      title: 'Light leak',
    ),
    MaterialClipItem(
      id: 'tn4',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':01',
      categoryId: 'transition',
      title: 'Flashbang',
    ),
    MaterialClipItem(
      id: 'tn5',
      thumbnailUrl: '$_g/3o6Zt4HU9qB8lNiFSs/giphy.gif',
      durationLabel: ':02',
      categoryId: 'transition',
      title: 'Morph',
    ),
    MaterialClipItem(
      id: 'tn6',
      thumbnailUrl: '$_g/26BRuo6eRewS4nsIC/giphy.gif',
      durationLabel: ':01',
      categoryId: 'transition',
      title: 'Slide',
    ),

    // —— ATMOSPHERE ——
    MaterialClipItem(
      id: 'at1',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
      durationLabel: ':06',
      categoryId: 'atmosphere',
      title: 'Rain loop',
    ),
    MaterialClipItem(
      id: 'at2',
      thumbnailUrl: '$_g/3o6Zt6WGWefqgaguQY/giphy.gif',
      durationLabel: ':05',
      categoryId: 'atmosphere',
      title: 'Bokeh',
    ),
    MaterialClipItem(
      id: 'at3',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
      durationLabel: ':06',
      categoryId: 'atmosphere',
      title: 'Spark dust',
    ),
    MaterialClipItem(
      id: 'at4',
      thumbnailUrl: '$_g/l0MYC0LajbaPoEADu/giphy.gif',
      durationLabel: ':05',
      categoryId: 'atmosphere',
      title: 'Smoke',
    ),
    MaterialClipItem(
      id: 'at5',
      thumbnailUrl: '$_g/3oriO0OEd9QIDdllqo/giphy.gif',
      durationLabel: ':06',
      categoryId: 'atmosphere',
      title: 'Neon haze',
    ),
    MaterialClipItem(
      id: 'at6',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':05',
      categoryId: 'atmosphere',
      title: 'Soft grain',
    ),

    // —— BACKGROUND ——
    MaterialClipItem(
      id: 'bg1',
      thumbnailUrl: '$_g/3o6Zt6WGWefqgaguQY/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'Gradient loop',
    ),
    MaterialClipItem(
      id: 'bg2',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'City blur',
    ),
    MaterialClipItem(
      id: 'bg3',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'Abstract',
    ),
    MaterialClipItem(
      id: 'bg4',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'Studio soft',
    ),
    MaterialClipItem(
      id: 'bg5',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'Pastel wash',
    ),
    MaterialClipItem(
      id: 'bg6',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':08',
      categoryId: 'background',
      title: 'Party bg',
    ),

    // —— SOCIAL ——
    MaterialClipItem(
      id: 'sc1',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':03',
      categoryId: 'social',
      title: 'Like stamp',
    ),
    MaterialClipItem(
      id: 'sc2',
      thumbnailUrl: '$_g/13Co7DWhnie0yeQ/giphy.gif',
      durationLabel: ':02',
      categoryId: 'social',
      title: 'Heart rain',
    ),
    MaterialClipItem(
      id: 'sc3',
      thumbnailUrl: '$_g/l0MYt5jPR6QX5pnqM/giphy.gif',
      durationLabel: ':03',
      categoryId: 'social',
      title: 'Follow pop',
    ),
    MaterialClipItem(
      id: 'sc4',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':02',
      categoryId: 'social',
      title: 'Share burst',
    ),
    MaterialClipItem(
      id: 'sc5',
      thumbnailUrl: '$_g/26ufdipQqU2lhNA4g/giphy.gif',
      durationLabel: ':03',
      categoryId: 'social',
      title: 'Comment vibe',
    ),
    MaterialClipItem(
      id: 'sc6',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':02',
      categoryId: 'social',
      title: 'Trend tag',
    ),

    // —— GREEN SCREEN ——
    MaterialClipItem(
      id: 'gs1',
      thumbnailUrl: '$_g/l3q2K5jinAlChoCLS/giphy.gif',
      durationLabel: ':04',
      categoryId: 'green_screen',
      title: 'Key subject A',
    ),
    MaterialClipItem(
      id: 'gs2',
      thumbnailUrl: '$_g/3o6Zt4HU9qB8lNiFSs/giphy.gif',
      durationLabel: ':04',
      categoryId: 'green_screen',
      title: 'Key subject B',
    ),
    MaterialClipItem(
      id: 'gs3',
      thumbnailUrl: '$_g/JIX9tEAiOfLEAOEAss/giphy.gif',
      durationLabel: ':03',
      categoryId: 'green_screen',
      title: 'Key cat',
    ),
    MaterialClipItem(
      id: 'gs4',
      thumbnailUrl: '$_g/mlvseq9yvZhba/giphy.gif',
      durationLabel: ':03',
      categoryId: 'green_screen',
      title: 'Key dance',
    ),
    MaterialClipItem(
      id: 'gs5',
      thumbnailUrl: '$_g/VbnUQpnihPSIgILuDv/giphy.gif',
      durationLabel: ':04',
      categoryId: 'green_screen',
      title: 'Key wow',
    ),
    MaterialClipItem(
      id: 'gs6',
      thumbnailUrl: '$_g/d3mlE7uhX8KbJLIA/giphy.gif',
      durationLabel: ':03',
      categoryId: 'green_screen',
      title: 'Key meme',
    ),

    // —— EMPTY SHOT ——
    MaterialClipItem(
      id: 'es1',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
      durationLabel: ':05',
      categoryId: 'empty_shot',
      title: 'Desk plate',
    ),
    MaterialClipItem(
      id: 'es2',
      thumbnailUrl: '$_g/3o6Zt6WGWefqgaguQY/giphy.gif',
      durationLabel: ':05',
      categoryId: 'empty_shot',
      title: 'Room ambience',
    ),
    MaterialClipItem(
      id: 'es3',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':06',
      categoryId: 'empty_shot',
      title: 'Hallway',
    ),
    MaterialClipItem(
      id: 'es4',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':05',
      categoryId: 'empty_shot',
      title: 'Window light',
    ),
    MaterialClipItem(
      id: 'es5',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':05',
      categoryId: 'empty_shot',
      title: 'Studio empty',
    ),
    MaterialClipItem(
      id: 'es6',
      thumbnailUrl: '$_g/l0MYC0LajbaPoEADu/giphy.gif',
      durationLabel: ':06',
      categoryId: 'empty_shot',
      title: 'Street plate',
    ),

    // —— PICTURE FESTIVAL ——
    MaterialClipItem(
      id: 'pf1',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':03',
      categoryId: 'picture_festival',
      title: 'Confetti',
    ),
    MaterialClipItem(
      id: 'pf2',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
      durationLabel: ':03',
      categoryId: 'picture_festival',
      title: 'Spark fest',
    ),
    MaterialClipItem(
      id: 'pf3',
      thumbnailUrl: '$_g/3oriO0OEd9QIDdllqo/giphy.gif',
      durationLabel: ':04',
      categoryId: 'picture_festival',
      title: 'Holiday pop',
    ),
    MaterialClipItem(
      id: 'pf4',
      thumbnailUrl: '$_g/13Co7DWhnie0yeQ/giphy.gif',
      durationLabel: ':03',
      categoryId: 'picture_festival',
      title: 'Love fest',
    ),
    MaterialClipItem(
      id: 'pf5',
      thumbnailUrl: '$_g/26ufdipQqU2lhNA4g/giphy.gif',
      durationLabel: ':04',
      categoryId: 'picture_festival',
      title: 'Dance fest',
    ),
    MaterialClipItem(
      id: 'pf6',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
      durationLabel: ':03',
      categoryId: 'picture_festival',
      title: 'Cheer',
    ),

    // —— WITH SHOT ——
    MaterialClipItem(
      id: 'ws1',
      thumbnailUrl: '$_g/JIX9tEAiOfLEAOEAss/giphy.gif',
      durationLabel: ':04',
      categoryId: 'with_shot',
      title: 'B-roll A',
    ),
    MaterialClipItem(
      id: 'ws2',
      thumbnailUrl: '$_g/mlvseq9yvZhba/giphy.gif',
      durationLabel: ':04',
      categoryId: 'with_shot',
      title: 'B-roll B',
    ),
    MaterialClipItem(
      id: 'ws3',
      thumbnailUrl: '$_g/VbnUQpnihPSIgILuDv/giphy.gif',
      durationLabel: ':03',
      categoryId: 'with_shot',
      title: 'Insert',
    ),
    MaterialClipItem(
      id: 'ws4',
      thumbnailUrl: '$_g/d3mlE7uhX8KbJLIA/giphy.gif',
      durationLabel: ':04',
      categoryId: 'with_shot',
      title: 'Cutaway',
    ),
    MaterialClipItem(
      id: 'ws5',
      thumbnailUrl: '$_g/wIvQlOWihZNV6/giphy.gif',
      durationLabel: ':03',
      categoryId: 'with_shot',
      title: 'Reaction plate',
    ),
    MaterialClipItem(
      id: 'ws6',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
      durationLabel: ':04',
      categoryId: 'with_shot',
      title: 'Detail shot',
    ),

    // —— BACK CLIPS ——
    MaterialClipItem(
      id: 'bc1',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
      durationLabel: ':05',
      categoryId: 'back_clips',
      title: 'Backdrop A',
    ),
    MaterialClipItem(
      id: 'bc2',
      thumbnailUrl: '$_g/3o6Zt6WGWefqgaguQY/giphy.gif',
      durationLabel: ':05',
      categoryId: 'back_clips',
      title: 'Backdrop B',
    ),
    MaterialClipItem(
      id: 'bc3',
      thumbnailUrl: '$_g/26BRv0ThAp56FxASs/giphy.gif',
      durationLabel: ':06',
      categoryId: 'back_clips',
      title: 'Layer loop',
    ),
    MaterialClipItem(
      id: 'bc4',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
      durationLabel: ':05',
      categoryId: 'back_clips',
      title: 'Soft plate',
    ),
    MaterialClipItem(
      id: 'bc5',
      thumbnailUrl: '$_g/3oEjI6SIIHBdRxXI40/giphy.gif',
      durationLabel: ':05',
      categoryId: 'back_clips',
      title: 'Motion plate',
    ),
    MaterialClipItem(
      id: 'bc6',
      thumbnailUrl: '$_g/5GoVLqeAOo6PK/giphy.gif',
      durationLabel: ':06',
      categoryId: 'back_clips',
      title: 'Party plate',
    ),
  ];

  static List<MaterialClipItem> forCategory(
    String categoryId, {
    String? filterId,
    String query = '',
  }) {
    var items = all.where((e) => e.categoryId == categoryId);
    if (categoryId == 'clips' &&
        filterId != null &&
        filterId.isNotEmpty &&
        filterId != 'trending') {
      items = items.where((e) => e.filterId == filterId);
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items.where(
        (e) =>
            e.title.toLowerCase().contains(q) ||
            e.filterId.toLowerCase().contains(q) ||
            e.categoryId.toLowerCase().contains(q),
      );
    }
    return items.toList(growable: false);
  }

  /// Legacy helpers.
  static List<MaterialClipItem> forFilter(String filterId) =>
      forCategory('clips', filterId: filterId);

  static List<MaterialClipItem> search(String query) =>
      forCategory('clips', query: query);

  static List<MaterialClipItem> get trending => forFilter('trending');
}

/// Shared gallery layout metrics (not brand colors — those stay in [EditorHomeTheme]).
abstract final class GalleryLayout {
  static const double sourceTabHeight = 52;
  static const double categoryBarHeight = 44;
  static const double filterChipHeight = 36;
  static const double searchBarHeight = 48;
  static const double gridGapPhone = 4;
  static const double gridGapTablet = 6;
  static const double tileRadius = 8;
  static const double horizontalPadding = 16;
  static const double sheetTopRadius = 24;
  static const int phoneGridColumns = 3;
  static const int tabletGridColumns = 4;
  static const int wideGridColumns = 5;
  static const double tabletBreakpoint = 600;
  static const double wideBreakpoint = 900;

  static int gridColumnsForWidth(double width) {
    if (width >= wideBreakpoint) return wideGridColumns;
    if (width >= tabletBreakpoint) return tabletGridColumns;
    return phoneGridColumns;
  }

  static double gridGapForWidth(double width) {
    return width >= tabletBreakpoint ? gridGapTablet : gridGapPhone;
  }

  static EdgeInsets pagePaddingForWidth(double width) {
    final horizontal = width >= tabletBreakpoint ? 24.0 : horizontalPadding;
    return EdgeInsets.fromLTRB(horizontal, 8, horizontal, 0);
  }

  static EdgeInsets gridPaddingForWidth(double width) {
    final gap = gridGapForWidth(width);
    final horizontal = width >= tabletBreakpoint ? 12.0 : 8.0;
    // Extra bottom inset so doodles stay visible under the last grid row.
    return EdgeInsets.fromLTRB(horizontal, gap, horizontal, 28);
  }
}
