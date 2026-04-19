import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../shared/network/iptv_http_headers.dart';

/// Credentials extracted from an Xtream-style playlist URL
/// (both `/get.php?...` and `/player_api.php?...` forms).
class XtreamCreds {
  const XtreamCreds({
    required this.scheme,
    required this.host,
    required this.username,
    required this.password,
  });

  final String scheme;
  final String host;
  final String username;
  final String password;

  String get apiBase =>
      '$scheme://$host/player_api.php'
      '?username=${Uri.encodeQueryComponent(username)}'
      '&password=${Uri.encodeQueryComponent(password)}';

  // IPTV panels almost always serve live/VOD media over plain HTTP on port 80,
  // even when the portal itself is HTTPS.
  String get streamBase => 'http://$host';
}

/// Returns non-null when `url` looks like an Xtream panel URL carrying
/// username + password in its query string. The caller should route these
/// through `XtreamClient.fetch` instead of downloading the flat M3U body.
XtreamCreds? tryParseXtreamUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;

  final path = uri.path.toLowerCase();
  final matches = path.endsWith('/get.php') || path.endsWith('/player_api.php');
  if (!matches) return null;

  final u = uri.queryParameters['username']?.trim();
  final p = uri.queryParameters['password']?.trim();
  if (u == null || u.isEmpty || p == null || p.isEmpty) return null;

  return XtreamCreds(
    scheme: uri.scheme,
    host: uri.host,
    username: u,
    password: p,
  );
}

class XtreamFetchResult {
  const XtreamFetchResult({
    required this.m3u,
    required this.liveCount,
    required this.vodCount,
    required this.userMessage,
  });

  /// A synthesized `#EXTM3U` body, identical in shape to what
  /// `/get.php?type=m3u_plus` *would* have returned if the panel allowed it.
  /// The existing M3uParser consumes this as-is.
  final String m3u;
  final int liveCount;
  final int vodCount;
  final String? userMessage;
}

class XtreamClient {
  XtreamClient({
    HttpClient? client,
    Duration timeout = const Duration(seconds: 120),
  }) : _client = client ?? (HttpClient()..userAgent = playableDefaultUserAgent),
       _timeout = timeout {
    _client.connectionTimeout = _timeout;
    _client.idleTimeout = const Duration(seconds: 30);
  }

  final HttpClient _client;
  final Duration _timeout;

  Future<XtreamFetchResult> fetch(XtreamCreds creds) async {
    final auth = await _getJson(creds.apiBase);
    String? userMessage;
    if (auth is Map && auth['user_info'] is Map) {
      final info = auth['user_info'] as Map;
      final status = (info['status'] as String?)?.toLowerCase();
      if (status == 'expired') {
        throw StateError('Subscription is expired on this panel.');
      }
      if (status == 'banned' || status == 'disabled') {
        throw StateError('Account is $status on this panel.');
      }
      userMessage = info['message'] as String?;
    }

    // Parallel fetch of the four data endpoints. The full dataset can be
    // 5+ MB of JSON, so kicking them off together shaves real wall time.
    final results = await Future.wait([
      _getJson('${creds.apiBase}&action=get_live_categories'),
      _getJson('${creds.apiBase}&action=get_live_streams'),
      _getJson('${creds.apiBase}&action=get_vod_categories'),
      _getJson('${creds.apiBase}&action=get_vod_streams'),
    ]);

    final synth = await compute(_synthesizeM3u, _SynthesizeInput(
      streamBase: creds.streamBase,
      username: creds.username,
      password: creds.password,
      liveCategories: results[0],
      liveStreams: results[1],
      vodCategories: results[2],
      vodStreams: results[3],
    ));

    return XtreamFetchResult(
      m3u: synth.body,
      liveCount: synth.liveCount,
      vodCount: synth.vodCount,
      userMessage: userMessage,
    );
  }

