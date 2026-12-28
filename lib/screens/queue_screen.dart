import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          if (!state.configured) {
            return const EmptyState(
              icon: Icons.cloud_off_outlined,
              text: 'Not connected. Set up your server in Settings.',
            );
          }
          final items = state.jobs
              .where((j) => j.isActive || j.canRetry)
              .toList();
          return Column(children: [
            if (state.connectionError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: ErrorBanner(state.connectionError!),
              ),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.inbox_outlined,
                      text: 'Nothing downloading right now.\nPaste a link on Home to start.',
                    )
                  : RefreshIndicator(
                      onRefresh: state.refresh,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(20),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _JobTile(job: items[i], state: state),
                      ),
                    ),
            ),
          ]);
        },
      );
}

class _JobTile extends StatelessWidget {
  const _JobTile({required this.job, required this.state});

  final DownloadJob job;
  final AppState state;

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Indeterminate while queued or converting; determinate only while bytes are arriving.
    final determinate = job.status == 'downloading' && job.progress > 0;
    final detail = [
      job.statusLabel,
      if (job.status == 'downloading' && job.progress > 0) '${job.progress.toStringAsFixed(0)}%',
      if (job.speed != null && job.speed!.isNotEmpty) job.speed!,
      if (job.eta != null && job.eta!.isNotEmpty) 'ETA ${job.eta}',
      if (job.status == 'failed' && job.error != null) job.error!,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: panelDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(job.displayTitle,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          if (job.isActive)
            IconButton(
              tooltip: 'Cancel',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => _run(context, () => state.cancel(job)),
            ),
          if (job.canRetry) ...[
            IconButton(
              tooltip: 'Retry',
              icon: const Icon(Icons.replay_rounded),
              onPressed: () => _run(context, () async => state.retry(job)),
            ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _run(context, () => state.remove(job)),
            ),
          ],
        ]),
        const SizedBox(height: 6),
        Text(detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: job.status == 'failed' ? AppColors.danger : AppColors.muted,
              fontSize: 12,
            )),
        if (job.isActive) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: determinate ? job.progress / 100 : null,
            minHeight: 6,
          ),
        ],
      ]),
    );
  }
}
