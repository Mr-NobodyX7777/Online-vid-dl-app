import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Copies of finished downloads kept in the app's private storage. They play offline and
/// can be shared without fetching them again.
class LocalStore {
  static Future<Directory> _root() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/downloads');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _name(DownloadJob job) => job.filename ?? '${job.id}.bin';

  /// Returns the saved copy if it exists and its size matches the server's (so partial copies are ignored).
  static Future<File?> savedFile(DownloadJob job) async {
    final root = await _root();
    final file = File('${root.path}/${job.id}/${_name(job)}');
    if (!await file.exists()) return null;
    if (job.filesize != null && await file.length() != job.filesize) return null;
    return file;
  }

  static Future<File> targetFile(DownloadJob job) async {
    final root = await _root();
    final dir = Directory('${root.path}/${job.id}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/${_name(job)}');
  }

  static Future<void> delete(DownloadJob job) async {
    final root = await _root();
    final dir = Directory('${root.path}/${job.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
