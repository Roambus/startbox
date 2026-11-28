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
    Border? border;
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
        break;
      case SfButtonKind.secondary:
        background = _hovered && enabled ? SfColors.surfaceHover : SfColors.surfaceHigh;
        foreground = SfColors.text;
        border = Border.all(color: _hovered && enabled ? const Color(0xFF33405A) : SfColors.border);
        break;
      case SfButtonKind.danger:
        background = _hovered && enabled ? SfColors.danger.withOpacity(0.18) : SfColors.danger.withOpacity(0.1);
        foreground = SfColors.danger;
        border = Border.all(color: SfColors.danger.withOpacity(0.35));
        break;
      case SfButtonKind.ghost:
        background = _hovered && enabled ? Colors.white.withOpacity(0.06) : Colors.transparent;
        foreground = SfColors.textDim;
        border = null;
        break;
    }

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy)
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: foreground),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: widget.dense ? 14 : 15, color: foreground),
        if (widget.busy || widget.icon != null) SizedBox(width: widget.dense ? 6 : 8),
        Text(
          widget.label,
          style: TextStyle(
            fontSize: widget.dense ? 12 : 12.5,
            fontWeight: FontWeight.w600,
            color: enabled ? foreground : foreground.withOpacity(0.45),
            letterSpacing: 0.1,
          ),
        ),
      ],
    );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: enabled ? 1 : 0.55,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: widget.expand ? double.infinity : null,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? 10 : 13),
          decoration: BoxDecoration(
            color: gradient == null ? background : null,
            gradient: gradient,
            borderRadius: BorderRadius.circular(9),
            border: border,
            boxShadow: shadow,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: enabled ? widget.onPressed : null,
                  borderRadius: BorderRadius.circular(9),
                  hoverColor: Colors.transparent,
                  splashColor: Colors.white.withOpacity(0.06),
                  child: Center(widthFactor: 1, child: content),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SfIconButton extends StatefulWidget {
  const SfIconButton({
    super.key,
    required this.icon,
    this.tooltip,
    this.onPressed,
    this.size = 30,
    this.iconSize = 16,
    this.color,
    this.danger = false,
  });

  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? color;
  final bool danger;

  @override
  State<SfIconButton> createState() => _SfIconButtonState();
}

class _SfIconButtonState extends State<SfIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final baseColor = widget.danger
        ? SfColors.danger
        : (widget.color ?? SfColors.textDim);
    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: _hovered && enabled
              ? (widget.danger ? SfColors.danger.withOpacity(0.14) : Colors.white.withOpacity(0.07))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            borderRadius: BorderRadius.circular(8),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: enabled ? baseColor : baseColor.withOpacity(0.35),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return button;
    return Tooltip(message: widget.tooltip!, child: button);
  }
}

class SfBadge extends StatelessWidget {
  const SfBadge({
    super.key,
    required this.text,
    this.color = SfColors.textDim,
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
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 8, vertical: dense ? 2 : 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 10 : 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: dense ? 10 : 10.5,
              fontWeight: FontWeight.w600,
              color: color,
              letterSpacing: 0.1,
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
    this.margin,
    this.color,
    this.border = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final bool border;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? SfColors.surface,
        borderRadius: BorderRadius.circular(SfRadius.lg),
        border: border ? Border.all(color: SfColors.borderSoft) : null,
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
    this.subtitle,
    this.actions = const [],
    this.leading,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 12, color: SfColors.textDim),
                ),
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
      ],
    );
  }
}

class SfSearchField extends StatefulWidget {
  const SfSearchField({
    super.key,
    required this.controller,
    this.hint = '搜索',
    this.onChanged,
    this.width = 240,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final double width;

  @override
  State<SfSearchField> createState() => _SfSearchFieldState();
}

class _SfSearchFieldState extends State<SfSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: 34,
      child: TextField(
        controller: widget.controller,
        onChanged: widget.onChanged,
        style: const TextStyle(fontSize: 12.5, color: SfColors.text),
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.search_rounded, size: 16, color: SfColors.textFaint),
          prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 30),
          suffixIcon: widget.controller.text.isEmpty
              ? null
              : IconButton(
                  splashRadius: 14,
                  icon: const Icon(Icons.close_rounded, size: 14, color: SfColors.textFaint),
                  onPressed: () {
                    widget.controller.clear();
                    widget.onChanged?.call('');
                  },
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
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
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: SfColors.accentSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 26, color: SfColors.accent),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SfColors.text)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: SfColors.textDim, height: 1.5),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

Future<bool> showSfConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确认',
  String cancelLabel = '取消',
  bool danger = false,
  String? extraNote,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      return Dialog(
        backgroundColor: SfColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SfRadius.lg),
          side: const BorderSide(color: SfColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: (danger ? SfColors.danger : SfColors.accent).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
                        size: 18,
                        color: danger ? SfColors.danger : SfColors.accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  message,
                  style: const TextStyle(fontSize: 12.5, color: SfColors.textDim, height: 1.6),
                ),
                if (extraNote != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: SfColors.warning.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: SfColors.warning.withOpacity(0.2)),
                    ),
                    child: Text(
                      extraNote,
                      style: const TextStyle(fontSize: 11.5, color: SfColors.warning, height: 1.5),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SfButton(
                      label: cancelLabel,
                      kind: SfButtonKind.ghost,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 8),
                    SfButton(
                      label: confirmLabel,
                      kind: danger ? SfButtonKind.danger : SfButtonKind.primary,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

class SfDialog extends StatelessWidget {
  const SfDialog({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.width = 460,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: SfColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SfRadius.lg),
        side: const BorderSide(color: SfColors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: SfColors.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: SfColors.accent),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: const TextStyle(fontSize: 11.5, color: SfColors.textDim),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Flexible(
                child: SingleChildScrollView(
                  child: child,
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration sfFieldDecoration({String? hint, String? label, Widget? suffix}) {
  return InputDecoration(
    hintText: hint,
    labelText: label,
    labelStyle: const TextStyle(fontSize: 12, color: SfColors.textDim),
    floatingLabelStyle: const TextStyle(fontSize: 12, color: SfColors.accent),
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );
}

void showAppToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 460,
      backgroundColor: error ? const Color(0xFF2A1620) : SfColors.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: error ? SfColors.danger.withOpacity(0.4) : SfColors.border),
      ),
      content: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            size: 17,
            color: error ? SfColors.danger : SfColors.success,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: SfColors.text),
            ),
          ),
        ],
      ),
      duration: Duration(seconds: error ? 5 : 3),
    ),
  );
}
