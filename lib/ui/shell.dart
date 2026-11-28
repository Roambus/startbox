import 'package:flutter/material.dart';

import '../launcher/launcher_controller.dart';
import '../services/apps_service.dart';
import '../services/start_menu_service.dart';
import '../services/startup_service.dart';
import '../services/system_service.dart';
import '../state/app_state.dart';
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
  });

  final AppState state;
  final LauncherController launcher;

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
    ('开始菜单', Icons.widgets_rounded, '整理快捷方式与文件夹'),
    ('应用库', Icons.apps_rounded, '扫描并添加所有应用'),
    ('启动项', Icons.rocket_launch_rounded, '管理开机自启动'),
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
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B0F16), SfColors.bgDeep],
          ),
        ),
        child: Column(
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
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 218,
      decoration: const BoxDecoration(
        color: Color(0xFF090D13),
        border: Border(right: BorderSide(color: SfColors.borderSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 20, 18, 10),
            child: Text(
              '工作区',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: SfColors.textFaint,
              ),
            ),
          ),
          for (var i = 0; i < _sections.length; i++)
            _NavItem(
              icon: _sections[i].$2,
              label: _sections[i].$1,
              subtitle: _sections[i].$3,
              active: _index == i,
              onTap: () => _select(i),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: SfButton(
              label: '打开启动台',
              icon: Icons.grid_view_rounded,
              kind: SfButtonKind.secondary,
              dense: true,
              expand: true,
              onPressed: widget.launcher.show,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 7, 18, 0),
            child: Text(
              '拦截 Win 键与开始按钮，随时呼出',
              style: TextStyle(fontSize: 9, color: SfColors.textFaint, height: 1.4),
            ),
          ),
          const Spacer(),
          _buildSystemCard(),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Text(
              'StartForge 1.0  ·  Windows',
              style: TextStyle(fontSize: 9.5, color: SfColors.textFaint),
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
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                (admin ? SfColors.success : SfColors.accent).withOpacity(0.12),
                Colors.transparent,
              ],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (admin ? SfColors.success : SfColors.accent).withOpacity(0.22),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: (admin ? SfColors.success : SfColors.accent).withOpacity(0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      admin ? Icons.shield_rounded : Icons.person_outline_rounded,
                      size: 16,
                      color: admin ? SfColors.success : SfColors.accent,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          admin ? '管理员模式' : '标准用户',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: SfColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          info == null
                              ? '正在读取系统信息…'
                              : '${info.userName}@${info.computerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 9.5, color: SfColors.textFaint),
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
                  icon: Icons.admin_panel_settings_rounded,
                  kind: SfButtonKind.primary,
                  dense: true,
                  expand: true,
                  onPressed: _restartAsAdmin,
                )
              else
                const Text(
                  '已解锁服务、注册表与全局菜单的完整管理能力。',
                  style: TextStyle(fontSize: 9.5, color: SfColors.textDim, height: 1.5),
                ),
            ],
          ),
        );
      },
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
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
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
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: widget.active
                ? SfColors.accent.withOpacity(0.12)
                : (_hovered ? Colors.white.withOpacity(0.035) : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.active ? SfColors.accent.withOpacity(0.25) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: widget.active
                      ? SfColors.accent.withOpacity(0.16)
                      : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  widget.icon,
                  size: 15,
                  color: widget.active ? SfColors.accent : SfColors.textDim,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: widget.active ? FontWeight.w700 : FontWeight.w500,
                        color: widget.active ? SfColors.text : SfColors.textDim,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9.5, color: SfColors.textFaint),
                    ),
                  ],
                ),
              ),
              if (widget.active)
                Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: SfColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
