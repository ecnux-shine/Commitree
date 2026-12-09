import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../core/RepoWatcher.dart';
import '../widgets/BranchDropdown.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

class MoveBranchDialog extends StatefulWidget {
  const MoveBranchDialog({
    super.key,
    required this.commitHash,
    required this.commitLabel,
    required this.currentBranch,
    this.initialBranch,
  });

  final String commitHash;
  final String commitLabel;
  final String? currentBranch;
  final String? initialBranch;

  static Future<String?> show(
    BuildContext context, {
    required String commitHash,
    required String commitLabel,
    required String? currentBranch,
    String? initialBranch,
  }) {
    return showDialog<String?>(
      context: context,
      builder: (BuildContext context) => MoveBranchDialog(
        commitHash: commitHash,
        commitLabel: commitLabel,
        currentBranch: currentBranch,
        initialBranch: initialBranch,
      ),
    );
  }

  @override
  State<MoveBranchDialog> createState() => _MoveBranchDialogState();
}

class _MoveBranchDialogState extends State<MoveBranchDialog> {
  List<String> _branches = const <String>[];
  String _selected = '';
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
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'branch', '--format=%(refname:short)'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      final List<String> branches = result.exitCode == 0
          ? (result.stdout as String)
                .split('\n')
                .map((String line) => line.trim())
                .where(
                  (String line) => line.isNotEmpty && !line.startsWith('('),
                )
                .toList()
          : <String>[];
      final String? preset = widget.initialBranch;
      setState(() {
        _branches = branches;
        _selected = preset != null && branches.contains(preset)
            ? preset
            : (branches.isNotEmpty ? branches.first : '');
        _loading = false;
      });
    } on ProcessException {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canMove => !_loading && _selected.isNotEmpty;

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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Move branch pointer'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('Force a local branch to point at the selected commit.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 18),
              BranchDropdown(
                label: LocalizationService.instance.t('Branch'),
                value: _selected,
                branches: _branches,
                onChanged: (String value) => setState(() => _selected = value),
              ),
              SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: ThemeService.instance.palette.value.surfaceAlt,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: ThemeService.instance.palette.value.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(LocalizationService.instance.t('Move to'),
                      style: TextStyle(
                        fontSize: 11,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '${widget.commitLabel}  (${widget.commitHash.substring(0, widget.commitHash.length > 7 ? 7 : widget.commitHash.length)})',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ],
                ),
              ),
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
                    opacity: _canMove ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !_canMove,
                      child: HoverButton(
                        onPress: () => Navigator.of(context).pop(_selected),
                        text: LocalizationService.instance.t('Move'),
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
