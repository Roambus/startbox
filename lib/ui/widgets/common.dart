import 'dart:io';

import 'package:flutter/material.dart';

import '../theme.dart';

enum SfButtonKind { primary, secondary, danger, ghost }

class SfButton extends StatefulWidget {
  const SfButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.kind = SfButtonKind.secondary,
    this.dense = false,
    this.busy = false,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final SfButtonKind kind;
  final bool dense;
  final bool busy;
  final bool expand;

  @override
  State<SfButton> createState() => _SfButtonState();
}

class _SfButtonState extends State<SfButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final height = widget.dense ? 30.0 : 34.0;

    var background = SfColors.surfaceHigh;
    var foreground = SfColors.text;
    Border? border = Border.all(color: SfColors.border);
    Gradient? gradient;
    var shadow = const <BoxShadow>[];

    switch (widget.kind) {
      case SfButtonKind.primary:
        gradient = const LinearGradient(
          colors: [SfColors.accent, SfColors.accent2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
        background = SfColors.accent;
        foreground = Colors.white;
        border = null;
        if (_hovered && enabled) {
          shadow = [
            BoxShadow(
              color: SfColors.accent.withOpacity(0.35),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ];
        }
      case SfButtonKind.secondary:
        background = _hovered && enabled ? SfColors.surfaceHover : SfColors.surfaceHigh;
        foreground = SfColors.text;
      case SfButtonKind.danger:
        background = _hovered && enabled ? const Color(0xFF3A1D22) : const Color(0xFF2A161A);
        foreground = SfColors.danger;
        border = Border.all(color: SfColors.danger.withOpacity(0.35));
      case SfButtonKind.ghost:
        background = _hovered && enabled ? Colors.white.withOpacity(0.05) : Colors.transparent;
        foreground = SfColors.textDim;
        border = null;
    }

    if (!enabled) {
      foreground = foreground.withOpacity(0.45);
    }

    final foregroundColor = foreground;

    Widget content;
    if (widget.busy) {
      content = SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 1.8,
          valueColor: AlwaysStoppedAnimation<Color>(foregroundColor),
        ),
      );
    } else {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: widget.dense ? 14 : 15, color: foregroundColor),
            const SizedBox(width: 6),
          ],
          Text(
            widget.label,
            style: TextStyle(
              fontSize: widget.dense ? 11.5 : 12.5,
              fontWeight: FontWeight.w600,
              color: foregroundColor,
            ),
          ),
        ],
      );
    }

    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: height,
      padding: EdgeInsets.symmetric(horizontal: widget.dense ? 12 : 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: gradient == null ? background : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(SfRadius.md),
        border: border,
        boxShadow: shadow,
      ),
      child: content,
    );

    final interactive = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onPressed : null,
        child: body,
      ),
    );

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: interactive);
    }
    return interactive;
  }
}

class SfIconButton extends StatefulWidget {
  const SfIconButton({
    super.key,
    required this.icon,
    this.tooltip,
    this.onPressed,
  });

  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  State<SfIconButton> createState() => _SfIconButtonState();
}

