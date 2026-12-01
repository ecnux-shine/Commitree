import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/PushSettings.dart';
import '../core/ThemeService.dart';
import '../widgets/HoverButton.dart';
import '../widgets/InputBox.dart';

class PushSettingsDialog extends StatefulWidget {
  const PushSettingsDialog({
    super.key,
    required this.currentBranch,
    required this.initialTarget,
    required this.remote,
  });

  final String currentBranch;
  final String initialTarget;
  final String? remote;

  static Future<String?> show(
    BuildContext context, {
    required String currentBranch,
    required String initialTarget,
    String? remote,
  }) {
    return showDialog<String>(
      context: context,
      builder: (BuildContext context) => PushSettingsDialog(
        currentBranch: currentBranch,
        initialTarget: initialTarget,
        remote: remote,
      ),
    );
  }

  @override
  State<PushSettingsDialog> createState() => _PushSettingsDialogState();
}

class _PushSettingsDialogState extends State<PushSettingsDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTarget,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _target {
    final String value = _controller.text.trim();
    return value.isEmpty ? widget.currentBranch : value;
  }

  bool get _followsBranch => _target == widget.currentBranch;

  void _submit() {
    Navigator.of(context).pop(_target);
  }

  void _followCurrent() {
    _controller.text = widget.currentBranch;
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    String t(String key) => LocalizationService.instance.t(key);
    final String remoteLabel = widget.remote ?? 'the remote';
    return Dialog(
      backgroundColor: palette.surface,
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
                t('Push settings'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                '${t('Choose the branch to push to')} $remoteLabel.',
                style: TextStyle(fontSize: 11.5, color: palette.muted),
              ),
              SizedBox(height: 14),
              Text(
                t('Target branch'),
                style: TextStyle(fontSize: 11, color: palette.muted),
              ),
              SizedBox(height: 5),
              InputBox(
                controller: _controller,
                autofocus: true,
                height: 38,
                hintText: widget.currentBranch,
                hintStyle: TextStyle(fontSize: 12.5, color: palette.muted),
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                textStyle: TextStyle(fontSize: 12.5, color: palette.text),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                fillColor: palette.surfaceAlt,
                enabledBorderColor: palette.border,
                focusColor: palette.accent,
                borderRadius: 6,
              ),
              SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _followsBranch
                          ? 'Follows the current branch (${widget.currentBranch}) '
                                'and stays in sync when you switch branches.'
                          : 'Always pushes to "$_target". If $remoteLabel has no '
                                'such branch, it will be created.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: _followsBranch ? palette.muted : palette.danger,
                      ),
                    ),
                  ),
                  if (!_followsBranch) ...[
                    SizedBox(width: 8),
                    _LinkText(label: t('Follow branch'), onTap: _followCurrent),
                  ],
                ],
              ),
              SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  HoverButton(
                    onPress: () => Navigator.of(context).pop(),
                    text: t('Cancel'),
                    width: 76,
                    height: 30,
                    radius: 6,
                    fontSize: 12,
                    fontColor: palette.muted,
                    hoverFontColor: palette.text,
                    hoverBackground: palette.hover,
                    cursor: SystemMouseCursors.basic,
                  ),
                  SizedBox(width: 8),
                  HoverButton(
                    onPress: _submit,
                    text: t('Save'),
                    width: 76,
                    height: 30,
                    radius: 6,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    background: palette.accent,
                    hoverBackground: palette.accent,
                    fontColor: Colors.white,
                    hoverFontColor: Colors.white,
                    cursor: SystemMouseCursors.basic,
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

Future<void> showPushSettingsDialog(
  BuildContext context, {
  required String root,
}) async {
  final String current = await PushSettings.currentBranch(root) ?? 'HEAD';
  final String remote = await PushSettings.primaryRemote(root) ?? 'origin';
  if (!context.mounted) return;
  final String? target = await PushSettingsDialog.show(
    context,
    currentBranch: current,
    initialTarget: PushSettings.effectiveTarget(current),
    remote: remote,
  );
  if (target == null) return;
  PushSettings.setTarget(target == current ? null : target);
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
            fontSize: 10.5,
            color: _hovered
                ? ThemeService.instance.palette.value.accent
                : ThemeService.instance.palette.value.muted,
            decoration: TextDecoration.underline,
            decorationColor: _hovered
                ? ThemeService.instance.palette.value.accent
                : ThemeService.instance.palette.value.border,
          ),
        ),
      ),
    );
  }
}
