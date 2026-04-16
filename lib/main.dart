import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'core/box_names.dart';
import 'core/runtime_flags.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 3));
    RuntimeFlags.firebaseReady = true;
  } catch (_) {
    RuntimeFlags.firebaseReady = false;
  }
  await Hive.initFlutter();
  await Hive.openBox<Map>(BoxNames.notes);
  await Hive.openBox<Map>(BoxNames.queue);
  await Hive.openBox<Map>(BoxNames.syncStats);
  runApp(const OfflineFirstApp());
}
