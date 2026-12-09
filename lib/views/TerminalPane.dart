import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:kyroon_pty/kyroon_pty.dart';
import 'package:xterm3/xterm.dart';

import '../core/Fonts.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../widgets/HoverButton.dart';

class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.workingDirectory,
    this.onClose,
    this.onToggle,
  });

  final String workingDirectory;

  final VoidCallback? onClose;

  final VoidCallback? onToggle;

  static String get shellName => _resolveShell().label;

  @override
  State<TerminalPane> createState() => _TerminalPaneState();
}

const TerminalTheme _softDark = TerminalTheme(
  cursor: Color(0xFFD8DEE9),
  selection: Color(0x8C5A6884),
  foreground: Color(0xFFD8DEE9),
  background: Color(0xFF23272F),
  black: Color(0xFF23272F),
  red: Color(0xFFE06C75),
  green: Color(0xFF9ECB8B),
  yellow: Color(0xFFD6B36A),
  blue: Color(0xFF7AA2F7),
  magenta: Color(0xFFC099E8),
  cyan: Color(0xFF79C7D4),
  white: Color(0xFFD8DEE9),
  brightBlack: Color(0xFF6B7280),
  brightRed: Color(0xFFEF7C86),
  brightGreen: Color(0xFFB0DCA0),
  brightYellow: Color(0xFFE8C97F),
  brightBlue: Color(0xFF9AB8FF),
  brightMagenta: Color(0xFFD3B0F5),
  brightCyan: Color(0xFF93D7E2),
  brightWhite: Color(0xFFF2F5F9),
  searchHitBackground: Color(0x55D6B36A),
  searchHitBackgroundCurrent: Color(0x99D6B36A),
  searchHitForeground: Color(0xFF23272F),
);

const Color _terminalBg = Color(0xFF23272F);
Color get _tabBarColor => ThemeService.instance.palette.value.surfaceAlt;
const Color _tabTextActive = Color(0xFFE3E8EF);
Color get _tabTextIdle => ThemeService.instance.palette.value.muted;
Color get _tabIconIdle => ThemeService.instance.palette.value.muted;
const double _paneInset = 18;
const double _tabInset = 36;
const double _paneRadius = 6;
const double _tabHeight = 28;
const double _tabRadius = 8;
const double _tabWidth = 170;
Color get _tabAccent => ThemeService.instance.palette.value.accent;
Color get _tabHoverBg => ThemeService.instance.palette.value.hover;

