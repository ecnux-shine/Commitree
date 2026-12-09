import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/Fonts.dart';
import '../core/RemoteOperationProgress.dart';
import '../core/RepoWatcher.dart';
import '../core/ThemeService.dart';
import '../views/GitGraphView.dart';
import '../views/TerminalPane.dart';
import 'Sidebar.dart';
import '../core/Localization.dart';

class Workspace extends StatefulWidget {
  const Workspace({super.key});

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  double _sidebarWidth = Sidebar.defaultWidth;
  bool _handleHovered = false;
  bool _dragging = false;
  double? _terminalHeight;
  double _terminalMaxHeight = 480;
  bool _terminalDragging = false;
  bool _terminalHandleHovered = false;
  bool _terminalVisible = true;
  String? _rootPath;
  int _repositoryGeneration = 0;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    ThemeService.instance.palette.addListener(_onPaletteChanged);
    RepoWatcher.instance.ensureStarted();
    _rootPath = RepoWatcher.instance.rootPath;
    _repositoryGeneration = RepoWatcher.instance.generation;
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    super.dispose();
  }

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  void _onRepositoryChanged() {
    final String? path = RepoWatcher.instance.rootPath;
    final int generation = RepoWatcher.instance.generation;
    if (path == _rootPath && generation == _repositoryGeneration) return;
    if (!mounted) return;
    setState(() {
      _rootPath = path;
      _repositoryGeneration = generation;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _sidebarWidth = (_sidebarWidth + details.delta.dx)
          .clamp(Sidebar.minWidth, Sidebar.maxWidth)
          .toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: ValueKey<String>('repo:${_rootPath ?? ''}:$_repositoryGeneration'),
      child: Stack(
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(width: _sidebarWidth, child: const Sidebar()),
              Expanded(child: _buildTerminalRegion(_rootPath)),
            ],
          ),
          Positioned(
            left: _sidebarWidth - 3.5,
            top: 0,
            bottom: 0,
            width: 7,
            child: _buildSidebarResizeHandle(),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarResizeHandle() {
    final AppPalette p = ThemeService.instance.palette.value;
    final bool active = _handleHovered || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _handleHovered = true),
      onExit: (_) => setState(() => _handleHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: (_) => setState(() => _dragging = false),
        onHorizontalDragCancel: () => setState(() => _dragging = false),
        child: Container(
          alignment: Alignment.center,
          color: Colors.transparent,
          child: Container(
            width: active ? 2 : 1,
            color: active ? p.accent : p.border,
          ),
        ),
      ),
    );
  }

  Widget _buildTerminalRegion(String? root) {
    final AppPalette p = ThemeService.instance.palette.value;
    if (root == null) return const SizedBox.expand();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _terminalMaxHeight = (constraints.maxHeight - 120)
            .clamp(160.0, double.infinity)
            .toDouble();
        _terminalHeight ??= (constraints.maxHeight * 0.30)
            .clamp(160.0, _terminalMaxHeight)
            .roundToDouble();
        final double height = _terminalHeight!
            .clamp(160.0, _terminalMaxHeight)
            .roundToDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ValueListenableBuilder<int>(
              valueListenable: RemoteOperationProgress.active,
              builder: (BuildContext context, int active, Widget? child) {
                if (active <= 0) return const SizedBox(height: 0);
                return ValueListenableBuilder<String?>(
                  valueListenable: RemoteOperationProgress.label,
                  builder:
                      (BuildContext context, String? label, Widget? child) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            SizedBox(
                              height: 20,
                              child: Container(
                                color: p.selection,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  label ?? 'Working…',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                            ),
                            LinearProgressIndicator(
                              minHeight: 2,
                              backgroundColor: p.border,
                              color: p.accent,
                            ),
                          ],
                        );
                      },
                );
              },
            ),
            const Expanded(child: GitGraphView()),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _terminalVisible ? 1 : 0),
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              builder: (BuildContext context, double t, Widget? child) {
                if (t <= 0.002) return _buildCollapsedTerminalBar();
                return ClipRect(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    heightFactor: t,
                    child: child,
                  ),
                );
              },
              child: SizedBox(
                height: height + 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildTerminalResizeHandle(),
                    SizedBox(
                      height: height,
                      child: TerminalPane(
                        workingDirectory: root,
                        onClose: () => _setTerminalVisible(false),
                        onToggle: () => _setTerminalVisible(!_terminalVisible),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTerminalResizeHandle() {
    final AppPalette p = ThemeService.instance.palette.value;
    final bool active = _terminalHandleHovered || _terminalDragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      onEnter: (_) => setState(() => _terminalHandleHovered = true),
      onExit: (_) => setState(() => _terminalHandleHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => setState(() => _terminalDragging = true),
        onVerticalDragUpdate: (DragUpdateDetails details) {
          setState(() {
            _terminalHeight = ((_terminalHeight ?? 0) - details.delta.dy)
                .clamp(160.0, _terminalMaxHeight)
                .roundToDouble();
          });
        },
        onVerticalDragEnd: (_) => setState(() => _terminalDragging = false),
        onVerticalDragCancel: () => setState(() => _terminalDragging = false),
        child: Container(
          height: 7,
          alignment: Alignment.center,
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            height: active ? 2 : 1,
            color: active ? p.accent : p.border,
          ),
        ),
      ),
    );
  }

  void _setTerminalVisible(bool visible) {
    setState(() {
      _terminalVisible = visible;
      _terminalHandleHovered = false;
      _terminalDragging = false;
    });
  }

  Widget _buildCollapsedTerminalBar() {
    final AppPalette p = ThemeService.instance.palette.value;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (BuildContext context, double t, Widget? child) =>
          Opacity(opacity: t, child: child),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _terminalHandleHovered = true),
        onExit: (_) => setState(() => _terminalHandleHovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setTerminalVisible(true),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _terminalHandleHovered ? p.hover : p.surfaceAlt,
              border: Border(top: BorderSide(color: p.border)),
            ),
            child: Row(
              children: <Widget>[
                SvgPicture.asset('res/icons/bottom.svg', width: 12, height: 12),
                const SizedBox(width: 7),
                Text(LocalizationService.instance.t('Terminal'),
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontFamilyFallback: kUiFontFallback,
                    fontSize: 11,
                    color: ThemeService.instance.palette.value.muted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
