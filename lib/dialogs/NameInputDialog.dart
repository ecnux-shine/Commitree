import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../widgets/HoverButton.dart';
import '../widgets/InputBox.dart';

class NameInputDialog extends StatefulWidget {
  const NameInputDialog({
    super.key,
    required this.title,
    required this.hintText,
    this.initialText = '',
    this.confirmLabel = 'OK',
  });

  final String title;
  final String hintText;
  final String initialText;
  final String confirmLabel;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String hintText,
    String initialText = '',
    String confirmLabel = 'OK',
  }) {
    return showDialog<String?>(
      context: context,
      builder: (BuildContext context) => NameInputDialog(
        title: title,
        hintText: hintText,
        initialText: initialText,
        confirmLabel: confirmLabel,
      ),
    );
  }

  @override
  State<NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState extends State<NameInputDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _canSubmit = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialText;
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialText.length,
    );
    _canSubmit = widget.initialText.trim().isNotEmpty;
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
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 16),
              InputBox(
                controller: _controller,
                autofocus: true,
                height: 38,
                hintText: widget.hintText,
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
                textInputAction: TextInputAction.done,
                onChanged: (String value) {
                  final bool enabled = value.trim().isNotEmpty;
                  if (enabled != _canSubmit) {
                    setState(() => _canSubmit = enabled);
                  }
                },
                onSubmitted: (_) => _submit(),
                textStyle: TextStyle(
                  fontSize: 12.5,
                  color: ThemeService.instance.palette.value.text,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                fillColor: ThemeService.instance.palette.value.surface,
                enabledBorderColor: ThemeService.instance.palette.value.border,
                focusColor: ThemeService.instance.palette.value.accent,
                borderRadius: 6,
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
                        text: widget.confirmLabel,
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
