import 'package:flutter/material.dart';

import '../launcher/launcher_controller.dart';
import '../services/apps_service.dart';
import '../services/start_menu_service.dart';
import '../services/startup_service.dart';
import '../services/system_service.dart';
import '../settings/app_settings.dart';
import '../state/app_state.dart';
import 'dialogs/settings_dialog.dart';
import 'pages/apps_page.dart';
import 'pages/start_menu_page.dart';
import 'pages/startup_page.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/title_bar.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.state,
    required this.launcher,
    required this.settings,
  });

  final AppState state;
  final LauncherController launcher;
  final SettingsController settings;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  late final StartMenuService _startMenuService = StartMenuService(widget.state);
  late final AppsService _appsService = AppsService();
  late final StartupService _startupService = StartupService(widget.state);
  final Map<int, Widget> _pageCache = <int, Widget>{};

  static const _sections = [
    ('开始菜单', Icons.grid_view_rounded),
    ('应用库', Icons.apps_rounded),
    ('启动项', Icons.rocket_launch_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _pageCache[0] = _createPage(0);
  }

  Widget _createPage(int index) {
    if (index == 0) {
      return StartMenuPage(state: widget.state, service: _startMenuService);
    }
    if (index == 1) {
      return AppsPage(
        state: widget.state,
        appsService: _appsService,
        startMenuService: _startMenuService,
      );
    }
    return StartupPage(state: widget.state, service: _startupService);
  }

  void _select(int index) {
    setState(() {
      _index = index;
      _pageCache.putIfAbsent(index, () => _createPage(index));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SfColors.bg,
      body: Column(
        children: [
          AppTitleBar(state: widget.state, section: _sections[_index].$1),
          Expanded(
            child: Row(
              children: [
                _buildSidebar(),
                Expanded(
                  child: ClipRect(
                    child: IndexedStack(
                      index: _index,
                      children: List.generate(
                        3,
                        (index) => _pageCache[index] ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 236,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: SfColors.borderSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          for (var i = 0; i < _sections.length; i++)
            _NavItem(
              icon: _sections[i].$2,
              label: _sections[i].$1,
              active: _index == i,
              onTap: () => _select(i),
            ),
          const SizedBox(height: 6),
          _LauncherItem(onTap: widget.launcher.show),
          _NavItem(
            icon: Icons.settings_outlined,
            label: '设置',
            active: false,
            onTap: _openSettings,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
            child: Text(
              '按 Win 键或点击开始按钮，随时呼出启动台。',
              style: TextStyle(fontSize: 10.5, color: SfColors.textFaint, height: 1.5),
            ),
          ),
          const Spacer(),
          _buildSystemCard(),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 20, 16),
            child: Text(
              'StartForge 1.0  ·  Windows',
              style: TextStyle(fontSize: 10, color: SfColors.textFaint),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemCard() {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final info = widget.state.info;
        final admin = widget.state.isAdmin;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SfColors.surface,
            borderRadius: BorderRadius.circular(SfRadius.lg),
            border: Border.all(color: SfColors.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: SfColors.text.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(SfRadius.sm),
                    ),
                    child: Icon(
                      admin ? Icons.shield_rounded : Icons.person_outline_rounded,
                      size: 16,
                      color: admin ? SfColors.success : SfColors.textDim,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          admin ? '管理员模式' : '标准用户',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: SfColors.text,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          info == null
                              ? '正在读取系统信息…'
                              : '${info.userName}@${info.computerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: SfColors.textFaint),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!admin)
                SfButton(
                  label: '以管理员身份重启',
                  icon: Icons.admin_panel_settings_outlined,
                  kind: SfButtonKind.secondary,
                  dense: true,
                  expand: true,
                  onPressed: _restartAsAdmin,
                )
              else
                Text(
                  '已解锁服务、注册表与全局菜单的完整管理能力。',
                  style: TextStyle(fontSize: 10, color: SfColors.textDim, height: 1.5),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openSettings() async {
    await showSettingsDialog(
      context,
      settings: widget.settings,
      launcher: widget.launcher,
      startMenu: _startMenuService,
    );
  }

  Future<void> _restartAsAdmin() async {
    final elevated = await SystemService.restartAsAdmin();
    if (!mounted || elevated) return;
    showAppToast(context, '已取消管理员授权，部分功能仍受限', error: true);
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hoverFill = SfColors.isDark
        ? Colors.white.withOpacity(0.04)
        : Colors.black.withOpacity(0.03);
    final activeFill = SfColors.isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.black.withOpacity(0.05);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: widget.active ? activeFill : (_hovered ? hoverFill : Colors.transparent),
            borderRadius: BorderRadius.circular(SfRadius.sm),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 3,
                height: 16,
                decoration: BoxDecoration(
                  color: widget.active ? SfColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 11),
              Icon(
                widget.icon,
                size: 18,
                color: widget.active ? SfColors.accent : SfColors.textDim,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400,
                    color: widget.active ? SfColors.text : SfColors.textDim,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LauncherItem extends StatefulWidget {
  const _LauncherItem({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_LauncherItem> createState() => _LauncherItemState();
}

class _LauncherItemState extends State<_LauncherItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? (SfColors.isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(SfRadius.sm),
          ),
          child: Row(
            children: [
              const SizedBox(width: 3),
              const SizedBox(width: 11),
              Icon(Icons.start_rounded, size: 18, color: SfColors.textDim),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '打开启动台',
                  style: TextStyle(fontSize: 13.5, color: SfColors.textDim),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: SfColors.text.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(SfRadius.sm),
                  border: Border.all(color: SfColors.borderSoft),
                ),
                child: Text(
                  'Win',
                  style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
