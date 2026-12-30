import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/prefs/pre_db_prefs.dart';
import 'data/providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preDbPrefs = await PreDbPrefsService.create();

  runApp(
    ProviderScope(
      overrides: [
        preDbPrefsServiceProvider.overrideWithValue(preDbPrefs),
      ],
      child: const JTrainApp(),
    ),
  );
}
