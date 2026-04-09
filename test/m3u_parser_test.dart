import 'package:flutter_test/flutter_test.dart';
import 'package:playable/features/library/models/library_models.dart';
import 'package:playable/features/library/services/m3u_parser.dart';

void main() {
  group('M3uParser', () {
    test('parses playlist entries, headers, groups, and subtitle hints', () {
      const raw = '''
#EXTM3U url-tvg="https://example.com/guide.xml"
#EXTINF:-1 tvg-id="alpha" tvg-logo="https://example.com/logo.png" group-title="News" subtitles="https://example.com/subs.vtt",Alpha News
#EXTVLCOPT:http-user-agent=PlayableTest
#EXTGRP:News
https://example.com/live.m3u8
#EXTINF:-1 group-title="Movies",Big Buck Bunny
https://example.com/movie.mp4
''';

      final parser = M3uParser();
      final items = parser.parse(
        sourceId: 'source-1',
        sourceName: 'Demo',
        raw: raw,
      );

      expect(items, hasLength(2));

      expect(items.first.id, 'source-1|https://example.com/live.m3u8');
      expect(items.first.name, 'Alpha News');
      expect(items.first.groupTitle, 'News');
      expect(items.first.streamType, StreamType.live);
      expect(items.first.logoUrl, 'https://example.com/logo.png');
      expect(items.first.httpHeaders['User-Agent'], 'PlayableTest');
      expect(items.first.subtitleUrls, ['https://example.com/subs.vtt']);
      expect(items.first.epgUrl, 'https://example.com/guide.xml');

      expect(items.last.name, 'Big Buck Bunny');
      expect(items.last.streamType, StreamType.vod);
    });

    test('detects series heuristics from title', () {
      const raw = '''
#EXTM3U
#EXTINF:-1 group-title="Series",Demo Show S01E02
https://example.com/episode.mp4
''';

      final parser = M3uParser();
      final items = parser.parse(
        sourceId: 'source-2',
        sourceName: 'Series',
        raw: raw,
      );

      expect(items.single.streamType, StreamType.series);
    });

    test('merges source headers and resolves relative URLs', () {
      const raw = '''
#EXTM3U
#EXTINF:-1 group-title="Live",Relative Channel
/live/alpha.ts
''';

      final parser = M3uParser();
      final items = parser.parse(
        sourceId: 'source-3',
        sourceName: 'Provider',
        raw: raw,
        baseUri: Uri.parse('http://provider.example/root/list.m3u'),
        defaultHttpHeaders: const {
          'User-Agent': 'ProviderUA/1.0',
          'Referer': 'http://provider.example',
        },
      );

      expect(items.single.url, 'http://provider.example/live/alpha.ts');
      expect(items.single.httpHeaders['User-Agent'], 'ProviderUA/1.0');
      expect(items.single.httpHeaders['Referer'], 'http://provider.example');
    });
  });
}
