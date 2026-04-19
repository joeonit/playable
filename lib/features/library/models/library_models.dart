import 'dart:convert';

enum PlaylistSourceType {
  url,
  file,
  demo,
  xtream;

  String get label => switch (this) {
    PlaylistSourceType.url => 'Remote URL',
    PlaylistSourceType.file => 'Local file',
    PlaylistSourceType.demo => 'Demo',
    PlaylistSourceType.xtream => 'Xtream panel',
  };
}

enum StreamType {
  live,
  vod,
  series;

  String get label => switch (this) {
    StreamType.live => 'Live',
    StreamType.vod => 'VOD',
    StreamType.series => 'Series',
  };
}

class PlaylistSource {
  const PlaylistSource({
    required this.id,
    required this.name,
    required this.type,
    required this.location,
    this.originalPath,
    this.requestHeaders = const {},
    this.lastSyncedAt,
    this.lastError,
  });

  final String id;
  final String name;
  final PlaylistSourceType type;
  final String location;
  final String? originalPath;
  final Map<String, String> requestHeaders;
  final DateTime? lastSyncedAt;
  final String? lastError;

  PlaylistSource copyWith({
    String? id,
    String? name,
    PlaylistSourceType? type,
    String? location,
    String? originalPath,
    Map<String, String>? requestHeaders,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearLastError = false,
  }) {
    return PlaylistSource(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      location: location ?? this.location,
      originalPath: originalPath ?? this.originalPath,
      requestHeaders: requestHeaders ?? this.requestHeaders,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearLastError ? null : lastError ?? this.lastError,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type.name,
      'location': location,
      'originalPath': originalPath,
      'requestHeaders': requestHeaders,
      'lastSyncedAt': lastSyncedAt?.toIso8601String(),
      'lastError': lastError,
    };
  }

  factory PlaylistSource.fromJson(Map<String, dynamic> json) {
    return PlaylistSource(
      id: json['id'] as String,
      name: json['name'] as String,
      type: PlaylistSourceType.values.byName(json['type'] as String),
      location: json['location'] as String,
      originalPath: json['originalPath'] as String?,
      requestHeaders: Map<String, String>.from(
        (json['requestHeaders'] as Map<dynamic, dynamic>? ?? const {}),
      ),
      lastSyncedAt: json['lastSyncedAt'] == null
          ? null
          : DateTime.tryParse(json['lastSyncedAt'] as String),
      lastError: json['lastError'] as String?,
    );
  }
}

class PlaylistEntry {
  const PlaylistEntry({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.name,
    required this.url,
    required this.groupTitle,
    required this.streamType,
    this.logoUrl,
    this.tvgId,
    this.tvgName,
    this.epgUrl,
    this.httpHeaders = const {},
    this.subtitleUrls = const [],
    this.hasCatchup = false,
  });

  final String id;
  final String sourceId;
  final String sourceName;
  final String name;
  final String url;
  final String groupTitle;
  final StreamType streamType;
  final String? logoUrl;
  final String? tvgId;
  final String? tvgName;
  final String? epgUrl;
  final Map<String, String> httpHeaders;
  final List<String> subtitleUrls;
  final bool hasCatchup;

  RecentEntry toRecentEntry(DateTime playedAt) {
    return RecentEntry(
      id: id,
      sourceId: sourceId,
      sourceName: sourceName,
      name: name,
      url: url,
      groupTitle: groupTitle,
      streamType: streamType,
      playedAt: playedAt,
      logoUrl: logoUrl,
      tvgId: tvgId,
      tvgName: tvgName,
      epgUrl: epgUrl,
      httpHeaders: httpHeaders,
      subtitleUrls: subtitleUrls,
      hasCatchup: hasCatchup,
    );
  }
}

class RecentEntry {
  const RecentEntry({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.name,
    required this.url,
    required this.groupTitle,
    required this.streamType,
    required this.playedAt,
    this.logoUrl,
    this.tvgId,
    this.tvgName,
    this.epgUrl,
    this.httpHeaders = const {},
    this.subtitleUrls = const [],
    this.hasCatchup = false,
  });

  final String id;
  final String sourceId;
  final String sourceName;
  final String name;
  final String url;
  final String groupTitle;
  final StreamType streamType;
  final DateTime playedAt;
  final String? logoUrl;
  final String? tvgId;
  final String? tvgName;
  final String? epgUrl;
  final Map<String, String> httpHeaders;
  final List<String> subtitleUrls;
  final bool hasCatchup;

