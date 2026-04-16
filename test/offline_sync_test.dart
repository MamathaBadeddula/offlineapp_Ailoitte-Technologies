import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:offline_fir/models/note.dart';
import 'package:offline_fir/models/queue_action.dart';
import 'package:offline_fir/repository/local_store.dart';
import 'package:offline_fir/repository/sync_queue_repository.dart';
import 'package:offline_fir/services/remote_api.dart';
import 'package:offline_fir/services/sync_engine.dart';
import 'package:uuid/uuid.dart';

class TestRemoteApi implements RemoteApi {
  final Map<String, Note> _remoteNotes = <String, Note>{};
  final Set<String> _processedActionIds = <String>{};
  bool failNextRequest = false;

  @override
  Future<List<Note>> fetchNotes() async {
    return _remoteNotes.values.toList();
  }

  @override
  Future<void> applyAction(QueueAction action) async {
    if (failNextRequest) {
      failNextRequest = false;
      throw TransientSyncException('Simulated transient failure');
    }
    if (_processedActionIds.contains(action.actionId)) {
      return;
    }
    _remoteNotes[action.entityId] = Note.fromMap(action.payload);
    _processedActionIds.add(action.actionId);
  }

  int get processedActionCount => _processedActionIds.length;
}

void main() {
  late Directory tempDir;
  late Box<Map> notesBox;
  late Box<Map> queueBox;
  late Box<Map> statsBox;
  late LocalStore localStore;
  late SyncQueueRepository queueRepository;
  late TestRemoteApi remoteApi;
  late SyncEngine engine;
  final uuid = const Uuid();
  var online = true;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('offline_sync_test_');
    Hive.init(tempDir.path);
    notesBox = await Hive.openBox<Map>('notesBox');
    queueBox = await Hive.openBox<Map>('queueBox');
    statsBox = await Hive.openBox<Map>('syncStatsBox');
    localStore = LocalStore(notesBox: notesBox, statsBox: statsBox);
    queueRepository = SyncQueueRepository(queueBox);
    remoteApi = TestRemoteApi();
    online = true;
    engine = SyncEngine(
      queueRepository: queueRepository,
      remoteApi: remoteApi,
      localStore: localStore,
      isOnline: () => online,
    );
  });

  tearDown(() async {
    engine.dispose();
    await notesBox.close();
    await queueBox.close();
    await statsBox.close();
    await Hive.deleteBoxFromDisk('notesBox');
    await Hive.deleteBoxFromDisk('queueBox');
    await Hive.deleteBoxFromDisk('syncStatsBox');
    await tempDir.delete(recursive: true);
  });

  test('offline add note queues and later syncs', () async {
    online = false;
    final note = Note(
      id: uuid.v4(),
      text: 'offline note',
      liked: false,
      updatedAt: DateTime.now(),
      version: 1,
    );
    await localStore.upsertNote(note);
    await queueRepository.enqueue(
      QueueAction(
        actionId: uuid.v4(),
        entityId: note.id,
        type: QueueActionType.addNote,
        payload: note.toMap(),
        attemptCount: 0,
        nextAttemptAt: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );

    await engine.syncNow();
    expect(queueRepository.pendingCount, 1);

    online = true;
    await engine.syncNow();
    final stats = localStore.getStats();
    debugPrint('scenario1 events: ${stats.events}');
    expect(queueRepository.pendingCount, 0);
    expect(stats.successCount, 1);
  });

  test('offline like survives restart and syncs later', () async {
    final note = Note(
      id: uuid.v4(),
      text: 'persist me',
      liked: false,
      updatedAt: DateTime.now(),
      version: 1,
    );
    await localStore.upsertNote(note);
    online = false;
    final liked = note.copyWith(
      liked: true,
      updatedAt: DateTime.now(),
      version: 2,
    );
    await localStore.upsertNote(liked);
    await queueRepository.enqueue(
      QueueAction(
        actionId: uuid.v4(),
        entityId: note.id,
        type: QueueActionType.toggleLike,
        payload: liked.toMap(),
        attemptCount: 0,
        nextAttemptAt: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );
    expect(queueRepository.pendingCount, 1);

    await notesBox.close();
    await queueBox.close();
    await statsBox.close();
    notesBox = await Hive.openBox<Map>('notesBox');
    queueBox = await Hive.openBox<Map>('queueBox');
    statsBox = await Hive.openBox<Map>('syncStatsBox');
    localStore = LocalStore(notesBox: notesBox, statsBox: statsBox);
    queueRepository = SyncQueueRepository(queueBox);
    engine = SyncEngine(
      queueRepository: queueRepository,
      remoteApi: remoteApi,
      localStore: localStore,
      isOnline: () => online,
    );

    expect(queueRepository.pendingCount, 1);
    online = true;
    await engine.syncNow();
    final stats = localStore.getStats();
    debugPrint('scenario2 events: ${stats.events}');
    expect(queueRepository.pendingCount, 0);
    expect(stats.successCount, 1);
  });

  test('retry once and idempotent action application', () async {
    final note = Note(
      id: uuid.v4(),
      text: 'retry note',
      liked: false,
      updatedAt: DateTime.now(),
      version: 1,
    );
    await queueRepository.enqueue(
      QueueAction(
        actionId: 'stable-action-id',
        entityId: note.id,
        type: QueueActionType.addNote,
        payload: note.toMap(),
        attemptCount: 0,
        nextAttemptAt: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );

    remoteApi.failNextRequest = true;
    await engine.syncNow();
    expect(queueRepository.pendingCount, 1);

    await Future<void>.delayed(const Duration(seconds: 3));
    await engine.syncNow();
    expect(queueRepository.pendingCount, 0);
    expect(remoteApi.processedActionCount, 1);

    await queueRepository.enqueue(
      QueueAction(
        actionId: 'stable-action-id',
        entityId: note.id,
        type: QueueActionType.addNote,
        payload: note.toMap(),
        attemptCount: 0,
        nextAttemptAt: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );
    await engine.syncNow();
    expect(remoteApi.processedActionCount, 1);
    final stats = localStore.getStats();
    debugPrint('scenario3 events: ${stats.events}');
  });
}
