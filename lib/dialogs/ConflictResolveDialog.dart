import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../core/AppPopup.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

enum ConflictChoice { ours, theirs, both }

class _ConflictHunk {
  _ConflictHunk({required this.ours, required this.theirs});

  final String ours;
  final String theirs;
  ConflictChoice choice = ConflictChoice.both;

  String get resolved {
    switch (choice) {
      case ConflictChoice.ours:
        return ours;
      case ConflictChoice.theirs:
        return theirs;
      case ConflictChoice.both:
        if (ours.isEmpty) return theirs;
        if (theirs.isEmpty) return ours;
        return '$ours${ours.endsWith('\n') ? '' : '\n'}$theirs';
    }
  }
}

class ConflictResolveDialog extends StatefulWidget {
  const ConflictResolveDialog({
    super.key,
    required this.rootPath,
    required this.path,
  });

  final String rootPath;
  final String path;

  static Future<bool> show(
    BuildContext context, {
    required String rootPath,
    required String path,
  }) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          ConflictResolveDialog(rootPath: rootPath, path: path),
    );
    return saved ?? false;
  }

  @override
  State<ConflictResolveDialog> createState() => _ConflictResolveDialogState();
}

class _ConflictResolveDialogState extends State<ConflictResolveDialog> {
  final TextEditingController _controller = TextEditingController();
  final List<_ConflictHunk> _hunks = <_ConflictHunk>[];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _manualEdit = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final String absolute =
          '${widget.rootPath}${Platform.pathSeparator}'
          '${widget.path.replaceAll('/', Platform.pathSeparator)}';
      final File file = File(absolute);
      if (!file.existsSync()) {
        final String ours = await _stageContent('2');
        final String theirs = await _stageContent('3');
        if (!mounted) return;
        _hunks.add(_ConflictHunk(ours: ours, theirs: theirs));
        _originalContent =
            '<<<<<<< ours\n$ours\n=======\n$theirs\n>>>>>>> theirs\n';
        _controller.text = _buildResolved();
      } else {
        final String content = await file.readAsString();
        _originalContent = content;
        _parse(content);
        _controller.text = _buildResolved();
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to read conflict: $e';
        _loading = false;
      });
    }
  }

  Future<String> _stageContent(String stage) async {
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', widget.rootPath, 'show', ':$stage:${widget.path}'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      return result.exitCode == 0 ? (result.stdout as String) : '';
    } on ProcessException {
      return '';
    }
  }

  void _parse(String content) {
    const String startMarker = '<<<<<<<';
    const String midMarker = '=======';
    const String endMarker = '>>>>>>>';
    final List<String> lines = content.split('\n');
    final StringBuffer plain = StringBuffer();
    int i = 0;
    while (i < lines.length) {
      final String line = lines[i];
      if (line.startsWith(startMarker)) {
        final StringBuffer ours = StringBuffer();
        final StringBuffer theirs = StringBuffer();
        bool inTheirs = false;
        bool closed = false;
        i++;
        while (i < lines.length) {
          final String current = lines[i];
          if (current.startsWith(midMarker)) {
            inTheirs = true;
          } else if (current.startsWith(endMarker)) {
            closed = true;
            i++;
            break;
          } else if (inTheirs) {
            if (theirs.isNotEmpty) theirs.writeln();
            theirs.write(current);
          } else {
            if (ours.isNotEmpty) ours.writeln();
            ours.write(current);
          }
          i++;
        }
        if (closed) {
          _hunks.add(
            _ConflictHunk(ours: ours.toString(), theirs: theirs.toString()),
          );
          continue;
        }
        plain.writeln(line);
        continue;
      }
      plain.writeln(line);
      i++;
    }
  }

  String _buildResolved() {
    if (_manualEdit) return _controller.text;
    if (_hunks.isEmpty) {
      return _controller.text;
    }
    final String original = _originalContent ?? '';
    final StringBuffer result = StringBuffer();
    final List<String> lines = original.split('\n');
    int hunkIndex = 0;
    int i = 0;
    while (i < lines.length) {
      final String line = lines[i];
      if (!line.startsWith('<<<<<<<') || hunkIndex >= _hunks.length) {
        result.writeln(line);
        i++;
        continue;
      }
      while (i < lines.length && !lines[i].startsWith('>>>>>>>')) {
        i++;
      }
      if (i < lines.length) i++;
      final String resolved = _hunks[hunkIndex].resolved;
      result.write(resolved);
      if (!resolved.endsWith('\n')) result.writeln();
      hunkIndex++;
    }
    return result.toString();
  }

  String? _originalContent;

  void _applyAll(ConflictChoice choice) {
    if (_manualEdit) {
      setState(() => _manualEdit = false);
    }
    setState(() {
      for (final _ConflictHunk hunk in _hunks) {
        hunk.choice = choice;
      }
      _controller.text = _buildResolved();
    });
  }

  void _onHunkChanged(int index, ConflictChoice choice) {
    setState(() {
      _hunks[index].choice = choice;
      _manualEdit = false;
      _controller.text = _buildResolved();
    });
  }

  Future<void> _save() async {
    final String content = _controller.text;
    if (content.contains('<<<<<<<') ||
        content.contains('=======') ||
        content.contains('>>>>>>>')) {
      if (!mounted) return;
      final bool proceed = await AppPopup.confirm(
        context,
        title: LocalizationService.instance.t('Unresolved markers'),
        message:
            LocalizationService.instance.t('The content still contains conflict markers. Save anyway?'),
        confirmLabel: LocalizationService.instance.t('Save anyway'),
      );
      if (!proceed || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      final String absolute =
          '${widget.rootPath}${Platform.pathSeparator}'
          '${widget.path.replaceAll('/', Platform.pathSeparator)}';
      await File(absolute).writeAsString(content);
      final ProcessResult add = await GitExec.run(
        <String>['-C', widget.rootPath, 'add', '--', widget.path],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (add.exitCode != 0) {
        setState(() {
          _saving = false;
          _error = (add.stderr as String).trim().isEmpty
              ? (add.stdout as String).trim()
              : (add.stderr as String).trim();
        });
        return;
      }
      Navigator.of(context).pop(true);
    } on FileSystemException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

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
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(LocalizationService.instance.t('Resolve conflict'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: ThemeService.instance.palette.value.muted,
                    ),
                    splashRadius: 16,
                  ),
                ],
              ),
              SizedBox(height: 2),
              Text(
                widget.path,
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 12),
              if (_loading)
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else ...[
                Row(
                  children: <Widget>[
                    Text(
                      '${_hunks.length} conflict block(s)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                    const Spacer(),
                    _SmallButton(
                      label: LocalizationService.instance.t('All ours'),
                      onTap: () => _applyAll(ConflictChoice.ours),
                    ),
                    SizedBox(width: 6),
                    _SmallButton(
                      label: LocalizationService.instance.t('All theirs'),
                      onTap: () => _applyAll(ConflictChoice.theirs),
                    ),
                    SizedBox(width: 6),
                    _SmallButton(
                      label: LocalizationService.instance.t('All both'),
                      onTap: () => _applyAll(ConflictChoice.both),
                    ),
                  ],
                ),
                SizedBox(height: 10),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        width: 230,
                        child: _hunks.isEmpty
                            ? Center(
                                child: Text(LocalizationService.instance.t('No conflict markers found.\nEdit the content on the right.'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: ThemeService
                                        .instance
                                        .palette
                                        .value
                                        .muted,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: _hunks.length,
                                itemBuilder: (BuildContext context, int index) {
                                  final _ConflictHunk hunk = _hunks[index];
                                  return _HunkCard(
                                    index: index + 1,
                                    hunk: hunk,
                                    onChanged: (ConflictChoice r) =>
                                        _onHunkChanged(index, r),
                                  );
                                },
                              ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(LocalizationService.instance.t('Result (editable)'),
                              style: TextStyle(
                                fontSize: 11,
                                color:
                                    ThemeService.instance.palette.value.muted,
                              ),
                            ),
                            SizedBox(height: 5),
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                maxLines: null,
                                expands: true,
                                onChanged: (_) => _manualEdit = true,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  fontFamily: 'monospace',
                                  color:
                                      ThemeService.instance.palette.value.text,
                                ),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: ThemeService
                                      .instance
                                      .palette
                                      .value
                                      .surface,
                                  contentPadding: const EdgeInsets.all(8),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                      color: ThemeService
                                          .instance
                                          .palette
                                          .value
                                          .border,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                      color: ThemeService
                                          .instance
                                          .palette
                                          .value
                                          .accent,
                                    ),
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
              ],
              if (_error != null) ...[
                SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 11.5, color: ThemeService.instance.palette.value.danger),
                ),
              ],
              SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  HoverButton(
                    onPress: () => Navigator.of(context).pop(false),
                    text: LocalizationService.instance.t('Cancel'),
                    width: 76,
                    height: 30,
                    radius: 6,
                    fontSize: 12,
                    fontColor: ThemeService.instance.palette.value.muted,
                    hoverFontColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    cursor: SystemMouseCursors.basic,
                  ),
                  SizedBox(width: 8),
                  Opacity(
                    opacity: _loading || _saving ? 0.45 : 1,
                    child: IgnorePointer(
                      ignoring: _loading || _saving,
                      child: HoverButton(
                        onPress: _save,
                        text: LocalizationService.instance.t('Mark resolved'),
                        width: 110,
                        height: 30,
                        radius: 6,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        background: ThemeService.instance.palette.value.accent,
                        hoverBackground:
                            ThemeService.instance.palette.value.accent,
                        fontColor: Colors.white,
                        hoverFontColor: Colors.white,
                        cursor: SystemMouseCursors.basic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallButton extends StatefulWidget {
  const _SmallButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_SmallButton> createState() => _SmallButtonState();
}

class _SmallButtonState extends State<_SmallButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.hover
                : ThemeService.instance.palette.value.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: ThemeService.instance.palette.value.border,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 11,
              color: ThemeService.instance.palette.value.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _HunkCard extends StatelessWidget {
  const _HunkCard({
    required this.index,
    required this.hunk,
    required this.onChanged,
  });

  final int index;
  final _ConflictHunk hunk;
  final ValueChanged<ConflictChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: ThemeService.instance.palette.value.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ThemeService.instance.palette.value.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Conflict $index',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ThemeService.instance.palette.value.text,
            ),
          ),
          SizedBox(height: 6),
          Row(
            children: <Widget>[
              _ChoiceChip(
                label: LocalizationService.instance.t('Ours'),
                selected: hunk.choice == ConflictChoice.ours,
                onTap: () => onChanged(ConflictChoice.ours),
              ),
              SizedBox(width: 5),
              _ChoiceChip(
                label: LocalizationService.instance.t('Theirs'),
                selected: hunk.choice == ConflictChoice.theirs,
                onTap: () => onChanged(ConflictChoice.theirs),
              ),
              SizedBox(width: 5),
              _ChoiceChip(
                label: LocalizationService.instance.t('Both'),
                selected: hunk.choice == ConflictChoice.both,
                onTap: () => onChanged(ConflictChoice.both),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatefulWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ChoiceChip> createState() => _ChoiceChipState();
}

class _ChoiceChipState extends State<_ChoiceChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected
                ? ThemeService.instance.palette.value.selection
                : (_hovered
                      ? ThemeService.instance.palette.value.hover
                      : ThemeService.instance.palette.value.surface),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: widget.selected
                  ? ThemeService.instance.palette.value.accent
                  : ThemeService.instance.palette.value.border,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 10.5,
              color: widget.selected
                  ? ThemeService.instance.palette.value.accent
                  : ThemeService.instance.palette.value.muted,
            ),
          ),
        ),
      ),
    );
  }
}
