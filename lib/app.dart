import 'package:flutter/material.dart';

import 'state/app_state.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

class StartForgeApp extends StatelessWidget {
  const StartForgeApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StartForge',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.dark,
      locale: const Locale('zh', 'CN'),
      home: AppShell(state: state),
    );
  }
}
