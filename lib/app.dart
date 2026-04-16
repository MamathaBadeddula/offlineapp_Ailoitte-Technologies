import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/notes/ui/notes_screen.dart';

class OfflineFirstApp extends StatelessWidget {
  const OfflineFirstApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Offline-first Sync Queue',
        home: NotesScreen(),
      ),
    );
  }
}
