import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../state/app_state.dart';
import '../theme.dart';

class AppTitleBar extends StatefulWidget {
  const AppTitleBar({super.key, required this.state, this.section = ''});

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
      });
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
        color: SfColors.bgDeep,
        border: Border(bottom: BorderSide(color: SfColors.borderSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [SfColors.accent, SfColors.accent2],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.rocket_launch_rounded, size: 13, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'StartForge',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        color: SfColors.text,
                      ),
                    ),
                    if (widget.section.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      const Text('·', style: TextStyle(color: SfColors.textFaint, fontSize: 12)),
                      const SizedBox(width: 10),
                      Text(
                        widget.section,
                        style: const TextStyle(fontSize: 12, color: SfColors.textDim),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: widget.state,
            builder: (context, _) {
              final loading = widget.state.loading;
              final admin = widget.state.isAdmin;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: loading
                        ? Colors.white.withOpacity(0.04)
                        : (admin ? SfColors.success.withOpacity(0.1) : SfColors.warning.withOpacity(0.1)),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: loading
                          ? SfColors.border
                          : (admin
                              ? SfColors.success.withOpacity(0.25)
                              : SfColors.warning.withOpacity(0.25)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        loading
                            ? Icons.hourglass_empty_rounded
                            : (admin ? Icons.shield_rounded : Icons.person_outline_rounded),
                        size: 11,
                        color: loading
                            ? SfColors.textFaint
                            : (admin ? SfColors.success : SfColors.warning),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        loading
                            ? '检测中'
                            : (admin ? '管理员模式' : '标准用户'),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: loading
                              ? SfColors.textFaint
                              : (admin ? SfColors.success : SfColors.warning),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          _WindowButton(
            icon: Icons.remove_rounded,
            tooltip: '最小化',
            onTap: () => windowManager.minimize(),
          ),
          _WindowButton(
            icon: _maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
            iconSize: _maximized ? 12 : 14,
            tooltip: _maximized ? '还原' : '最大化',
            onTap: () async {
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
            close: true,
            onTap: () => windowManager.close(),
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
    this.close = false,
    this.iconSize = 14,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool close;
  final double iconSize;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 40,
          height: 30,
          decoration: BoxDecoration(
            color: _hovered
                ? (widget.close ? SfColors.danger : Colors.white.withOpacity(0.07))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: _hovered && widget.close ? Colors.white : SfColors.textDim,
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return button;
    return Tooltip(message: widget.tooltip!, child: button);
  }
}
