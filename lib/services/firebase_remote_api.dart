import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/note.dart';
import '../models/queue_action.dart';
import 'remote_api.dart';

class FirebaseRemoteApi implements RemoteApi {
  FirebaseRemoteApi({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  CollectionReference<Map<String, dynamic>> get _notes =>
      _firestore.collection('notes');
  CollectionReference<Map<String, dynamic>> get _processed =>
      _firestore.collection('processed_actions');

  @override
  Future<List<Note>> fetchNotes() async {
    final snapshot = await _notes.get();
    final notes = snapshot.docs
        .map((doc) => Note.fromMap(doc.data()))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return notes;
  }

  @override
  Future<void> applyAction(QueueAction action) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final processedRef = _processed.doc(action.actionId);
        final processedSnap = await transaction.get(processedRef);
        if (processedSnap.exists) {
          return;
        }

        final noteRef = _notes.doc(action.entityId);
        final noteSnap = await transaction.get(noteRef);
        final incoming = Note.fromMap(action.payload);
        final existing = noteSnap.exists ? Note.fromMap(noteSnap.data()!) : null;

        if (existing == null || incoming.updatedAt.isAfter(existing.updatedAt)) {
          transaction.set(noteRef, incoming.toMap());
        }

        transaction.set(processedRef, {
          'actionId': action.actionId,
          'entityId': action.entityId,
          'type': action.type.name,
          'processedAt': DateTime.now().toIso8601String(),
        });
      });
    } on FirebaseException catch (error) {
      if (_isTransient(error)) {
        throw TransientSyncException(error.message ?? 'Transient Firebase error');
      }
      rethrow;
    }
  }

  bool _isTransient(FirebaseException error) {
    const transientCodes = <String>{
      'unavailable',
      'deadline-exceeded',
      'resource-exhausted',
      'aborted',
      'cancelled',
      'internal',
      'unknown',
    };
    return transientCodes.contains(error.code);
  }
}
