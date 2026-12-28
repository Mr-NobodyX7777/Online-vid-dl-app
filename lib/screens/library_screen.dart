import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api_client.dart';
import '../core/app_state.dart';
import '../core/local_store.dart';
import '../core/media_saver.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'preview_screen.dart';

class _Busy {
  _Busy(this.action, this.progress);

  final String action; // 'download', 'saving', or 'share'
  final double progress; // 0..1, or 0 when unknown
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.state});

  final AppState state;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final Map<String, _Busy> _busy = {};
  final Map<String, Future<bool>> _savedCache = {};

  Future<bool> _isSaved(DownloadJob job) =>
      _savedCache.putIfAbsent(job.id, () async => (await LocalStore.savedFile(job)) != null);

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Returns the phone's copy, fetching it from the server first if needed.
  Future<File> _ensureLocal(DownloadJob job, String action) async {
    final existing = await LocalStore.savedFile(job);
    if (existing != null) return existing;
    final c = widget.state.client;
    if (c == null) throw StateError('Connect to your server in Settings first.');
    final dest = await LocalStore.targetFile(job);
    setState(() => _busy[job.id] = _Busy(action, 0));
    await c.downloadFile(job.id, dest, onProgress: (received, total) {
      if (total > 0 && mounted) setState(() => _busy[job.id] = _Busy(action, received / total));
    });
    _savedCache.remove(job.id);
    return dest;
  }

  Future<void> _run(DownloadJob job, Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(job.id));
    }
  }

  /// Fetches the video if needed, then puts a copy in the phone's Downloads folder.
  Future<void> _download(DownloadJob job) => _run(job, () async {
        final file = await _ensureLocal(job, 'download');
        if (!MediaSaver.supported) {
          _snack('Saved in the app. Use Share to save it to Files.');
          return;
        }
        if (await MediaSaver.isInDownloads(job)) {
          _snack('Already in Downloads.');
          return;
        }
        if (mounted) setState(() => _busy[job.id] = _Busy('saving', 0));
        final where = await MediaSaver.saveToDownloads(file, job);
        if (mounted) _snack('Saved to $where');
      });

  Future<void> _share(DownloadJob job) => _run(job, () async {
        final file = await _ensureLocal(job, 'share');
        await Share.shareXFiles([XFile(file.path)], subject: job.displayTitle);
      });

  void _preview(DownloadJob job) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PreviewScreen(state: widget.state, job: job)),
      );

  Future<void> _delete(DownloadJob job) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete?'),
        content: Text(
          '"${job.displayTitle}" will be removed from the server and the app. '
          'A copy in Downloads stays on your phone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(job, () async {
      await widget.state.remove(job);
      await LocalStore.delete(job);
      _savedCache.remove(job.id);
    });
  }

  String _busyText(String action) => switch (action) {
        'share' => 'Preparing to share…',
        'saving' => 'Saving to Downloads…',
        _ => 'Downloading to phone…',
      };

  Widget _tile(DownloadJob job) {
    final busy = _busy[job.id];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: panelDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(job.mediaType == 'audio' ? Icons.headphones_outlined : Icons.movie_outlined, color: AppColors.cyan),
          const SizedBox(width: 12),
          Expanded(
            child: Text(job.displayTitle,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 6),
        FutureBuilder<bool>(
          future: _isSaved(job),
          builder: (context, snap) => Text(
            '${formatBytes(job.filesize)} · ${snap.data == true ? 'On this phone' : 'On server only'}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ),
        const SizedBox(height: 8),
        if (busy != null) ...[
          LinearProgressIndicator(value: busy.progress > 0 ? busy.progress : null, minHeight: 6),
          const SizedBox(height: 4),
          Text(_busyText(busy.action), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ] else
          Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            TextButton.icon(
              onPressed: () => _preview(job),
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Preview'),
            ),
            TextButton.icon(
              onPressed: () => _download(job),
              icon: const Icon(Icons.download_rounded),
              label: const Text('Download'),
            ),
            TextButton.icon(
              onPressed: () => _share(job),
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Share'),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(job),
            ),
          ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          if (!widget.state.configured) {
            return const EmptyState(icon: Icons.cloud_off_outlined, text: 'Not connected. Set up your server in Settings.');
          }
          final items = widget.state.jobs.where((j) => j.isCompleted).toList();
          if (items.isEmpty) {
            return const EmptyState(icon: Icons.video_library_outlined, text: 'Finished downloads appear here.');
          }
          return RefreshIndicator(
            onRefresh: widget.state.refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _tile(items[i]),
            ),
          );
        },
      );
}
