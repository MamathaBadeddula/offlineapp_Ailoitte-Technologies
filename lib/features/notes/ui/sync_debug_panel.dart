import 'package:flutter/material.dart';

import '../../../models/sync_stats.dart';

class SyncDebugPanel extends StatelessWidget {
  const SyncDebugPanel({
    super.key,
    required this.stats,
    required this.isOnline,
    required this.isSyncing,
  });

  final SyncStats stats;
  final bool isOnline;
  final bool isSyncing;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Verification / Observability',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('Pending Queue: ${stats.pendingCount}'),
            Text('Success: ${stats.successCount}'),
            Text('Failed: ${stats.failureCount}'),
            Text('Online: $isOnline'),
            Text('Syncing: $isSyncing'),
            Text('Last sync: ${stats.lastSyncAt?.toIso8601String() ?? '-'}'),
            const Divider(height: 20),
            Text(
              'Recent logs',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 180,
              child: ListView.builder(
                itemCount: stats.events.length,
                itemBuilder: (context, index) {
                  final event = stats.events[stats.events.length - 1 - index];
                  return Text(
                    event,
                    style: const TextStyle(fontSize: 12),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
