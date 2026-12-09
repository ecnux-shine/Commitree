import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/AppPopup.dart';
import '../core/Fonts.dart';
import '../widgets/HoverButton.dart';
import 'ImageViewerDialog.dart';
import '../core/TreeIcons.dart';
import '../core/SyntaxHighlighter.dart';

Future<void> showMarkdownViewer(
  BuildContext context, {
  required String path,
  required String name,
  bool markdown = true,
  bool startEditing = false,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Markdown viewer',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return _MarkdownViewerDialog(
            path: path,
            name: name,
            markdown: markdown,
            startEditing: startEditing,
          );
        },
    transitionBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          final Animation<double> curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
              alignment: Alignment.center,
              child: child,
            ),
          );
        },
  );
}

class _MarkdownViewerDialog extends StatefulWidget {
  const _MarkdownViewerDialog({
    required this.path,
    required this.name,
    this.markdown = true,
    this.startEditing = false,
  });

  final String path;
  final String name;

  final bool markdown;

  final bool startEditing;

  @override
  State<_MarkdownViewerDialog> createState() => _MarkdownViewerDialogState();
}

class _MarkdownViewerDialogState extends State<_MarkdownViewerDialog> {
  final ScrollController _scrollController = ScrollController();

  late String _currentPath;
  late String _currentName;
  late Future<String> _contentFuture;
  bool _fading = false;
  bool _navigating = false;

  late bool _preview = widget.markdown;
  bool _previewHover = false;

  String? _codeCacheKey;
  List<List<TextSpan>>? _codeCacheLines;

  bool _editing = false;
  bool _dirty = false;
  bool _editHover = false;
  bool _saveHover = false;
  String _savedText = '';
  late final _EditController _editController;
  final FocusNode _editFocus = FocusNode();
  final ScrollController _editScroll = ScrollController();

  static const double _gutterWidth = 40;
  static const double _editorTextLeft = 10;
  static const double _editorLineHeight = 11.5 * 1.55;

  static TextStyle _editorTextStyle = TextStyle(
    fontFamily: kMonoFontFamily,
    fontFamilyFallback: kMonoFontFallback,
    fontSize: 11.5,
    height: 1.55,
    color: ThemeService.instance.palette.value.text,
  );

  static const StrutStyle _editorStrut = StrutStyle(
    fontFamily: kMonoFontFamily,
    fontFamilyFallback: kMonoFontFallback,
    fontSize: 11.5,
    height: 1.55,
    forceStrutHeight: true,
  );

  static const TextStyle _editorGutterStyle = TextStyle(
    fontFamily: kMonoFontFamily,
    fontFamilyFallback: kMonoFontFallback,
    fontSize: 11,
    height: 1.55,
    color: Color(0xFFB0B6BE),
  );

  String? _wrapCacheKey;
  List<int> _wrapCache = <int>[];

