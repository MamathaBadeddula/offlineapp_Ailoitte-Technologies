import 'package:hive/hive.dart';

import '../models/queue_action.dart';

class SyncQueueRepository {
  SyncQueueRepository(this._queueBox);

  final Box<Map> _queueBox;

  List<QueueAction> getAll() {
    final actions =
        _queueBox.values.map((raw) => QueueAction.fromMap(raw)).toList();
    actions.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return actions;
  }

  int get pendingCount => _queueBox.length;

  Future<void> enqueue(QueueAction action) async {
    await _queueBox.put(action.actionId, action.toMap());
  }

  Future<void> update(QueueAction action) async {
    await _queueBox.put(action.actionId, action.toMap());
  }

  Future<void> remove(String actionId) async {
    await _queueBox.delete(actionId);
  }
}
