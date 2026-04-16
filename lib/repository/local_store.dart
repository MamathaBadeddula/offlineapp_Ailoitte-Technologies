import '../models/note.dart';
import '../models/sync_stats.dart';
import 'package:hive/hive.dart';

class LocalStore {
  LocalStore({
    required Box<Map> notesBox,
    required Box<Map> statsBox,
  })  : _notesBox = notesBox,
        _statsBox = statsBox;

  final Box<Map> _notesBox;
  final Box<Map> _statsBox;

  List<Note> getNotes() {
    return _notesBox.values
        .map((raw) => Note.fromMap(raw))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> upsertNote(Note note) async {
    await _notesBox.put(note.id, note.toMap());
  }

  Future<void> applyRemoteNotesLww(List<Note> remoteNotes) async {
    final localById = {
      for (final note in getNotes()) note.id: note,
    };

    for (final remote in remoteNotes) {
      final local = localById[remote.id];
      if (local == null || remote.updatedAt.isAfter(local.updatedAt)) {
        await upsertNote(remote);
      }
    }
  }

  SyncStats getStats() {
    final raw = _statsBox.get('stats');
    if (raw == null) {
      return SyncStats.empty();
    }
    return SyncStats.fromMap(raw);
  }

  Future<void> saveStats(SyncStats stats) async {
    await _statsBox.put('stats', stats.toMap());
  }
}