  @override
  void initState() {
    super.initState();
    _currentPath = widget.path;
    _currentName = widget.name;
    _contentFuture = File(_currentPath).readAsString();
    _editController = _EditController(
      colorOf: _tokenColor,
      language: SyntaxHighlighter.languageOf(_currentName),
      markdownSpanBuilder: widget.markdown ? _mdSpansForEdit : null,
    );
    _editController.addListener(_onEditChanged);
    if (widget.startEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_enterEdit());
      });
    }
  }

  void _onEditChanged() {
    if (!_editing) return;
    setState(() => _dirty = _editController.text != _savedText);
  }

  Future<void> _loadPage(_ViewerPage page) async {
    if (_navigating || page.path == _currentPath) return;
    _navigating = true;
    setState(() => _fading = true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (!mounted) return;
    setState(() {
      _currentPath = page.path;
      _currentName = page.name;
      _contentFuture = File(page.path).readAsString();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (!mounted) return;
    setState(() => _fading = false);
    _navigating = false;
  }

  Future<void> _closeDialog() async {
    if (_editing && _dirty) {
      final _SaveChoice? choice = await _askSave();
      if (choice == null) return;
      if (choice == _SaveChoice.save && !await _save()) return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _enterEdit() async {
    String source;
    try {
      source = await File(_currentPath).readAsString();
    } catch (_) {
      if (!mounted) return;
      await AppPopup.error(context, 'Unable to open this file for editing.');
      return;
    }
    if (!mounted) return;
    _editController.language = SyntaxHighlighter.languageOf(_currentName);
    setState(() {
      _savedText = source;
      _editController.text = source;
      _editController.selection = TextSelection.collapsed(offset: 0);
      _editing = true;
      _dirty = false;
      _preview = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _editFocus.requestFocus();
      if (_editScroll.hasClients) _editScroll.jumpTo(0);
    });
  }

  Future<void> _exitEdit() async {
    if (_dirty) {
      final _SaveChoice? choice = await _askSave();
      if (choice == null) return;
      if (choice == _SaveChoice.save && !await _save()) return;
    }
    if (!mounted) return;
    setState(() {
      _editing = false;
      _dirty = false;
      _preview = widget.markdown;
    });
  }

  Future<bool> _save() async {
    final String text = _editController.text;
    try {
      await File(_currentPath).writeAsString(text);
    } catch (_) {
      if (mounted) {
        await AppPopup.error(context, 'Unable to save this file.');
      }
      return false;
    }
    if (!mounted) return false;
    setState(() {
      _savedText = text;
      _dirty = false;
      _contentFuture = Future<String>.value(text);
      _codeCacheKey = null;
      _codeCacheLines = null;
    });
    return true;
  }

  Future<_SaveChoice?> _askSave() {
    return showDialog<_SaveChoice>(
      context: context,
      builder: (BuildContext context) => _SavePromptDialog(name: _currentName),
    );
  }

  void _openLocalPage(String path, String name) {
    if (_editing || _navigating || path == _currentPath) return;
    _loadPage(_ViewerPage(path, name));
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _editController.removeListener(_onEditChanged);
    _editController.dispose();
    _editFocus.dispose();
    _editScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: !_dirty,
      onPopInvokedWithResult: (bool didPop, void result) async {
        if (didPop) return;
        final NavigatorState navigator = Navigator.of(context);
        final _SaveChoice? choice = await _askSave();
        if (choice == null) return;
        if (choice == _SaveChoice.save && !await _save()) return;
        if (!mounted) return;
        navigator.pop();
      },
      child: TextSelectionTheme(
        data: TextSelectionThemeData(
          cursorColor: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))),
          selectionColor: ThemeService.instance.palette.value.selection,
          selectionHandleColor: ThemeService.instance.palette.value.muted,
        ),
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: Container(
            width: 860,
            height: 640,
            decoration: BoxDecoration(
              color: ThemeService.instance.palette.value.surface,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _buildHeader(context),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: ThemeService.instance.palette.value.border,
                ),
                Expanded(
                  child: _editing
                      ? _buildEditor()
                      : AnimatedOpacity(
                          opacity: _fading ? 0 : 1,
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOutCubic,
                          child: IgnorePointer(
                            ignoring: _fading,
                            child: FutureBuilder<String>(
                              future: _contentFuture,
                              builder:
                                  (
                                    BuildContext context,
                                    AsyncSnapshot<String> snapshot,
                                  ) {
                                    if (snapshot.connectionState !=
                                        ConnectionState.done) {
                                      return Center(
                                        child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      );
                                    }
                                    if (snapshot.hasError) {
                                      return Center(
                                        child: Text(LocalizationService.instance.t('Unable to load this file.'),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ThemeService
                                                .instance
                                                .palette
                                                .value
                                                .muted,
                                          ),
                                        ),
                                      );
                                    }
                                    return _preview
                                        ? _buildDocument(snapshot.data ?? '')
                                        : _buildSource(snapshot.data ?? '');
                                  },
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

  Widget _buildHeader(BuildContext context) {
    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 8),
        child: Row(
          children: [
            if (_editing) ...<Widget>[_buildSaveButton(), SizedBox(width: 6)],
            TreeIcons.file(_currentName),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                _currentName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
            ),
            SizedBox(width: 8),
            if (!widget.markdown || !_preview) ...<Widget>[
              _buildEditButton(),
              SizedBox(width: 4),
            ],
            if (widget.markdown && !_editing) ...<Widget>[
              _buildPreviewToggle(),
              SizedBox(width: 4),
            ],
            HoverIconButton(
              onPress: _closeDialog,
              width: 28,
              height: 28,
              svgPath: 'res/icons/close.svg',
              svgWidth: 13,
              svgHeight: 13,
              svgColor: ThemeService.instance.palette.value.muted,
              hoverSvgColor: ThemeService.instance.palette.value.text,
              hoverBackground: ThemeService.instance.palette.value.hover,
              radius: 5,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    final bool enabled = _dirty;
    final Color iconColor = !enabled
        ? ThemeService.instance.palette.value.muted
        : (_saveHover ? ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))) : const Color(0xFF4C8F62));
    return Tooltip(
      message: enabled
          ? LocalizationService.instance.t('Save changes')
          : LocalizationService.instance.t('No changes to save'),
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (enabled && !_saveHover) setState(() => _saveHover = true);
        },
        onExit: (_) {
          if (_saveHover) setState(() => _saveHover = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? _save : null,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: enabled && _saveHover
                  ? ThemeService.instance.palette.value.tint(
                      const Color(0xFFE9F6EE),
                    )
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Center(
              child: SvgPicture.asset(
                'res/icons/save.svg',
                width: 14,
                height: 14,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditButton() {
    final bool active = _editing;
    final Color iconColor = active
        ? ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043)))
        : ThemeService.instance.palette.value.muted;
    return Tooltip(
      message: active
          ? LocalizationService.instance.t('Stop editing')
          : LocalizationService.instance.t('Edit file'),
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_editHover) setState(() => _editHover = true);
        },
        onExit: (_) {
          if (_editHover) setState(() => _editHover = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: active ? _exitEdit : _enterEdit,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? ThemeService.instance.palette.value.tint(
                      const Color(0xFFE9F6EE),
                    )
                  : (_editHover
                        ? ThemeService.instance.palette.value.hover
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(5),
              border: active
                  ? Border.all(
                      color: ThemeService.instance.palette.value.tint(
                        const Color(0xFFB9E2C7),
                        alpha: 0.35,
                      ),
                    )
                  : null,
            ),
            child: Center(
              child: SvgPicture.asset(
                'res/icons/edit.svg',
                width: 13.5,
                height: 13.5,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditor() {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveShortcut,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            _saveShortcut,
      },
      child: _buildEditorBody(),
    );
  }

  void _saveShortcut() {
    if (!_editing || !_dirty) return;
    _save();
  }

  Widget _buildEditorBody() {
    return Container(
      color: ThemeService.instance.palette.value.surface,
      padding: const EdgeInsets.fromLTRB(2, 12, 12, 8),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double textWidth =
              constraints.maxWidth - _gutterWidth - 1 - _editorTextLeft;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(width: _gutterWidth, child: _buildGutter(textWidth)),
              Container(
                width: 1,
                color: ThemeService.instance.palette.value.border,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: _editorTextLeft),
                  child: TextField(
                    controller: _editController,
                    focusNode: _editFocus,
                    scrollController: _editScroll,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    keyboardType: TextInputType.multiline,
                    cursorColor: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))),
                    cursorWidth: 1.4,
                    style: _editorTextStyle,
                    strutStyle: _editorStrut,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGutter(double textWidth) {
    final List<int> wraps = _lineWrapCounts(_editController.text, textWidth);
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minHeight: 0,
        maxHeight: double.infinity,
        child: AnimatedBuilder(
          animation: _editScroll,
          builder: (BuildContext context, Widget? child) {
            final double offset = _editScroll.hasClients
                ? _editScroll.offset
                : 0;
            return Transform.translate(
              offset: Offset(0, -offset),
              child: child,
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < wraps.length; i++)
                SizedBox(
                  height: wraps[i] * _editorLineHeight,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text('${i + 1}', style: _editorGutterStyle),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<int> _lineWrapCounts(String text, double width) {
    final String key =
        '${text.length}:${text.hashCode}:${width.toStringAsFixed(1)}';
    if (key == _wrapCacheKey) return _wrapCache;

    final List<String> lines = text.split('\n');
    List<int> counts;
    if (text.length > 200000 || width <= 0) {
      counts = List<int>.filled(lines.length, 1);
    } else {
      final TextPainter painter = TextPainter(
        textDirection: TextDirection.ltr,
        strutStyle: _editorStrut,
      );
      counts = <int>[];
      for (final String line in lines) {
        if (line.isEmpty) {
          counts.add(1);
          continue;
        }
        painter.text = TextSpan(text: line, style: _editorTextStyle);
        painter.layout(maxWidth: width);
        counts.add(painter.computeLineMetrics().length);
      }
      painter.dispose();
    }
    _wrapCacheKey = key;
    _wrapCache = counts;
    return counts;
  }

  List<TextSpan> _mdSpansForEdit(String text) {
    final List<TextSpan> spans = <TextSpan>[];
    final List<String> lines = text.split('\n');
    bool inFence = false;
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      final String left = line.trimLeft();
      final bool isFence = left.startsWith('```') || left.startsWith('~~~');
      spans.addAll(_mdSpans(line, inCodeBlock: inFence, isFence: isFence));
      if (isFence) inFence = !inFence;
      if (i != lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return spans;
  }

  Widget _buildPreviewToggle() {
    final bool active = _preview;
    final Color iconColor = active
        ? ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043)))
        : ThemeService.instance.palette.value.muted;
    return Tooltip(
      message: active ? 'View source' : 'View preview',
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_previewHover) setState(() => _previewHover = true);
        },
        onExit: (_) {
          if (_previewHover) setState(() => _previewHover = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _preview = !_preview);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || !_scrollController.hasClients) return;
              final ScrollPosition pos = _scrollController.position;
              if (pos.pixels > pos.maxScrollExtent) {
                _scrollController.jumpTo(pos.maxScrollExtent);
              }
            });
          },
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? ThemeService.instance.palette.value.tint(
                      const Color(0xFFE9F6EE),
                    )
                  : (_previewHover
                        ? ThemeService.instance.palette.value.hover
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(5),
              border: active
                  ? Border.all(
                      color: ThemeService.instance.palette.value.tint(
                        const Color(0xFFB9E2C7),
                        alpha: 0.35,
                      ),
                    )
                  : null,
            ),
            child: Center(
              child: SvgPicture.asset(
                'res/icons/preview.svg',
                width: 14,
                height: 14,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<List<TextSpan>> _codeLineSpans(String source, int lineCount) {
    final String key = '$_currentPath|$_currentName|${source.length}';
    if (_codeCacheKey == key && _codeCacheLines != null) {
      return _codeCacheLines!;
    }
    final CodeLanguage language = SyntaxHighlighter.languageOf(_currentName);
    final List<HighlightSpan> tokens = SyntaxHighlighter.highlight(
      source,
      language,
    );
    final List<List<TextSpan>> lines = <List<TextSpan>>[<TextSpan>[]];
    for (final HighlightSpan token in tokens) {
      int start = 0;
      while (true) {
        final int nl = token.text.indexOf('\n', start);
        if (nl < 0) break;
        final String segment = token.text.substring(start, nl);
        if (segment.isNotEmpty) {
          lines.last.add(_mdSpan(segment, _tokenColor(token.kind)));
        }
        lines.add(<TextSpan>[]);
        start = nl + 1;
      }
      final String tail = token.text.substring(start);
      if (tail.isNotEmpty) {
        lines.last.add(_mdSpan(tail, _tokenColor(token.kind)));
      }
    }
    while (lines.length < lineCount) {
      lines.add(<TextSpan>[]);
    }
    _codeCacheKey = key;
    _codeCacheLines = lines;
    return lines;
  }

  Color _tokenColor(TokenKind kind) {
    switch (kind) {
      case TokenKind.comment:
        return _mdTone(const Color(0xFF6E7781), const Color(0xFF8B949E));
      case TokenKind.string:
        return _mdTone(const Color(0xFF0A3069), const Color(0xFF9FB0F5));
      case TokenKind.number:
        return _mdTone(const Color(0xFF0550AE), const Color(0xFF79B8FF));
      case TokenKind.keyword:
        return _mdTone(const Color(0xFFCF222E), const Color(0xFFFF8A8A));
      case TokenKind.type:
        return _mdTone(ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF8250DF))), const Color(0xFFC3A6F0));
      case TokenKind.function:
        return _mdTone(ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF8250DF))), const Color(0xFFC3A6F0));
      case TokenKind.annotation:
        return _mdTone(const Color(0xFF953800), const Color(0xFFE3A869));
      case TokenKind.tag:
        return _mdTone(const Color(0xFF116329), const Color(0xFF7FD49B));
      case TokenKind.attribute:
        return _mdTone(const Color(0xFF0550AE), const Color(0xFF79B8FF));
      case TokenKind.property:
        return _mdTone(const Color(0xFF0550AE), const Color(0xFF79B8FF));
      case TokenKind.selector:
        return _mdTone(const Color(0xFF116329), const Color(0xFF7FD49B));
      case TokenKind.builtin:
        return _mdTone(const Color(0xFF0550AE), const Color(0xFF79B8FF));
      case TokenKind.macro:
        return _mdTone(const Color(0xFF953800), const Color(0xFFE3A869));
      case TokenKind.operator:
        return _mdTone(const Color(0xFFCF222E), const Color(0xFFFF9C9C));
      case TokenKind.punctuation:
        return _mdMark;
      case TokenKind.plain:
        return _mdPlain;
    }
  }

  Widget _buildSource(String source) {
    if (source.startsWith('\uFEFF')) source = source.substring(1);
    source = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final List<String> lines = source.split('\n');
    if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();

    final bool markdown = widget.markdown;
    final List<List<TextSpan>>? codeLines = markdown
        ? null
        : _codeLineSpans(source, lines.length);

    final List<Widget> rows = <Widget>[];
    bool inFence = false;
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      final String left = line.trimLeft();
      final bool isFence = left.startsWith('```') || left.startsWith('~~~');
      final bool codeBlock = markdown && (inFence || isFence);
      final List<TextSpan> spans = markdown
          ? _mdSpans(line, inCodeBlock: inFence, isFence: isFence)
          : (i < codeLines!.length && codeLines[i].isNotEmpty
                ? codeLines[i]
                : <TextSpan>[_mdSpan(line.isEmpty ? ' ' : line, _mdPlain)]);
      if (isFence) inFence = !inFence;

      rows.add(
        Container(
          color: codeBlock ? _mdCodeBg : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 34,
                child: SelectableText(
                  '${i + 1}',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontFamily: kMonoFontFamily,
                    fontFamilyFallback: kMonoFontFallback,
                    fontSize: 11,
                    height: 1.55,
                    color: Color(0xFFB0B6BE),
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: SelectableText.rich(
                  TextSpan(style: _mdBaseStyle, children: spans),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scrollbar(
      controller: _scrollController,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(12, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }

  List<TextSpan> _mdSpans(
    String line, {
    required bool inCodeBlock,
    required bool isFence,
  }) {
    if (inCodeBlock || isFence) {
      return <TextSpan>[_mdSpan(line, _mdCode)];
    }

    final RegExpMatch? heading = RegExp(r'^(\s*#{1,6})(\s+)(.*)$')
        .firstMatch(line);
    if (heading != null) {
      return <TextSpan>[
        _mdSpan(heading.group(1)!, _mdMark),
        _mdSpan(heading.group(2)!, _mdPlain),
        _mdSpan(heading.group(3)!, _mdHeading, weight: FontWeight.w600),
      ];
    }

    if (RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$').hasMatch(line)) {
      return <TextSpan>[_mdSpan(line, _mdMark)];
    }

    int prefix = 0;
    final List<TextSpan> spans = <TextSpan>[];

    final RegExpMatch? quote = RegExp(r'^\s*>\s?').firstMatch(line);
    if (quote != null) {
      prefix = quote.group(0)!.length;
      spans.add(_mdSpan(quote.group(0)!, _mdMark));
    } else {
      final RegExpMatch? bullet = RegExp(r'^\s*(?:[-*+]|\d+\.)\s+')
          .firstMatch(line);
      if (bullet != null) {
        prefix = bullet.group(0)!.length;
        spans.add(_mdSpan(bullet.group(0)!, _mdMark));
      }
    }

    spans.addAll(_mdInline(line.substring(prefix)));
    return spans;
  }

  List<TextSpan> _mdInline(String text) {
    final List<TextSpan> spans = <TextSpan>[];
    final StringBuffer plain = StringBuffer();

    void flush() {
      if (plain.isEmpty) return;
      spans.add(_mdSpan(plain.toString(), _mdPlain));
      plain.clear();
    }

    int i = 0;
    while (i < text.length) {
      final String rest = text.substring(i);

      if (rest.startsWith('`')) {
        final int end = rest.indexOf('`', 1);
        if (end > 1) {
          flush();
          spans.add(
            _mdSpan(rest.substring(0, end + 1), _mdCode, background: _mdCodeBg),
          );
          i += end + 1;
          continue;
        }
      }

      if (rest.startsWith('[') || rest.startsWith('![')) {
        final RegExpMatch? link = RegExp(r'^!?\[[^\]]*\]\([^)]*\)')
            .firstMatch(rest);
        if (link != null) {
          final String whole = link.group(0)!;
          final int idx = whole.indexOf('](');
          flush();
          spans.add(_mdSpan(whole.substring(0, idx + 1), _mdLinkText));
          spans.add(_mdSpan('(', _mdMark));
          spans.add(
            _mdSpan(whole.substring(idx + 2, whole.length - 1), _mdLink),
          );
          spans.add(_mdSpan(')', _mdMark));
          i += whole.length;
          continue;
        }
      }

      if (rest.startsWith('<')) {
        final RegExpMatch? tag = RegExp(
          r'^</?[A-Za-z][A-Za-z0-9-]*(?:\s[^>]*)?/?>',
        ).firstMatch(rest);
        if (tag != null) {
          flush();
          spans.addAll(_mdHtmlTag(tag.group(0)!));
          i += tag.group(0)!.length;
          continue;
        }
      }

      final RegExpMatch? bold = RegExp(r'^(\*\*|__)(.+?)\1').firstMatch(rest);
      if (bold != null) {
        flush();
        spans.add(_mdSpan(bold.group(1)!, _mdMark));
        spans.add(_mdSpan(bold.group(2)!, _mdEm, weight: FontWeight.w600));
        spans.add(_mdSpan(bold.group(1)!, _mdMark));
        i += bold.group(0)!.length;
        continue;
      }

      final RegExpMatch? italic = RegExp(r'^(\*|_)(?!\1)(.+?)\1(?![\w*_])')
          .firstMatch(rest);
      if (italic != null) {
        flush();
        spans.add(_mdSpan(italic.group(1)!, _mdMark));
        spans.add(_mdSpan(italic.group(2)!, _mdEm));
        spans.add(_mdSpan(italic.group(1)!, _mdMark));
        i += italic.group(0)!.length;
        continue;
      }

      plain.write(text[i]);
      i++;
    }
    flush();
    return spans;
  }

  List<TextSpan> _mdHtmlTag(String tag) {
    final List<TextSpan> spans = <TextSpan>[];
    final String open = tag.startsWith('</') ? '</' : '<';
    spans.add(_mdSpan(open, _mdMark));
    int i = open.length;

    final RegExpMatch? name = RegExp(r'^[A-Za-z][A-Za-z0-9-]*')
        .firstMatch(tag.substring(i));
    if (name != null) {
      spans.add(_mdSpan(name.group(0)!, _mdTag, weight: FontWeight.w500));
      i += name.group(0)!.length;
    }

    while (i < tag.length) {
      final String rest = tag.substring(i);
      if (rest.startsWith('/>')) {
        spans.add(_mdSpan('/>', _mdMark));
        i += 2;
        continue;
      }
      if (rest.startsWith('>')) {
        spans.add(_mdSpan('>', _mdMark));
        i += 1;
        continue;
      }

      final RegExpMatch? value =
          RegExp(r'^=\s*"[^"]*"').firstMatch(rest) ??
          RegExp(r"^=\s*'[^']*'").firstMatch(rest);
      if (value != null) {
        final String whole = value.group(0)!;
        final int quote = whole.indexOf(RegExp('["\']'));
        spans.add(_mdSpan(whole.substring(0, quote), _mdPlain));
        spans.add(_mdSpan(whole.substring(quote), _mdString));
        i += whole.length;
        continue;
      }

      final RegExpMatch? attr = RegExp(r'^[A-Za-z_:][-A-Za-z0-9_:.]*')
          .firstMatch(rest);
      if (attr != null) {
        spans.add(_mdSpan(attr.group(0)!, _mdAttr));
        i += attr.group(0)!.length;
        continue;
      }

      spans.add(_mdSpan(rest[0], _mdPlain));
      i++;
    }
    return spans;
  }

  TextSpan _mdSpan(
    String text,
    Color color, {
    Color? background,
    FontWeight? weight,
  }) {
    return TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        backgroundColor: background,
        fontWeight: weight,
      ),
    );
  }

  Widget _buildDocument(String source) {
    if (source.startsWith('\uFEFF')) source = source.substring(1);
    final List<String> lines = source.replaceAll('\r\n', '\n').split('\n');
    final List<Widget> blocks = _buildBlocks(lines);
    if (blocks.isEmpty) {
      return Center(
        child: Text(LocalizationService.instance.t('Empty file.'),
          style: TextStyle(
            fontSize: 12,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
      );
    }

    return Scrollbar(
      controller: _scrollController,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(26, 20, 26, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: blocks,
        ),
      ),
    );
  }

  List<Widget> _buildBlocks(List<String> lines) {
    final List<Widget> blocks = <Widget>[];
    int i = 0;
    while (i < lines.length) {
      final String line = lines[i];
      final String trimmed = line.trim();

      if (trimmed.isEmpty) {
        blocks.add(SizedBox(height: 9));
        i++;
        continue;
      }

      if (RegExp(r'^<hr\b', caseSensitive: false).hasMatch(trimmed)) {
        blocks.add(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: ThemeService.instance.palette.value.border,
            ),
          ),
        );
        i++;
        continue;
      }

      final RegExpMatch? htmlBlock = RegExp(
        r'^<(p|div|center|h[1-6]|table|blockquote)(?:\s|>)',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (htmlBlock != null) {
        final String tag = htmlBlock.group(1)!.toLowerCase();
        final StringBuffer buffer = StringBuffer();
        while (i < lines.length) {
          buffer.writeln(lines[i]);
          final bool closed = RegExp(
            '</$tag\\s*>',
            caseSensitive: false,
          ).hasMatch(lines[i]);
          i++;
          if (closed) break;
        }
        blocks.add(_buildHtmlBlock(buffer.toString()));
        continue;
      }

      final RegExpMatch? markdownImage = RegExp(r'^!\[([^\]]*)\]\(([^)]+)\)$')
          .firstMatch(trimmed);
      if (markdownImage != null) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: _buildImage(
              markdownImage.group(2)!.trim(),
              alt: markdownImage.group(1),
            ),
          ),
        );
        i++;
        continue;
      }

      if (trimmed.startsWith('```')) {
        final List<String> code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        blocks.add(_buildCodeBlock(code.join('\n')));
        continue;
      }

      final RegExpMatch? heading = RegExp(r'^(#{1,6})\s+(.*)$')
          .firstMatch(trimmed);
      if (heading != null) {
        final int level = heading.group(1)!.length;
        final double size = switch (level) {
          1 => 24,
          2 => 20,
          3 => 17,
          4 => 15,
          _ => 13.5,
        };
        blocks.add(
          Padding(
            padding: EdgeInsets.only(top: level == 1 ? 4 : 14, bottom: 6),
            child: Text.rich(
              TextSpan(children: _buildInline(heading.group(2)!, bold: true)),
              style: TextStyle(
                fontSize: size,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: ThemeService.instance.palette.value.text,
              ),
            ),
          ),
        );
        i++;
        continue;
      }

      if (RegExp(r'^(\*{3,}|-{3,}|_{3,})$').hasMatch(trimmed)) {
        blocks.add(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: ThemeService.instance.palette.value.border,
            ),
          ),
        );
        i++;
        continue;
      }

      if (trimmed.startsWith('>')) {
        final List<String> quote = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          quote.add(lines[i].trim().replaceFirst(RegExp(r'^>\s?'), ''));
          i++;
        }
        blocks.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(12, 7, 10, 7),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: ThemeService.instance.palette.value.border,
                  width: 3,
                ),
              ),
              color: ThemeService.instance.palette.value.surfaceAlt,
            ),
            child: Text.rich(
              TextSpan(children: _buildInline(quote.join('\n'))),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
          ),
        );
        continue;
      }

      final RegExpMatch? list = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$')
          .firstMatch(line);
      if (list != null) {
        final int indent = list.group(1)!.length;
        blocks.add(
          Padding(
            padding: EdgeInsets.only(
              left: 8.0 + (indent ~/ 2) * 14,
              top: 2,
              bottom: 2,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 18,
                  child: Text(
                    list.group(2)!.replaceAll(RegExp(r'[.)]'), '.'),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: ThemeService.instance.palette.value.muted,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: _buildInline(list.group(3)!)),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: ThemeService.instance.palette.value.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        i++;
        continue;
      }

      blocks.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(
            TextSpan(children: _buildInline(trimmed)),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.65,
              color: ThemeService.instance.palette.value.text,
            ),
          ),
        ),
      );
      i++;
    }
    return blocks;
  }

  Widget _buildCodeBlock(String code) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThemeService.instance.palette.value.surfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ThemeService.instance.palette.value.border),
      ),
      child: Text(
        code,
        style: TextStyle(
          fontFamily: kDiffFontFamily,
          fontFamilyFallback: kDiffFontFallback,
          fontSize: 11.5,
          height: 1.5,
          color: ThemeService.instance.palette.value.text,
        ),
      ),
    );
  }

  Widget _buildHtmlBlock(String html) {
    final bool centered =
        RegExp(
          r'''align\s*=\s*["']?center''',
          caseSensitive: false,
        ).hasMatch(html) ||
        html.toLowerCase().contains('<center');
    final String inner = html
        .replaceFirst(RegExp(r'^<[^>]+>'), '')
        .replaceFirst(RegExp(r'</[^>]+>\s*$'), '');
    final List<Widget> pieces = _buildHtmlPieces(inner, centered: centered);
    if (pieces.isEmpty) return const SizedBox.shrink();

    final Widget content = pieces.length == 1
        ? pieces.first
        : Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: pieces,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: centered
          ? Center(child: content)
          : Align(alignment: Alignment.centerLeft, child: content),
    );
  }

  List<Widget> _buildHtmlPieces(String html, {required bool centered}) {
    final List<Widget> pieces = <Widget>[];
    final RegExp imageTag = RegExp(r'<img\b[^>]*>', caseSensitive: false);
    final RegExp anchorPattern = RegExp(
      r'''<a\b[^>]*\bhref\s*=\s*["']([^"']+)["'][^>]*>\s*$''',
      caseSensitive: false,
    );
    int start = 0;
    for (final RegExpMatch match in imageTag.allMatches(html)) {
      final String text = html.substring(start, match.start);
      final RegExpMatch? anchor = anchorPattern.firstMatch(text);
      final String? href = anchor?.group(1);
      _addHtmlText(pieces, text, centered);
      final Widget image = _buildHtmlImageTag(match.group(0)!);
      if (href != null && href.trim().isNotEmpty) {
        pieces.add(
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openLink(href),
              child: image,
            ),
          ),
        );
      } else {
        pieces.add(image);
      }
      start = match.end;
    }
    _addHtmlText(pieces, html.substring(start), centered);
    return pieces;
  }

  void _addHtmlText(List<Widget> pieces, String html, bool centered) {
    final String normalized = html
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
    final String plain = _decodeHtmlEntities(
      normalized.replaceAll(RegExp(r'<[^>]*>'), ''),
    ).trim();
    if (plain.isEmpty) return;
    pieces.add(
      Text.rich(
        TextSpan(children: _buildHtmlSpans(normalized)),
        textAlign: centered ? TextAlign.center : TextAlign.start,
        style: TextStyle(
          fontSize: 12.5,
          height: 1.65,
          color: ThemeService.instance.palette.value.text,
        ),
      ),
    );
  }

  List<InlineSpan> _buildHtmlSpans(String html) {
    final RegExp token = RegExp(
      r'<(/?)(b|strong|i|em|br|a)\b([^>]*)>',
      caseSensitive: false,
    );
    final List<InlineSpan> spans = <InlineSpan>[];
    bool bold = false;
    bool italic = false;
    String? linkHref;
    int start = 0;

    void addText(String value) {
      final String text = _decodeHtmlEntities(
        value.replaceAll(RegExp(r'<[^>]*>'), ''),
      );
      if (text.isEmpty) return;
      if (linkHref != null) {
        final String href = linkHref;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _openLink(href),
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ThemeService.instance.palette.value.accent,
                    decoration: TextDecoration.underline,
                    decorationColor: Color(0xFF9DBEF5),
                  ),
                ),
              ),
            ),
          ),
        );
        return;
      }
      spans.add(
        TextSpan(
          text: text,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w700 : null,
            fontStyle: italic ? FontStyle.italic : null,
          ),
        ),
      );
    }

    for (final RegExpMatch match in token.allMatches(html)) {
      addText(html.substring(start, match.start));
      final bool closing = match.group(1) == '/';
      final String name = match.group(2)!.toLowerCase();
      if (name == 'br') {
        spans.add(const TextSpan(text: '\n'));
      } else if (name == 'b' || name == 'strong') {
        bold = !closing;
      } else if (name == 'i' || name == 'em') {
        italic = !closing;
      } else if (name == 'a') {
        if (closing) {
          linkHref = null;
        } else {
          final RegExpMatch? href = RegExp(
            r'''\bhref\s*=\s*["']([^"']+)["']''',
            caseSensitive: false,
          ).firstMatch(match.group(3) ?? '');
          linkHref = href == null
              ? null
              : _decodeHtmlEntities(href.group(1) ?? '');
        }
      }
      start = match.end;
    }
    addText(html.substring(start));
    return spans;
  }

  Widget _buildHtmlImageTag(String tag) {
    final Map<String, String> attrs = <String, String>{};
    final RegExp attr = RegExp(
      r'''([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',
    );
    for (final RegExpMatch match in attr.allMatches(tag)) {
      attrs[match.group(1)!.toLowerCase()] =
          match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
    }
    return _buildImage(
      attrs['src'] ?? '',
      width: double.tryParse(attrs['width'] ?? ''),
      height: double.tryParse(attrs['height'] ?? ''),
      alt: attrs['alt'],
    );
  }

  Future<void> _openLink(String rawHref) async {
    final String href = rawHref.trim();
    if (href.isEmpty || href.startsWith('#')) return;

    final Uri? uri = Uri.tryParse(href);
    final String scheme = uri?.scheme.toLowerCase() ?? '';
    if (scheme == 'http' || scheme == 'https' || scheme == 'mailto') {
      try {
        await Process.start('rundll32', <String>[
          'url.dll,FileProtocolHandler',
          href,
        ], mode: ProcessStartMode.detached);
      } catch (_) {
        if (mounted) {
          await AppPopup.error(context, 'Unable to open link: $href');
        }
      }
      return;
    }

    String localHref = href;
    if (scheme == 'file' && uri != null) {
      try {
        localHref = uri.toFilePath();
      } catch (_) {}
    }
    try {
      localHref = Uri.decodeFull(localHref);
    } catch (_) {}
    localHref = localHref.split('#').first.split('?').first;
    if (localHref.isEmpty) return;

    final String target;
    if (localHref.startsWith('/') ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(localHref)) {
      target = localHref;
    } else {
      target =
          '${File(_currentPath).parent.path}${Platform.pathSeparator}'
          '${localHref.replaceAll('/', Platform.pathSeparator)}';
    }

    final File file = File(target);
    if (!file.existsSync()) {
      if (mounted) {
        await AppPopup.error(context, 'File not found: $localHref');
      }
      return;
    }

    final String name = target
        .split(RegExp(r'[\\/]'))
        .where((String part) => part.isNotEmpty)
        .last;
    if (!mounted) return;
    if (TreeIcons.isImageFile(name)) {
      await showImageViewer(
        context,
        path: target,
        name: name,
        barrierColor: Colors.transparent,
      );
    } else {
      _openLocalPage(target, name);
    }
  }

  Widget _buildImage(
    String source, {
    double? width,
    double? height,
    String? alt,
  }) {
    final String src = source.trim();
    if (src.isEmpty) return _imagePlaceholder(alt, width, height);

    if (src.startsWith('http://') || src.startsWith('https://')) {
      final Uri? uri = Uri.tryParse(src);
      final bool isShield = uri?.host == 'img.shields.io';
      if (isShield) {
        String path = uri!.path;
        if (path.toLowerCase().endsWith('.svg')) {
          path = path.substring(0, path.length - 4);
        }
        if (!path.toLowerCase().endsWith('.png')) path = '$path.png';
        final String pngUrl = uri.replace(path: path).toString();
        final double badgeHeight = height ?? 20;
        return Image.network(
          pngUrl,
          width: width,
          height: badgeHeight,
          fit: BoxFit.contain,
          errorBuilder: (
            BuildContext context,
            Object error,
            StackTrace? stack,
          ) => _imagePlaceholder(alt, width, badgeHeight),
        );
      }
      final bool isSvg = src.toLowerCase().contains('.svg');
      if (isSvg) {
        final double badgeHeight = height ?? 20;
        return SizedBox(
          height: badgeHeight,
          child: SvgPicture.network(
            src,
            width: width,
            height: badgeHeight,
            fit: BoxFit.contain,
            placeholderBuilder: (BuildContext context) =>
                _imagePlaceholder(alt, width, badgeHeight),
          ),
        );
      }
      return Image.network(
        src,
        width: width,
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
            _imagePlaceholder(alt, width, height),
      );
    }

    String localPath;
    if (src.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(src)) {
      localPath = src;
    } else {
      localPath =
          '${File(_currentPath).parent.path}${Platform.pathSeparator}'
          '${src.replaceAll('/', Platform.pathSeparator)}';
    }

    File file = File(localPath);
    if (!file.existsSync() && src.toLowerCase().endsWith('.png')) {
      final File svg = File(
        '${localPath.substring(0, localPath.length - 4)}.svg',
      );
      if (svg.existsSync()) file = svg;
    }
    if (!file.existsSync()) return _imagePlaceholder(alt, width, height);

    if (file.path.toLowerCase().endsWith('.svg')) {
      return SvgPicture.file(
        file,
        width: width,
        height: height,
        fit: BoxFit.contain,
      );
    }
    return Image.file(
      file,
      width: width,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          _imagePlaceholder(alt, width, height),
    );
  }

  Widget _imagePlaceholder(String? alt, double? width, double? height) {
    return Container(
      width: width ?? 90,
      height: height ?? 24,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ThemeService.instance.palette.value.hover,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        alt?.trim().isNotEmpty == true ? alt! : 'image',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          color: ThemeService.instance.palette.value.muted,
        ),
      ),
    );
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAllMapped(
          RegExp(r'&#(\d+);'),
          (Match match) => String.fromCharCode(int.parse(match.group(1)!)),
        );
  }

  List<InlineSpan> _buildInline(String text, {bool bold = false}) {
    final RegExp pattern = RegExp(
      r'(\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\[[^\]]+\]\([^)]+\)|\*[^*]+\*|_[^_]+_)',
    );
    final List<InlineSpan> spans = <InlineSpan>[];
    int start = 0;
    for (final RegExpMatch match in pattern.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      final String token = match.group(0)!;
      if (token.startsWith('**') || token.startsWith('__')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: TextStyle(
              fontFamily: kDiffFontFamily,
              fontFamilyFallback: kDiffFontFallback,
              fontSize: 11.5,
              backgroundColor: ThemeService.instance.palette.value.hover,
              color: ThemeService.instance.palette.value.danger,
            ),
          ),
        );
      } else if (token.startsWith('[')) {
        final int split = token.indexOf('](');
        final int end = token.lastIndexOf(')');
        if (split > 0 && end > split + 2) {
          final String label = token.substring(1, split);
          final String href = token.substring(split + 2, end);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _openLink(href),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: ThemeService.instance.palette.value.accent,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0xFF9DBEF5),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      } else {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    if (bold) {
      return spans.map((InlineSpan span) {
        if (span is WidgetSpan) return span;
        return TextSpan(
          text: span.toPlainText(),
          style: span.style?.copyWith(fontWeight: FontWeight.w700),
        );
      }).toList();
    }
    return spans;
  }
}

class _ViewerPage {
  const _ViewerPage(this.path, this.name);

  final String path;
  final String name;
}

Color get _mdPlain => ThemeService.instance.palette.value.text;
Color get _mdMark => ThemeService.instance.palette.value.muted;
Color get _mdHeading =>
    _mdTone(const Color(0xFF0550AE), const Color(0xFF79B8FF));
Color get _mdTag => _mdTone(const Color(0xFF116329), const Color(0xFF7FD49B));
Color get _mdAttr => _mdTone(ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF8250DF))), const Color(0xFFC3A6F0));
Color get _mdString =>
    _mdTone(const Color(0xFF0A3069), const Color(0xFF9FB0F5));
Color get _mdLinkText =>
    _mdTone(const Color(0xFF0969DA), const Color(0xFF7CB2FF));
Color get _mdLink => ThemeService.instance.palette.value.muted;
Color get _mdCode => _mdTone(const Color(0xFF953800), const Color(0xFFE3A869));
Color get _mdCodeBg => ThemeService.instance.palette.value.surfaceAlt;
Color get _mdEm => _mdTone(const Color(0xFF0A3069), const Color(0xFF9FB0F5));

Color _mdTone(Color light, Color dark) =>
    ThemeService.instance.palette.value.isDark ? dark : light;

TextStyle _mdBaseStyle = TextStyle(
  fontFamily: kMonoFontFamily,
  fontFamilyFallback: kMonoFontFallback,
  fontSize: 11.5,
  height: 1.55,
  color: _mdPlain,
);

enum _SaveChoice { save, discard }

class _SavePromptDialog extends StatelessWidget {
  const _SavePromptDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: ThemeService.instance.palette.value.danger,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(LocalizationService.instance.t('Unsaved changes'),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10),
              Text(
                '"$name" has unsaved changes. Save before closing?',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  _promptButton(
                    context,
                    label: LocalizationService.instance.t('Cancel'),
                    result: null,
                    background: ThemeService.instance.palette.value.surface,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    fontColor: ThemeService.instance.palette.value.text,
                    borderColor: ThemeService.instance.palette.value.border,
                  ),
                  SizedBox(width: 8),
                  _promptButton(
                    context,
                    label: "Don't save",
                    result: _SaveChoice.discard,
                    background: ThemeService.instance.palette.value.surface,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    fontColor: const Color(0xFFA61B1B),
                    borderColor: const Color(0xFFE4C4C4),
                  ),
                  SizedBox(width: 8),
                  _promptButton(
                    context,
                    label: LocalizationService.instance.t('Save'),
                    result: _SaveChoice.save,
                    background: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))),
                    hoverBackground: const Color(0xFF278A3B),
                    fontColor: Colors.white,
                    borderColor: Colors.transparent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _promptButton(
    BuildContext context, {
    required String label,
    required _SaveChoice? result,
    required Color background,
    required Color hoverBackground,
    required Color fontColor,
    required Color borderColor,
  }) {
    return HoverTextButton(
      onPress: () => Navigator.of(context).pop(result),
      str: label,
      width: 92,
      height: 30,
      background: background,
      hoverBackground: hoverBackground,
      fontColor: fontColor,
      hoverFontColor: fontColor,
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      radius: 6,
      border: Border.all(color: borderColor),
    );
  }
}

class _EditController extends TextEditingController {
  _EditController({
    required this.colorOf,
    required CodeLanguage language,
    this.markdownSpanBuilder,
  }) {
    _language = language;
  }

  final Color Function(TokenKind kind) colorOf;

  final List<TextSpan> Function(String text)? markdownSpanBuilder;

  CodeLanguage _language = CodeLanguage.plain;
  CodeLanguage get language => _language;
  set language(CodeLanguage value) {
    if (value == _language) return;
    _language = value;
    _cachedText = null;
    _cachedSpans = null;
  }

  String? _cachedText;
  List<TextSpan>? _cachedSpans;

  static const int _highlightLimit = 200000;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final List<TextSpan>? spans = _resolveSpans();
    if (spans == null) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final TextRange composing = value.composing;
    final bool hasComposing =
        withComposing && composing.isValid && !composing.isCollapsed;
    return TextSpan(
      style: style,
      children: hasComposing ? _withComposing(spans, composing) : spans,
    );
  }

  List<TextSpan> _withComposing(List<TextSpan> spans, TextRange range) {
    final List<TextSpan> result = <TextSpan>[];
    int offset = 0;
    for (final TextSpan span in spans) {
      final String content = span.text ?? '';
      final int start = offset;
      final int end = offset + content.length;
      offset = end;
      if (end <= range.start || start >= range.end) {
        result.add(span);
        continue;
      }
      final int from = range.start - start < 0 ? 0 : range.start - start;
      final int to = range.end - start > content.length
          ? content.length
          : range.end - start;
      if (from > 0) {
        result.add(
          TextSpan(text: content.substring(0, from), style: span.style),
        );
      }
      result.add(
        TextSpan(
          text: content.substring(from, to),
          style: (span.style ?? TextStyle()).copyWith(
            decoration: TextDecoration.underline,
            decorationColor: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))),
          ),
        ),
      );
      if (to < content.length) {
        result.add(TextSpan(text: content.substring(to), style: span.style));
      }
    }
    return result;
  }

  List<TextSpan>? _resolveSpans() {
    final String value = text;
    if (_cachedText == value && _cachedSpans != null) return _cachedSpans;
    if (value.isEmpty) return const <TextSpan>[];

    List<TextSpan>? spans;
    final List<TextSpan> Function(String)? builder = markdownSpanBuilder;
    if (value.length <= _highlightLimit) {
      if (builder != null) {
        spans = builder(value);
      } else {
        spans = <TextSpan>[
          for (final HighlightSpan token in SyntaxHighlighter.highlight(
            value,
            _language,
          ))
            TextSpan(
              text: token.text,
              style: TextStyle(color: colorOf(token.kind)),
            ),
        ];
      }
      if (_flatten(spans) != value) spans = null;
    }

    _cachedText = value;
    _cachedSpans = spans;
    return spans;
  }

  static String _flatten(List<TextSpan> spans) {
    final StringBuffer buffer = StringBuffer();
    for (final TextSpan span in spans) {
      buffer.write(span.text ?? '');
    }
    return buffer.toString();
  }
}
