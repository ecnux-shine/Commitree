import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/Fonts.dart';
import '../core/GitGraph.dart';
import '../core/GitTreeLayout.dart';
import '../core/RepoWatcher.dart';
import '../widgets/BranchDropdown.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

class CherryPickCommit {
  const CherryPickCommit({
    required this.hash,
    required this.shortHash,
    required this.author,
    required this.date,
    required this.subject,
    required this.index,
    required this.isMerge,
    this.refs = const <String>[],
  });

  final String hash;
  final String shortHash;
  final String author;
  final String date;
  final String subject;

  final int index;

  final bool isMerge;

  final List<String> refs;

  bool get selectable => !isMerge;
}

class CherryPickRequest {
  const CherryPickRequest({required this.branch, required this.commits});

  final String branch;
  final List<CherryPickCommit> commits;
}

class CherryPickDialog extends StatefulWidget {
  const CherryPickDialog({super.key, required this.currentBranch, this.layout});

  final String currentBranch;

  final GitTreeLayout? layout;

  static Future<CherryPickRequest?> show(
    BuildContext context, {
    required String currentBranch,
    GitTreeLayout? layout,
  }) {
    return showDialog<CherryPickRequest?>(
      context: context,
      builder: (BuildContext context) =>
          CherryPickDialog(currentBranch: currentBranch, layout: layout),
    );
  }

  @override
  State<CherryPickDialog> createState() => _CherryPickDialogState();
}

class _CherryPickDialogState extends State<CherryPickDialog> {
  static const int _maxCommits = 300;

  static const double _listMaxHeight = 360;

  final ScrollController _scrollController = ScrollController();

  List<String> _branches = const <String>[];

