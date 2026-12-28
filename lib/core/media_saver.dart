import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Saves finished files into the phone's public Downloads folder (Android only for now).
class MediaSaver {
  static const _channel = MethodChannel('youtube_dl_mobile/media');
  static const _prefKey = 'saved_to_downloads';

  static bool get supported => Platform.isAndroid;

  static Future<bool> isInDownloads(DownloadJob job) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_prefKey) ?? const []).contains(job.id);
  }

  /// Copies [file] into Downloads/YouTubeDL and returns the path it was saved to.
  static Future<String> saveToDownloads(File file, DownloadJob job) async {
    final name = file.uri.pathSegments.last;
    try {
      final where = await _channel.invokeMethod<String>('saveToDownloads', {
        'path': file.path,
        'name': name,
        'mime': _mimeFor(name),
      });
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefKey) ?? <String>[];
      if (!saved.contains(job.id)) {
        await prefs.setStringList(_prefKey, [...saved, job.id]);
      }
      return where ?? 'Downloads';
    } on PlatformException catch (e) {
      throw StateError(e.message ?? 'Could not save to Downloads.');
    }
  }

  static String _mimeFor(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'mp4' => 'video/mp4',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      'mov' => 'video/quicktime',
      'mp3' => 'audio/mpeg',
      'm4a' => 'audio/mp4',
      'wav' => 'audio/wav',
      'flac' => 'audio/flac',
      _ => 'application/octet-stream',
    };
  }
}
