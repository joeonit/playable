import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import '../../shared/network/iptv_http_headers.dart';
import 'models/library_models.dart';
import 'services/library_storage.dart';
import 'services/m3u_parser.dart';
import 'services/remote_playlist_client.dart';

class LibraryController extends ChangeNotifier {
  LibraryController({
    required LibraryStorage storage,
    M3uParser? parser,
    RemotePlaylistClient? remoteClient,
  }) : _storage = storage,
       _parser = parser ?? M3uParser(),
       _remoteClient = remoteClient ?? RemotePlaylistClient();

  final LibraryStorage _storage;
  final M3uParser _parser;
  final RemotePlaylistClient _remoteClient;

  AppLibraryState _state = AppLibraryState.initial();
  final Map<String, List<PlaylistEntry>> _entriesBySource = {};

  bool _initializing = true;
  bool _busy = false;
  String _query = '';
  StreamType? _activeType;
  String? _activeGroup;

  int navigationIndex = 0;

  bool get initializing => _initializing;
  bool get busy => _busy;
  String get query => _query;
  StreamType? get activeType => _activeType;
  String? get activeGroup => _activeGroup;
  String? get selectedSourceId => _state.selectedSourceId;
  List<PlaylistSource> get sources => _state.sources;
  List<RecentEntry> get recents => _state.recents;
  Set<String> get favoriteIds => _state.favoriteIds;

