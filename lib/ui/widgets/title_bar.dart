import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../state/app_state.dart';
import '../theme.dart';

class AppTitleBar extends StatefulWidget {
  const AppTitleBar({
    super.key,
    required this.state,
    required this.section,
  });

  final AppState state;
  final String section;

  @override
  State<AppTitleBar> createState() => _AppTitleBarState();
}

class _AppTitleBarState extends State<AppTitleBar> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      windowManager.addListener(this);
      windowManager.isMaximized().then((value) {
        if (mounted) setState(() => _maximized = value);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _maximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _maximized = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      color: SfColors.bg,
      child: Row(
        children: [
          DragToMoveArea(
            child: Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: SfColors.accent,
                      borderRadius: BorderRadius.circular(SfRadius.sm),
                    ),
                    child: Icon(Icons.rocket_launch_rounded, size: 11, color: SfColors.onAccent),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'StartForge',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: SfColors.text,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: SfColors.border,
                  ),
                  Text(
                    widget.section,
                    style: TextStyle(fontSize: 12, color: SfColors.textDim),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          AnimatedBuilder(
            animation: widget.state,
            builder: (context, _) {
              final admin = widget.state.isAdmin;
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  children: [
                    Icon(
                      admin ? Icons.shield_rounded : Icons.person_outline_rounded,
                      size: 12,
                      color: admin ? SfColors.success : SfColors.textFaint,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      admin ? '管理员' : '标准用户',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: admin ? SfColors.success : SfColors.textFaint,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          _WindowButton(
            icon: Icons.remove_rounded,
            tooltip: '最小化',
            onTap: () {
              if (Platform.isWindows) windowManager.minimize();
            },
          ),
          _WindowButton(
            icon: _maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
            tooltip: _maximized ? '还原' : '最大化',
            iconSize: 10,
            onTap: () async {
              if (!Platform.isWindows) return;
              if (_maximized) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            },
          ),
          _WindowButton(
            icon: Icons.close_rounded,
            tooltip: '关闭',
            danger: true,
            iconSize: 12,
            onTap: () {
              if (Platform.isWindows) windowManager.close();
            },
          ),
        ],
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.danger = false,
    this.iconSize = 15,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool danger;
  final double iconSize;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    Widget button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          width: 46,
          height: 36,
          decoration: BoxDecoration(
            color: _hovered
                ? (widget.danger
                    ? const Color(0xFFC42B1C)
                    : (SfColors.isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05)))
                : Colors.transparent,
          ),
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: _hovered && widget.danger ? Colors.white : SfColors.textDim,
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}
