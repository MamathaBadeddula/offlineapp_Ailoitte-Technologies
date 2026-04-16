import '../models/note.dart';
import '../models/queue_action.dart';

class TransientSyncException implements Exception {
  TransientSyncException(this.message);
  final String message;
}

abstract class RemoteApi {
  Future<List<Note>> fetchNotes();
  Future<void> applyAction(QueueAction action);
}
