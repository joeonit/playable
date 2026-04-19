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
import 'services/xtream_client.dart';

/// Run the M3U parser on a background isolate. For 79k-entry Xtream dumps
/// this keeps the UI responsive during import/refresh.
List<PlaylistEntry> _parseOnIsolate(_ParseInput input) {
  return M3uParser().parse(
    sourceId: input.sourceId,
    sourceName: input.sourceName,
    raw: input.raw,
    baseUri: input.baseUriString == null
        ? null
        : Uri.tryParse(input.baseUriString!),
    defaultHttpHeaders: input.defaultHttpHeaders,
  );
}

class _ParseInput {
  const _ParseInput({
    required this.sourceId,
    required this.sourceName,
    required this.raw,
    required this.baseUriString,
    required this.defaultHttpHeaders,
  });
  final String sourceId;
  final String sourceName;
  final String raw;
  final String? baseUriString;
  final Map<String, String> defaultHttpHeaders;
}

class LibraryController extends ChangeNotifier {
  LibraryController({
    required LibraryStorage storage,
    RemotePlaylistClient? remoteClient,
    XtreamClient? xtreamClient,
  }) : _storage = storage,
       _remoteClient = remoteClient ?? RemotePlaylistClient(),
       _xtreamClient = xtreamClient ?? XtreamClient();

  final LibraryStorage _storage;
  final RemotePlaylistClient _remoteClient;
  final XtreamClient _xtreamClient;

  AppLibraryState _state = AppLibraryState.initial();
  final Map<String, List<PlaylistEntry>> _entriesBySource = {};
  // Per-entry lowercase haystack, computed once at load. Keeps the search
  // loop pointer-only and avoids lowercasing strings per keystroke.
  final Map<String, List<String>> _haystackBySource = {};

  bool _initializing = true;
  bool _busy = false;
  String _query = '';
  StreamType? _activeType;
  String? _activeGroup;

  Timer? _queryDebounce;

