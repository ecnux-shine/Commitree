import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/Fonts.dart';
import '../core/GitGraph.dart';
import '../core/GitTreeLayout.dart';
import '../core/RepoWatcher.dart';
import '../menu/MenuButton.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

enum RebaseAction { pick, squash, fixup, drop }

extension RebaseActionLabel on RebaseAction {
  String get token => switch (this) {
    RebaseAction.pick => 'pick',
    RebaseAction.squash => 'squash',
    RebaseAction.fixup => 'fixup',
    RebaseAction.drop => 'drop',
  };

  String get label => switch (this) {
    RebaseAction.pick => 'Pick',
    RebaseAction.squash => 'Squash',
    RebaseAction.fixup => 'Fixup',
    RebaseAction.drop => 'Drop',
  };

  Color get color => switch (this) {
    RebaseAction.pick => ThemeService.instance.palette.value.accent,
    RebaseAction.squash => ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F))),
    RebaseAction.fixup => const Color(0xFF1F9C93),
    RebaseAction.drop => ThemeService.instance.palette.value.danger,
  };
}

class RebaseCommit {
  const RebaseCommit({
    required this.hash,
    required this.shortHash,
    required this.author,
    required this.date,
    required this.subject,
  });

  final String hash;
  final String shortHash;
  final String author;
  final String date;
  final String subject;
}

class RebaseStep {
  RebaseStep(this.commit, this.action);

  final RebaseCommit commit;
  RebaseAction action;
}

class InteractiveRebasePlan {
  const InteractiveRebasePlan({
    required this.branch,
    required this.base,
    required this.baseLabel,
    required this.steps,
  });

  final String branch;
  final String base;
  final String baseLabel;

  final List<RebaseStep> steps;

  bool get isEmpty => steps.isEmpty;

  int countOf(RebaseAction action) =>
      steps.where((RebaseStep s) => s.action == action).length;

  String get summary {
    final List<String> parts = <String>[];
    for (final RebaseAction action in RebaseAction.values) {
      final int count = countOf(action);
      if (count > 0) parts.add('$count ${action.label.toLowerCase()}');
    }
    return parts.join(' · ');
  }

  String toTodo() {
    final StringBuffer buffer = StringBuffer();
    for (final RebaseStep step in steps) {
      buffer.writeln(
        '${step.action.token} ${step.commit.hash} ${step.commit.subject}',
      );
    }
    return buffer.toString();
  }
}

class InteractiveRebaseDialog extends StatefulWidget {
  const InteractiveRebaseDialog({super.key, this.layout});

  final GitTreeLayout? layout;

  static Future<InteractiveRebasePlan?> show(
    BuildContext context, {
    GitTreeLayout? layout,
  }) {
    return showDialog<InteractiveRebasePlan?>(
      context: context,
      builder: (BuildContext context) =>
          InteractiveRebaseDialog(layout: layout),
    );
  }

  @override
  State<InteractiveRebaseDialog> createState() =>
      _InteractiveRebaseDialogState();
}

class _InteractiveRebaseDialogState extends State<InteractiveRebaseDialog> {
  static const int _maxCommits = 200;

  static const double _listMaxHeight = 360;

  final ScrollController _pickScroll = ScrollController();
  final ScrollController _planScroll = ScrollController();

