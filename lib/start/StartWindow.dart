import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:window_manager/window_manager.dart';

import '../core/AboutInfo.dart';
import '../core/AppPopup.dart';
import '../core/AppSettings.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../core/Fonts.dart';
import '../core/RecentProjects.dart';
import '../core/RepoWatcher.dart';
import '../core/SessionState.dart';
import '../core/WindowDefaults.dart';
import '../menu/MenuButton.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../dialogs/SettingsDialog.dart';
import '../widgets/HoverButton.dart';

TextStyle _startStyle(double size, Color color, {double? height}) => TextStyle(
  fontFamily: kUiFontFamily,
  fontSize: size,
  height: height,
  fontWeight: FontWeight.w400,
  color: color,
  decoration: TextDecoration.none,
);

class StartWindow extends StatefulWidget {
  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onPull;

  const StartWindow({
    super.key,
    required this.onNew,
    required this.onOpen,
    required this.onPull,
  });

  @override
  State<StartWindow> createState() => _StartWindowState();
}

class _StartWindowState extends State<StartWindow> {
  static const double _recentPanelWidth = 240;

  int _generation = RepoWatcher.instance.generation;
  late bool _visible = RepoWatcher.instance.welcomeVisible;

  AppPalette get _p => ThemeService.instance.palette.value;

  String _t(String key, [Map<String, Object?>? params]) =>
      LocalizationService.instance.t(key, params);
  bool _recentExpanded = true;
  List<RecentProject> _recent = <RecentProject>[];

