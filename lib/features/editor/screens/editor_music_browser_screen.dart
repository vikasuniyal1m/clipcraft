// Full-screen Music browser — Featured / My Music (InShot-style).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../models/featured_music_catalog.dart';
import '../providers/editor_action_provider.dart';
import '../utils/timeline_layout.dart';

/// Result when the user adds a song and closes the browser.
class MusicBrowserResult {
  const MusicBrowserResult({required this.added});

  final bool added;
}

/// InShot-like Music page opened from Audio → Music.
class EditorMusicBrowserScreen extends ConsumerStatefulWidget {
  const EditorMusicBrowserScreen({
    super.key,
    required this.projectId,
  });

  final String projectId;

  @override
  ConsumerState<EditorMusicBrowserScreen> createState() =>
      _EditorMusicBrowserScreenState();
}

class _EditorMusicBrowserScreenState
    extends ConsumerState<EditorMusicBrowserScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _category = 'Hot';
  String? _expandedId;
  String? _downloadingId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _addFeatured(FeaturedMusicSong song) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _downloadingId = song.id;
    });
    final ok = await ref.read(editorActionProvider.notifier).addFeaturedMusic(
          projectId: widget.projectId,
          title: song.title,
          durationMs: song.durationMs,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _downloadingId = null;
    });
    if (ok) {
      Navigator.of(context).pop(const MusicBrowserResult(added: true));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add music')),
      );
    }
  }

  Future<void> _importFromDevice() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await ref
        .read(editorActionProvider.notifier)
        .importMusic(projectId: widget.projectId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop(const MusicBrowserResult(added: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Scaffold(
      backgroundColor: home.pageBackgroundGradientEnd,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: EditorHomeBackground()),
          SafeArea(
            child: Column(
              children: [
                _Header(
                  tabs: _tabs,
                  onBack: () => Navigator.of(context).pop(
                    const MusicBrowserResult(added: false),
                  ),
                  onSearch: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Search — next')),
                    );
                  },
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _FeaturedTab(
                        category: _category,
                        expandedId: _expandedId,
                        downloadingId: _downloadingId,
                        onCategory: (c) => setState(() => _category = c),
                        onExpand: (id) => setState(
                          () => _expandedId = _expandedId == id ? null : id,
                        ),
                        onAdd: _addFeatured,
                        onExtract: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Extract audio — next'),
                            ),
                          );
                        },
                        onImport: _importFromDevice,
                      ),
                      _MyMusicTab(onImport: _importFromDevice, busy: _busy),
                      Center(
                        child: Text(
                          'Sound effects — next',
                          style: TextStyle(color: home.actionLabelColor),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_busy)
            const ColoredBox(
              color: Color(0x33000000),
              child: LoadingIndicator(),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.tabs,
    required this.onBack,
    required this.onSearch,
  });

  final TabController tabs;
  final VoidCallback onBack;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: home.brandTextColor),
          ),
          Expanded(
            child: TabBar(
              controller: tabs,
              labelColor: home.brandTextColor,
              unselectedLabelColor: home.actionLabelColor,
              indicatorColor: home.linkTextColor,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
              tabs: const [
                Tab(text: 'Featured'),
                Tab(text: 'My Music'),
                Tab(text: 'Effects'),
              ],
            ),
          ),
          IconButton(
            onPressed: onSearch,
            icon: Icon(Icons.search_rounded, color: home.brandTextColor),
          ),
        ],
      ),
    );
  }
}

class _FeaturedTab extends StatelessWidget {
  const _FeaturedTab({
    required this.category,
    required this.expandedId,
    required this.downloadingId,
    required this.onCategory,
    required this.onExpand,
    required this.onAdd,
    required this.onExtract,
    required this.onImport,
  });

