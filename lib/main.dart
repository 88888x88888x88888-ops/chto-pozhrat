import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/app_shell.dart';
import 'services/store_repository.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: ChtoPozhratApp()));
}

class ChtoPozhratApp extends ConsumerWidget {
  const ChtoPozhratApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seedColor = ref.watch(
      familyStoreProvider.select((s) => s.themeSeedColor),
    );
    return MaterialApp(
      title: 'Что пожрать?',
      debugShowCheckedModeBanner: false,
      theme: buildCosmicFrostedTheme(seedColorArgb: seedColor),
      home: const AppShell(),
    );
  }
}
