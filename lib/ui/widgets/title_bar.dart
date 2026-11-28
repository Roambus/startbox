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
      height: 44,
      decoration: const BoxDecoration(
        color: Color(0xFF090D13),
        border: Border(bottom: BorderSide(color: SfColors.borderSoft)),
      ),
      child: Row(
        children: [
          DragToMoveArea(
            child: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Row(
                children: [
                  Container(
                    width: 23,
                    height: 23,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [SfColors.accent, SfColors.accent2]),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.rocket_launch_rounded, size: 13, color: Colors.white),
                  ),
                  const SizedBox(width: 9),
                  const Text(
                    'StartForge',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: SfColors.text,
                      letterSpacing: 0.2,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 13,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: SfColors.border,
                  ),
                  Text(
                    widget.section,
                    style: const TextStyle(fontSize: 11.5, color: SfColors.textDim),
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
              return Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (admin ? SfColors.success : SfColors.accent).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: (admin ? SfColors.success : SfColors.accent).withOpacity(0.28),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      admin ? Icons.shield_rounded : Icons.person_outline_rounded,
                      size: 11,
                      color: admin ? SfColors.success : SfColors.accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      admin ? '管理员模式' : '标准用户',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: admin ? SfColors.success : SfColors.accent,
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
            iconSize: 13,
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
            onTap: () {
              if (Platform.isWindows) windowManager.close();
            },
          ),
          const SizedBox(width: 4),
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
          duration: const Duration(milliseconds: 120),
          width: 40,
          height: 32,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: _hovered
                ? (widget.danger ? const Color(0xFFB9373F) : Colors.white.withOpacity(0.07))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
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
