import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/Fonts.dart';
import '../core/Localization.dart';
import '../core/RemoteService.dart';
import '../core/ThemeService.dart';
import '../core/RepoWatcher.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/HoverButton.dart';
import '../dialogs/NameInputDialog.dart';

class RemoteSelector extends StatefulWidget {
  const RemoteSelector({super.key, this.maxWidth = 120});

  final double maxWidth;

  @override
  State<RemoteSelector> createState() => RemoteSelectorState();
}

class RemoteSelectorState extends State<RemoteSelector> {
  AppPalette get _p => ThemeService.instance.palette.value;
  final LayerLink _link = LayerLink();
  final Object _tapGroup = Object();

  List<String> _remotes = const <String>[];
  String? _current;
  bool _open = false;
  bool _hovered = false;
  OverlayEntry? _menuEntry;
  OverlayEntry? _moreEntry;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_reload);
    _hideMenu();
    super.dispose();
  }

  Future<void> _reload() async {
    final List<String> remotes = await RemoteService.list();
    final String? current = await RemoteService.primary();
    if (!mounted) return;
    setState(() {
      _remotes = remotes;
      _current = current;
    });
  }

  void _hideMenu() {
    _hideMore();
    final OverlayEntry? entry = _menuEntry;
    if (entry == null) return;
    _menuEntry = null;
    _open = false;
    entry.remove();
    entry.dispose();
    if (mounted) setState(() {});
  }

  void _hideMore() {
    final OverlayEntry? entry = _moreEntry;
    if (entry == null) return;
    _moreEntry = null;
    entry.remove();
    entry.dispose();
  }

  double _measureText(String text, TextStyle style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  double _boxWidth(String label) {
    final double textWidth = _measureText(
      label,
      const TextStyle(
        fontFamily: kUiFontFamily,
        fontFamilyFallback: kUiFontFallback,
        fontSize: 11,
      ),
    );
    return (textWidth + 16).clamp(56.0, widget.maxWidth);
  }

  double _menuWidth(TextStyle baseStyle) {
    final TextStyle itemStyle = baseStyle.copyWith(fontSize: 13);
    double maxTextWidth = _measureText(
      LocalizationService.instance.t('New remote…'),
      itemStyle,
    );
    for (final String remote in _remotes) {
      maxTextWidth = math.max(maxTextWidth, _measureText(remote, itemStyle));
    }
    final double screenLimit = MediaQuery.of(context).size.width - 24;
    final double upper = math.max(148.0, math.min(320.0, screenLimit));
    return (maxTextWidth + 42 + 8).clamp(148.0, upper);
  }

  void _toggleMenu() {
    if (_open) {
      _hideMenu();
    } else {
      _showMenu();
    }
  }

  void _showMenu() {
    if (_menuEntry != null) return;
    final BuildContext hostContext = context;
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;

    _menuEntry = OverlayEntry(
      builder: (BuildContext overlayContext) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomCenter,
          followerAnchor: Alignment.topCenter,
          offset: const Offset(0, 4),
          child: TapRegion(
            groupId: _tapGroup,
            onTapOutside: (_) => _hideMenu(),
            child: Theme(
              data: theme,
              child: DefaultTextStyle(
                style: textStyle,
                child: Material(
                  color: Colors.transparent,
                  child: ToolsMenu(
                    width: _menuWidth(textStyle),
                    animationDuration: const Duration(milliseconds: 120),
                    animationCurve: Curves.easeOutCubic,
                    scaleAlignment: Alignment.topCenter,
                    children: <Widget>[
                      for (final String remote in _remotes)
                        _RemoteMenuItem(
                          label: remote,
                          selected: remote == _current,
                          onTap: () {
                            _hideMenu();
                            RemoteService.select(remote);
                            setState(() => _current = remote);
                            RemoteService.fetch(hostContext, remote);
                          },
                          onContextMenu: (Offset global) =>
                              _showMoreMenu(global, remote),
                        ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 4,
                        endIndent: 4,
                        color: ThemeService.instance.palette.value.border,
                      ),
                      ToolButton(
                        onPress: () {
                          _hideMenu();
                          RemoteService.addRemote(hostContext);
                        },
                        text: LocalizationService.instance.t('New remote…'),
                        icon: 'res/icons/add.svg',
                        iconSize: 13,
                        fontColor: ThemeService.instance.palette.value.accent,
                        hoverFontColor: ThemeService.instance.palette.value.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_menuEntry!);
    setState(() => _open = true);
  }

  void _showMoreMenu(Offset global, String remote) {
    _hideMore();
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    final Size screen = MediaQuery.of(context).size;
    const double menuWidth = 150;
    final Offset position = Offset(
      global.dx.clamp(0.0, math.max(0.0, screen.width - menuWidth - 12)),
      global.dy.clamp(0.0, math.max(0.0, screen.height - 2 * 32.0 - 12)),
    );

    _moreEntry = OverlayEntry(
      builder: (BuildContext overlayContext) => Positioned(
        left: position.dx,
        top: position.dy,
        child: TapRegion(
          groupId: _tapGroup,
          onTapOutside: (_) => _hideMore(),
          child: Theme(
            data: theme,
            child: DefaultTextStyle(
              style: textStyle,
              child: Material(
                color: Colors.transparent,
                child: ToolsMenu(
                  width: menuWidth + 8,
                  animationDuration: const Duration(milliseconds: 120),
                  scaleAlignment: Alignment.topLeft,
                  children: <Widget>[
                    ToolButton(
                      onPress: () {
                        _hideMore();
                        _rename(remote);
                      },
                      text: LocalizationService.instance.t('Rename'),
                    ),
                    ToolButton(
                      onPress: () {
                        _hideMore();
                        _remove(remote);
                      },
                      text: LocalizationService.instance.t('Delete'),
                      fontColor: ThemeService.instance.palette.value.danger,
                      hoverFontColor: const Color(0xFFC13B3B),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_moreEntry!);
  }

  Future<void> _rename(String remote) async {
    _hideMenu();
    final String? name = await NameInputDialog.show(
      context,
      title: LocalizationService.instance.t('Rename remote'),
      hintText: LocalizationService.instance.t('Remote name'),
      initialText: remote,
      confirmLabel: LocalizationService.instance.t('Rename'),
    );
    if (name == null || !mounted) return;
    await RemoteService.rename(context, from: remote, to: name.trim());
    await _reload();
  }

  Future<void> _remove(String remote) async {
    _hideMenu();
    await RemoteService.remove(context, remote);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_remotes.isEmpty) {
      return HoverButton(
        onPress: () => RemoteService.addRemote(context),
        text: LocalizationService.instance.t('Remote'),
        svgPath: 'res/icons/add.svg',
        svgWidth: 11,
        svgHeight: 11,
        spacing: 4,
        width: 74,
        height: 22,
        radius: 5,
        fontSize: 11,
        background: _p.surfaceAlt,
        hoverBackground: _p.hover,
        svgColor: _p.text,
        hoverSvgColor: _p.accent,
        fontColor: _p.text,
        hoverFontColor: _p.accent,
        border: Border.all(color: _p.border),
      );
    }

    final String label = _current ?? _remotes.first;
    final bool active = _hovered || _open;
    return TapRegion(
      groupId: _tapGroup,
      child: CompositedTransformTarget(
        link: _link,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleMenu,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double measured = _boxWidth(label);
                final double boxWidth = constraints.maxWidth.isFinite
                    ? math.min(measured, constraints.maxWidth)
                    : measured;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 100),
                  width: boxWidth,
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: active ? _p.surface : _p.surfaceAlt,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: active ? _p.accent : _p.border),
                  ),
                  child: Center(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kUiFontFamily,
                        fontFamilyFallback: kUiFontFallback,
                        fontSize: 11,
                        color: active ? _p.accent : _p.text,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RemoteMenuItem extends StatefulWidget {
  const _RemoteMenuItem({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onContextMenu,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset> onContextMenu;

  @override
  State<_RemoteMenuItem> createState() => _RemoteMenuItemState();
}

class _RemoteMenuItemState extends State<_RemoteMenuItem> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapUp: (TapUpDetails details) =>
            widget.onContextMenu(details.globalPosition),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? _p.hover : _p.surface,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                child: widget.selected
                    ? Icon(Icons.check_rounded, size: 14, color: _p.text)
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: _p.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