  // Memoized derived collections. Invalidated by `_invalidateCaches`.
  List<PlaylistEntry>? _allEntriesCache;
  List<PlaylistEntry>? _visibleEntriesCache;
  List<String>? _availableGroupsCache;
  int? _liveCountCache;
  int? _vodCountCache;
  int? _seriesCountCache;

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
    return _allEntriesCache ??= () {
      final out = <PlaylistEntry>[];
      for (final list in _entriesBySource.values) {
        out.addAll(list);
      }
      out.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return out;
    }();
  }

  List<PlaylistEntry> get visibleEntries {
    return _visibleEntriesCache ??= _computeVisibleEntries();
  }

  List<String> get availableGroups {
    return _availableGroupsCache ??= () {
      final seen = <String>{};
      for (final entry in _sourceAndTypeScopedEntries()) {
        seen.add(entry.groupTitle);
      }
      final out = seen.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return out;
    }();
  }

  List<PlaylistEntry> get favoriteEntries {
    return allEntries
        .where((entry) => _state.favoriteIds.contains(entry.id))
        .toList(growable: false);
  }

  List<PlaylistEntry> get recentPlayableEntries {
    return _state.recents.map((item) => item.toPlaylistEntry()).toList();
  }

  int get liveCount => _liveCountCache ??= _countKind(StreamType.live);
  int get vodCount => _vodCountCache ??= _countKind(StreamType.vod);
  int get seriesCount => _seriesCountCache ??= _countKind(StreamType.series);

  int _countKind(StreamType kind) {
    var count = 0;
    for (final list in _entriesBySource.values) {
      for (final entry in list) {
        if (entry.streamType == kind) count++;
      }
    }
    return count;
  }

  void _invalidateCaches() {
    _allEntriesCache = null;
    _visibleEntriesCache = null;
    _availableGroupsCache = null;
    _liveCountCache = null;
    _vodCountCache = null;
    _seriesCountCache = null;
  }

  void _invalidateViewCaches() {
    _visibleEntriesCache = null;
    _availableGroupsCache = null;
  }

  List<PlaylistEntry> _computeVisibleEntries() {
    final needle = _query.trim().toLowerCase();
    final activeGroup = _activeGroup;
    final activeType = _activeType;
    final selectedSourceId = _state.selectedSourceId;

    final out = <PlaylistEntry>[];

    final sourceIds = selectedSourceId == null
        ? _entriesBySource.keys
        : [selectedSourceId].where(_entriesBySource.containsKey);

    for (final sid in sourceIds) {
      final entries = _entriesBySource[sid]!;
      final haystacks = _haystackBySource[sid] ?? const <String>[];
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        if (activeType != null && entry.streamType != activeType) continue;
        if (activeGroup != null && entry.groupTitle != activeGroup) continue;
        if (needle.isNotEmpty) {
          final hay = i < haystacks.length ? haystacks[i] : '';
          if (!hay.contains(needle)) continue;
        }
        out.add(entry);
      }
    }

    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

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

  /// Debounced query setter — coalesces keystrokes so filtering only runs
  /// after typing pauses. 200ms tracks well with natural typing cadence.
  void setQuery(String value) {
    if (_query == value) return;
    _query = value;
    _queryDebounce?.cancel();
    _queryDebounce = Timer(const Duration(milliseconds: 200), () {
      _invalidateViewCaches();
      _normalizeFilters();
      notifyListeners();
    });
  }

  void selectSource(String? sourceId) {
    _state = _state.copyWith(
      selectedSourceId: sourceId,
      clearSelectedSourceId: sourceId == null,
    );
    unawaited(_persistState());
    _invalidateViewCaches();
    _normalizeFilters();
    notifyListeners();
  }

  void setActiveType(StreamType? type) {
    _activeType = type;
    _invalidateViewCaches();
    _normalizeFilters();
    notifyListeners();
  }

  void setActiveGroup(String? group) {
    _activeGroup = group;
    _invalidateViewCaches();
    notifyListeners();
  }

  void toggleFavorite(PlaylistEntry entry) {
    final next = Set<String>.from(_state.favoriteIds);
    if (!next.add(entry.id)) {
      next.remove(entry.id);
    }
    _state = _state.copyWith(favoriteIds: next);
    unawaited(_persistState());
    // favorites derive from state.favoriteIds — no entry-cache invalidation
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

      // Xtream fast path: panels often block /get.php (Cloudflare rule,
      // UA filters, HTTP 884 sentinels) while keeping /player_api.php open.
      // Detect the credentials in the URL and synthesize the M3U ourselves.
      final xtream = tryParseXtreamUrl(trimmedUrl);
      if (xtream != null) {
        final result = await _xtreamClient.fetch(xtream);
        final playlistName = _sanitizeName(
          name?.trim(),
          _guessNameFromUrl(xtream.host),
        );
        final source = PlaylistSource(
          id: _newId('xtream'),
          name: playlistName,
          type: PlaylistSourceType.xtream,
          location: trimmedUrl,
          requestHeaders: sourceHeaders,
          lastSyncedAt: DateTime.now(),
        );
        await _storage.writeSourceContent(source.id, result.m3u);
        _state = _state.copyWith(
          sources: [..._state.sources, source],
          selectedSourceId: source.id,
        );
        await _persistState();
        await _reloadSource(source);
        final welcome = result.userMessage == null
            ? ''
            : ' (${result.userMessage})';
        return 'Imported $playlistName — '
            '${result.liveCount} live, ${result.vodCount} VOD$welcome.';
      }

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
      _haystackBySource.remove(sourceId);
      _invalidateCaches();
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

  Future<void> _reloadAllSources() async {
    _entriesBySource.clear();
    _haystackBySource.clear();
    for (final source in _state.sources) {
      await _reloadSource(source);
    }
    _invalidateCaches();
    _normalizeFilters();
    notifyListeners();
  }

  Future<void> _reloadSource(PlaylistSource source) async {
    try {
      final raw = await _storage.readSourceContent(source);
      final baseUri = switch (source.type) {
        PlaylistSourceType.url || PlaylistSourceType.xtream =>
          Uri.tryParse(source.location),
        _ => null,
      };

      final items = await compute(
        _parseOnIsolate,
        _ParseInput(
          sourceId: source.id,
          sourceName: source.name,
          raw: raw,
          baseUriString: baseUri?.toString(),
          defaultHttpHeaders: source.requestHeaders,
        ),
      );
      _entriesBySource[source.id] = items;
      _haystackBySource[source.id] = List<String>.generate(
        items.length,
        (i) {
          final e = items[i];
          return '${e.name} ${e.groupTitle} ${e.sourceName}'.toLowerCase();
        },
        growable: false,
      );
      _invalidateCaches();
      if (source.lastError != null) {
        await _replaceSource(source.copyWith(clearLastError: true));
      }
    } catch (error) {
      _entriesBySource[source.id] = const [];
      _haystackBySource[source.id] = const [];
      _invalidateCaches();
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
      PlaylistSourceType.xtream => _fetchXtreamContent(source.location),
    };
  }

  Future<String> _fetchXtreamContent(String url) async {
    final creds = tryParseXtreamUrl(url);
    if (creds == null) {
      throw StateError('Xtream credentials could not be parsed from $url.');
    }
    final result = await _xtreamClient.fetch(creds);
    return result.m3u;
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

  @override
  void dispose() {
    _queryDebounce?.cancel();
    _xtreamClient.dispose();
    super.dispose();
  }
}
