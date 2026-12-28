import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:youtube_dl_mobile/core/api_client.dart';
import 'package:youtube_dl_mobile/core/models.dart';
import 'package:youtube_dl_mobile/services/share_intake.dart';

Map<String, dynamic> jobJson({String status = 'downloading'}) => {
      'id': 'abc123',
      'url': 'https://example.com/v',
      'status': status,
      'progress': 42.5,
      'title': 'Clip',
      'filename': 'Clip [abc].mp4',
      'filesize': 2048,
      'speed': '1.2MiB/s',
      'eta': '00:03',
      'error': null,
      'options': {'media_type': 'video', 'quality': '1080p', 'audio_format': 'mp3'},
      'created_at': '2026-12-25T10:00:00+00:00',
    };

void main() {
  group('normalizeHost', () {
    test('adds scheme and default port to a bare LAN address', () {
      expect(normalizeHost('192.168.1.5'), 'http://192.168.1.5:8765');
    });
    test('keeps an explicit port and strips trailing slashes', () {
      expect(normalizeHost(' http://10.0.0.2:9000/ '), 'http://10.0.0.2:9000');
    });
    test('empty stays empty', () {
      expect(normalizeHost('  '), '');
    });
  });

  group('DownloadJob', () {
    test('parses engine JSON including options', () {
      final job = DownloadJob.fromJson(jobJson());
      expect(job.quality, '1080p');
      expect(job.progress, 42.5);
      expect(job.isActive, isTrue);
      expect(job.statusLabel, 'Downloading');
      expect(job.displayTitle, 'Clip');
    });
    test('active, completed and retry states', () {
      expect(DownloadJob.fromJson(jobJson(status: 'completed')).isCompleted, isTrue);
      expect(DownloadJob.fromJson(jobJson(status: 'completed')).isActive, isFalse);
      expect(DownloadJob.fromJson(jobJson(status: 'failed')).canRetry, isTrue);
      expect(DownloadJob.fromJson(jobJson(status: 'cancelling')).isActive, isTrue);
    });
  });

  group('MediaInfo', () {
    test('collects available heights and the maximum', () {
      final info = MediaInfo.fromJson({
        'title': 'T',
        'formats': [
          {'height': 360}, {'height': 1080}, {'height': null}, {'height': 720}, {'height': 720},
        ],
      });
      expect(info.heights, [360, 720, 1080]);
      expect(info.maxHeight, 1080);
    });
    test('no formats means no height limit', () {
      expect(MediaInfo.fromJson({'formats': []}).maxHeight, isNull);
    });
  });

  group('ApiClient', () {
    test('sends bearer key and parses a queued job', () async {
      late http.Request seen;
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8765',
        apiKey: 'secret',
        httpClient: MockClient((req) async {
          seen = req;
          return http.Response(jsonEncode({...jobJson(status: 'queued'), 'download_id': 'abc123'}), 202);
        }),
      );
      final job = await client.startDownload(
        url: 'https://example.com/v', mediaType: 'video', quality: 'best', audioFormat: 'mp3',
      );
      expect(seen.headers['Authorization'], 'Bearer secret');
      expect(seen.url.path, '/api/v1/download');
      expect(job.status, 'queued');
    });

    test('401 becomes a readable error', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8765',
        apiKey: 'wrong',
        httpClient: MockClient((_) async => http.Response(jsonEncode({'detail': 'nope'}), 401)),
      );
      await expectLater(client.settings(), throwsA(isA<ApiException>()));
      try {
        await client.settings();
      } catch (e) {
        expect(friendlyError(e), contains('API key was rejected'));
      }
    });

    test('409 on file fetch surfaces the server detail', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8765',
        apiKey: 'k',
        httpClient: MockClient((_) async => http.Response('{"detail":"Download is not complete"}', 409)),
      );
      final dest = File('${Directory.systemTemp.path}/yt-test-${DateTime.now().microsecondsSinceEpoch}.bin');
      await expectLater(client.downloadFile('abc', dest), throwsA(isA<ApiException>()));
      expect(await dest.exists(), isFalse);
    });
  });

  group('share intake', () {
    test('extracts the first link from shared text', () {
      expect(extractUrl('Check this out https://youtu.be/xyz?si=1 great'), 'https://youtu.be/xyz?si=1');
      expect(extractUrl('no link here'), isNull);
    });
  });
}
