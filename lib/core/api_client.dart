import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

const defaultPort = 8765;

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Turns any thrown error into a sentence the user can act on.
String friendlyError(Object e) {
  if (e is ApiException) {
    return e.statusCode == 401 ? 'The API key was rejected. Check it in Settings.' : e.message;
  }
  if (e is TimeoutException) {
    return 'The server did not respond in time. Check the address and your Wi-Fi.';
  }
  if (e is SocketException || e is http.ClientException) {
    return 'Cannot reach the server. Make sure it is running and you are on the same Wi-Fi.';
  }
  if (e is StateError) return e.message;
  return 'Something went wrong. ($e)';
}

/// Accepts "192.168.1.5", "http://192.168.1.5:8765/" and similar; returns a clean base URL.
String normalizeHost(String raw) {
  var text = raw.trim();
  if (text.isEmpty) return text;
  if (!text.startsWith('http://') && !text.startsWith('https://')) {
    text = 'http://$text';
  }
  final uri = Uri.parse(text);
  final port = uri.hasPort ? uri.port : defaultPort;
  return '${uri.scheme}://${uri.host}:$port';
}

class ApiClient {
  ApiClient({required this.baseUrl, required this.apiKey, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final http.Client _http;

  static const _timeout = Duration(seconds: 6);

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl/api/v1$path').replace(queryParameters: query);

  Map<String, String> get _auth => {'Authorization': 'Bearer $apiKey'};

  /// Headers for media players that fetch the file directly (they need the key too).
  Map<String, String> get authHeaders => Map.unmodifiable(_auth);

  Uri fileUrl(String id) => _uri('/downloads/$id/file');

  dynamic _decode(http.Response r) {
    final text = utf8.decode(r.bodyBytes);
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }
    var message = 'Server error (HTTP ${r.statusCode}).';
    try {
      final detail = (jsonDecode(text) as Map)['detail'];
      if (detail != null) message = detail is String ? detail : detail.toString();
    } catch (_) {
      // Keep the generic message when the body is not JSON.
    }
    throw ApiException(r.statusCode, message);
  }

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final r = await _http.get(_uri(path, query), headers: _auth).timeout(_timeout);
    return _decode(r);
  }

  Future<dynamic> _send(String method, String path, {Map<String, dynamic>? body}) async {
    final req = http.Request(method, _uri(path))
      ..headers.addAll({..._auth, 'Content-Type': 'application/json'});
    if (body != null) req.body = jsonEncode(body);
    final streamed = await _http.send(req).timeout(_timeout);
    return _decode(await http.Response.fromStream(streamed));
  }

  Future<Map<String, dynamic>> settings() async =>
      Map<String, dynamic>.from(await _get('/settings') as Map);

  Future<MediaInfo> inspect(String url) async =>
      MediaInfo.fromJson(Map<String, dynamic>.from(await _get('/info', {'url': url}) as Map));

  Future<DownloadJob> startDownload({
    required String url,
    required String mediaType,
    required String quality,
    required String audioFormat,
  }) async {
    final body = await _send('POST', '/download', body: {
      'url': url,
      'media_type': mediaType,
      'quality': quality,
      'audio_format': audioFormat,
    });
    return DownloadJob.fromJson(Map<String, dynamic>.from(body as Map));
  }

  Future<List<DownloadJob>> listDownloads() async {
    final list = await _get('/downloads') as List;
    return list
        .map((e) => DownloadJob.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> cancel(String id) async {
    await _send('DELETE', '/downloads/$id');
  }

  Future<void> remove(String id) async {
    await _send('DELETE', '/downloads/$id');
  }

  /// Streams a finished download to [dest], reporting progress as bytes arrive.
  Future<void> downloadFile(
    String id,
    File dest, {
    void Function(int received, int total)? onProgress,
  }) async {
    final req = http.Request('GET', _uri('/downloads/$id/file'))..headers.addAll(_auth);
    final res = await _http.send(req).timeout(_timeout);
    if (res.statusCode != 200) {
      await res.stream.drain<void>();
      throw ApiException(res.statusCode, 'Could not fetch the file (HTTP ${res.statusCode}).');
    }
    final total = res.contentLength ?? 0;
    var received = 0;
    final sink = dest.openWrite();
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } catch (_) {
      await sink.close();
      if (await dest.exists()) await dest.delete();
      rethrow;
    }
    await sink.close();
  }
}
