import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../widgets/HoverButton.dart';
import '../widgets/InputBox.dart';

class EditCommitMessageDialog extends StatefulWidget {
  const EditCommitMessageDialog({
    super.key,
    required this.commitLabel,
    required this.initialMessage,
  });

  final String commitLabel;
  final String initialMessage;

  static Future<String?> show(
    BuildContext context, {
    required String commitLabel,
    required String initialMessage,
  }) {
    return showDialog<String?>(
      context: context,
      builder: (BuildContext context) => EditCommitMessageDialog(
        commitLabel: commitLabel,
        initialMessage: initialMessage,
      ),
    );
  }

  @override
  State<EditCommitMessageDialog> createState() =>
      _EditCommitMessageDialogState();
}

class _EditCommitMessageDialogState extends State<EditCommitMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialMessage.trimRight(),
  );
  bool _canSave = false;

  @override
  void initState() {
    super.initState();
    _canSave = _controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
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
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Edit commit message'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                widget.commitLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 14),
              InputBox(
                controller: _controller,
                autofocus: true,
                height: 140,
                expands: true,
                minLines: null,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                textAlignVertical: TextAlignVertical.top,
                hintText: LocalizationService.instance.t('Commit message'),
                hintStyle: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
                onChanged: (String value) {
                  final bool canSave = value.trim().isNotEmpty;
                  if (canSave != _canSave) setState(() => _canSave = canSave);
                },
                textStyle: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: ThemeService.instance.palette.value.text,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 7,
                ),
                fillColor: ThemeService.instance.palette.value.surface,
                enabledFillColor: ThemeService.instance.palette.value.surface,
                hoverFillColor: ThemeService.instance.palette.value.surfaceAlt,
                focusFillColor: ThemeService.instance.palette.value.surface,
                enabledBorderColor: ThemeService.instance.palette.value.border,
                hoverBorderColor: ThemeService.instance.palette.value.border,
                focusColor: ThemeService.instance.palette.value.accent,
                focusedBorderWidth: 1.2,
                borderRadius: 6,
              ),
              SizedBox(height: 10),
              Text(LocalizationService.instance.t('First line becomes the title; leave a blank line before the body.'),
                style: TextStyle(
                  fontSize: 10.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 14),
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
                    opacity: _canSave ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !_canSave,
                      child: HoverButton(
                        onPress: _submit,
                        text: LocalizationService.instance.t('Save'),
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
