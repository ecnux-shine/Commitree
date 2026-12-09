import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

import 'package:flutter_svg/flutter_svg.dart';

import '../core/Fonts.dart';
import '../widgets/HoverButton.dart';
import '../core/TreeIcons.dart';
import '../core/GitExec.dart';
import '../core/Localization.dart';

Future<void> showDiffDialog(
  BuildContext context, {
  required String rootPath,
  required String path,
  required String status,
  String? commit,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => _DiffDialog(
      rootPath: rootPath,
      path: path,
      status: status,
      commit: commit,
    ),
  );
}

class _DiffDialog extends StatefulWidget {
  final String rootPath;
  final String path;
  final String status;
  final String? commit;

  const _DiffDialog({
    required this.rootPath,
    required this.path,
    required this.status,
    this.commit,
  });

  @override
  State<_DiffDialog> createState() => _DiffDialogState();
}

class _DiffDialogState extends State<_DiffDialog> {
  late final Future<String> _diff;
  final ScrollController _scrollController = ScrollController();

  bool _split = false;
  bool _splitHover = false;

  @override
  void initState() {
    super.initState();
    _diff = _loadDiff();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<String> _loadDiff() async {
    final String? commit = widget.commit;
    if (commit != null) {
      final bool hasParent = await _hasParent(commit);
      final String? commitDiff = hasParent
          ? await _runGit(<String>[
              'diff',
              '--no-color',
              '--unified=3',
              '$commit^1',
              commit,
              '--',
              widget.path,
            ])
          : await _runGit(<String>[
              'show',
              '--no-color',
              '--unified=3',
              '--format=',
              commit,
              '--',
              widget.path,
            ]);
      if (commitDiff != null) return commitDiff;
      return 'No changes in this commit for this file.\n';
    }

    final String? headDiff = await _runGit(<String>[
      'diff',
      '--no-color',
      '--unified=3',
      'HEAD',
      '--',
      widget.path,
    ]);
    if (headDiff != null) return headDiff;

    final String? cachedDiff = await _runGit(<String>[
      'diff',
      '--no-color',
      '--unified=3',
      '--cached',
      '--',
      widget.path,
    ]);
    if (cachedDiff != null) return cachedDiff;

    final String? worktreeDiff = await _runGit(<String>[
      'diff',
      '--no-color',
      '--unified=3',
      '--',
      widget.path,
    ]);
    if (worktreeDiff != null) return worktreeDiff;

    return _addedFileDiff();
  }

  Future<bool> _hasParent(String commit) async {
    try {
      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          widget.rootPath,
          'rev-parse',
          '--verify',
          '--quiet',
          '$commit^1',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      return result.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  Future<String?> _runGit(List<String> arguments) async {
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', widget.rootPath, ...arguments],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) return null;
      final String output = (result.stdout as String).trimRight();
      return output.isEmpty ? null : '$output\n';
    } on ProcessException {
      return null;
    }
  }

  Future<String> _addedFileDiff() async {
    final File file = File('${widget.rootPath}/${widget.path}');
    if (!await file.exists()) {
      return 'No changes to display.\n';
    }

    final List<int> bytes = await file.readAsBytes();
    const int maxBytes = 200000;
    final List<int> visible = bytes.length > maxBytes
        ? bytes.sublist(0, maxBytes)
        : bytes;
    if (visible.contains(0)) {
      return 'Binary file — preview is not available.\n';
    }

    final String content = utf8.decode(visible, allowMalformed: true);
    final List<String> lines = content.split('\n');
    final StringBuffer buffer = StringBuffer()
      ..writeln('--- /dev/null')
      ..writeln('+++ b/${widget.path}')
      ..writeln('@@ -0,0 +1,${lines.length} @@');
    for (final String line in lines) {
      buffer.writeln('+$line');
    }
    if (bytes.length > maxBytes) {
      buffer.writeln('... (file truncated)');
    }
    return buffer.toString();
  }

  Future<void> _close() async {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 820,
        height: 560,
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
            _buildHeader(),
            Divider(
              height: 1,
              thickness: 1,
              color: ThemeService.instance.palette.value.border,
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 8),
        child: Row(
          children: [
            TreeIcons.file(widget.path),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.path,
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
            _buildSplitToggle(),
            SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: ThemeService.instance.palette.value.hover,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                widget.status,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ),
            SizedBox(width: 6),
            HoverIconButton(
              onPress: _close,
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

  Widget _buildBody() {
    return FutureBuilder<String>(
      future: _diff,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Unable to load diff.\n${snapshot.error}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: ThemeService.instance.palette.value.danger,
              ),
            ),
          );
        }

        final String diff = snapshot.data ?? '';
        if (diff.trim().isEmpty) {
          return Center(
            child: Text(LocalizationService.instance.t('No changes to display.'),
              style: TextStyle(
                fontSize: 12,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
          );
        }

        return _split ? _buildSplitView(diff) : _buildDiffList(diff);
      },
    );
  }

  Widget _buildSplitToggle() {
    final bool active = _split;
    final Color iconColor = active
        ? ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043)))
        : ThemeService.instance.palette.value.muted;
    return Tooltip(
      message: active ? 'Unified view' : 'Split view',
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_splitHover) setState(() => _splitHover = true);
        },
        onExit: (_) {
          if (_splitHover) setState(() => _splitHover = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _split = !_split),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? _lineBg(
                      ThemeService.instance.palette.value.tint(
                        const Color(0xFFE9F6EE),
                      ),
                    )
                  : (_splitHover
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
                'res/icons/split-screen.svg',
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

  Widget _buildSplitView(String diff) {
    final List<_DiffLine> lines = _parseDiff(diff);
    final List<_SplitRow> rows = <_SplitRow>[];
    final List<_DiffLine> pendingDeletes = <_DiffLine>[];

    void flushDeletes() {
      for (final _DiffLine line in pendingDeletes) {
        rows.add(_SplitRow(left: line));
      }
      pendingDeletes.clear();
    }

    for (final _DiffLine line in lines) {
      if (line.marker == '-') {
        pendingDeletes.add(line);
        continue;
      }
      if (line.marker == '+') {
        if (pendingDeletes.isNotEmpty) {
          rows.add(_SplitRow(left: pendingDeletes.removeAt(0), right: line));
        } else {
          rows.add(_SplitRow(right: line));
        }
        continue;
      }
      flushDeletes();
      if (line.marker == ' ') {
        rows.add(_SplitRow(left: line, right: line));
      } else {
        rows.add(_SplitRow(header: line));
      }
    }
    flushDeletes();

    if (rows.isEmpty) {
      return Center(
        child: Text(LocalizationService.instance.t('No changes to display.'),
          style: TextStyle(
            fontSize: 12,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
      );
    }

    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: rows.length,
        itemBuilder: (context, index) => _buildSplitRow(rows[index]),
      ),
    );
  }

  Widget _buildSplitRow(_SplitRow row) {
    if (row.header != null) {
      final _DiffLineTheme theme = _lineTheme(row.header!);
      return Container(
        width: double.infinity,
        color: theme.background,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Text(
          row.header!.text,
          style: TextStyle(
            fontFamily: kDiffFontFamily,
            fontFamilyFallback: kDiffFontFallback,
            fontSize: 11,
            height: 1.5,
            color: theme.foreground,
          ),
        ),
      );
    }

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _splitCellBackground(row.left),
                    border: Border(
                      right: BorderSide(
                        color: ThemeService.instance.palette.value.border,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Container(color: _splitCellBackground(row.right)),
              ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _buildSplitCell(row.left, deleted: true)),
            Expanded(child: _buildSplitCell(row.right, deleted: false)),
          ],
        ),
      ],
    );
  }

  static Color _lineBg(Color light) {
    final AppPalette palette = ThemeService.instance.palette.value;
    if (!palette.isDark) return light;
    return Color.alphaBlend(light.withValues(alpha: 0.16), palette.surface);
  }

  Color _splitCellBackground(_DiffLine? line) {
    if (line == null) return ThemeService.instance.palette.value.surfaceAlt;
    if (line.marker == '-') return _lineBg(const Color(0xFFFDECEC));
    if (line.marker == '+') return _lineBg(const Color(0xFFE6F4EA));
    return Colors.transparent;
  }

  Widget _buildSplitCell(_DiffLine? line, {required bool deleted}) {
    final AppPalette palette = ThemeService.instance.palette.value;
    Color foreground = palette.text;
    if (line?.marker == '-') {
      foreground = palette.onTint(const Color(0xFFA61B1B));
    } else if (line?.marker == '+') {
      foreground = palette.onTint(const Color(0xFF1E6B3A));
    }

    final int? number = deleted ? line?.oldNumber : line?.newNumber;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 34,
            child: Text(
              number?.toString() ?? '',
              textAlign: TextAlign.right,
              softWrap: false,
              style: TextStyle(
                fontFamily: kDiffFontFamily,
                fontFamilyFallback: kDiffFontFallback,
                fontSize: 10.5,
                height: 1.55,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              (line?.text ?? '').isEmpty ? ' ' : line!.text,
              softWrap: true,
              style: TextStyle(
                fontFamily: kDiffFontFamily,
                fontFamilyFallback: kDiffFontFallback,
                fontSize: 11.5,
                height: 1.45,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiffList(String diff) {
    final List<_DiffLine> lines = _parseDiff(diff);

    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: lines.length,
        itemBuilder: (context, index) {
          final _DiffLine line = lines[index];
          final _DiffLineTheme theme = _lineTheme(line);
          return Container(
            width: double.infinity,
            color: theme.background,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 72,
                  padding: const EdgeInsets.only(top: 2, right: 5),
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: Color(0x141F2329))),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _buildLineNumber(line.oldNumber),
                      SizedBox(width: 2),
                      _buildLineNumber(line.newNumber),
                      SizedBox(width: 4),
                      SizedBox(
                        width: 9,
                        child: Text(
                          line.marker ?? '',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: kDiffFontFamily,
                            fontFamilyFallback: kDiffFontFallback,
                            fontSize: 10.5,
                            height: 1.55,
                            fontWeight: FontWeight.w700,
                            color: _markerColor(line.marker),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: SelectableText(
                    line.text.isEmpty ? ' ' : line.text,
                    style: TextStyle(
                      fontFamily: kDiffFontFamily,
                      fontFamilyFallback: kDiffFontFallback,
                      fontSize: 11.5,
                      height: 1.45,
                      color: theme.foreground,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLineNumber(int? number) {
    return SizedBox(
      width: 25,
      child: Text(
        number?.toString() ?? '',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        textAlign: TextAlign.right,
        style: TextStyle(
          fontFamily: kDiffFontFamily,
          fontFamilyFallback: kDiffFontFallback,
          fontSize: 9.5,
          height: 1.55,
          fontWeight: FontWeight.w400,
          color: ThemeService.instance.palette.value.muted,
        ),
      ),
    );
  }

  Color _markerColor(String? marker) {
    if (marker == '+') return ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2F855A)));
    if (marker == '-') return ThemeService.instance.palette.value.danger;
    return ThemeService.instance.palette.value.muted;
  }

  List<_DiffLine> _parseDiff(String diff) {
    final List<String> rawLines = diff.split('\n');
    if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
      rawLines.removeLast();
    }

    final RegExp hunkPattern = RegExp(
      r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@',
    );
    final List<_DiffLine> result = <_DiffLine>[];
    int? oldLine;
    int? newLine;
    bool inHunk = false;

    for (final String text in rawLines) {
      if (text.startsWith('@@')) {
        final RegExpMatch? match = hunkPattern.firstMatch(text);
        oldLine = int.tryParse(match?.group(1) ?? '');
        newLine = int.tryParse(match?.group(2) ?? '');
        inHunk = oldLine != null && newLine != null;
        result.add(_DiffLine(text: text));
        continue;
      }

      if (!inHunk) {
        result.add(_DiffLine(text: text));
        continue;
      }

      if (text.startsWith('+')) {
        result.add(
          _DiffLine(text: text.substring(1), marker: '+', newNumber: newLine),
        );
        if (newLine != null) newLine = newLine + 1;
      } else if (text.startsWith('-')) {
        result.add(
          _DiffLine(text: text.substring(1), marker: '-', oldNumber: oldLine),
        );
        if (oldLine != null) oldLine = oldLine + 1;
      } else if (text.startsWith(' ')) {
        result.add(
          _DiffLine(
            text: text.substring(1),
            marker: ' ',
            oldNumber: oldLine,
            newNumber: newLine,
          ),
        );
        if (oldLine != null) oldLine = oldLine + 1;
        if (newLine != null) newLine = newLine + 1;
      } else {
        result.add(_DiffLine(text: text));
      }
    }
    return result;
  }

  _DiffLineTheme _lineTheme(_DiffLine line) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final Color text = palette.text;
    if (line.marker == '+') {
      return _DiffLineTheme(
        background: _lineBg(const Color(0xFFE6F4EA)),
        foreground: Color.alphaBlend(
          const Color(0xFF1E6B3A).withValues(alpha: palette.isDark ? 0.15 : 0),
          palette.isDark ? const Color(0xFF7FD49B) : const Color(0xFF1E6B3A),
        ),
      );
    }
    if (line.marker == '-') {
      return _DiffLineTheme(
        background: _lineBg(const Color(0xFFFDECEC)),
        foreground: Color.alphaBlend(
          const Color(0xFFA61B1B).withValues(alpha: palette.isDark ? 0.15 : 0),
          palette.isDark ? const Color(0xFFF09A9A) : const Color(0xFFA61B1B),
        ),
      );
    }
    if (line.marker != null) {
      return _DiffLineTheme(foreground: text);
    }
    if (line.text.startsWith('+++') || line.text.startsWith('---')) {
      return _DiffLineTheme(
        background: palette.surfaceAlt,
        foreground: palette.isDark
            ? const Color(0xFF9FB0F5)
            : ThemeService.instance.palette.value.accent,
      );
    }
    if (line.text.startsWith('@@')) {
      return _DiffLineTheme(
        background: _lineBg(const Color(0xFFF0E9FC)),
        foreground: palette.isDark
            ? const Color(0xFFC3A6F0)
            : ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF6B46C1))),
      );
    }
    if (line.text.startsWith('diff --git') ||
        line.text.startsWith('index ') ||
        line.text.startsWith('\\') ||
        line.text.startsWith('new file mode') ||
        line.text.startsWith('deleted file mode') ||
        line.text.startsWith('similarity index') ||
        line.text.startsWith('rename from') ||
        line.text.startsWith('rename to')) {
      return _DiffLineTheme(
        background: palette.surfaceAlt,
        foreground: palette.muted,
      );
    }
    return _DiffLineTheme(foreground: text);
  }
}

class _DiffLine {
  const _DiffLine({
    required this.text,
    this.oldNumber,
    this.newNumber,
    this.marker,
  });

  final String text;
  final int? oldNumber;
  final int? newNumber;
  final String? marker;
}

class _DiffLineTheme {
  const _DiffLineTheme({this.background, required this.foreground});

  final Color? background;
  final Color foreground;
}

class _SplitRow {
  final _DiffLine? left;
  final _DiffLine? right;
  final _DiffLine? header;

  const _SplitRow({this.left, this.right, this.header});
}
