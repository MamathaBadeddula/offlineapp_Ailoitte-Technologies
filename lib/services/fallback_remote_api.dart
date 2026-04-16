import '../models/note.dart';
import '../models/queue_action.dart';
import 'remote_api.dart';

class FallbackRemoteApi implements RemoteApi {
  @override
  Future<List<Note>> fetchNotes() async {
    return const <Note>[];
  }

  @override
  Future<void> applyAction(QueueAction action) async {
    throw TransientSyncException('Firebase is not configured on this build');
  }
}
