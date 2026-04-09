import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playable/features/library/services/remote_playlist_client.dart';

void main() {
  group('RemotePlaylistClient', () {
    test(
      'accepts slow chunked playlist downloads without a hard total timeout',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((request) async {
          request.response.statusCode = 200;
          request.response.headers.contentType = ContentType(
            'audio',
            'x-mpegurl',
            charset: 'utf-8',
          );
          request.response.write('#EXTM3U\n');
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 120));
          request.response.write('#EXTINF:-1,Demo\n');
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 120));
          request.response.write('http://example.com/live.ts\n');
          await request.response.close();
        });

        final client = RemotePlaylistClient(
          responseTimeout: const Duration(milliseconds: 100),
          readIdleTimeout: const Duration(milliseconds: 500),
        );

        final payload = await client.fetch(
          'http://127.0.0.1:${server.port}/playlist.m3u',
        );

        expect(payload.content, contains('#EXTM3U'));
        expect(payload.content, contains('http://example.com/live.ts'));
      },
    );

    test('fails when the playlist stream stalls for too long', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((request) async {
        request.response.statusCode = 200;
        request.response.write('#EXTM3U\n');
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        request.response.write(
          '#EXTINF:-1,Too Slow\nhttp://example.com/live.ts\n',
        );
        await request.response.close();
      });

      final client = RemotePlaylistClient(
        responseTimeout: const Duration(milliseconds: 50),
        readIdleTimeout: const Duration(milliseconds: 50),
      );

      await expectLater(
        () => client.fetch('http://127.0.0.1:${server.port}/playlist.m3u'),
        throwsA(
          predicate(
            (error) =>
                error is StateError &&
                error.toString().contains('Playlist download stalled'),
          ),
        ),
      );
    });
  });
}
