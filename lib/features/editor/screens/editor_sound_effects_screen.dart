// Audio → Effects — categories, preview, add at playhead.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../models/sound_effects_catalog.dart';
import '../providers/editor_action_provider.dart';
import '../utils/featured_music_audio_factory.dart';
import '../utils/timeline_layout.dart';

/// Result when the user closes Effects after adding.
class SoundEffectsResult {
  const SoundEffectsResult({required this.added});

  final bool added;
}

/// Sound-effects page opened from Audio → Effects.
class EditorSoundEffectsScreen extends ConsumerStatefulWidget {
  const EditorSoundEffectsScreen({
    super.key,
    required this.projectId,
    required this.playheadTimelineMs,
  });

  final String projectId;
  final int playheadTimelineMs;

  @override
  ConsumerState<EditorSoundEffectsScreen> createState() =>
      _EditorSoundEffectsScreenState();
}

class _EditorSoundEffectsScreenState
    extends ConsumerState<EditorSoundEffectsScreen> {
  final TextEditingController _search = TextEditingController();
  final AudioPlayer _player = AudioPlayer();

  String _category = 'All';
  String _query = '';
  String? _previewingId;
  String? _addingId;
  bool _previewBusy = false;
  bool _didAdd = false;
  String? _loadedPath;
  final Set<String> _addedIds = <String>{};
  final Map<String, String> _attachedVisuals = <String, String>{};

  StreamSubscription<PlayerState>? _playerSub;

  @override
  void initState() {
    super.initState();
    _playerSub = _player.playerStateStream.listen((state) {
      if (!mounted || _previewBusy) return;
      if (state.processingState == ProcessingState.completed) {
        unawaited(_player.pause());
        setState(() => _previewingId = null);
      }
    });
    unawaited(_preloadPreviewTone());
  }

  @override
  void dispose() {
    unawaited(_playerSub?.cancel());
    unawaited(_player.dispose());
    _search.dispose();
    super.dispose();
  }

  Future<void> _preloadPreviewTone() async {
    try {
      final path = await FeaturedMusicAudioFactory.sharedTonePath();
      await _player.setFilePath(path, preload: true);
      _loadedPath = path;
    } catch (_) {}
  }

  Future<void> _playPath(String path) async {
    try {
      await _player.stop();
    } catch (_) {}
    await _player.setVolume(1);
    if (_loadedPath != path) {
      await _player.setFilePath(path, preload: true);
      _loadedPath = path;
    }
    await _player.seek(Duration.zero);
    unawaited(_player.play());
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

  Future<void> _togglePreview(SoundEffectItem effect) async {
    if (_addingId != null) return;
    if (_previewingId == effect.id) {
      unawaited(_stopPreview());
      return;
    }
    setState(() {
      _previewingId = effect.id;
      _previewBusy = true;
    });
    try {
      final path = await FeaturedMusicAudioFactory.previewWavPath(
        songId: effect.id,
        durationMs: effect.durationMs,
      );
      await _playPath(path);
    } catch (_) {
      if (mounted) {
        setState(() => _previewingId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not preview this effect.')),
        );
      }
    } finally {
      if (mounted) setState(() => _previewBusy = false);
    }
  }

  Future<bool> _confirmAdd(SoundEffectItem effect) async {
    final hasVisual = _attachedVisuals.containsKey(effect.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add this effect?'),
        content: Text(
          hasVisual
              ? 'Add “${effect.title}” plus the attached visual overlay at the playhead.'
              : 'Add “${effect.title}” at the playhead. Original video audio stays on Track 1.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _attachVisual(SoundEffectItem effect) async {
    if (_addingId != null) return;
    setState(() => _addingId = 'visual-${effect.id}');
    final result = await ref
        .read(editorActionProvider.notifier)
        .importCustomSticker(context: context);
    if (!mounted) return;
    switch (result) {
      case Failure(:final code):
        setState(() => _addingId = null);
        if (code != 'CANCELLED') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not attach this image.')),
          );
        }
      case Success(:final data):
        setState(() {
          _addingId = null;
          _attachedVisuals[effect.id] = data;
        });
    }
  }

  Future<void> _add(SoundEffectItem effect) async {
    if (_addingId != null || _addedIds.contains(effect.id)) return;
    final confirmed = await _confirmAdd(effect);
    if (!confirmed || !mounted) return;
    setState(() => _addingId = effect.id);
    unawaited(_stopPreview());
    final ok = await ref.read(editorActionProvider.notifier).addSoundEffect(
          projectId: widget.projectId,
          title: effect.title,
          durationMs: effect.durationMs,
          timelineStartMs: widget.playheadTimelineMs,
        );
    final visualId = _attachedVisuals[effect.id];
    if (ok && visualId != null) {
      await ref.read(editorActionProvider.notifier).addStickerLayer(
            projectId: widget.projectId,
            stickerId: visualId,
            timelineStartMs: widget.playheadTimelineMs,
            durationMs: effect.durationMs.clamp(400, 4000),
          );
    }
    if (!mounted) return;
    setState(() {
      _addingId = null;
      if (ok) {
        _didAdd = true;
        _addedIds.add(effect.id);
      }
    });
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add this effect.')),
      );
    }
  }

  void _close() {
    Navigator.of(context).pop(SoundEffectsResult(added: _didAdd));
  }

  IconData _iconFor(String name) {
    return switch (name) {
      'whoosh' => Icons.air_rounded,
      'impact' => Icons.bolt_rounded,
      'pop' => Icons.bubble_chart_rounded,
      'nature' => Icons.park_rounded,
      _ => Icons.graphic_eq_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final items = SoundEffectsCatalog.filter(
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: busy ? null : _close,
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: home.brandTextColor,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Sound Effects',
                          style: TextStyle(
                            color: home.brandTextColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: TextField(
                    controller: _search,
                    enabled: !busy,
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search effects',
                      hintStyle: TextStyle(
                        color: home.actionLabelColor,
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: home.actionLabelColor,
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
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: SoundEffectsCatalog.categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final label = SoundEffectsCatalog.categories[index];
                      final selected = _category == label;
                      return ChoiceChip(
                        label: Text(label),
                        selected: selected,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => _category = label),
                        selectedColor: home.linkTextColor,
                        labelStyle: TextStyle(
                          color: selected
                              ? home.actionIconColor
                              : home.actionLabelColor,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12,
                        ),
                        backgroundColor: home.createCardColor,
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                      );
                    },
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            'No effects match your search',
                            style: TextStyle(
                              color: home.brandTextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final effect = items[index];
                            final added = _addedIds.contains(effect.id);
                            final adding = _addingId == effect.id;
                            final attaching =
                                _addingId == 'visual-${effect.id}';
                            final previewing = _previewingId == effect.id;
                            final visualId = _attachedVisuals[effect.id];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: home.createCardColor
                                    .withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(10, 8, 6, 8),
                                  child: Row(
                                    children: [
                                      GestureDetector(
                                        onTap: busy
                                            ? null
                                            : () => unawaited(
                                                  _togglePreview(effect),
                                                ),
                                        child: Container(
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: Color(effect.accent)
                                                .withValues(alpha: 0.4),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: visualId != null
                                              ? Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    Icon(
                                                      _iconFor(effect.iconName),
                                                      color: home.brandTextColor,
                                                    ),
                                                    const Align(
                                                      alignment:
                                                          Alignment.bottomRight,
                                                      child: Icon(
                                                        Icons.image_rounded,
                                                        size: 16,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : Icon(
                                                  previewing
                                                      ? Icons.pause_rounded
                                                      : _iconFor(
                                                          effect.iconName,
                                                        ),
                                                  color: home.brandTextColor,
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              effect.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: home.brandTextColor,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                              ),
                                            ),
                                            Text(
                                              '${effect.category}  ${formatPreciseDurationMs(effect.durationMs)}',
                                              style: TextStyle(
                                                color: home.actionLabelColor,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: previewing
                                            ? 'Pause'
                                            : 'Preview',
                                        onPressed: busy
                                            ? null
                                            : () => unawaited(
                                                  _togglePreview(effect),
                                                ),
                                        icon: _previewBusy && previewing
                                            ? SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: home.linkTextColor,
                                                ),
                                              )
                                            : Icon(
                                                previewing
                                                    ? Icons
                                                        .pause_circle_filled_rounded
                                                    : Icons
                                                        .play_circle_outline_rounded,
                                                color: home.linkTextColor,
                                              ),
                                      ),
                                      IconButton(
                                        tooltip: visualId == null
                                            ? 'Attach visual'
                                            : 'Visual attached',
                                        onPressed: busy
                                            ? null
                                            : () => unawaited(
                                                  _attachVisual(effect),
                                                ),
                                        icon: attaching
                                            ? SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: home.linkTextColor,
                                                ),
                                              )
                                            : Icon(
                                                visualId == null
                                                    ? Icons
                                                        .add_photo_alternate_outlined
                                                    : Icons
                                                        .image_rounded,
                                                color: visualId == null
                                                    ? home.actionLabelColor
                                                    : home.linkTextColor,
                                              ),
                                      ),
                                      if (added)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: Icon(
                                            Icons.check_circle_rounded,
                                            color: home.linkTextColor,
                                          ),
                                        )
                                      else
                                        IconButton(
                                          tooltip: 'Add',
                                          onPressed: busy
                                              ? null
                                              : () => unawaited(_add(effect)),
                                          style: IconButton.styleFrom(
                                            backgroundColor:
                                                home.actionPhotoColor,
                                            foregroundColor:
                                                home.actionIconColor,
                                            disabledBackgroundColor: home
                                                .actionPhotoColor
                                                .withValues(alpha: 0.45),
                                            minimumSize: const Size(40, 40),
                                          ),
                                          icon: adding
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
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
                            );
                          },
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