class _TerminalPaneState extends State<TerminalPane>
    with TickerProviderStateMixin {
  final List<_Session> _sessions = <_Session>[];
  final ScrollController _tabScroll = ScrollController();
  int _active = 0;

  bool _cursorSolid = true;
  Timer? _cursorTimer;
  final GlobalKey _bodyKey = GlobalKey();
  double _fontSize = 12;
  static const double _minFontSize = 8;
  static const double _maxFontSize = 28;
  final ValueNotifier<bool> _ctrlDown = ValueNotifier<bool>(false);
  final ValueNotifier<int> _scrollTick = ValueNotifier<int>(0);
  late final AnimationController _lineSlide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
    value: 1,
  );
  late final AnimationController _switchFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
    ThemeService.instance.palette.addListener(_onPaletteChanged);
    final _Session session = _Session();
    _start(session);
    _sessions.add(session);
    _focusLater(session);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncCursorBlink());
  }

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    _lineSlide.dispose();
    _switchFade.dispose();
    _ctrlDown.dispose();
    _scrollTick.dispose();
    _cursorTimer?.cancel();
    _tabScroll.dispose();
    for (final _Session session in _sessions) {
      session.dispose();
    }
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    final bool down = HardwareKeyboard.instance.isControlPressed;
    if (_ctrlDown.value != down) _ctrlDown.value = down;
    return false;
  }

  void _handleCtrlWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final double delta = event.scrollDelta.dy;
    if (delta == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted) return;
      setState(() {
        _fontSize = (_fontSize - delta.sign)
            .clamp(_minFontSize, _maxFontSize)
            .toDouble();
      });
    });
  }

  bool _scrollTickPending = false;

  void _bumpScrollTick() {
    if (_scrollTickPending) return;
    _scrollTickPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollTickPending = false;
      if (mounted) _scrollTick.value++;
    });
  }

  void _syncCursorBlink() {
    _cursorTimer?.cancel();
    _cursorTimer = null;
    if (!mounted || _sessions.isEmpty) return;
    final _Session session = _current;
    session.terminal.setCursorBlinkMode(false);

    if (!session.focusNode.hasFocus) {
      session.terminal.setCursorVisibleMode(true);
      if (!_cursorSolid) setState(() => _cursorSolid = true);
      return;
    }

    session.terminal.setCursorVisibleMode(true);
    if (!_cursorSolid) setState(() => _cursorSolid = true);
    _cursorTimer = Timer.periodic(const Duration(milliseconds: 530), (_) {
      if (!mounted) return;
      setState(() => _cursorSolid = !_cursorSolid);
      _current.terminal.setCursorVisibleMode(_cursorSolid);
    });
  }

  _Session get _current => _sessions[_active];

  void _openSession() {
    final _Session session = _Session();
    _start(session);
    setState(() {
      _sessions.add(session);
      _active = _sessions.length - 1;
    });
    _focusLater(session);
    _syncCursorBlink();
    _switchFade.forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tabScroll.hasClients) return;
      _tabScroll.animateTo(
        _tabScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _ensureTabVisible(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tabScroll.hasClients) return;
      final double viewport = _tabScroll.position.viewportDimension;
      final double start = _tabScroll.offset;
      const double leading = _tabInset;
      final double left = leading + index * _tabWidth;
      final double right = left + _tabWidth;
      double target = start;
      if (left < start) {
        target = left;
      } else if (right > start + viewport) {
        target = right - viewport;
      }
      target = target
          .clamp(0.0, _tabScroll.position.maxScrollExtent)
          .toDouble();
      if ((target - start).abs() < 1) return;
      _tabScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _closeSession(int index) {
    final _Session session = _sessions[index];
    _sessions.removeAt(index);
    WidgetsBinding.instance.addPostFrameCallback((_) => session.dispose());
    if (_sessions.isEmpty) {
      _cursorTimer?.cancel();
      _cursorTimer = null;
      widget.onClose?.call();
      return;
    }
    setState(() {
      if (index < _active) _active -= 1;
      _active = _active.clamp(0, _sessions.length - 1);
    });
    _focusLater(_current);
    _syncCursorBlink();
  }

  void _selectSession(int index) {
    if (index == _active) return;
    setState(() => _active = index);
    _switchFade.forward(from: 0);
    _focusLater(_current);
    _syncCursorBlink();
    _ensureTabVisible(index);
  }

  void _reorderSessions(int oldIndex, int newIndex) {
    if (newIndex == oldIndex) return;
    final _Session active = _current;
    setState(() {
      final _Session moved = _sessions.removeAt(oldIndex);
      _sessions.insert(newIndex, moved);
      _active = _sessions.indexOf(active);
    });
  }

  Widget _buildTabDragProxy(
    Widget child,
    int index,
    Animation<double> animation,
  ) {
    return Material(
      color: Colors.transparent,
      child: Opacity(opacity: 0.9, child: child),
    );
  }

  void _focusLater(_Session session) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) session.focusNode.requestFocus();
    });
  }

  void _start(_Session session) {
    session.focusNode.removeListener(_syncCursorBlink);
    session.focusNode.addListener(_syncCursorBlink);
    session.terminal.onOutput = (String data) =>
        session.pty?.write(utf8.encode(data));
    session.terminal.onResize = (int width, int height, int pw, int ph) =>
        session.pty?.resize(height, width);

    if (Platform.isWindows) {
      final String dllPath =
          '${File(Platform.resolvedExecutable).parent.path}'
          '${Platform.pathSeparator}kyroon_pty.dll';
      if (!File(dllPath).existsSync()) {
        session.error =
            'kyroon_pty.dll 未生成，原生插件还没有参与构建。\n\n'
            '请在项目目录执行：\n'
            '  flutter clean\n'
            '  flutter pub get\n'
            '  flutter run -d windows\n\n'
            '预期路径：$dllPath';
        return;
      }
    }

    try {
      final _Shell shell = _resolveShell();
      session.shellLabel = shell.label;
      final Pty pty = Pty.start(
        shell.executable,
        arguments: shell.arguments,
        workingDirectory: widget.workingDirectory,
        rows: 24,
        columns: 100,
        environment: <String, String>{
          ...Platform.environment,
          'TERM': 'xterm-256color',
        },
      );
      session.pty = pty;
      session.output = pty.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(session.terminal.write);
      pty.exitCode.then((int code) {
        if (!mounted || session.disposed) return;
        session.terminal.write(
          '\r\n\x1b[38;5;244m[process exited: $code]\x1b[0m\r\n',
        );
      });
    } catch (error) {
      session.error = '$error';
    }
  }

  void _retry(_Session session) {
    session.output?.cancel();
    session.output = null;
    try {
      session.pty?.kill();
    } catch (_) {
    }
    session.pty = null;
    setState(() {
      session.error = null;
      _start(session);
    });
  }

  Future<void> _handleSecondaryTap(_Session session) async {
    final BufferRange? selection = session.controller.selectionFor(
      session.terminal.buffer,
    );
    if (selection != null) {
      final String text = session.terminal.buffer.getText(selection, true);
      if (text.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: text));
      }
      session.controller.clearSelection();
      return;
    }
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    final String? text = data?.text;
    if (text != null && text.isNotEmpty) {
      session.terminal.paste(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sessions.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sessions.isEmpty) _openSession();
      });
      return const SizedBox.shrink();
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (BuildContext context, double t, Widget? child) {
        final double eased = Curves.easeOutCubic.transform(t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - eased)),
            child: child,
          ),
        );
      },
      child: Container(
        color: _tabBarColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildTabBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_sessions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(_paneInset, 0, _paneInset, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_paneRadius),
        child: ColoredBox(color: _terminalBg, child: _buildBodyContent()),
      ),
    );
  }

  Widget _buildBodyContent() {
    final _Session session = _current;
    if (session.error != null) return _buildError(session);
    final Widget view = TerminalView(
      session.terminal,
      key: session.viewKey,
      controller: session.controller,
      theme: _softDark,
      focusNode: session.focusNode,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      textStyle: TerminalStyle(
        fontSize: _fontSize,
        height: 1.2,
        fontFamily: kDiffFontFamily,
        fontFamilyFallback: kDiffFontFallback,
      ),
      autofocus: false,
      alwaysShowCursor: false,
      cursorType: TerminalCursorType.block,
      backgroundOpacity: 1,
      onSecondaryTapUp: (TapUpDetails details, CellOffset offset) =>
          _handleSecondaryTap(session),
      onKeyEvent: (FocusNode node, KeyEvent event) {
        if (event is KeyDownEvent) _syncCursorBlink();
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
          _lineSlide.forward(from: 0);
        }
        return KeyEventResult.ignored;
      },
    );
    final Widget content = Stack(
      key: _bodyKey,
      children: <Widget>[
        Positioned.fill(
          child: NotificationListener<ScrollNotification>(
            onNotification: (ScrollNotification notification) {
              _bumpScrollTick();
              return false;
            },
            child: view,
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _cursorSolid ? 0 : 1,
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOut,
              child: AnimatedBuilder(
                animation: Listenable.merge(<Listenable>[
                  session.listenable,
                  _scrollTick,
                ]),
                builder: (BuildContext context, Widget? child) => CustomPaint(
                  painter: _HollowCursorPainter(
                    rect: _hollowCursorRect(session),
                    color: _softDark.cursor,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ValueListenableBuilder<bool>(
            valueListenable: _ctrlDown,
            builder: (BuildContext context, bool ctrl, Widget? child) {
              if (!ctrl) return const SizedBox.shrink();
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerSignal: _handleCtrlWheel,
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
      ],
    );
    return AnimatedBuilder(
      animation: _switchFade,
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeOutCubic.transform(_switchFade.value);
        return Opacity(
          opacity: 0.15 + 0.85 * t,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - t)),
            child: child,
          ),
        );
      },
      child: AnimatedBuilder(
        animation: _lineSlide,
        builder: (BuildContext context, Widget? child) {
          final double t = Curves.easeOutCubic.transform(_lineSlide.value);
          if (t >= 1) return child!;
          return ClipRect(
            child: Transform.translate(
              offset: Offset(0, (1 - t) * session.lineHeight * 0.35),
              child: child,
            ),
          );
        },
        child: content,
      ),
    );
  }

  Rect? _hollowCursorRect(_Session session) {
    final BuildContext? context = _bodyKey.currentContext;
    final TerminalViewState? state = session.viewKey.currentState;
    if (context == null || state == null) return null;
    try {
      final RenderBox? box = context.findRenderObject() as RenderBox?;
      if (box == null) return null;
      final Rect global = state.globalCursorRect;
      final Offset local = box.globalToLocal(global.topLeft);
      return Rect.fromLTWH(local.dx, local.dy, global.width, global.height);
    } catch (_) {
      return null;
    }
  }

  Widget _buildTabBar() {
    return Container(
      height: _tabHeight,
      decoration: BoxDecoration(color: _tabBarColor),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: ClipRect(
              clipper: const _TabStripClipper(),
              child: ReorderableListView.builder(
                scrollController: _tabScroll,
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(left: _tabInset),
                itemCount: _sessions.length,
                onReorderItem: _reorderSessions,
                proxyDecorator: _buildTabDragProxy,
                itemBuilder: (BuildContext context, int i) =>
                    ReorderableDragStartListener(
                      key: ObjectKey(_sessions[i]),
                      index: i,
                      child: _TerminalTab(
                        width: _tabWidth,
                        title: _titleFor(i),
                        active: i == _active,
                        onSelect: () => _selectSession(i),
                        onClose: () => _closeSession(i),
                      ),
                    ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 2, left: 2, right: 2),
            child: Tooltip(
              message: LocalizationService.instance.t('New terminal'),
              waitDuration: const Duration(milliseconds: 600),
              child: HoverIconButton(
                onPress: _openSession,
                svgPath: 'res/icons/add.svg',
                svgWidth: 11,
                svgHeight: 11,
                width: 26,
                height: 24,
                radius: 5,
                hoverBackground: _tabHoverBg,
                svgColor: _tabIconIdle,
                hoverSvgColor: _tabAccent,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 2, left: 2, right: 8),
            child: Tooltip(
              message: LocalizationService.instance.t('Toggle terminal'),
              waitDuration: const Duration(milliseconds: 600),
              child: HoverIconButton(
                onPress: () => widget.onToggle?.call(),
                svgPath: 'res/icons/bottom.svg',
                svgWidth: 11,
                svgHeight: 11,
                width: 26,
                height: 24,
                radius: 5,
                hoverBackground: _tabHoverBg,
                svgColor: _tabIconIdle,
                hoverSvgColor: _tabAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _titleFor(int index) {
    final String base = _sessions[index].title;
    int order = 0;
    for (int i = 0; i <= index; i++) {
      if (_sessions[i].title == base) order++;
    }
    return order == 1 ? base : '$base ($order)';
  }

  Widget _buildError(_Session session) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              child: SelectableText(
                'Failed to start terminal:\n${session.error}',
                style: TextStyle(
                  fontFamily: kDiffFontFamily,
                  fontFamilyFallback: kDiffFontFallback,
                  fontSize: 11.5,
                  height: 1.5,
                  color: Color(0xFFE06C75),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: HoverTextButton(
              onPress: () => _retry(session),
              str: LocalizationService.instance.t('Retry'),
              fontSize: 10.5,
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              radius: 3,
              fontColor: const Color(0xFFC3CAD6),
              hoverFontColor: const Color(0xFF7AA2F7),
              hoverBackground: const Color(0x1AFFFFFF),
            ),
          ),
        ],
      ),
    );
  }
}

class _TerminalTab extends StatefulWidget {
  const _TerminalTab({
    required this.width,
    required this.title,
    required this.active,
    required this.onSelect,
    required this.onClose,
  });

  final double width;
  final String title;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  State<_TerminalTab> createState() => _TerminalTabState();
}

class _TerminalTabState extends State<_TerminalTab> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.active;
    final Color background = active
        ? _terminalBg
        : (_hovered ? _tabHoverBg : _tabBarColor);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (BuildContext context, double t, Widget? child) =>
          Opacity(opacity: t, child: child),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onSelect,
          child: SizedBox(
            width: widget.width,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Container(
                  height: _tabHeight,
                  padding: const EdgeInsets.only(left: 12, right: 5),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(_tabRadius),
                      topRight: Radius.circular(_tabRadius),
                    ),
                    border: active
                        ? const Border(
                            top: BorderSide(color: Color(0x1AFFFFFF)),
                          )
                        : null,
                  ),
                  child: Row(
                    children: <Widget>[
                      SvgPicture.asset(
                        'res/icons/terminal.svg',
                        width: 12,
                        height: 12,
                        colorFilter: ColorFilter.mode(
                          active ? _tabTextActive : _tabIconIdle,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: kDiffFontFamily,
                            fontFamilyFallback: kDiffFontFallback,
                            fontSize: 11.5,
                            letterSpacing: 0.1,
                            color: active ? _tabTextActive : _tabTextIdle,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 24,
                        child: IgnorePointer(
                          ignoring: !(active || _hovered),
                          child: AnimatedOpacity(
                            opacity: (active || _hovered) ? 1 : 0,
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOut,
                            child: AnimatedScale(
                              scale: (active || _hovered) ? 1 : 0.8,
                              duration: const Duration(milliseconds: 140),
                              curve: Curves.easeOut,
                              child: HoverIconButton(
                                onPress: widget.onClose,
                                svgPath: 'res/icons/close.svg',
                                svgWidth: 9,
                                svgHeight: 9,
                                width: 20,
                                height: 20,
                                radius: 3,
                                hoverBackground: active
                                    ? const Color(0x1AFFFFFF)
                                    : _tabHoverBg,
                                svgColor: active
                                    ? const Color(0xFFAEB8C6)
                                    : _tabIconIdle,
                                hoverSvgColor: active
                                    ? const Color(0xFF7AA2F7)
                                    : _tabAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (active)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: -3,
                    height: 5,
                    child: IgnorePointer(child: ColoredBox(color: _terminalBg)),
                  ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _pressed ? 1 : 0,
                      duration: const Duration(milliseconds: 110),
                      curve: Curves.easeOut,
                      child: Container(
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0x24FFFFFF)
                              : const Color(0x14000000),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(_tabRadius),
                            topRight: Radius.circular(_tabRadius),
                          ),
                        ),
                      ),
                    ),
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

class _Session {
  _Session() : terminal = Terminal(maxLines: 10000) {
    listenable = _TerminalListenable(terminal);
  }

  final Terminal terminal;
  final TerminalController controller = TerminalController();
  final FocusNode focusNode = FocusNode(debugLabel: 'terminal');
  final GlobalKey<TerminalViewState> viewKey = GlobalKey<TerminalViewState>();
  late final _TerminalListenable listenable;
  Pty? pty;
  StreamSubscription<String>? output;
  String? error;
  String shellLabel = '';
  bool disposed = false;

  String get title => shellLabel.isEmpty ? 'Terminal' : shellLabel;

  double get lineHeight {
    final TerminalViewState? state = viewKey.currentState;
    if (state == null) return 0;
    try {
      return state.renderTerminal.lineHeight;
    } catch (_) {
      return 0;
    }
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    output?.cancel();
    output = null;
    try {
      pty?.kill();
    } catch (_) {
    }
    pty = null;
    controller.dispose();
    focusNode.dispose();
    listenable.dispose();
  }
}

class _TerminalListenable extends ChangeNotifier {
  _TerminalListenable(this._terminal) {
    _terminal.addListener(notifyListeners);
  }

  final Terminal _terminal;

  @override
  void dispose() {
    _terminal.removeListener(notifyListeners);
    super.dispose();
  }
}

class _TabStripClipper extends CustomClipper<Rect> {
  const _TabStripClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 0, size.width, size.height + 8);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

class _HollowCursorPainter extends CustomPainter {
  const _HollowCursorPainter({required this.rect, required this.color});

  final Rect? rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect? target = rect;
    if (target == null || target.isEmpty) return;
    if (target.bottom <= 0 || target.top >= size.height) return;
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    canvas.drawRect(target.deflate(0.6), paint);
  }

  @override
  bool shouldRepaint(_HollowCursorPainter oldDelegate) =>
      oldDelegate.rect != rect || oldDelegate.color != color;
}

class _Shell {
  const _Shell(this.label, this.executable, this.arguments);

  final String label;
  final String executable;
  final List<String> arguments;
}

_Shell _resolveShell() {
  if (Platform.isWindows) {
    final String? pwsh = _which('pwsh.exe');
    if (pwsh != null) {
      return _Shell('PowerShell', pwsh, const <String>['-NoLogo']);
    }
    final String? powershell = _which('powershell.exe');
    if (powershell != null) {
      return _Shell('Windows PowerShell', powershell, const <String>[
        '-NoLogo',
      ]);
    }
    return const _Shell('Command Prompt', 'cmd.exe', <String>[]);
  }
  final String shell =
      Platform.environment['SHELL'] ??
      (Platform.isMacOS ? '/bin/zsh' : '/bin/bash');
  final String name = shell.split('/').last;
  return _Shell(name, shell, const <String>['-l']);
}

String? _which(String executable) {
  final String? path = Platform.environment['PATH'];
  if (path == null) return null;
  for (final String dir in path.split(Platform.isWindows ? ';' : ':')) {
    if (dir.isEmpty) continue;
    final String candidate = '$dir${Platform.pathSeparator}$executable';
    if (File(candidate).existsSync()) return candidate;
  }
  return null;
}