  PlaylistEntry toPlaylistEntry() {
    return PlaylistEntry(
      id: id,
      sourceId: sourceId,
      sourceName: sourceName,
      name: name,
      url: url,
      groupTitle: groupTitle,
      streamType: streamType,
      logoUrl: logoUrl,
      tvgId: tvgId,
      tvgName: tvgName,
      epgUrl: epgUrl,
      httpHeaders: httpHeaders,
      subtitleUrls: subtitleUrls,
      hasCatchup: hasCatchup,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourceId': sourceId,
      'sourceName': sourceName,
      'name': name,
      'url': url,
      'groupTitle': groupTitle,
      'streamType': streamType.name,
      'playedAt': playedAt.toIso8601String(),
      'logoUrl': logoUrl,
      'tvgId': tvgId,
      'tvgName': tvgName,
      'epgUrl': epgUrl,
      'httpHeaders': httpHeaders,
      'subtitleUrls': subtitleUrls,
      'hasCatchup': hasCatchup,
    };
  }

  factory RecentEntry.fromJson(Map<String, dynamic> json) {
    return RecentEntry(
      id: json['id'] as String,
      sourceId: json['sourceId'] as String,
      sourceName: json['sourceName'] as String,
      name: json['name'] as String,
      url: json['url'] as String,
      groupTitle: json['groupTitle'] as String,
      streamType: StreamType.values.byName(json['streamType'] as String),
      playedAt: DateTime.parse(json['playedAt'] as String),
      logoUrl: json['logoUrl'] as String?,
      tvgId: json['tvgId'] as String?,
      tvgName: json['tvgName'] as String?,
      epgUrl: json['epgUrl'] as String?,
      httpHeaders: Map<String, String>.from(
        (json['httpHeaders'] as Map<dynamic, dynamic>? ?? const {}),
      ),
      subtitleUrls: (json['subtitleUrls'] as List<dynamic>? ?? const [])
          .map((item) => item as String)
          .toList(),
      hasCatchup: json['hasCatchup'] as bool? ?? false,
    );
  }
}

class AppLibraryState {
  const AppLibraryState({
    this.sources = const [],
    this.favoriteIds = const {},
    this.recents = const [],
    this.selectedSourceId,
    this.demoSeeded = false,
  });

  final List<PlaylistSource> sources;
  final Set<String> favoriteIds;
  final List<RecentEntry> recents;
  final String? selectedSourceId;
  final bool demoSeeded;

  AppLibraryState copyWith({
    List<PlaylistSource>? sources,
    Set<String>? favoriteIds,
    List<RecentEntry>? recents,
    String? selectedSourceId,
    bool? demoSeeded,
    bool clearSelectedSourceId = false,
  }) {
    return AppLibraryState(
      sources: sources ?? this.sources,
      favoriteIds: favoriteIds ?? this.favoriteIds,
      recents: recents ?? this.recents,
      selectedSourceId: clearSelectedSourceId
          ? null
          : selectedSourceId ?? this.selectedSourceId,
      demoSeeded: demoSeeded ?? this.demoSeeded,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sources': sources.map((source) => source.toJson()).toList(),
      'favoriteIds': favoriteIds.toList(),
      'recents': recents.map((item) => item.toJson()).toList(),
      'selectedSourceId': selectedSourceId,
      'demoSeeded': demoSeeded,
    };
  }

  String encode() => jsonEncode(toJson());

  factory AppLibraryState.initial() => const AppLibraryState();

  factory AppLibraryState.fromJson(Map<String, dynamic> json) {
    return AppLibraryState(
      sources: (json['sources'] as List<dynamic>? ?? const [])
          .map((item) => PlaylistSource.fromJson(item as Map<String, dynamic>))
          .toList(),
      favoriteIds: (json['favoriteIds'] as List<dynamic>? ?? const [])
          .map((item) => item as String)
          .toSet(),
      recents: (json['recents'] as List<dynamic>? ?? const [])
          .map((item) => RecentEntry.fromJson(item as Map<String, dynamic>))
          .toList(),
      selectedSourceId: json['selectedSourceId'] as String?,
      demoSeeded: json['demoSeeded'] as bool? ?? false,
    );
  }

  factory AppLibraryState.decode(String raw) {
    if (raw.trim().isEmpty) {
      return AppLibraryState.initial();
    }
    return AppLibraryState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
