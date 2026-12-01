import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/RepoWatcher.dart';
import '../widgets/BranchDropdown.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

enum BranchOperation { merge, rebase }

class MergeSelection {
  const MergeSelection({
    required this.source,
    required this.target,
    this.operation = BranchOperation.merge,
  });

  final String source;
  final String target;
  final BranchOperation operation;
}

class MergeBranchDialog extends StatefulWidget {
  const MergeBranchDialog({
    super.key,
    this.operation = BranchOperation.merge,
    this.initialSource,
    this.initialTarget,
  });

  final BranchOperation operation;

  final String? initialSource;
  final String? initialTarget;

  static Future<MergeSelection?> show(
    BuildContext context, {
    BranchOperation operation = BranchOperation.merge,
    String? source,
    String? target,
  }) {
    return showDialog<MergeSelection?>(
      context: context,
      builder: (BuildContext context) => MergeBranchDialog(
        operation: operation,
        initialSource: source,
        initialTarget: target,
      ),
    );
  }

  @override
  State<MergeBranchDialog> createState() => _MergeBranchDialogState();
}

class _MergeBranchDialogState extends State<MergeBranchDialog> {
  List<String> _branches = const <String>[];
  String _source = '';
  String _target = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null || !RepoWatcher.instance.hasGitRepository) {
      if (mounted) setState(() => _loading = false);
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
          : 'HEAD';
      if (current == 'HEAD' && !branches.contains('HEAD')) {
        branches.insert(0, 'HEAD');
      }
      final String main = branches.contains('main')
          ? 'main'
          : (branches.contains('master')
                ? 'master'
                : (branches.isNotEmpty ? branches.first : ''));

      setState(() {
        _branches = branches;
        final String? presetSource = widget.initialSource;
        final String? presetTarget = widget.initialTarget;
        _source = presetSource != null && branches.contains(presetSource)
            ? presetSource
            : current;
        _target = presetTarget != null && branches.contains(presetTarget)
            ? presetTarget
            : main;
        _loading = false;
      });
    } on ProcessException {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _isRebase => widget.operation == BranchOperation.rebase;

  String get _verb => _isRebase ? 'rebase' : 'merge';

  String get _verbTitle => _isRebase ? 'Rebase' : 'Merge';

  String? get _hint {
    if (_loading) return null;
    if (_branches.isEmpty) return 'No branches available';
    if (_source == 'HEAD') return 'Cannot $_verb from a detached HEAD';
    if (_source == _target) return 'Cannot $_verb a branch into itself';
    return null;
  }

  bool get _canMerge => !_loading && _hint == null;

  void _submit() {
    if (!_canMerge) return;
    Navigator.of(context).pop(
      MergeSelection(
        source: _source,
        target: _target,
        operation: widget.operation,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? hint = _hint;
    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _isRebase ? 'Rebase branch' : 'Merge branch',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                _isRebase
                    ? 'Replay one branch on top of another.'
                    : 'Merge one branch into another.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: BranchDropdown(
                      label: _isRebase ? 'Branch' : 'From',
                      value: _source,
                      branches: _branches,
                      onChanged: (String value) =>
                          setState(() => _source = value),
                    ),
                  ),
                  SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: SvgPicture.asset(
                      'res/icons/chevron-right.svg',
                      width: 16,
                      height: 16,
                      colorFilter: ColorFilter.mode(
                        ThemeService.instance.palette.value.accent,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: BranchDropdown(
                      label: _isRebase ? 'Onto' : 'Into',
                      value: _target,
                      branches: _branches,
                      onChanged: (String value) =>
                          setState(() => _target = value),
                    ),
                  ),
                ],
              ),
              if (hint != null) ...[
                SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 14,
                      color: ThemeService.instance.palette.value.danger,
                    ),
                    SizedBox(width: 6),
                    Text(
                      hint,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ThemeService.instance.palette.value.danger,
                      ),
                    ),
                  ],
                ),
              ],
              SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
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
                    opacity: _canMerge ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !_canMerge,
                      child: HoverButton(
                        onPress: _submit,
                        text: _verbTitle,
                        width: 76,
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