  String _branch = '';
  int _step = 0;
  bool _loading = true;
  bool _loadingCommits = false;
  String? _error;
  List<CherryPickCommit> _commits = const <CherryPickCommit>[];
  final Set<String> _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadBranches() async {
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
      final ProcessResult branchResult = await GitExec.run(
        <String>['-C', root, 'branch', '--format=%(refname:short)'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final ProcessResult symbolicResult = await GitExec.run(
        <String>['-C', root, 'symbolic-ref', '--short', '-q', 'HEAD'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;

      final List<String> branches = branchResult.exitCode == 0
          ? (branchResult.stdout as String)
                .split('\n')
                .map((String line) => line.trim())
                .where(
                  (String line) => line.isNotEmpty && !line.startsWith('('),
                )
                .toList()
          : <String>[];
      final String current = symbolicResult.exitCode == 0
          ? (symbolicResult.stdout as String).trim()
          : widget.currentBranch;

      setState(() {
        _branches = branches;
        _branch = branches.contains(current)
            ? current
            : (widget.currentBranch.isNotEmpty
                  ? widget.currentBranch
                  : (branches.isNotEmpty ? branches.first : ''));
        _loading = false;
        _error = branches.isEmpty ? 'No branches available' : null;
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

  Future<void> _loadCommits() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() {
      _loadingCommits = true;
      _error = null;
      _commits = const <CherryPickCommit>[];
      _selected.clear();
    });

    try {
      final ProcessResult log = await GitExec.run(
        <String>[
          '-C',
          root,
          'log',
          '--all',
          '--topo-order',
          '-n',
          '$_maxCommits',
          '-z',
          '--date=format:%Y-%m-%d',
          '--pretty=format:%H%x1f%h%x1f%an%x1f%ad%x1f%P%x1f%D%x1f%s',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;

      if (log.exitCode != 0) {
        setState(() {
          _loadingCommits = false;
          _error = _firstLine(log);
        });
        return;
      }

      setState(() {
        _commits = _parseLog(log.stdout as String);
        _loadingCommits = false;
        _error = _commits.isEmpty ? 'No commits in this repository' : null;
      });
    } on ProcessException {
      if (mounted) {
        setState(() {
          _loadingCommits = false;
          _error = 'Git is not available';
        });
      }
    }
  }

  static List<CherryPickCommit> _parseLog(String output) {
    final List<CherryPickCommit> commits = <CherryPickCommit>[];
    int index = 0;
    for (final String record in output.split('\u0000')) {
      final String text = record.trim();
      if (text.isEmpty) continue;
      final List<String> parts = text.split('\u001f');
      if (parts.length < 7) continue;
      final String parents = parts[4].trim();
      commits.add(
        CherryPickCommit(
          hash: parts[0],
          shortHash: parts[1],
          author: parts[2],
          date: parts[3],
          subject: parts[6],
          index: index++,
          isMerge: parents.contains(' '),
          refs: _parseRefs(parts[5]),
        ),
      );
    }
    return commits;
  }

  static List<String> _parseRefs(String decorated) {
    final List<String> refs = <String>[];
    for (final String part in decorated.split(',')) {
      String ref = part.trim();
      if (ref.isEmpty) continue;
      if (ref.startsWith('HEAD -> ')) ref = ref.substring(8).trim();
      if (ref.isEmpty || ref == 'HEAD') continue;
      if (ref.startsWith('tag: ') || ref.contains('/')) continue;
      if (!refs.contains(ref)) refs.add(ref);
    }
    return refs;
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  bool get _canNext => !_loading && _error == null && _branch.isNotEmpty;

  bool get _canSubmit => _selected.isNotEmpty;

  void _next() {
    if (!_canNext) return;
    setState(() => _step = 1);
    _loadCommits();
  }

  void _back() {
    setState(() {
      _step = 0;
      _commits = const <CherryPickCommit>[];
      _selected.clear();
      _error = null;
    });
  }

  void _toggle(CherryPickCommit commit) {
    if (!commit.selectable) return;
    setState(() {
      if (!_selected.remove(commit.hash)) _selected.add(commit.hash);
    });
  }

  void _toggleAll() {
    final List<CherryPickCommit> selectable = _commits
        .where((CherryPickCommit c) => c.selectable)
        .toList();
    setState(() {
      if (_selected.length == selectable.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(selectable.map((CherryPickCommit c) => c.hash));
      }
    });
  }

  void _submit() {
    if (!_canSubmit) return;
    final List<CherryPickCommit> picked =
        _commits
            .where((CherryPickCommit c) => _selected.contains(c.hash))
            .toList()
          ..sort(
            (CherryPickCommit a, CherryPickCommit b) =>
                b.index.compareTo(a.index),
          );
    Navigator.of(context)
        .pop(CherryPickRequest(branch: _branch, commits: picked));
  }

  Color _colorFor(CherryPickCommit commit) {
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
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Cherry pick'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                _step == 0
                    ? 'Choose the branch to switch to (git checkout).'
                    : 'Pick commits to cherry-pick onto "$_branch".',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              if (_step == 0) _buildBranchStep() else _buildCommitStep(),
              SizedBox(height: 16),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBranchStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BranchDropdown(
          label: LocalizationService.instance.t('Branch'),
          value: _branch,
          branches: _branches,
          onChanged: (String value) => setState(() => _branch = value),
        ),
        SizedBox(height: 12),
        Row(
          children: <Widget>[
            Icon(
              Icons.arrow_forward_rounded,
              size: 13,
              color: ThemeService.instance.palette.value.muted,
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'HEAD will switch to "$_branch", then you pick commits from '
                'the whole tree.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[SizedBox(height: 10), _buildError(_error!)],
      ],
    );
  }

  Widget _buildCommitStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(LocalizationService.instance.t('Commits'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ThemeService.instance.palette.value.text,
              ),
            ),
            SizedBox(width: 6),
            Text(
              '${_commits.length}',
              style: TextStyle(
                fontSize: 11,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
            const Spacer(),
            if (_commits.any((CherryPickCommit c) => c.selectable))
              _LinkText(
                label:
                    _selected.length ==
                        _commits
                            .where((CherryPickCommit c) => c.selectable)
                            .length
                    ? 'Clear all'
                    : 'Select all',
                onTap: _toggleAll,
              ),
            SizedBox(width: 10),
            Text(
              '${_selected.length} selected',
              style: TextStyle(
                fontSize: 11,
                color: ThemeService.instance.palette.value.accent,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _listMaxHeight),
          child: _buildCommitList(),
        ),
        if (_error != null) ...[SizedBox(height: 10), _buildError(_error!)],
      ],
    );
  }

  Widget _buildCommitList() {
    if (_loadingCommits) {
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
    if (_commits.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 30),
        child: Text(LocalizationService.instance.t('No commits available'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
      );
    }

    return Scrollbar(
      controller: _scrollController,
      child: ListView.separated(
        controller: _scrollController,
        shrinkWrap: true,
        padding: const EdgeInsets.only(top: 2, bottom: 4),
        itemCount: _commits.length,
        separatorBuilder: (BuildContext context, int index) => Divider(
          height: 1,
          thickness: 1,
          indent: 24,
          endIndent: 12,
          color: ThemeService.instance.palette.value.border,
        ),
        itemBuilder: (BuildContext context, int index) {
          final CherryPickCommit commit = _commits[index];
          return _CherryPickRow(
            commit: commit,
            color: _colorFor(commit),
            selected: _selected.contains(commit.hash),
            onTap: () => _toggle(commit),
          );
        },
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
              text: _step == 0 ? 'Next' : 'Cherry pick',
              width: _step == 0 ? 76 : 100,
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

class _CherryPickRow extends StatefulWidget {
  const _CherryPickRow({
    required this.commit,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final CherryPickCommit commit;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CherryPickRow> createState() => _CherryPickRowState();
}

class _CherryPickRowState extends State<_CherryPickRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final CherryPickCommit commit = widget.commit;
    final bool enabled = commit.selectable;
    final Color subjectColor = enabled
        ? ThemeService.instance.palette.value.text
        : ThemeService.instance.palette.value.muted;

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
                width: 13,
                height: 13,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: widget.selected
                      ? ThemeService.instance.palette.value.accent
                      : ThemeService.instance.palette.value.surface,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: widget.selected
                        ? ThemeService.instance.palette.value.accent
                        : (enabled
                              ? ThemeService.instance.palette.value.muted
                                    .withValues(alpha: 0.6)
                              : ThemeService.instance.palette.value.border),
                  ),
                ),
                child: widget.selected
                    ? Icon(Icons.check_rounded, size: 10, color: Colors.white)
                    : null,
              ),
              SizedBox(width: 9),
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 4),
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
                      commit.subject,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                        color: subjectColor,
                      ),
                    ),
                    SizedBox(height: 5),
                    Row(
                      children: <Widget>[
                        Text(
                          commit.shortHash,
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
                        if (commit.refs.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  ThemeService.instance.palette.value.selection,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              commit.refs.first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                color:
                                    ThemeService.instance.palette.value.accent,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            commit.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ThemeService.instance.palette.value.muted,
                            ),
                          ),
                        ),
                        if (commit.isMerge) ...[
                          SizedBox(width: 6),
                          Text(
                            'merge',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: ThemeService.instance.palette.value.muted,
                            ),
                          ),
                        ],
                        SizedBox(width: 6),
                        Text(
                          commit.date,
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