  final String category;
  final String? expandedId;
  final String? downloadingId;
  final ValueChanged<String> onCategory;
  final ValueChanged<String> onExpand;
  final ValueChanged<FeaturedMusicSong> onAdd;
  final VoidCallback onExtract;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    const songs = FeaturedMusicCatalog.songs;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Material(
                color: home.createCardColor.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: onExtract,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Extract audio from video',
                            style: TextStyle(
                              color: home.brandTextColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.smart_display_outlined,
                          color: home.linkTextColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: home.createCardColor.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: onImport,
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.file_upload_outlined,
                    color: home.linkTextColor,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              'Albums',
              style: TextStyle(
                color: home.brandTextColor,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: home.actionLabelColor),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: FeaturedMusicCatalog.albums.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final album = FeaturedMusicCatalog.albums[index];
              final color = Color(album.accent);
              return Container(
                width: 96,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: 0.85),
                      color.withValues(alpha: 0.45),
                    ],
                  ),
                ),
                padding: const EdgeInsets.all(10),
                alignment: Alignment.bottomLeft,
                child: Text(
                  album.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Icon(Icons.favorite_border_rounded, color: home.actionLabelColor),
              const SizedBox(width: 12),
              Icon(Icons.history_rounded, color: home.actionLabelColor),
              const SizedBox(width: 12),
              for (final c in FeaturedMusicCatalog.categories) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c),
                    selected: category == c,
                    onSelected: (_) => onCategory(c),
                    selectedColor: home.actionVideoColor,
                    labelStyle: TextStyle(
                      color: category == c
                          ? home.actionIconColor
                          : home.actionLabelColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    backgroundColor: home.createCardColor,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final song in songs)
          _SongTile(
            song: song,
            expanded: expandedId == song.id,
            downloading: downloadingId == song.id,
            onTap: () => onExpand(song.id),
            onAdd: () => onAdd(song),
          ),
      ],
    );
  }
}

class _SongTile extends StatelessWidget {
  const _SongTile({
    required this.song,
    required this.expanded,
    required this.downloading,
    required this.onTap,
    required this.onAdd,
  });

  final FeaturedMusicSong song;
  final bool expanded;
  final bool downloading;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final accent = Color(song.accent);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: home.createCardColor.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            expanded
                                ? Icons.pause_rounded
                                : Icons.music_note_rounded,
                            color: home.brandTextColor,
                          ),
                        ),
                        if (song.isPro)
                          Positioned(
                            top: 2,
                            right: 2,
                            child: Icon(
                              Icons.workspace_premium_rounded,
                              size: 14,
                              color: home.proIconColor,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: expanded
                                  ? home.linkTextColor
                                  : home.brandTextColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                formatDurationMs(song.durationMs),
                                style: TextStyle(
                                  color: home.actionLabelColor,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: home.actionLabelColor
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  song.tag,
                                  style: TextStyle(
                                    color: home.actionLabelColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (expanded) ...[
                      Icon(Icons.favorite_border, color: home.actionLabelColor),
                      const SizedBox(width: 6),
                      Material(
                        color: home.actionPhotoColor,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          onTap: downloading ? null : onAdd,
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: downloading
                                ? const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    Icons.add_rounded,
                                    color: home.actionIconColor,
                                  ),
                          ),
                        ),
                      ),
                    ] else
                      IconButton(
                        onPressed: onAdd,
                        icon: Icon(
                          Icons.cloud_download_outlined,
                          color: home.linkTextColor,
                        ),
                      ),
                  ],
                ),
                if (expanded) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 56,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _WaveformPainter(
                        color: home.actionVideoColor.withValues(alpha: 0.85),
                        playheadColor: home.brandTextColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.color,
    required this.playheadColor,
  });

  final Color color;
  final Color playheadColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = color.withValues(alpha: 0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(10),
      ),
      bg,
    );

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    const bars = 48;
    for (var i = 0; i < bars; i++) {
      final t = i / bars;
      final h = (0.25 + 0.7 * (0.5 + 0.5 * (i % 7) / 7) * (1 - (t - 0.5).abs()))
          * size.height;
      final x = 8 + t * (size.width - 16);
      final top = (size.height - h) / 2;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), paint);
    }

    final playX = size.width * 0.22;
    canvas.drawLine(
      Offset(playX, 4),
      Offset(playX, size.height - 4),
      Paint()
        ..color = playheadColor
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MyMusicTab extends StatelessWidget {
  const _MyMusicTab({
    required this.onImport,
    required this.busy,
  });

  final VoidCallback onImport;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.library_music_rounded,
              size: 48,
              color: home.actionLabelColor,
            ),
            const SizedBox(height: 12),
            Text(
              'Import songs from your device',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: home.brandTextColor,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: busy ? null : onImport,
              style: FilledButton.styleFrom(
                backgroundColor: home.actionVideoColor,
                foregroundColor: home.actionIconColor,
              ),
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Choose files'),
            ),
          ],
        ),
      ),
    );
  }
}