  String _branch = '';
  List<RebaseCommit> _commits = const <RebaseCommit>[];
  List<RebaseStep> _steps = <RebaseStep>[];
  int? _baseIndex;
  int _step = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pickScroll.dispose();
    _planScroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null || !RepoWatcher.instance.hasGitRepository) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No Git repository is open';
        });
      }
      return;
    }

    try {
      final ProcessResult symbolic = await GitExec.run(
        <String>['-C', root, 'symbolic-ref', '--short', '-q', 'HEAD'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final ProcessResult log = await GitExec.run(
        <String>[
          '-C',
          root,
          'log',
          'HEAD',
          '-n',
          '$_maxCommits',
          '-z',
          '--date=format:%Y-%m-%d',
          '--pretty=format:%H%x1f%h%x1f%an%x1f%ad%x1f%s',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;

      if (log.exitCode != 0) {
        setState(() {
          _loading = false;
          _error = _firstLine(log);
        });
        return;
      }

      final List<RebaseCommit> commits = _parseLog(log.stdout as String);
      setState(() {
        _branch = symbolic.exitCode == 0
            ? (symbolic.stdout as String).trim()
            : 'HEAD';
        _commits = commits;
        _loading = false;
        _error = commits.length < 2
            ? 'Need at least two commits to run an interactive rebase'
            : null;
      });
    } on ProcessException {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Git is not available';
        });
      }
    }
  }

  static List<RebaseCommit> _parseLog(String output) {
    final List<RebaseCommit> commits = <RebaseCommit>[];
    for (final String record in output.split('\u0000')) {
      final String text = record.trim();
      if (text.isEmpty) continue;
      final List<String> parts = text.split('\u001f');
      if (parts.length < 5) continue;
      commits.add(
        RebaseCommit(
          hash: parts[0],
          shortHash: parts[1],
          author: parts[2],
          date: parts[3],
          subject: parts[4],
        ),
      );
    }
    return commits;
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  List<RebaseCommit> get _aboveBase {
    final int? index = _baseIndex;
    if (index == null || index <= 0) return const <RebaseCommit>[];
    return _commits.sublist(0, index).reversed.toList();
  }

  bool get _canNext => !_loading && _error == null && _aboveBase.isNotEmpty;

  String? get _planError {
    if (_steps.isEmpty) return 'Nothing to rebase';
    if (_steps.every((RebaseStep s) => s.action == RebaseAction.drop)) {
      return 'All commits are marked as drop';
    }
    for (int i = 0; i < _steps.length; i++) {
      final RebaseAction action = _steps[i].action;
      if (action != RebaseAction.squash && action != RebaseAction.fixup) {
        continue;
      }
      final bool hasPrevious = _steps
          .take(i)
          .any((RebaseStep s) => s.action != RebaseAction.drop);
      if (!hasPrevious) {
        return 'The first commit cannot be ${action.label.toLowerCase()}';
      }
    }
    return null;
  }

  bool get _canSubmit => _planError == null;

  void _next() {
    if (!_canNext) return;
    setState(() {
      _steps = _aboveBase
          .map((RebaseCommit c) => RebaseStep(c, RebaseAction.pick))
          .toList();
      _step = 1;
    });
  }

  void _back() {
    setState(() {
      _step = 0;
      _steps = <RebaseStep>[];
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final RebaseStep moved = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, moved);
    });
  }

  void _setAction(int index, RebaseAction action) {
    setState(() => _steps[index].action = action);
  }

  void _resetPlan() {
    setState(() {
      for (final RebaseStep step in _steps) {
        step.action = RebaseAction.pick;
      }
    });
  }

  void _submit() {
    if (!_canSubmit) return;
    final int? index = _baseIndex;
    if (index == null) return;
    final RebaseCommit base = _commits[index];
    Navigator.of(context).pop(
      InteractiveRebasePlan(
        branch: _branch,
        base: base.hash,
        baseLabel: '${base.shortHash}  ${base.subject}',
        steps: List<RebaseStep>.unmodifiable(_steps),
      ),
    );
  }

  Color _colorFor(RebaseCommit commit) {
    final GitTreeLayout? layout = widget.layout;
    if (layout == null) return Color(GitGraphPalette.at(0));
    if (layout.colorByHash.containsKey(commit.hash)) {
      return Color(GitGraphPalette.at(layout.colorOf(commit.hash)));
    }
    return Color(GitGraphPalette.at(layout.branchColorOf(_branch) ?? 0));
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
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Interactive rebase'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                _step == 0
                    ? 'Choose the commit to rebase onto.'
                    : 'Reorder commits and pick an action for each of them.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              if (_step == 0) _buildBaseStep() else _buildPlanStep(),
              SizedBox(height: 16),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBaseStep() {
    if (_loading) return _buildSpinner();
    if (_commits.isEmpty) {
      return _buildEmpty('No commits on the current branch');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(LocalizationService.instance.t('Branch'),
              style: TextStyle(
                fontSize: 11,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
            SizedBox(width: 6),
            Text(
              _branch,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ThemeService.instance.palette.value.text,
              ),
            ),
            const Spacer(),
            Text(
              '${_commits.length} commits',
              style: TextStyle(
                fontSize: 10.5,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _listMaxHeight),
          child: Scrollbar(
            controller: _pickScroll,
            child: ListView.separated(
              controller: _pickScroll,
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: _commits.length,
              separatorBuilder: (BuildContext context, int index) => Divider(
                height: 1,
                thickness: 1,
                indent: 24,
                endIndent: 12,
                color: ThemeService.instance.palette.value.border,
              ),
              itemBuilder: (BuildContext context, int index) {
                final RebaseCommit commit = _commits[index];
                return _BaseRow(
                  commit: commit,
                  color: _colorFor(commit),
                  selected: _baseIndex == index,
                  enabled: index > 0,
                  onTap: () => setState(() => _baseIndex = index),
                );
              },
            ),
          ),
        ),
        if (_error != null) ...[SizedBox(height: 10), _buildError(_error!)],
      ],
    );
  }

  Widget _buildPlanStep() {
    final String? planError = _planError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'Onto ${_commits[_baseIndex!].shortHash}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(LocalizationService.instance.t('oldest first · drag to reorder'),
                style: TextStyle(
                  fontSize: 10.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ),
            _LinkText(label: LocalizationService.instance.t('Reset all'), onTap: _resetPlan),
          ],
        ),
        SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _listMaxHeight),
          child: Scrollbar(
            controller: _planScroll,
            child: ReorderableListView.builder(
              scrollController: _planScroll,
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              itemCount: _steps.length,
              onReorderItem: _reorder,
              proxyDecorator: (Widget child, int index, Animation<double> a) =>
                  Material(color: Colors.transparent, child: child),
              itemBuilder: (BuildContext context, int index) {
                final RebaseStep step = _steps[index];
                return _PlanRow(
                  key: ValueKey<String>(step.commit.hash),
                  index: index,
                  step: step,
                  color: _colorFor(step.commit),
                  onAction: (RebaseAction action) => _setAction(index, action),
                );
              },
            ),
          ),
        ),
        SizedBox(height: 8),
        if (planError != null) _buildError(planError),
      ],
    );
  }

  Widget _buildSpinner() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 1.8,
            color: ThemeService.instance.palette.value.accent,
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: ThemeService.instance.palette.value.muted,
        ),
      ),
    );
  }

  Widget _buildError(String message) {
    return Row(
      children: <Widget>[
        Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: ThemeService.instance.palette.value.danger,
        ),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: ThemeService.instance.palette.value.danger,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final bool primaryEnabled = _step == 0 ? _canNext : _canSubmit;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: <Widget>[
        if (_step == 1) ...[
          HoverButton(
            onPress: _back,
            text: LocalizationService.instance.t('Back'),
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
        ],
        HoverButton(
          onPress: () => Navigator.of(context).pop(),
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
          opacity: primaryEnabled ? 1 : 0.45,
          child: IgnorePointer(
            ignoring: !primaryEnabled,
            child: HoverButton(
              onPress: _step == 0 ? _next : _submit,
              text: _step == 0 ? 'Next' : 'Start rebase',
              width: _step == 0 ? 76 : 110,
              height: 30,
              radius: 6,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              background: ThemeService.instance.palette.value.accent,
              hoverBackground: ThemeService.instance.palette.value.accent,
              fontColor: Colors.white,
              hoverFontColor: Colors.white,
              cursor: SystemMouseCursors.basic,
            ),
          ),
        ),
      ],
    );
  }
}

