import '../models/library_models.dart';

class M3uParser {
  List<PlaylistEntry> parse({
    required String sourceId,
    required String sourceName,
    required String raw,
    Uri? baseUri,
    Map<String, String> defaultHttpHeaders = const {},
  }) {
    final lines = raw.split(RegExp(r'\r?\n'));
    final headerAttrs = <String, String>{};
    final entries = <PlaylistEntry>[];

    Map<String, String> pendingAttrs = {};
    final pendingHeaders = <String, String>{};
    final pendingSubtitleUrls = <String>[];
    String? pendingName;
    String? pendingGroup;

    for (final original in lines) {
      final line = original.trim();
      if (line.isEmpty) {
        continue;
      }

      if (line.startsWith('#EXTM3U')) {
        headerAttrs.addAll(_parseAttributes(line.substring(7).trim()));
        continue;
      }

      if (line.startsWith('#EXTINF:')) {
        pendingAttrs = {};
        pendingHeaders.clear();
        pendingSubtitleUrls.clear();
        pendingGroup = null;

        final body = line.substring(8);
        final commaIndex = _findUnquotedComma(body);
        final meta = commaIndex == -1 ? body : body.substring(0, commaIndex);
        pendingName = commaIndex == -1
            ? 'Untitled stream'
            : body.substring(commaIndex + 1).trim();
        final firstSpace = meta.indexOf(' ');
        if (firstSpace != -1) {
          pendingAttrs = _parseAttributes(meta.substring(firstSpace + 1));
        }
        pendingGroup = pendingAttrs['group-title'];
        pendingSubtitleUrls.addAll(_extractSubtitleUrls(pendingAttrs));
        continue;
      }

      if (line.startsWith('#EXTGRP:')) {
        pendingGroup = line.substring(8).trim();
        continue;
      }

      if (line.startsWith('#EXTVLCOPT:')) {
        final option = line.substring(11).trim();
        final separator = option.indexOf('=');
        if (separator != -1) {
          final key = option.substring(0, separator);
          final value = option.substring(separator + 1).trim();
          switch (key) {
            case 'http-user-agent':
              pendingHeaders['User-Agent'] = value;
            case 'http-referrer':
              pendingHeaders['Referer'] = value;
            case 'http-origin':
              pendingHeaders['Origin'] = value;
            case 'sub-file':
              pendingSubtitleUrls.add(value);
          }
        }
        continue;
      }

      if (line.startsWith('#')) {
        continue;
      }

      final normalizedUrl = _resolveUrl(line.trim(), baseUri);
      final groupTitle =
          (pendingGroup ?? pendingAttrs['group-title'] ?? 'Ungrouped').trim();
      final id = '$sourceId|$normalizedUrl';
      final streamType = _inferStreamType(
        url: normalizedUrl,
        name: pendingName ?? 'Untitled stream',
        groupTitle: groupTitle,
      );

      entries.add(
        PlaylistEntry(
          id: id,
          sourceId: sourceId,
          sourceName: sourceName,
          name: pendingName?.trim().isNotEmpty == true
              ? pendingName!.trim()
              : 'Untitled stream',
          url: normalizedUrl,
          groupTitle: groupTitle.isEmpty ? 'Ungrouped' : groupTitle,
          streamType: streamType,
          logoUrl: _nullable(pendingAttrs['tvg-logo']),
          tvgId: _nullable(pendingAttrs['tvg-id']),
          tvgName: _nullable(pendingAttrs['tvg-name']),
          epgUrl: _nullable(
            pendingAttrs['url-tvg'] ??
                pendingAttrs['x-tvg-url'] ??
                headerAttrs['url-tvg'] ??
                headerAttrs['x-tvg-url'],
          ),
          httpHeaders: {...defaultHttpHeaders, ...pendingHeaders},
          subtitleUrls: pendingSubtitleUrls.toSet().toList(),
          hasCatchup:
              pendingAttrs.containsKey('catchup') ||
              pendingAttrs.containsKey('catchup-days') ||
              pendingAttrs.containsKey('timeshift'),
        ),
      );

      pendingAttrs = {};
      pendingHeaders.clear();
      pendingSubtitleUrls.clear();
      pendingName = null;
      pendingGroup = null;
    }

    return entries;
  }

  StreamType _inferStreamType({
    required String url,
    required String name,
    required String groupTitle,
  }) {
    final haystack = '$url $name $groupTitle'.toLowerCase();

    if (haystack.contains('/series/') ||
        haystack.contains(' series') ||
        haystack.contains('season ') ||
        RegExp(r's\d{1,2}e\d{1,2}').hasMatch(haystack)) {
      return StreamType.series;
    }

    const vodHints = <String>[
      '.mp4',
      '.mkv',
      '.avi',
      '.mov',
      '.m4v',
      '.webm',
      '.mpd',
      '/movie/',
      '/vod/',
      ' movie',
      ' movies',
      ' vod',
      ' film',
      ' cinema',
    ];

    if (vodHints.any(haystack.contains)) {
      return StreamType.vod;
    }

    return StreamType.live;
  }

  List<String> _extractSubtitleUrls(Map<String, String> attrs) {
    const keys = <String>[
      'subtitles',
      'subtitle',
      'sub-file',
      'subtitles-url',
      'srt',
      'vtt',
    ];

    final urls = <String>[];
    for (final key in keys) {
      final value = attrs[key];
      if (value == null || value.trim().isEmpty) {
        continue;
      }
      urls.addAll(
        value
            .split(RegExp(r'[|,]'))
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty),
      );
    }
    return urls;
  }

  Map<String, String> _parseAttributes(String raw) {
    final matches = RegExp(
      r'([A-Za-z0-9_-]+)="([^"]*)"|([A-Za-z0-9_-]+)=([^"\s,]+)',
    ).allMatches(raw);

    final attributes = <String, String>{};
    for (final match in matches) {
      final key = match.group(1) ?? match.group(3);
      final value = match.group(2) ?? match.group(4);
      if (key != null && value != null) {
        attributes[key] = value;
      }
    }
    return attributes;
  }

  int _findUnquotedComma(String value) {
    var inQuote = false;
    for (var index = 0; index < value.length; index++) {
      final char = value[index];
      if (char == '"') {
        inQuote = !inQuote;
      }
      if (char == ',' && !inQuote) {
        return index;
      }
    }
    return -1;
  }

  String? _nullable(String? value) {
    if (value == null) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _resolveUrl(String value, Uri? baseUri) {
    final uri = Uri.tryParse(value);
    if (uri != null && uri.hasScheme) {
      return value;
    }

    if (baseUri == null) {
      return value;
    }

    try {
      return baseUri.resolve(value).toString();
    } catch (_) {
      return value;
    }
  }
}
