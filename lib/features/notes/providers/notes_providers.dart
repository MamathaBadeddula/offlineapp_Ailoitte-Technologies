import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

import '../../../core/box_names.dart';
import '../../../core/runtime_flags.dart';
import '../../../models/note.dart';
import '../../../models/queue_action.dart';
import '../../../models/sync_stats.dart';
import '../../../repository/local_store.dart';
import '../../../repository/sync_queue_repository.dart';
import '../../../services/fallback_remote_api.dart';
import '../../../services/firebase_remote_api.dart';
import '../../../services/remote_api.dart';
import '../../../services/sync_engine.dart';

final notesBoxProvider = Provider<Box<Map>>(
  (ref) => Hive.box<Map>(BoxNames.notes),
);
final queueBoxProvider = Provider<Box<Map>>(
  (ref) => Hive.box<Map>(BoxNames.queue),
);
final statsBoxProvider = Provider<Box<Map>>(
  (ref) => Hive.box<Map>(BoxNames.syncStats),
);

final localStoreProvider = Provider<LocalStore>(
  (ref) => LocalStore(
    notesBox: ref.watch(notesBoxProvider),
    statsBox: ref.watch(statsBoxProvider),
  ),
);

final queueRepositoryProvider = Provider<SyncQueueRepository>(
  (ref) => SyncQueueRepository(ref.watch(queueBoxProvider)),
);

final remoteApiProvider = Provider<RemoteApi>((ref) {
  if (RuntimeFlags.firebaseReady) {
    return FirebaseRemoteApi();
  }
  return FallbackRemoteApi();
});

final networkStateProvider = StateProvider<bool>((ref) => true);
final forcedOfflineProvider = StateProvider<bool>((ref) => false);
final connectivityProvider = Provider<Connectivity>((ref) => Connectivity());

final notesControllerProvider =
    StateNotifierProvider<NotesController, NotesState>((ref) {
  final controller = NotesController(
    localStore: ref.watch(localStoreProvider),
    queueRepository: ref.watch(queueRepositoryProvider),
    remoteApi: ref.watch(remoteApiProvider),
    isOnline: () =>
        ref.read(networkStateProvider) && !ref.read(forcedOfflineProvider),
  );
  final connectivity = ref.read(connectivityProvider);
  final streamSub = connectivity.onConnectivityChanged.listen((results) async {
    final connectivityOnline = !results.contains(ConnectivityResult.none);
    ref.read(networkStateProvider.notifier).state = connectivityOnline;
    final effectiveOnline =
        connectivityOnline && !ref.read(forcedOfflineProvider);
    await controller.setOnline(effectiveOnline);
  });
  connectivity.checkConnectivity().then((results) async {
    final connectivityOnline = !results.contains(ConnectivityResult.none);
    ref.read(networkStateProvider.notifier).state = connectivityOnline;
    final effectiveOnline =
        connectivityOnline && !ref.read(forcedOfflineProvider);
    await controller.setOnline(effectiveOnline);
  });
  ref.onDispose(controller.dispose);
  ref.onDispose(streamSub.cancel);
  return controller;
});

class NotesState {
  const NotesState({
    required this.notes,
    required this.stats,
    required this.isOnline,
    required this.isSyncing,
  });

  final List<Note> notes;
  final SyncStats stats;
  final bool isOnline;
  final bool isSyncing;

  NotesState copyWith({
    List<Note>? notes,
    SyncStats? stats,
    bool? isOnline,
    bool? isSyncing,
  }) {
    return NotesState(
      notes: notes ?? this.notes,
      stats: stats ?? this.stats,
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }

  factory NotesState.initial() {
    return NotesState(
      notes: const <Note>[],
      stats: SyncStats.empty(),
      isOnline: true,
      isSyncing: false,
    );
  }
}

class NotesController extends StateNotifier<NotesState> {
  NotesController({
    required LocalStore localStore,
    required SyncQueueRepository queueRepository,
    required RemoteApi remoteApi,
    required bool Function() isOnline,
  })  : _localStore = localStore,
        _queueRepository = queueRepository,
        _remoteApi = remoteApi,
        _isOnline = isOnline,
        super(NotesState.initial()) {
    _engine = SyncEngine(
      queueRepository: _queueRepository,
      remoteApi: _remoteApi,
      localStore: _localStore,
      isOnline: _isOnline,
      consumeInjectedTransientFailure: _consumeInjectedTransientFailure,
    );
    _engine.start();
    _bootstrap();
  }

