import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';

import '../../../shared/network/iptv_http_headers.dart';
import '../../library/library_controller.dart';
import '../../library/models/library_models.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    required this.queue,
    required this.initialIndex,
    super.key,
  }) : assert(queue.length > 0);

  final List<PlaylistEntry> queue;
  final int initialIndex;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _videoController;
  final GlobalKey<VideoState> _videoKey = GlobalKey<VideoState>();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  int _currentIndex = 0;
  String? _activeExternalSubtitleId;

  PlaylistEntry get _currentEntry => widget.queue[_currentIndex];
  bool get _isLive => _currentEntry.streamType == StreamType.live;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.queue.length - 1);
    _player = Player();
    _videoController = VideoController(_player);
    _subscriptions.add(_player.stream.playlist.listen(_handlePlaylistUpdate));
    _subscriptions.add(_player.stream.error.listen(_handlePlayerError));
    _openQueue();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final currentEntry = _currentEntry;
    final favorite = library.isFavorite(currentEntry.id);

    return Scaffold(
      backgroundColor: const Color(0xFF050A11),
      appBar: AppBar(
        backgroundColor: const Color(0xFF050A11),
        foregroundColor: Colors.white,
        title: Text(currentEntry.name),
        actions: [
          IconButton(
            tooltip: favorite ? 'Remove favorite' : 'Add favorite',
            onPressed: () => library.toggleFavorite(currentEntry),
            icon: Icon(
              favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_outline_rounded,
              color: favorite ? Colors.redAccent : Colors.white,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: MaterialVideoControlsTheme(
                normal: const MaterialVideoControlsThemeData(
                  automaticallyImplySkipNextButton: true,
                  automaticallyImplySkipPreviousButton: true,
                  visibleOnMount: true,
                  seekOnDoubleTap: true,
                  seekGesture: true,
                ),
                fullscreen: const MaterialVideoControlsThemeData(
                  automaticallyImplySkipNextButton: true,
                  automaticallyImplySkipPreviousButton: true,
                ),
                child: Card(
                  color: Colors.black,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  clipBehavior: Clip.antiAlias,
                  child: Video(
                    key: _videoKey,
                    controller: _videoController,
                    subtitleViewConfiguration: const SubtitleViewConfiguration(
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        shadows: [
                          Shadow(blurRadius: 12, color: Colors.black87),
                        ],
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 4,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PlayerTag(label: currentEntry.streamType.label),
                      _PlayerTag(label: currentEntry.groupTitle),
                      _PlayerTag(label: currentEntry.sourceName),
                      if (currentEntry.subtitleUrls.isNotEmpty)
                        const _PlayerTag(label: 'Playlist subtitles'),
                      if (currentEntry.hasCatchup)
                        const _PlayerTag(label: 'Catch-up'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    currentEntry.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    currentEntry.url,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: widget.queue.length > 1 ? _showQueue : null,
                        icon: const Icon(Icons.queue_play_next_rounded),
                        label: const Text('Queue'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _showAudioTracks,
                        icon: const Icon(Icons.multitrack_audio_rounded),
                        label: const Text('Audio'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _showSubtitleTracks,
                        icon: const Icon(Icons.subtitles_rounded),
                        label: const Text('Subtitles'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _isLive ? null : _showSpeedOptions,
                        icon: const Icon(Icons.speed_rounded),
                        label: const Text('Speed'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _toggleFullscreen,
                        icon: const Icon(Icons.fullscreen_rounded),
                        label: const Text('Fullscreen'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Card(
                    color: const Color(0xFF111A28),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Playback notes',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _isLive
                                ? 'This item is treated as a live stream, so seeking may be limited by the provider.'
                                : 'This item is treated as VOD or episodic content, so rate changes and seeking are available.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: Colors.white70),
                          ),
                          if (_activeExternalSubtitleId != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              'External subtitles active.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: const Color(0xFFFFC266)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openQueue() async {
    final playlist = Playlist(
      widget.queue
          .map(
            (entry) => Media(
              entry.url,
              httpHeaders: buildIptvRequestHeaders(entry.httpHeaders),
            ),
          )
          .toList(),
      index: _currentIndex,
    );

    await _player.open(playlist);
    await _player.setPlaylistMode(PlaylistMode.none);
    if (!mounted) {
      return;
    }
    context.read<LibraryController>().recordRecent(_currentEntry);
    await _applyPlaylistSubtitle(_currentEntry);
  }

  Future<void> _handlePlaylistUpdate(Playlist playlist) async {
    final nextIndex = playlist.index.clamp(0, widget.queue.length - 1);
    if (!mounted) {
      return;
    }
    if (_currentIndex != nextIndex) {
      setState(() {
        _currentIndex = nextIndex;
        _activeExternalSubtitleId = null;
      });
      context.read<LibraryController>().recordRecent(_currentEntry);
      await _applyPlaylistSubtitle(_currentEntry);
      return;
    }
    setState(() {});
  }

  Future<void> _applyPlaylistSubtitle(PlaylistEntry entry) async {
    if (entry.subtitleUrls.isEmpty) {
      await _player.setSubtitleTrack(SubtitleTrack.auto());
      return;
    }

    final url = entry.subtitleUrls.first;
    _activeExternalSubtitleId = url;
    await _player.setSubtitleTrack(
      SubtitleTrack.uri(url, title: _subtitleLabel(url)),
    );
    if (mounted) {
      setState(() {});
    }
  }

  void _handlePlayerError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showAudioTracks() async {
    final audioTracks = _player.state.tracks.audio;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return _TrackSheet(
          title: 'Audio tracks',
          children: audioTracks.map((track) {
            final selected = _player.state.track.audio == track;
            return ListTile(
              title: Text(_audioLabel(track)),
              trailing: selected ? const Icon(Icons.check_rounded) : null,
              onTap: () async {
                await _player.setAudioTrack(track);
                if (!context.mounted) {
                  return;
                }
                Navigator.of(context).pop();
                setState(() {});
              },
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _showSubtitleTracks() async {
    final subtitleTracks = _player.state.tracks.subtitle;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return _TrackSheet(
          title: 'Subtitles',
          children: [
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('Disable subtitles'),
              onTap: () async {
                await _player.setSubtitleTrack(SubtitleTrack.no());
                if (!context.mounted) {
                  return;
                }
                _activeExternalSubtitleId = null;
                Navigator.of(context).pop();
                setState(() {});
              },
            ),
            ...subtitleTracks.map((track) {
              final selected = _player.state.track.subtitle == track;
              return ListTile(
                title: Text(_subtitleTrackLabel(track)),
                trailing: selected ? const Icon(Icons.check_rounded) : null,
                onTap: () async {
                  await _player.setSubtitleTrack(track);
                  if (!context.mounted) {
                    return;
                  }
                  _activeExternalSubtitleId = track.id;
                  Navigator.of(context).pop();
                  setState(() {});
                },
              );
            }),
            const Divider(height: 24),
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: const Text('Load subtitle from URL'),
              onTap: () async {
                Navigator.of(context).pop();
                await _loadSubtitleFromUrl();
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: const Text('Load subtitle file'),
              onTap: () async {
                Navigator.of(context).pop();
                await _loadSubtitleFromFile();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _loadSubtitleFromUrl() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Subtitle URL'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'https://example.com/subtitles.vtt',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Load'),
            ),
          ],
        );
      },
    );

    if (value == null || value.isEmpty) {
      return;
    }

    await _player.setSubtitleTrack(
      SubtitleTrack.uri(value, title: _subtitleLabel(value)),
    );
    setState(() {
      _activeExternalSubtitleId = value;
    });
  }

  Future<void> _loadSubtitleFromFile() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: const ['srt', 'vtt', 'ssa', 'ass'],
      withData: true,
    );
    final file = result?.files.single;
    if (file == null || file.bytes == null) {
      return;
    }

    await _player.setSubtitleTrack(
      SubtitleTrack.data(String.fromCharCodes(file.bytes!), title: file.name),
    );
    setState(() {
      _activeExternalSubtitleId = file.name;
    });
  }

  Future<void> _showSpeedOptions() async {
    const speeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return _TrackSheet(
          title: 'Playback speed',
          children: speeds.map((speed) {
            final selected = _player.state.rate == speed;
            return ListTile(
              title: Text(
                '${speed.toStringAsFixed(speed.truncateToDouble() == speed ? 0 : 2)}x',
              ),
              trailing: selected ? const Icon(Icons.check_rounded) : null,
              onTap: () async {
                await _player.setRate(speed);
                if (!context.mounted) {
                  return;
                }
                Navigator.of(context).pop();
                setState(() {});
              },
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _showQueue() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return _TrackSheet(
          title: 'Queue',
          children: widget.queue.asMap().entries.map((entry) {
            final selected = entry.key == _currentIndex;
            final item = entry.value;
            return ListTile(
              leading: Icon(
                selected
                    ? Icons.play_circle_fill_rounded
                    : Icons.play_arrow_rounded,
              ),
              title: Text(item.name),
              subtitle: Text('${item.sourceName} • ${item.groupTitle}'),
              trailing: selected ? const Icon(Icons.check_rounded) : null,
              onTap: () async {
                await _player.jump(entry.key);
                if (!context.mounted) {
                  return;
                }
                Navigator.of(context).pop();
              },
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _toggleFullscreen() async {
    final videoState = _videoKey.currentState;
    if (videoState == null) {
      return;
    }
    await videoState.toggleFullscreen();
  }

  String _audioLabel(AudioTrack track) {
    if (track.id == 'auto') {
      return 'Automatic';
    }
    if (track.id == 'no') {
      return 'Mute audio';
    }
    return track.title ?? track.language ?? 'Audio ${track.id}';
  }

  String _subtitleTrackLabel(SubtitleTrack track) {
    if (track.id == 'auto') {
      return 'Automatic';
    }
    if (track.id == 'no') {
      return 'Off';
    }
    return track.title ?? track.language ?? _subtitleLabel(track.id);
  }

  String _subtitleLabel(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null) {
      return value;
    }
    final segments = uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    return segments.isEmpty ? value : segments.last;
  }
}

class _TrackSheet extends StatelessWidget {
  const _TrackSheet({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerTag extends StatelessWidget {
  const _PlayerTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF162236),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: Colors.white70),
        ),
      ),
    );
  }
}