  List<PlaylistEntry> get allEntries {
    return _entriesBySource.values.expand((items) => items).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  List<PlaylistEntry> get visibleEntries {
    final scoped = _sourceAndTypeScopedEntries();
    final queried = _applyQuery(scoped);
    final grouped = _applyGroupFilter(queried);
    return grouped.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  List<String> get availableGroups {
    final queried = _applyQuery(_sourceAndTypeScopedEntries());
    final groups = queried.map((entry) => entry.groupTitle).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return groups;
  }

  List<PlaylistEntry> get favoriteEntries {
    return allEntries
        .where((entry) => _state.favoriteIds.contains(entry.id))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  List<PlaylistEntry> get recentPlayableEntries {
    return _state.recents.map((item) => item.toPlaylistEntry()).toList();
  }

  int get liveCount =>
      allEntries.where((entry) => entry.streamType == StreamType.live).length;
  int get vodCount =>
      allEntries.where((entry) => entry.streamType == StreamType.vod).length;
  int get seriesCount =>
      allEntries.where((entry) => entry.streamType == StreamType.series).length;

  Future<void> initialize() async {
    _initializing = true;
    notifyListeners();

    try {
      _state = await _storage.readState();
      if (_state.sources.isEmpty && !_state.demoSeeded) {
        await _seedDemoSource();
      }
      await _reloadAllSources();
    } finally {
      _initializing = false;
      _normalizeFilters();
      notifyListeners();
    }
  }

  void setNavigationIndex(int value) {
    navigationIndex = value;
    notifyListeners();
  }

  void setQuery(String value) {
    _query = value;
    _normalizeFilters();
    notifyListeners();
  }

  void selectSource(String? sourceId) {
    _state = _state.copyWith(
      selectedSourceId: sourceId,
      clearSelectedSourceId: sourceId == null,
    );
    unawaited(_persistState());
    _normalizeFilters();
    notifyListeners();
  }

  void setActiveType(StreamType? type) {
    _activeType = type;
    _normalizeFilters();
    notifyListeners();
  }

  void setActiveGroup(String? group) {
    _activeGroup = group;
    notifyListeners();
  }

  void toggleFavorite(PlaylistEntry entry) {
    final next = Set<String>.from(_state.favoriteIds);
    if (!next.add(entry.id)) {
      next.remove(entry.id);
    }
    _state = _state.copyWith(favoriteIds: next);
    unawaited(_persistState());
    notifyListeners();
  }

  bool isFavorite(String entryId) => _state.favoriteIds.contains(entryId);

  void recordRecent(PlaylistEntry entry) {
    final next = List<RecentEntry>.from(_state.recents)
      ..removeWhere((item) => item.id == entry.id)
      ..insert(0, entry.toRecentEntry(DateTime.now()));

    _state = _state.copyWith(recents: next.take(30).toList(growable: false));
    unawaited(_persistState());
    notifyListeners();
  }

  PlaylistSource? sourceById(String sourceId) {
    for (final source in _state.sources) {
      if (source.id == sourceId) {
        return source;
      }
    }
    return null;
  }

  Future<String> addSourceFromUrl(
    String url, {
    String? name,
    String? userAgent,
    String? referer,
    String? origin,
  }) async {
    final trimmedUrl = url.trim();
    final uri = Uri.tryParse(trimmedUrl);
    if (trimmedUrl.isEmpty || uri == null || !uri.hasScheme) {
      throw StateError(
        'Enter a valid playlist URL including http:// or https://.',
      );
    }

    final exists = _state.sources.any(
      (source) =>
          source.type == PlaylistSourceType.url &&
          source.location == trimmedUrl,
    );
    if (exists) {
      throw StateError('That playlist URL is already imported.');
    }

    _setBusy(true);
    try {
      final sourceHeaders = buildSourceHeaderOverrides(
        userAgent: userAgent,
        referer: referer,
        origin: origin,
      );
      final response = await _remoteClient.fetch(
        trimmedUrl,
        headers: sourceHeaders,
      );

      final playlistName = _sanitizeName(
        name?.trim(),
        _guessNameFromUrl(response.resolvedUri.toString()),
      );
      final source = PlaylistSource(
        id: _newId('url'),
        name: playlistName,
        type: PlaylistSourceType.url,
        location: trimmedUrl,
        requestHeaders: sourceHeaders,
        lastSyncedAt: DateTime.now(),
      );

      await _storage.writeSourceContent(source.id, response.content);
      _state = _state.copyWith(
        sources: [..._state.sources, source],
        selectedSourceId: source.id,
      );
      await _persistState();
      await _reloadSource(source);
      return 'Imported $playlistName.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String> addSourceFromFile() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8', 'txt'],
      withData: true,
    );

    final file = result?.files.single;
    if (file == null) {
      throw StateError('No file was selected.');
    }

    final content = file.bytes != null
        ? utf8.decode(file.bytes!, allowMalformed: true)
        : await _storage.readLocalPlaylistFile(file.path, file.name);

    final exists = _state.sources.any(
      (source) =>
          source.type == PlaylistSourceType.file &&
          source.originalPath != null &&
          source.originalPath == file.path,
    );
    if (exists) {
      throw StateError('That local playlist file is already imported.');
    }

    final sourceName = _sanitizeName(
      path.basenameWithoutExtension(file.name),
      'Imported file',
    );
    final source = PlaylistSource(
      id: _newId('file'),
      name: sourceName,
      type: PlaylistSourceType.file,
      location: file.name,
      originalPath: file.path,
      lastSyncedAt: DateTime.now(),
    );

    _setBusy(true);
    try {
      await _storage.writeSourceContent(source.id, content);
      _state = _state.copyWith(
        sources: [..._state.sources, source],
        selectedSourceId: source.id,
      );
      await _persistState();
      await _reloadSource(source);
      return 'Imported $sourceName.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String> addDemoSource() async {
    final exists = _state.sources.any(
      (source) => source.type == PlaylistSourceType.demo,
    );
    if (exists) {
      throw StateError('The demo playlist is already available.');
    }

    _setBusy(true);
    try {
      await _seedDemoSource();
      await _reloadAllSources();
      return 'Loaded the Playable demo playlist.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String> refreshSource(String sourceId) async {
    final source = sourceById(sourceId);
    if (source == null) {
      throw StateError('That source no longer exists.');
    }

    _setBusy(true);
    try {
      final content = await _fetchLatestContent(source);
      final updatedSource = source.copyWith(
        lastSyncedAt: DateTime.now(),
        clearLastError: true,
      );
      await _storage.writeSourceContent(source.id, content);
      await _replaceSource(updatedSource);
      await _reloadSource(updatedSource);
      return 'Refreshed ${updatedSource.name}.';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> refreshAllSources() async {
    _setBusy(true);
    try {
      for (final source in List<PlaylistSource>.from(_state.sources)) {
        try {
          final content = await _fetchLatestContent(source);
          final updatedSource = source.copyWith(
            lastSyncedAt: DateTime.now(),
            clearLastError: true,
          );
          await _storage.writeSourceContent(source.id, content);
          await _replaceSource(updatedSource);
          await _reloadSource(updatedSource);
        } catch (error) {
          await _replaceSource(
            source.copyWith(
              lastError: error.toString().replaceFirst('Bad state: ', ''),
            ),
          );
        }
      }
    } finally {
      _setBusy(false);
    }
  }

  Future<String> removeSource(String sourceId) async {
    final source = sourceById(sourceId);
    if (source == null) {
      throw StateError('That source no longer exists.');
    }

    _setBusy(true);
    try {
      _entriesBySource.remove(sourceId);
      await _storage.deleteSourceContent(sourceId);

      final remainingSources = _state.sources
          .where((item) => item.id != sourceId)
          .toList(growable: false);
      final remainingFavorites = _state.favoriteIds
          .where((favoriteId) => !favoriteId.startsWith('$sourceId|'))
          .toSet();

      _state = _state.copyWith(
        sources: remainingSources,
        favoriteIds: remainingFavorites,
        clearSelectedSourceId: !remainingSources.any(
          (item) => item.id == _state.selectedSourceId,
        ),
      );
      await _persistState();
      _normalizeFilters();
      notifyListeners();
      return 'Removed ${source.name}.';
    } finally {
      _setBusy(false);
    }
  }

  Iterable<PlaylistEntry> _sourceAndTypeScopedEntries() {
    Iterable<PlaylistEntry> scoped = _state.selectedSourceId == null
        ? allEntries
        : (_entriesBySource[_state.selectedSourceId] ??
              const <PlaylistEntry>[]);

    if (_activeType != null) {
      scoped = scoped.where((entry) => entry.streamType == _activeType);
    }

    return scoped;
  }

  Iterable<PlaylistEntry> _applyQuery(Iterable<PlaylistEntry> entries) {
    final needle = _query.trim().toLowerCase();
    if (needle.isEmpty) {
      return entries;
    }

    return entries.where((entry) {
      final haystack = '${entry.name} ${entry.groupTitle} ${entry.sourceName}'
          .toLowerCase();
      return haystack.contains(needle);
    });
  }

  Iterable<PlaylistEntry> _applyGroupFilter(Iterable<PlaylistEntry> entries) {
    if (_activeGroup == null || _activeGroup!.isEmpty) {
      return entries;
    }
    return entries.where((entry) => entry.groupTitle == _activeGroup);
  }

  Future<void> _reloadAllSources() async {
    _entriesBySource.clear();
    for (final source in _state.sources) {
      await _reloadSource(source);
    }
    _normalizeFilters();
    notifyListeners();
  }

  Future<void> _reloadSource(PlaylistSource source) async {
    try {
      final raw = await _storage.readSourceContent(source);
      final items = _parser.parse(
        sourceId: source.id,
        sourceName: source.name,
        raw: raw,
        baseUri: source.type == PlaylistSourceType.url
            ? Uri.tryParse(source.location)
            : null,
        defaultHttpHeaders: source.requestHeaders,
      );
      _entriesBySource[source.id] = items;
      if (source.lastError != null) {
        await _replaceSource(source.copyWith(clearLastError: true));
      }
    } catch (error) {
      _entriesBySource[source.id] = const [];
      await _replaceSource(
        source.copyWith(
          lastError: error.toString().replaceFirst('Bad state: ', ''),
        ),
      );
    }
  }

  Future<void> _seedDemoSource() async {
    final source = PlaylistSource(
      id: _newId('demo'),
      name: 'Playable Demo',
      type: PlaylistSourceType.demo,
      location: 'asset://assets/demo/demo_playlist.m3u',
      lastSyncedAt: DateTime.now(),
    );
    final content = await _storage.loadDemoPlaylist();
    await _storage.writeSourceContent(source.id, content);
    _state = _state.copyWith(
      sources: [..._state.sources, source],
      selectedSourceId: source.id,
      demoSeeded: true,
    );
    await _persistState();
  }

  Future<String> _fetchLatestContent(PlaylistSource source) {
    return switch (source.type) {
      PlaylistSourceType.url => _fetchRemoteContent(
        source.location,
        headers: source.requestHeaders,
      ),
      PlaylistSourceType.file => _storage.readLocalPlaylistFile(
        source.originalPath,
        source.name,
      ),
      PlaylistSourceType.demo => _storage.loadDemoPlaylist(),
    };
  }

  Future<String> _fetchRemoteContent(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    final response = await _remoteClient.fetch(url, headers: headers);
    return response.content;
  }

  Future<void> _replaceSource(PlaylistSource source) async {
    final sources = _state.sources
        .map((item) => item.id == source.id ? source : item)
        .toList(growable: false);
    _state = _state.copyWith(sources: sources);
    await _persistState();
  }

  Future<void> _persistState() {
    return _storage.writeState(_state);
  }

  String _sanitizeName(String? candidate, String fallback) {
    final trimmed = candidate?.trim() ?? '';
    return trimmed.isEmpty ? fallback : trimmed;
  }

  String _guessNameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return 'Remote playlist';
    }
    final name = path.basenameWithoutExtension(uri.path);
    if (name.isEmpty) {
      return 'Remote playlist';
    }
    return name.replaceAll(RegExp(r'[-_]+'), ' ');
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}';

  void _normalizeFilters() {
    if (_state.selectedSourceId != null &&
        sourceById(_state.selectedSourceId!) == null) {
      _state = _state.copyWith(clearSelectedSourceId: true);
      unawaited(_persistState());
    }

    if (_activeGroup != null && !availableGroups.contains(_activeGroup)) {
      _activeGroup = null;
    }
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}
