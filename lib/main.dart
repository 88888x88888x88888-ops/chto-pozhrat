import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/app_shell.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: ChtoPozhratApp()));
}

class ChtoPozhratApp extends StatelessWidget {
  const ChtoPozhratApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Что пожрать?',
      debugShowCheckedModeBanner: false,
      theme: buildCosmicFrostedTheme(),
      home: const AppShell(),
    );
  }
}