  Future<dynamic> _getJson(String url) async {
    final uri = Uri.parse(url);
    late final HttpClientRequest request;
    try {
      request = await _client.getUrl(uri).timeout(_timeout);
    } on TimeoutException {
      throw StateError('Xtream API did not respond: $uri');
    } on SocketException catch (e) {
      throw StateError('Could not reach Xtream API: ${e.message}');
    }
    request.followRedirects = true;
    request.headers.set('User-Agent', playableDefaultUserAgent);
    request.headers.set('Accept', 'application/json, */*');

    late final HttpClientResponse response;
    try {
      response = await request.close().timeout(_timeout);
    } on TimeoutException {
      throw StateError('Xtream API stalled.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Xtream API HTTP ${response.statusCode}.');
    }
    final body = await response.transform(utf8.decoder).join();
    try {
      return jsonDecode(body);
    } catch (_) {
      throw StateError('Xtream API returned non-JSON data.');
    }
  }

  void dispose() {
    _client.close(force: true);
  }
}

class _SynthesizeInput {
  const _SynthesizeInput({
    required this.streamBase,
    required this.username,
    required this.password,
    required this.liveCategories,
    required this.liveStreams,
    required this.vodCategories,
    required this.vodStreams,
  });
  final String streamBase;
  final String username;
  final String password;
  final dynamic liveCategories;
  final dynamic liveStreams;
  final dynamic vodCategories;
  final dynamic vodStreams;
}

class _SynthesizeOutput {
  const _SynthesizeOutput({
    required this.body,
    required this.liveCount,
    required this.vodCount,
  });
  final String body;
  final int liveCount;
  final int vodCount;
}

_SynthesizeOutput _synthesizeM3u(_SynthesizeInput input) {
  String str(dynamic v, [String fallback = '']) {
    if (v == null) return fallback;
    if (v is String) return v;
    return v.toString();
  }

  Map<String, String> catMap(dynamic raw) {
    final out = <String, String>{};
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final id = str(item['category_id']);
          final name = str(item['category_name']);
          if (id.isNotEmpty) out[id] = name;
        }
      }
    }
    return out;
  }

  String attr(String value) => value.replaceAll('"', "'");

  final buffer = StringBuffer('#EXTM3U\n');
  int liveCount = 0;
  int vodCount = 0;

  final liveCats = catMap(input.liveCategories);
  final vodCats = catMap(input.vodCategories);
  final userEnc = Uri.encodeComponent(input.username);
  final passEnc = Uri.encodeComponent(input.password);

  if (input.liveStreams is List) {
    for (final s in input.liveStreams as List) {
      if (s is! Map) continue;
      final id = str(s['stream_id']);
      if (id.isEmpty) continue;
      final name = str(s['name'], 'Untitled');
      final group = liveCats[str(s['category_id'])] ?? 'Ungrouped';
      final logo = str(s['stream_icon']);
      final tvgId = str(s['epg_channel_id']);

      buffer
        ..write('#EXTINF:-1')
        ..write(' tvg-id="${attr(tvgId)}"')
        ..write(' tvg-name="${attr(name)}"')
        ..write(' tvg-logo="${attr(logo)}"')
        ..write(' group-title="${attr(group)}",')
        ..writeln(name)
        ..writeln('${input.streamBase}/live/$userEnc/$passEnc/$id.ts');
      liveCount++;
    }
  }

  if (input.vodStreams is List) {
    for (final s in input.vodStreams as List) {
      if (s is! Map) continue;
      final id = str(s['stream_id']);
      if (id.isEmpty) continue;
      final name = str(s['name'], 'Untitled');
      final group = vodCats[str(s['category_id'])] ?? 'Ungrouped';
      final logo = str(s['stream_icon']);
      final ext = str(s['container_extension'], 'mp4');

      buffer
        ..write('#EXTINF:-1')
        ..write(' tvg-name="${attr(name)}"')
        ..write(' tvg-logo="${attr(logo)}"')
        ..write(' group-title="${attr(group)}",')
        ..writeln(name)
        ..writeln('${input.streamBase}/movie/$userEnc/$passEnc/$id.$ext');
      vodCount++;
    }
  }

  return _SynthesizeOutput(
    body: buffer.toString(),
    liveCount: liveCount,
    vodCount: vodCount,
  );
}
