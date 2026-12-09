import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../core/RepoWatcher.dart';
import '../widgets/HoverButton.dart';
import '../core/GitExec.dart';

class CommitAmendDialog extends StatefulWidget {
  const CommitAmendDialog({super.key, required this.initialMessage});

  final String initialMessage;

  static Future<String?> show(
    BuildContext context, {
    required String initialMessage,
  }) {
    return showDialog<String?>(
      context: context,
      builder: (BuildContext context) =>
          CommitAmendDialog(initialMessage: initialMessage),
    );
  }

  @override
  State<CommitAmendDialog> createState() => _CommitAmendDialogState();
}

class _CommitAmendDialogState extends State<CommitAmendDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _canSubmit = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialMessage;
    _canSubmit = widget.initialMessage.trim().isNotEmpty;
    _controller.addListener(() {
      final bool enabled = _controller.text.trim().isNotEmpty;
      if (enabled != _canSubmit) setState(() => _canSubmit = enabled);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String message = _controller.text.trim();
    if (message.isEmpty) return;
    Navigator.of(context).pop(message);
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
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Amend last commit'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('The message below is taken from the previous commit.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              TextField(
                controller: _controller,
                autofocus: true,
                maxLines: 5,
                minLines: 3,
                cursorColor: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043))),
                style: TextStyle(
                  fontSize: 12.5,
                  color: ThemeService.instance.palette.value.text,
                ),
                decoration: InputDecoration(
                  hintText: LocalizationService.instance.t('Commit message'),
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: ThemeService.instance.palette.value.muted,
                  ),
                  filled: true,
                  fillColor: ThemeService.instance.palette.value.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                      color: ThemeService.instance.palette.value.border,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(
                      color: ThemeService.instance.palette.value.accent,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16),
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
                    opacity: _canSubmit ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !_canSubmit,
                      child: HoverButton(
                        onPress: _submit,
                        text: LocalizationService.instance.t('Amend'),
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

Future<String> loadLastCommitMessage() async {
  final String? root = RepoWatcher.instance.rootPath;
  if (root == null) return '';
  try {
    final ProcessResult result = await GitExec.run(
      <String>['-C', root, 'log', '-1', '--pretty=%B'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return '';
    return (result.stdout as String).trim();
  } on ProcessException {
    return '';
  }
}
