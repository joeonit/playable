// Most IPTV panels allow-list well-known streaming clients (VLC, Lavf, Kodi)
// but Cloudflare/WAF in front of the panels routinely block generic browser
// UAs. Default to a VLC UA — matches what the C++ player uses and what these
// services expect from legitimate IPTV apps.
const playableDefaultUserAgent = 'VLC/3.0.20 LibVLC/3.0.20';

Map<String, String> sanitizeIptvHeaderOverrides(Map<String, String> headers) {
  final sanitized = <String, String>{};

  for (final entry in headers.entries) {
    final key = entry.key.trim();
    final value = entry.value.trim();
    if (key.isEmpty || value.isEmpty) {
      continue;
    }
    sanitized[_canonicalHeaderName(key)] = value;
  }

  return sanitized;
}

Map<String, String> buildIptvRequestHeaders(Map<String, String> headers) {
  final sanitized = sanitizeIptvHeaderOverrides(headers);
  final merged = <String, String>{
    'User-Agent': playableDefaultUserAgent,
    'Accept': '*/*',
    'Accept-Language': 'en-US,en;q=0.9',
    'Accept-Encoding': 'identity',
    ...sanitized,
  };

  final origin = merged['Origin'];
  if (origin != null &&
      origin.isNotEmpty &&
      !merged.containsKey('Referer') &&
      !merged.containsKey('Referrer')) {
    merged['Referer'] = origin;
  }

  return merged;
}

Map<String, String> buildSourceHeaderOverrides({
  String? userAgent,
  String? referer,
  String? origin,
}) {
  return sanitizeIptvHeaderOverrides({
    'User-Agent': userAgent?.trim() ?? '',
    'Referer': referer?.trim() ?? '',
    'Origin': origin?.trim() ?? '',
  });
}

String _canonicalHeaderName(String value) {
  return switch (value.trim().toLowerCase()) {
    'user-agent' => 'User-Agent',
    'referer' || 'referrer' => 'Referer',
    'origin' => 'Origin',
    'accept' => 'Accept',
    'accept-language' => 'Accept-Language',
    'accept-encoding' => 'Accept-Encoding',
    _ => value.trim(),
  };
}
