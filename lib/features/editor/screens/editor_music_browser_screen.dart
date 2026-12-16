// Music browser — search, categories, preview, add (Featured + project tracks).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../models/featured_music_catalog.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_provider.dart';
import '../utils/featured_music_audio_factory.dart';
import '../utils/music_mood_match.dart';
import '../utils/timeline_layout.dart';

/// Result when the user closes the browser after adding music.
class MusicBrowserResult {
  const MusicBrowserResult({required this.added});

  final bool added;
}

/// Music page opened from Audio → Music.
class EditorMusicBrowserScreen extends ConsumerStatefulWidget {
  const EditorMusicBrowserScreen({
    super.key,
    required this.projectId,
    this.replaceTrackId,
    this.playheadTimelineMs = 0,
  });

  final String projectId;

  /// When set, adding a song replaces this clip instead of appending.
  final String? replaceTrackId;

  /// Playhead position — new music is placed here on the timeline.
  final int playheadTimelineMs;

  @override
  ConsumerState<EditorMusicBrowserScreen> createState() =>
      _EditorMusicBrowserScreenState();
}

class _EditorMusicBrowserScreenState
    extends ConsumerState<EditorMusicBrowserScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _search = TextEditingController();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSub;

  String _category = 'Hot';
  String _query = '';
  String? _selectedId;
  String? _previewingId;
  String? _addingId;
  bool _previewBusy = false;
  bool _didAdd = false;
  String? _loadedPath;
  final Set<String> _optimisticAdded = <String>{};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _playerSub = _player.playerStateStream.listen((state) {
      if (!mounted || _previewBusy) return;
      if (state.processingState == ProcessingState.completed) {
        unawaited(_player.pause());
        setState(() => _previewingId = null);
      }
    });
    unawaited(_preloadPreviewTone());
  }

  Future<void> _preloadPreviewTone() async {
    try {
      final first = FeaturedMusicCatalog.songs.first;
      final path = await FeaturedMusicAudioFactory.previewWavPath(
        songId: first.id,
        durationMs: 2000,
      );
      await _player.setFilePath(path, preload: true);
      _loadedPath = path;
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_playerSub?.cancel());
    unawaited(_player.stop());
    unawaited(_player.dispose());
    _search.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Set<String> _addedNames(EditorProject? project) {
    final names = <String>{};
    for (final track in project?.audioTracks ?? const <AudioTrack>[]) {
      names.add(track.displayName.trim().toLowerCase());
    }
    return names;
  }

  Future<void> _stopPreview() async {
    unawaited(
      _player.pause().timeout(
        const Duration(milliseconds: 400),
        onTimeout: () {},
      ),
    );
    if (mounted) setState(() => _previewingId = null);
  }

  Future<void> _playPath(String path) async {
    await _player.setVolume(1);
    if (_loadedPath != path) {
      try {
        await _player.stop();
      } catch (_) {}
      await _player.setFilePath(path, preload: true);
      _loadedPath = path;
    }
    await _player.seek(Duration.zero);
    // play() completes only when the clip ends — do not await or the
    // preview spinner stays up for the whole track.
    unawaited(_player.play());
  }

  Future<bool> _confirmCommit({required bool replacing}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(replacing ? 'Replace audio?' : 'Add this track?'),
        content: Text(
          replacing
              ? 'This will replace the current clip on the timeline.'
              : 'Add this track at the playhead on your video timeline. You can mix it with the original video audio in Volume.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(replacing ? 'Replace' : 'Add'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _addFeatured(FeaturedMusicSong song) async {
    final key = song.title.trim().toLowerCase();
    if (_optimisticAdded.contains(key) || _addingId != null) return;

    final replacing = widget.replaceTrackId != null;
    if (replacing) {
      final confirmed = await _confirmCommit(replacing: true);
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _addingId = song.id;
      _optimisticAdded.add(key);
      _selectedId = song.id;
    });
    unawaited(_stopPreview());

    var ok = false;
    try {
      ok = await ref.read(editorActionProvider.notifier).addFeaturedMusic(
            projectId: widget.projectId,
            title: song.title,
            durationMs: song.durationMs,
            songId: song.id,
            replaceTrackId: widget.replaceTrackId,
            timelineStartMs: widget.playheadTimelineMs,
          );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _addingId = null;
      _didAdd = _didAdd || ok;
      if (!ok) _optimisticAdded.remove(key);
    });
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add music. Please try again.')),
      );
    } else if (mounted) {
      // Close after add so the clip is visible on the video timeline.
      Navigator.of(context).pop(const MusicBrowserResult(added: true));
    }
  }

  Future<void> _importFromDevice() async {
    if (_addingId != null || _previewBusy) return;
    final replacing = widget.replaceTrackId != null;
    if (replacing) {
      final confirmed = await _confirmCommit(replacing: true);
      if (!confirmed || !mounted) return;
    }
    await _stopPreview();
    setState(() => _addingId = 'import');
    final ok = await ref
        .read(editorActionProvider.notifier)
        .importMusic(
          projectId: widget.projectId,
          replaceTrackId: widget.replaceTrackId,
          timelineStartMs: widget.playheadTimelineMs,
        );
    if (!mounted) return;
    setState(() {
      _addingId = null;
      _didAdd = _didAdd || ok;
    });
    if (ok && mounted) {
      Navigator.of(context).pop(const MusicBrowserResult(added: true));
    }
  }

  Future<void> _togglePreviewFeatured(FeaturedMusicSong song) async {
    if (_addingId != null) return;
    if (_previewingId == song.id) {
      unawaited(_stopPreview());
      return;
    }

    setState(() {
      _selectedId = song.id;
      _previewingId = song.id;
      _previewBusy = true;
    });
    try {
      final previewMs =
          song.durationMs > 8000 ? 8000 : song.durationMs.clamp(800, 8000);
      final path = await FeaturedMusicAudioFactory.previewWavPath(
        songId: song.id,
        durationMs: previewMs,
      );
      if (!mounted) return;
      await _playPath(path);
      if (mounted) setState(() => _previewingId = song.id);
    } catch (_) {
      if (mounted) {
        setState(() => _previewingId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not preview this track.')),
        );
      }
    } finally {
      if (mounted) setState(() => _previewBusy = false);
    }
  }

  Future<void> _togglePreviewFile(AudioTrack track) async {
    if (_previewBusy || _addingId != null) return;
    if (_previewingId == track.id && _player.playing) {
      await _player.pause();
      if (mounted) setState(() => _previewingId = null);
      return;
    }

    setState(() {
      _selectedId = track.id;
      _previewBusy = true;
    });
    try {
      await _playPath(track.sourcePath);
      await _player.setVolume(track.volume.clamp(0.0, 1.0));
      if (mounted) setState(() => _previewingId = track.id);
    } catch (_) {
      if (mounted) {
        setState(() => _previewingId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not preview this track.')),
        );
      }
    } finally {
      if (mounted) setState(() => _previewBusy = false);
    }
  }

  void _close() {
    Navigator.of(context).pop(MusicBrowserResult(added: _didAdd));
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final projectAsync = ref.watch(editorProjectProvider(widget.projectId));
    final project = projectAsync.asData?.value;
    final addedNames = {
      ..._addedNames(project),
      ..._optimisticAdded,
    };
    final songs = FeaturedMusicCatalog.filter(
      category: _category,
      query: _query,
    );
    final busy = _addingId != null;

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
                  onBack: _close,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: TextField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search music',
                      hintStyle: TextStyle(
                        color: home.actionLabelColor,
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: home.actionLabelColor,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                color: home.actionLabelColor,
                              ),
                            ),
                      filled: true,
                      fillColor: home.createCardColor.withValues(alpha: 0.92),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          AppConstants.defaultRadius,
                        ),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _FeaturedTab(
                        category: _category,
                        songs: songs,
                        selectedId: _selectedId,
                        previewingId: _previewingId,
                        previewBusy: _previewBusy,
                        addingId: _addingId,
                        addedNames: addedNames,
                        onCategory: (value) =>
                            setState(() => _category = value),
                        onMoodMatch: () {
                          final project = ref
                              .read(editorProjectProvider(widget.projectId))
                              .valueOrNull;
                          if (project == null) return;
                          final mood = suggestMusicMoodCategory(project);
                          setState(() => _category = mood);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Mood match · $mood')),
                          );
                        },
                        onSelect: (id) => setState(() => _selectedId = id),
                        onPreview: _togglePreviewFeatured,
                        onAdd: _addFeatured,
                        onImport: _importFromDevice,
                      ),
                      projectAsync.when(
                        loading: () => const LoadingIndicator(),
                        error: (error, _) {
                          final failure = error is FailureException
                              ? error.toFailure<EditorProject>()
                              : Failure<EditorProject>(
                                  message: error.toString(),
                                  code: 'UNKNOWN',
                                );
                          return ErrorStateWidget<EditorProject>(
                            failure: failure,
                            onRetry: () => ref.invalidate(
                              editorProjectProvider(widget.projectId),
                            ),
                          );
                        },
                        data: (loaded) => _MyMusicTab(
                          tracks: loaded.audioTracks,
                          selectedId: _selectedId,
                          previewingId: _previewingId,
                          previewBusy: _previewBusy,
                          busy: busy,
                          onImport: _importFromDevice,
                          onSelect: (id) => setState(() => _selectedId = id),
                          onPreview: _togglePreviewFile,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
  });

  final TabController tabs;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedTab extends StatelessWidget {
  const _FeaturedTab({
    required this.category,
    required this.songs,
    required this.selectedId,
    required this.previewingId,
    required this.previewBusy,
    required this.addingId,
    required this.addedNames,
    required this.onCategory,
    required this.onMoodMatch,
    required this.onSelect,
    required this.onPreview,
    required this.onAdd,
    required this.onImport,
  });

  final String category;
  final List<FeaturedMusicSong> songs;
  final String? selectedId;
  final String? previewingId;
  final bool previewBusy;
  final String? addingId;
  final Set<String> addedNames;
  final ValueChanged<String> onCategory;
  final VoidCallback onMoodMatch;
  final ValueChanged<String> onSelect;
  final ValueChanged<FeaturedMusicSong> onPreview;
  final ValueChanged<FeaturedMusicSong> onAdd;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Material(
          color: home.createCardColor.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: addingId != null ? null : onImport,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.folder_open_rounded,
                    color: home.linkTextColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import from device',
                          style: TextStyle(
                            color: home.brandTextColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'MP3, M4A, WAV and more — applies at the playhead',
                          style: TextStyle(
                            color: home.actionLabelColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: home.actionLabelColor,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: FeaturedMusicCatalog.categories.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (index == 0) {
                return ActionChip(
                  avatar: Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: home.linkTextColor,
                  ),
                  label: const Text('Match mood'),
                  onPressed: onMoodMatch,
                  backgroundColor: home.createCardColor,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                );
              }
              final label = FeaturedMusicCatalog.categories[index - 1];
              final selected = category == label;
              return ChoiceChip(
                label: Text(label),
                selected: selected,
                onSelected: (_) => onCategory(label),
                selectedColor: home.linkTextColor,
                labelStyle: TextStyle(
                  color: selected
                      ? home.actionIconColor
                      : home.actionLabelColor,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 12,
                ),
                backgroundColor: home.createCardColor,
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        if (songs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: Column(
              children: [
                Icon(
                  Icons.library_music_outlined,
                  size: 48,
                  color: home.actionLabelColor,
                ),
                const SizedBox(height: 12),
                Text(
                  'No songs match your search',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          )
        else
          for (final song in songs)
            _SongTile(
              title: song.title,
              durationMs: song.durationMs,
              tag: song.tag,
              accent: Color(song.accent),
              isPro: song.isPro,
              selected: selectedId == song.id,
              previewing: previewingId == song.id,
              previewBusy: previewBusy && selectedId == song.id,
              adding: addingId == song.id,
              added: addedNames.contains(song.title.trim().toLowerCase()),
              enabled: addingId == null,
              onTap: () => onSelect(song.id),
              onPreview: () => onPreview(song),
              onAdd: () => onAdd(song),
            ),
      ],
    );
  }
}

class _SongTile extends StatelessWidget {
  const _SongTile({
    required this.title,
    required this.durationMs,
    required this.tag,
    required this.accent,
    required this.selected,
    required this.previewing,
    required this.previewBusy,
    required this.adding,
    required this.added,
    required this.onTap,
    required this.onPreview,
    required this.onAdd,
    this.isPro = false,
    this.enabled = true,
  });

  final String title;
  final int durationMs;
  final String tag;
  final Color accent;
  final bool isPro;
  final bool selected;
  final bool previewing;
  final bool previewBusy;
  final bool adding;
  final bool added;
  final VoidCallback onTap;
  final VoidCallback onPreview;
  final VoidCallback onAdd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final titleColor = selected ? home.linkTextColor : home.brandTextColor;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: AppConstants.shortAnimation,
        decoration: BoxDecoration(
          color: home.createCardColor.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? home.linkTextColor.withValues(alpha: 0.85)
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              child: Row(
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
                          Icons.music_note_rounded,
                          color: home.brandTextColor,
                        ),
                      ),
                      if (isPro)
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
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: titleColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              formatDurationMs(durationMs),
                              style: TextStyle(
                                color: home.actionLabelColor,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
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
                                  tag,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: home.actionLabelColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: previewing ? 'Pause' : 'Preview',
                    onPressed: enabled ? onPreview : null,
                    icon: previewBusy
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: home.linkTextColor,
                            ),
                          )
                        : Icon(
                            previewing
                                ? Icons.pause_circle_filled_rounded
                                : Icons.play_circle_outline_rounded,
                            color: home.linkTextColor,
                            size: 28,
                          ),
                  ),
                  if (added)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: home.linkTextColor,
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Add',
                    onPressed: !enabled || adding || added ? null : onAdd,
                      style: IconButton.styleFrom(
                        backgroundColor: home.actionPhotoColor,
                        foregroundColor: home.actionIconColor,
                        disabledBackgroundColor:
                            home.actionPhotoColor.withValues(alpha: 0.6),
                        minimumSize: const Size(40, 40),
                        tapTargetSize: MaterialTapTargetSize.padded,
                      ),
                      icon: adding
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.add_rounded),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MyMusicTab extends StatelessWidget {
  const _MyMusicTab({
    required this.tracks,
    required this.selectedId,
    required this.previewingId,
    required this.previewBusy,
    required this.busy,
    required this.onImport,
    required this.onSelect,
    required this.onPreview,
  });

  final List<AudioTrack> tracks;
  final String? selectedId;
  final String? previewingId;
  final bool previewBusy;
  final bool busy;
  final VoidCallback onImport;
  final ValueChanged<String> onSelect;
  final ValueChanged<AudioTrack> onPreview;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    if (tracks.isEmpty) {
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
                'No music in this project yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: home.brandTextColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Import a song from your phone and it will apply on the video at the playhead',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 13,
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
                label: const Text('Import from device'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: busy ? null : onImport,
            style: FilledButton.styleFrom(
              backgroundColor: home.actionVideoColor,
              foregroundColor: home.actionIconColor,
            ),
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Import from device'),
          ),
        ),
        const SizedBox(height: 12),
        for (final track in tracks)
          _SongTile(
            title: track.displayName,
            durationMs: track.visibleDurationMs,
            tag: 'Project',
            accent: home.actionVideoColor,
            selected: selectedId == track.id,
            previewing: previewingId == track.id,
            previewBusy: previewBusy && selectedId == track.id,
            adding: false,
            added: true,
            onTap: () => onSelect(track.id),
            onPreview: () => onPreview(track),
            onAdd: () {},
          ),
      ],
    );
  }
}
