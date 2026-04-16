import 'dart:async';

import '../repository/local_store.dart';
import '../repository/sync_queue_repository.dart';
import '../models/queue_action.dart';
import 'remote_api.dart';

class SyncEngine {
  SyncEngine({
    required this.queueRepository,
    required this.remoteApi,
    required this.localStore,
    required this.isOnline,
    this.consumeInjectedTransientFailure,
  });

  final SyncQueueRepository queueRepository;
  final RemoteApi remoteApi;
  final LocalStore localStore;
  final bool Function() isOnline;
  final bool Function()? consumeInjectedTransientFailure;

  Timer? _timer;
  bool _processing = false;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => syncNow());
  }

  void dispose() {
    _timer?.cancel();
  }

  Future<void> refreshFromRemote() async {
    if (!isOnline()) {
      _log('refresh skipped: offline');
      return;
    }
    final remoteNotes = await remoteApi.fetchNotes();
    await localStore.applyRemoteNotesLww(remoteNotes);
    _log('refresh complete: pulled ${remoteNotes.length} notes');
  }

  Future<void> syncNow() async {
    if (_processing || !isOnline()) {
      return;
    }
    _processing = true;
    try {
      final now = DateTime.now();
      final all = queueRepository.getAll();
      for (final action in all) {
        if (action.nextAttemptAt.isAfter(now)) {
          continue;
        }
        await _processAction(action);
      }
      await _setPending();
    } finally {
      _processing = false;
    }
  }

  Future<void> _processAction(QueueAction action) async {
    try {
      if (consumeInjectedTransientFailure?.call() == true) {
        throw TransientSyncException('Injected transient failure for demo');
      }
      await remoteApi.applyAction(action);
      await queueRepository.remove(action.actionId);
      await _markSuccess(action);
    } on TransientSyncException catch (error) {
      if (action.attemptCount == 0) {
        final retry = action.copyWith(
          attemptCount: 1,
          nextAttemptAt: DateTime.now().add(const Duration(seconds: 2)),
        );
        await queueRepository.update(retry);
        _log(
          'retry scheduled: ${action.actionId} in 2s (${error.message})',
        );
      } else {
        await _markFailure(
          action,
          'retry exhausted: ${error.message}',
        );
      }
    } catch (error) {
      await _markFailure(action, error.toString());
    }
  }

  Future<void> _markSuccess(QueueAction action) async {
    final stats = localStore.getStats();
    final next = stats.copyWith(
      successCount: stats.successCount + 1,
      pendingCount: queueRepository.pendingCount,
      lastSyncAt: DateTime.now(),
      events: _pushEvent(
        stats.events,
        'SUCCESS action=${action.actionId} pending=${queueRepository.pendingCount}',
      ),
    );
    await localStore.saveStats(next);
  }

  Future<void> _markFailure(QueueAction action, String reason) async {
    final stats = localStore.getStats();
    final next = stats.copyWith(
      failureCount: stats.failureCount + 1,
      pendingCount: queueRepository.pendingCount,
      events: _pushEvent(
        stats.events,
        'FAIL action=${action.actionId} reason=$reason pending=${queueRepository.pendingCount}',
      ),
    );
    await localStore.saveStats(next);
  }

  Future<void> _setPending() async {
    final stats = localStore.getStats();
    await localStore.saveStats(
      stats.copyWith(pendingCount: queueRepository.pendingCount),
    );
  }

  Future<void> _log(String message) async {
    final stats = localStore.getStats();
    await localStore.saveStats(
      stats.copyWith(
        pendingCount: queueRepository.pendingCount,
        events: _pushEvent(stats.events, message),
      ),
    );
  }

  List<String> _pushEvent(List<String> current, String event) {
    final withTimestamp = '[${DateTime.now().toIso8601String()}] $event';
    final next = <String>[...current, withTimestamp];
    if (next.length > 30) {
      return next.sublist(next.length - 30);
    }
    return next;
  }
}
