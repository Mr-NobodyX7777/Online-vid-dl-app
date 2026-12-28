import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'models.dart';

/// App-wide state: connection settings, the job list (polled while the app is open),
/// and download defaults. Survives screen changes; lives for the app's lifetime.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  static const _prefHost = 'api_host';
  static const _prefMedia = 'default_media_type';
  static const _prefQuality = 'default_quality';
  static const _prefAudio = 'default_audio_format';
  static const _secureKeyName = 'api_key';
  static const _pollInterval = Duration(seconds: 2);

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  ApiClient? _client;
  Timer? _timer;

  String host = 'http://127.0.0.1:8765';
  String apiKey = '';
  String defaultMediaType = 'video';
  String defaultQuality = 'best';
  String defaultAudioFormat = 'mp3';

  List<DownloadJob> jobs = const [];
  bool connected = false;
  String? connectionError;
  Map<String, dynamic>? engineInfo;
  String? sharedUrl;

  ApiClient? get client => _client;
  bool get configured => _client != null;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    host = prefs.getString(_prefHost) ?? host;
    defaultMediaType = prefs.getString(_prefMedia) ?? defaultMediaType;
    defaultQuality = prefs.getString(_prefQuality) ?? defaultQuality;
    defaultAudioFormat = prefs.getString(_prefAudio) ?? defaultAudioFormat;
    apiKey = await _secure.read(key: _secureKeyName) ?? '';
    if (apiKey.isNotEmpty) {
      _client = ApiClient(baseUrl: host, apiKey: apiKey);
    }
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
    // Don't block startup on the network. The screen opens now and fills in when the server answers.
    refresh();
    loadEngineInfo();
  }

  /// Poll only while the app is in the foreground. On iOS the system suspends apps in the
  /// background anyway; on Android the server keeps downloading and the app catches up on resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      refresh();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(_pollInterval, (_) => refresh());
  }

  Future<void> refresh() async {
    final c = _client;
    if (c == null) return;
    try {
      jobs = await c.listDownloads();
      connected = true;
      connectionError = null;
    } catch (e) {
      connected = false;
      connectionError = friendlyError(e);
    }
    notifyListeners();
  }

  Future<void> loadEngineInfo() async {
    final c = _client;
    if (c == null) return;
    try {
      engineInfo = await c.settings();
    } catch (_) {
      engineInfo = null;
    }
    notifyListeners();
  }

  /// Tests the address and key against the server, then saves them. Returns an error message or null.
  Future<String?> saveConnection({required String newHost, required String newKey}) async {
    final normalized = normalizeHost(newHost);
    final key = newKey.trim();
    if (normalized.isEmpty || key.isEmpty) return 'Enter both the server address and the API key.';
    final candidate = ApiClient(baseUrl: normalized, apiKey: key);
    try {
      engineInfo = await candidate.settings();
    } catch (e) {
      return friendlyError(e);
    }
    host = normalized;
    apiKey = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefHost, host);
    await _secure.write(key: _secureKeyName, value: apiKey);
    _client = candidate;
    await refresh();
    return null;
  }

  Future<void> setDefaults({String? mediaType, String? quality, String? audioFormat}) async {
    final prefs = await SharedPreferences.getInstance();
    if (mediaType != null) {
      defaultMediaType = mediaType;
      await prefs.setString(_prefMedia, mediaType);
    }
    if (quality != null) {
      defaultQuality = quality;
      await prefs.setString(_prefQuality, quality);
    }
    if (audioFormat != null) {
      defaultAudioFormat = audioFormat;
      await prefs.setString(_prefAudio, audioFormat);
    }
    notifyListeners();
  }

  Future<DownloadJob> queue({
    required String url,
    String? mediaType,
    String? quality,
    String? audioFormat,
  }) async {
    final c = _client;
    if (c == null) throw StateError('Connect to your server in Settings first.');
    final job = await c.startDownload(
      url: url.trim(),
      mediaType: mediaType ?? defaultMediaType,
      quality: quality ?? defaultQuality,
      audioFormat: audioFormat ?? defaultAudioFormat,
    );
    await refresh();
    return job;
  }

  Future<void> retry(DownloadJob job) => queue(
        url: job.url,
        mediaType: job.mediaType,
        quality: job.quality,
        audioFormat: job.audioFormat,
      );

  Future<void> cancel(DownloadJob job) async {
    await _client?.cancel(job.id);
    await refresh();
  }

  Future<void> remove(DownloadJob job) async {
    await _client?.remove(job.id);
    await refresh();
  }

  /// Called by the share handler. The shell picks it up and queues it with the saved defaults.
  void receiveSharedUrl(String url) {
    sharedUrl = url;
    notifyListeners();
  }

  String? takeSharedUrl() {
    final url = sharedUrl;
    sharedUrl = null;
    return url;
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
