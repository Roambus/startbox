import 'package:flutter/material.dart';

import 'launcher/launcher_controller.dart';
import 'launcher/launcher_page.dart';
import 'state/app_state.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

class StartForgeApp extends StatelessWidget {
  const StartForgeApp({
    super.key,
    required this.state,
    required this.launcher,
  });

  final AppState state;
  final LauncherController launcher;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: launcher,
      builder: (context, _) {
        return MaterialApp(
          title: 'StartForge',
          debugShowCheckedModeBanner: false,
          theme: buildSfTheme(),
          home: launcher.visible
              ? LauncherPage(state: state, launcher: launcher)
              : AppShell(state: state, launcher: launcher),
        );
      },
    );
  }
}