  final LocalStore _localStore;
  final SyncQueueRepository _queueRepository;
  final RemoteApi _remoteApi;
  final bool Function() _isOnline;
  final Uuid _uuid = const Uuid();
  late final SyncEngine _engine;
  Timer? _uiRefreshTimer;
  bool _injectNextTransientFailure = false;

  Future<void> _bootstrap() async {
    await _refreshState();
    unawaited(_engine.refreshFromRemote().then((_) => _refreshState()));
    _uiRefreshTimer = Timer.periodic(
      const Duration(milliseconds: 800),
      (_) => _refreshState(),
    );
  }

  Future<void> addNote(String text) async {
    final now = DateTime.now();
    final note = Note(
      id: _uuid.v4(),
      text: text,
      liked: false,
      updatedAt: now,
      version: 1,
    );
    await _localStore.upsertNote(note);

    final action = QueueAction(
      actionId: _uuid.v4(),
      entityId: note.id,
      type: QueueActionType.addNote,
      payload: note.toMap(),
      attemptCount: 0,
      nextAttemptAt: now,
      createdAt: now,
    );
    await _queueRepository.enqueue(action);
    await _appendEvent('ENQUEUE addNote id=${action.actionId}');
    await _refreshState();
    unawaited(syncNow());
  }

  Future<void> toggleLike(Note note) async {
    final now = DateTime.now();
    final updated = note.copyWith(
      liked: !note.liked,
      updatedAt: now,
      version: note.version + 1,
    );
    await _localStore.upsertNote(updated);
    final action = QueueAction(
      actionId: _uuid.v4(),
      entityId: note.id,
      type: QueueActionType.toggleLike,
      payload: updated.toMap(),
      attemptCount: 0,
      nextAttemptAt: now,
      createdAt: now,
    );
    await _queueRepository.enqueue(action);
    await _appendEvent('ENQUEUE toggleLike id=${action.actionId}');
    await _refreshState();
    unawaited(syncNow());
  }

  Future<void> setOnline(bool online) async {
    await _appendEvent('NETWORK online=$online');
    await _refreshState(onlineOverride: online);
    if (online) {
      unawaited(_engine.refreshFromRemote().then((_) => syncNow()));
    }
  }

  Future<void> triggerTransientFailure() async {
    _injectNextTransientFailure = true;
    await _appendEvent('DEBUG failNextSync=true');
    await _refreshState();
  }

  Future<void> syncNow() async {
    state = state.copyWith(isSyncing: true);
    await _engine.syncNow();
    await _refreshState();
    state = state.copyWith(isSyncing: false);
  }

  bool _consumeInjectedTransientFailure() {
    if (!_injectNextTransientFailure) {
      return false;
    }
    _injectNextTransientFailure = false;
    return true;
  }

  Future<void> _appendEvent(String message) async {
    final stats = _localStore.getStats();
    final event = '[${DateTime.now().toIso8601String()}] $message';
    final events = <String>[...stats.events, event];
    final trimmed = events.length > 30 ? events.sublist(events.length - 30) : events;
    await _localStore.saveStats(
      stats.copyWith(
        pendingCount: _queueRepository.pendingCount,
        events: trimmed,
      ),
    );
  }

  Future<void> _refreshState({bool? onlineOverride}) async {
    state = state.copyWith(
      notes: _localStore.getNotes(),
      stats: _localStore
          .getStats()
          .copyWith(pendingCount: _queueRepository.pendingCount),
      isOnline: onlineOverride ?? _isOnline(),
    );
  }

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    _engine.dispose();
    super.dispose();
  }
}