class _SfIconButtonState extends State<SfIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    Widget button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _hovered && enabled ? SfColors.surfaceHover : SfColors.surfaceHigh,
            borderRadius: BorderRadius.circular(SfRadius.md),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: Icon(
            widget.icon,
            size: 16,
            color: enabled ? SfColors.textDim : SfColors.textFaint,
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

class SfBadge extends StatelessWidget {
  const SfBadge({
    super.key,
    required this.text,
    this.color = SfColors.accent,
    this.icon,
    this.dense = false,
  });

  final String text;
  final Color color;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 5 : 7, vertical: dense ? 1.5 : 2.5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 9 : 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: dense ? 9 : 9.5,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.iconPath,
    this.size = 36,
    this.radius,
  });

  final String name;
  final String? iconPath;
  final double size;
  final double? radius;

  static const _palettes = <List<Color>>[
    [Color(0xFF5B8DEF), Color(0xFF7C5CFF)],
    [Color(0xFF2FBF9F), Color(0xFF1E9E86)],
    [Color(0xFFF4A340), Color(0xFFE07A3F)],
    [Color(0xFFE06C9F), Color(0xFFB14C8D)],
    [Color(0xFF5AC8FA), Color(0xFF3E8ED0)],
    [Color(0xFF9B8CFF), Color(0xFF6C5CE7)],
    [Color(0xFF4ED6A5), Color(0xFF2A9D8F)],
    [Color(0xFFF27878), Color(0xFFD64545)],
  ];

  @override
  Widget build(BuildContext context) {
    final corner = radius ?? size * 0.28;
    final path = iconPath;
    Widget? image;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        image = ClipRRect(
          borderRadius: BorderRadius.circular(corner),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        );
      }
    }

    final colorIndex = name.isEmpty ? 0 : name.codeUnits.fold<int>(0, (a, b) => a + b) % _palettes.length;
    final palette = _palettes[colorIndex];
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return SizedBox(
      width: size,
      height: size,
      child: image ??
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: palette,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(corner),
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
    );
  }
}

class SfCard extends StatelessWidget {
  const SfCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: SfColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SfColors.borderSoft),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: SfColors.text,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: SfColors.textFaint),
              ),
            ],
          ),
        ),
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions[i],
        ],
      ],
    );
  }
}

class SfSearchField extends StatelessWidget {
  const SfSearchField({
    super.key,
    required this.controller,
    this.width = 240,
    this.hint = '搜索…',
    this.onChanged,
  });

  final TextEditingController controller;
  final double width;
  final String hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 32,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 12, color: SfColors.text),
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: const Color(0xFF0D1219),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          prefixIcon: const Icon(Icons.search_rounded, size: 15, color: SfColors.textFaint),
          prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(SfRadius.sm),
            borderSide: const BorderSide(color: SfColors.borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(SfRadius.sm),
            borderSide: const BorderSide(color: SfColors.accent),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: SfColors.accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 26, color: SfColors.accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SfColors.text),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: SfColors.textFaint, height: 1.5),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

InputDecoration sfFieldDecoration({
  String? hint,
  String? label,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    hintText: hint,
    labelText: label,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    hintStyle: const TextStyle(fontSize: 12, color: SfColors.textFaint),
    labelStyle: const TextStyle(fontSize: 12, color: SfColors.textDim),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
  );
}

class SfDialog extends StatelessWidget {
  const SfDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actions = const [],
    required this.child,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 470,
        constraints: const BoxConstraints(maxHeight: 620),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        decoration: BoxDecoration(
          color: SfColors.surfaceHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SfColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.5),
              blurRadius: 40,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: SfColors.accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(icon, size: 17, color: SfColors.accent),
                    ),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: SfColors.text,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: const TextStyle(fontSize: 11, color: SfColors.textFaint),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              child,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions[i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool> showSfConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  bool danger = false,
  String? extraNote,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.6),
    builder: (dialogContext) {
      return SfDialog(
        title: title,
        icon: danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
        actions: [
          SfButton(
            label: '取消',
            kind: SfButtonKind.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          SfButton(
            label: confirmLabel,
            kind: danger ? SfButtonKind.danger : SfButtonKind.primary,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: SfColors.textDim, height: 1.65),
            ),
            if (extraNote != null && extraNote.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: SfColors.warning.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: SfColors.warning.withOpacity(0.22)),
                ),
                child: Text(
                  extraNote,
                  style: const TextStyle(fontSize: 11, color: SfColors.warning, height: 1.55),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
  return result ?? false;
}

void showAppToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final color = error ? SfColors.danger : SfColors.success;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: SfColors.text),
            ),
          ),
        ],
      ),
      duration: const Duration(seconds: 3),
      behavior: SnackBarBehavior.floating,
      width: 440,
      backgroundColor: const Color(0xFF1B2432),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: color.withOpacity(0.4)),
      ),
    ),
  );
}