  @override
  void initState() {
    super.initState();
    _recent = RecentProjects.instance.load();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    ThemeService.instance.palette.addListener(_onAppearanceChanged);
    AppSettings.instance.language.addListener(_onAppearanceChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_visible && RepoWatcher.instance.generation == 0) {
        _configureWindow(true);
      }
    });
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    ThemeService.instance.palette.removeListener(_onAppearanceChanged);
    AppSettings.instance.language.removeListener(_onAppearanceChanged);
    super.dispose();
  }

  void _configureWindow(bool fixed) {
    final Window? window = WindowManager.instance.getCurrent();
    if (window == null) return;
    if (fixed) {
      window.unmaximize();
      window.isFullScreen = false;
      window.minimumSize = WindowDefaults.welcomeSize.toNative();
      window.isResizable = false;
      window.isMinimizable = false;
      window.isMaximizable = false;
      window.setSize(WindowDefaults.welcomeSize.toNative(), false);
      window.center();
      return;
    }

    window.minimumSize = WindowDefaults.minimumWorkspaceSize.toNative();
    window.isResizable = true;
    window.isMinimizable = true;
    window.isMaximizable = true;
    final ui.FlutterView view =
        WidgetsBinding.instance.platformDispatcher.views.first;
    window.setSize(
      WindowDefaults.workspaceSize(WindowDefaults.screenSize(view)).toNative(),
      false,
    );
    window.center();
  }

  void _onAppearanceChanged() {
    if (mounted) setState(() {});
  }

  void _onRepositoryChanged() {
    final int generation = RepoWatcher.instance.generation;
    if (generation == _generation) return;
    _generation = generation;
    if (!mounted) return;

    final Directory? root = RepoWatcher.instance.rootDirectory;
    if (root == null) {
      SessionState.instance.rememberWelcome();
      RepoWatcher.instance.welcomeVisible = true;
      setState(() {
        _recent = RecentProjects.instance.load();
        _visible = true;
      });
      _configureWindow(true);
      return;
    }

    SessionState.instance.rememberProject(root.path);
    RecentProjects.instance.add(root).then((_) {
      if (!mounted) return;
      setState(() => _recent = RecentProjects.instance.load());
    });
    if (_visible) {
      RepoWatcher.instance.welcomeVisible = false;
      _configureWindow(false);
      setState(() => _visible = false);
    }
  }

  Future<void> _openRecent(RecentProject project) async {
    final Directory directory = Directory(project.path);
    if (!directory.existsSync()) {
      if (!mounted) return;
      final bool remove = await AppPopup.confirm(
        context,
        title: LocalizationService.instance.t('Project not found'),
        message: _t(
          'The project folder could not be located:\n{path}\n\nIt may have been moved, renamed or deleted.\n\nRemove {name} from the recent list?',
          <String, Object?>{
            'path': project.path,
            'name': project.displayName,
          },
        ),
        cancelLabel: LocalizationService.instance.t('Keep'),
        confirmLabel: LocalizationService.instance.t('Remove'),
        warning: true,
      );
      if (!remove || !mounted) return;
      RecentProjects.instance.remove(project.path);
      setState(() => _recent = RecentProjects.instance.load());
      return;
    }
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Open project'),
      message: _t('Open {name}?\n{path}', <String, Object?>{
        'name': project.displayName,
        'path': project.displayPath,
      }),
      confirmLabel: LocalizationService.instance.t('Open'),
    );
    if (!confirmed || !mounted) return;
    RepoWatcher.instance.openDirectory(directory);
  }

  Future<void> _removeRecent(RecentProject project) async {
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Remove from recent'),
      message: _t(
        'Remove {name} from the recent list?\n{path}\n\nThe project folder is not deleted.',
        <String, Object?>{'name': project.displayName, 'path': project.displayPath},
      ),
      confirmLabel: LocalizationService.instance.t('Remove'),
    );
    if (!confirmed || !mounted) return;
    RecentProjects.instance.remove(project.path);
    setState(() => _recent = RecentProjects.instance.load());
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();

    return Positioned.fill(
      child: Container(
        color: _p.background,
        child: Column(
          children: [
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: DragToMoveArea(
                      child: Row(
                        children: [
                          const SizedBox(width: 10),
                          Image.asset(
                            'res/img/logo.png',
                            width: 20,
                            height: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(_t('Welcome!'), style: _startStyle(13, _p.text)),
                        ],
                      ),
                    ),
                  ),
                  HoverIconButton(
                    onPress: () => WindowManager.instance.getCurrent()?.close(),
                    width: 45,
                    height: 30,
                    svgWidth: 15,
                    svgHeight: 15,
                    radius: 3,
                    hoverBackground: Colors.red,
                    hoverSvgColor: Colors.white,
                    svgPath: 'res/icons/close.svg',
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        width: _recentExpanded ? _recentPanelWidth : 0,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: _p.surfaceAlt,
                          border: Border(
                            right: BorderSide(color: _p.border, width: 1),
                          ),
                        ),
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: _recentPanelWidth,
                          maxWidth: _recentPanelWidth,
                          child: _RecentPanel(
                            items: _recent,
                            onOpen: _openRecent,
                            onRemove: _removeRecent,
                            trailing: _SidebarButton(
                              onTap: () => setState(
                                () => _recentExpanded = !_recentExpanded,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 32),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _WelcomeHeader(),
                                const SizedBox(height: 32),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _StartAction(
                                      icon: 'res/icons/new.svg',
                                      label: _t('New Repository'),
                                      onPress: widget.onNew,
                                    ),
                                    const SizedBox(width: 16),
                                    _StartAction(
                                      icon: 'res/icons/open.svg',
                                      label: _t('Open Folder'),
                                      onPress: widget.onOpen,
                                    ),
                                    const SizedBox(width: 16),
                                    _StartAction(
                                      icon: 'res/icons/pull.svg',
                                      label: _t('Clone Repository'),
                                      onPress: widget.onPull,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: IgnorePointer(
                      ignoring: _recentExpanded,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: _recentExpanded ? 0 : 1,
                        child: _SidebarButton(
                          onTap: () => setState(
                            () => _recentExpanded = !_recentExpanded,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Tooltip(
                      message: LocalizationService.instance.t('Settings'),
                      child: HoverIconButton(
                        onPress: () => showSettingsDialog(context),
                        width: 32,
                        height: 32,
                        svgWidth: 16,
                        svgHeight: 16,
                        radius: 6,
                        svgPath: 'res/icons/setting.svg',
                        svgColor: _p.muted,
                        hoverSvgColor: _p.text,
                        hoverBackground: _p.hover,
                        cursor: SystemMouseCursors.basic,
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
}

class _SidebarButton extends StatefulWidget {
  final VoidCallback onTap;

  const _SidebarButton({required this.onTap});

  @override
  State<_SidebarButton> createState() => _SidebarButtonState();
}

class _SidebarButtonState extends State<_SidebarButton> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hovered ? _p.selection : Colors.transparent,
          ),
          alignment: Alignment.center,
          child: SvgPicture.asset(
            'res/icons/sider.svg',
            width: 17,
            height: 17,
            colorFilter: ColorFilter.mode(
              _hovered ? _p.accent : _p.muted,
              BlendMode.srcIn,
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentPanel extends StatelessWidget {
  final List<RecentProject> items;
  final ValueChanged<RecentProject> onOpen;
  final ValueChanged<RecentProject> onRemove;
  final Widget? trailing;

  const _RecentPanel({
    required this.items,
    required this.onOpen,
    required this.onRemove,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(
            children: [
              Text(
                LocalizationService.instance.t('Recent'),
                style: _startStyle(12, palette.muted),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
        ),
        Divider(height: 1, color: palette.border),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      LocalizationService.instance.t('No recent repositories'),
                      textAlign: TextAlign.center,
                      style: _startStyle(11.5, palette.muted),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: items.length,
                  itemBuilder: (BuildContext context, int index) => _RecentItem(
                    project: items[index],
                    onOpen: onOpen,
                    onRemove: onRemove,
                  ),
                ),
        ),
      ],
    );
  }
}

class _RecentItem extends StatefulWidget {
  final RecentProject project;
  final ValueChanged<RecentProject> onOpen;
  final ValueChanged<RecentProject> onRemove;

  const _RecentItem({
    required this.project,
    required this.onOpen,
    required this.onRemove,
  });

  @override
  State<_RecentItem> createState() => _RecentItemState();
}

class _RecentItemState extends State<_RecentItem> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onOpen(widget.project),
        child: Container(
          color: _hovered ? _p.selection : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              SvgPicture.asset(
                'res/icons/git.svg',
                width: 15,
                height: 15,
                colorFilter: ColorFilter.mode(_p.muted, BlendMode.srcIn),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.project.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _startStyle(12, _p.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.project.displayPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _startStyle(10.5, _p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              MenuButton(
                height: 26,
                width: 26,
                icon: 'res/icons/more.svg',
                iconWidth: 15,
                iconHeight: 15,
                alignment: MenuButtonAlignment.right,
                hoverBackground: _p.hover,
                radius: 4,
                menu: ToolsMenu(
                  width: 110,
                  children: [
                    ToolButton(
                      text: LocalizationService.instance.t('Open'),
                      onPress: () => widget.onOpen(widget.project),
                    ),
                    ToolButton(
                      text: LocalizationService.instance.t('Delete'),
                      onPress: () => widget.onRemove(widget.project),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader();

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Image.asset('res/img/logo.png', width: 76, height: 76),
        const SizedBox(width: 16),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              LocalizationService.instance.t('Welcome to Commitree!'),
              style: _startStyle(22, palette.text),
            ),
            const SizedBox(height: 8),
            Text(
              '${LocalizationService.instance.t('Version')}: ${AboutInfo.currentVersion.split('+').first}',
              style: _startStyle(12, palette.muted),
            ),
          ],
        ),
      ],
    );
  }
}

class _StartAction extends StatelessWidget {
  final String icon;
  final String label;
  final VoidCallback onPress;

  const _StartAction({
    required this.icon,
    required this.label,
    required this.onPress,
  });

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return SizedBox(
      width: 120,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HoverIconButton(
            onPress: onPress,
            width: 100,
            height: 100,
            svgWidth: 52,
            svgHeight: 52,
            radius: 18,
            background: palette.surfaceAlt,
            hoverBackground: palette.selection,
            svgColor: palette.text,
            hoverSvgColor: palette.accent,
            border: Border.all(color: palette.border, width: 1),
            svgPath: icon,
          ),
          const SizedBox(height: 10),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _startStyle(13, palette.text, height: 1.2),
          ),
        ],
      ),
    );
  }
}
