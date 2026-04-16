import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/note.dart';
import '../providers/notes_providers.dart';
import 'sync_debug_panel.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesControllerProvider);
    final notifier = ref.read(notesControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline-first Notes'),
        actions: [
          IconButton(
            onPressed: notifier.syncNow,
            icon: const Icon(Icons.sync),
            tooltip: 'Sync now',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'Works offline; syncs later',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  final text = _controller.text.trim();
                  if (text.isEmpty) {
                    return;
                  }
                  _controller.clear();
                  await notifier.addNote(text);
                },
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () async {
                  final forcedOffline = ref.read(forcedOfflineProvider);
                  final nextForcedOffline = !forcedOffline;
                  ref.read(forcedOfflineProvider.notifier).state =
                      nextForcedOffline;
                  final connectivityOnline = ref.read(networkStateProvider);
                  final effectiveOnline =
                      connectivityOnline && !nextForcedOffline;
                  await notifier.setOnline(effectiveOnline);
                },
                child: Text(
                  ref.watch(forcedOfflineProvider) ? 'Go Online' : 'Go Offline',
                ),
              ),
              FilledButton.tonal(
                onPressed: notifier.triggerTransientFailure,
                child: const Text('Fail Next Sync'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (state.notes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('No notes yet')),
            )
          else
            ...state.notes.map(
              (note) => _NoteTile(
                note: note,
                onLike: () => notifier.toggleLike(note),
              ),
            ),
          const SizedBox(height: 12),
          SyncDebugPanel(
            stats: state.stats,
            isOnline: state.isOnline,
            isSyncing: state.isSyncing,
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.note,
    required this.onLike,
  });

  final Note note;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(note.text),
        subtitle: Text('Updated: ${note.updatedAt.toIso8601String()}'),
        trailing: IconButton(
          onPressed: onLike,
          icon: Icon(
            note.liked ? Icons.favorite : Icons.favorite_border,
            color: note.liked ? Colors.red : null,
          ),
        ),
      ),
    );
  }
}
