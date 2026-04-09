import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../shared/network/iptv_http_headers.dart';

class RemotePlaylistPayload {
  const RemotePlaylistPayload({
    required this.content,
    required this.resolvedUri,
    required this.requestHeaders,
  });

  final String content;
  final Uri resolvedUri;
  final Map<String, String> requestHeaders;
}

class RemotePlaylistClient {
  RemotePlaylistClient({
    HttpClient? client,
    Duration responseTimeout = const Duration(seconds: 90),
    Duration readIdleTimeout = const Duration(seconds: 20),
  }) : _client = client ?? HttpClient(),
       _responseTimeout = responseTimeout,
       _readIdleTimeout = readIdleTimeout {
    _client.connectionTimeout = _responseTimeout;
    _client.idleTimeout = const Duration(seconds: 30);
    _client.userAgent = playableDefaultUserAgent;
  }

  final HttpClient _client;
  final Duration _responseTimeout;
  final Duration _readIdleTimeout;

  Future<RemotePlaylistPayload> fetch(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      throw StateError(
        'Enter a valid playlist URL including http:// or https://.',
      );
    }

    final requestHeaders = buildIptvRequestHeaders(headers);

    late final HttpClientRequest request;
    try {
      request = await _client.getUrl(uri).timeout(_responseTimeout);
    } on TimeoutException {
      throw StateError(
        'Playlist server did not respond after ${_formatDuration(_responseTimeout)}.',
      );
    } on SocketException catch (error) {
      throw StateError(
        'Could not connect to the playlist URL. ${error.message}',
      );
    }

    request.followRedirects = true;
    request.maxRedirects = 5;
    request.persistentConnection = true;
    for (final entry in requestHeaders.entries) {
      request.headers.set(entry.key, entry.value);
    }

    late final HttpClientResponse response;
    try {
      response = await request.close().timeout(_responseTimeout);
    } on TimeoutException {
      throw StateError(
        'Playlist server did not send a response after ${_formatDuration(_responseTimeout)}.',
      );
    } on SocketException catch (error) {
      throw StateError(
        'Could not connect to the playlist URL. ${error.message}',
      );
    } on HttpException catch (error) {
      throw StateError('Playlist request failed. ${error.message}');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Playlist request failed with HTTP ${response.statusCode}.',
      );
    }

    final bytesBuilder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.timeout(_readIdleTimeout)) {
        bytesBuilder.add(chunk);
      }
    } on TimeoutException {
      throw StateError(
        'Playlist download stalled for more than ${_formatDuration(_readIdleTimeout)}.',
      );
    } on HttpException catch (error) {
      throw StateError('Playlist download failed. ${error.message}');
    }

    final resolvedUri = _resolveResponseUri(
      originalUri: uri,
      redirects: response.redirects,
    );
    final content = decodePlaylistBytes(
      bytesBuilder.takeBytes(),
      contentType: response.headers.contentType?.toString(),
    );

    if (content.trim().isEmpty) {
      throw StateError('The playlist response was empty.');
    }

    if (!looksLikePlaylist(content)) {
      final preview = firstMeaningfulLine(content);
      final suffix = preview == null ? '' : ' First line: $preview';
      throw StateError(
        'The server responded, but the content did not look like an M3U playlist.$suffix',
      );
    }

    return RemotePlaylistPayload(
      content: content,
      resolvedUri: resolvedUri,
      requestHeaders: requestHeaders,
    );
  }

  static String decodePlaylistBytes(List<int> bytes, {String? contentType}) {
    if (bytes.isEmpty) {
      return '';
    }

    final charset = _extractCharset(contentType);
    final charsetDecoded = _decodeWithCharset(bytes, charset);
    if (charsetDecoded != null && looksLikePlaylist(charsetDecoded)) {
      return charsetDecoded;
    }

    final utf8Decoded = _stripBom(utf8.decode(bytes, allowMalformed: true));
    if (looksLikePlaylist(utf8Decoded)) {
      return utf8Decoded;
    }

    final latin1Decoded = _stripBom(latin1.decode(bytes, allowInvalid: true));
    if (looksLikePlaylist(latin1Decoded)) {
      return latin1Decoded;
    }

    return utf8Decoded.isNotEmpty ? utf8Decoded : latin1Decoded;
  }

  static bool looksLikePlaylist(String content) {
    final trimmed = _stripBom(content).trimLeft();
    if (trimmed.isEmpty) {
      return false;
    }

    if (trimmed.startsWith('#EXTM3U') ||
        trimmed.startsWith('#EXTINF:') ||
        trimmed.contains('\n#EXTINF:')) {
      return true;
    }

    final urlLikeLines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .take(3)
        .where((line) {
          final uri = Uri.tryParse(line);
          return uri != null && uri.hasScheme;
        });

    return urlLikeLines.isNotEmpty;
  }

  static String? firstMeaningfulLine(String content) {
    for (final line in content.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        return trimmed.length > 120
            ? '${trimmed.substring(0, 120)}...'
            : trimmed;
      }
    }
    return null;
  }

  static String? _extractCharset(String? contentType) {
    if (contentType == null || contentType.isEmpty) {
      return null;
    }

    final match = RegExp(
      r'charset=([^;]+)',
      caseSensitive: false,
    ).firstMatch(contentType);
    return match?.group(1)?.trim();
  }

  static String? _decodeWithCharset(List<int> bytes, String? charset) {
    if (charset == null || charset.isEmpty) {
      return null;
    }

    final normalized = charset.replaceAll('"', '').trim().toLowerCase();
    try {
      final encoding = Encoding.getByName(normalized);
      if (encoding == null) {
        return null;
      }
      return _stripBom(encoding.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  static String _stripBom(String value) {
    return value.startsWith('\uFEFF') ? value.substring(1) : value;
  }

  static String _formatDuration(Duration duration) {
    if (duration.inSeconds >= 1) {
      return '${duration.inSeconds} seconds';
    }
    return '${duration.inMilliseconds} ms';
  }

  static Uri _resolveResponseUri({
    required Uri originalUri,
    required List<RedirectInfo> redirects,
  }) {
    var current = originalUri;
    for (final redirect in redirects) {
      current = current.resolveUri(redirect.location);
    }
    return current;
  }
}