class _LinkText extends StatefulWidget {
  const _LinkText({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Text(
          widget.label,
          style: TextStyle(
            fontSize: 11,
            color: _hovered
                ? ThemeService.instance.palette.value.accent
                : ThemeService.instance.palette.value.muted,
          ),
        ),
      ),
    );
  }
}

class _BaseRow extends StatefulWidget {
  const _BaseRow({
    required this.commit,
    required this.color,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final RebaseCommit commit;
  final Color color;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_BaseRow> createState() => _BaseRowState();
}

class _BaseRowState extends State<_BaseRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onTap : null,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? ThemeService.instance.palette.value.selection
                : (_hovered && enabled
                      ? ThemeService.instance.palette.value.hover
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 5),
                decoration: BoxDecoration(
                  color: enabled
                      ? widget.color
                      : ThemeService.instance.palette.value.muted.withValues(
                          alpha: 0.6,
                        ),
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.commit.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: enabled
                            ? ThemeService.instance.palette.value.text
                            : ThemeService.instance.palette.value.muted,
                      ),
                    ),
                    SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Text(
                          widget.commit.shortHash,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: enabled
                                ? ThemeService.instance.palette.value.accent
                                : ThemeService.instance.palette.value.muted,
                            fontFamily: kMonoFontFamily,
                            fontFamilyFallback: kMonoFontFallback,
                          ),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.commit.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ThemeService.instance.palette.value.muted,
                            ),
                          ),
                        ),
                        Text(
                          widget.commit.date,
                          style: TextStyle(
                            fontSize: 10,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      ],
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

class _PlanRow extends StatefulWidget {
  const _PlanRow({
    super.key,
    required this.index,
    required this.step,
    required this.color,
    required this.onAction,
  });

  final int index;
  final RebaseStep step;
  final Color color;
  final ValueChanged<RebaseAction> onAction;

  @override
  State<_PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<_PlanRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final RebaseStep step = widget.step;
    final bool dropped = step.action == RebaseAction.drop;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
        decoration: BoxDecoration(
          color: _hovered
              ? ThemeService.instance.palette.value.hover
              : ThemeService.instance.palette.value.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: ThemeService.instance.palette.value.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            ReorderableDragStartListener(
              index: widget.index,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  size: 15,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dropped
                    ? ThemeService.instance.palette.value.muted.withValues(
                        alpha: 0.6,
                      )
                    : widget.color,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    step.commit.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: dropped
                          ? ThemeService.instance.palette.value.muted
                          : ThemeService.instance.palette.value.text,
                      decoration: dropped ? TextDecoration.lineThrough : null,
                      decorationColor:
                          ThemeService.instance.palette.value.muted,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    step.commit.shortHash,
                    style: TextStyle(
                      fontSize: 10,
                      color: dropped
                          ? ThemeService.instance.palette.value.muted
                          : ThemeService.instance.palette.value.accent,
                      fontFamily: kMonoFontFamily,
                      fontFamilyFallback: kMonoFontFallback,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 8),
            MenuButton(
              height: 24,
              width: 86,
              radius: 5,
              fontSize: 11,
              text: step.action.label,
              alignment: MenuButtonAlignment.center,
              fontColor: step.action.color,
              hoverFontColor: step.action.color,
              background: ThemeService.instance.palette.value.surface,
              border: Border.all(
                color: ThemeService.instance.palette.value.border,
              ),
              menu: ToolsMenu(
                width: 118,
                children: <Widget>[
                  for (final RebaseAction action in RebaseAction.values)
                    ToolButton(
                      onPress: () => widget.onAction(action),
                      text: action.label,
                      fontSize: 12,
                      fontColor: action.color,
                      hoverFontColor: action.color,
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
