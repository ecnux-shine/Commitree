import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../widgets/InputBox.dart';

class TagRequest {
  const TagRequest({required this.name, this.message});

  final String name;
  final String? message;
}

class CreateTagDialog extends StatefulWidget {
  const CreateTagDialog({
    super.key,
    required this.commitLabel,
    this.initialName = '',
  });

  final String commitLabel;
  final String initialName;

  static Future<TagRequest?> show(
    BuildContext context, {
    required String commitLabel,
    String initialName = '',
  }) {
    return showDialog<TagRequest?>(
      context: context,
      builder: (BuildContext context) =>
          CreateTagDialog(commitLabel: commitLabel, initialName: initialName),
    );
  }

  @override
  State<CreateTagDialog> createState() => _CreateTagDialogState();
}

class _CreateTagDialogState extends State<CreateTagDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialName,
  );
  final TextEditingController _messageController = TextEditingController();
  bool _withMessage = false;
  bool _canCreate = false;

  @override
  void initState() {
    super.initState();
    _canCreate = _nameController.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    final String name = _nameController.text.trim();
    if (name.isEmpty) return;
    final String message = _messageController.text.trim();
    Navigator.of(context).pop(
      TagRequest(
        name: name,
        message: _withMessage && message.isNotEmpty ? message : null,
      ),
    );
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
              Text(LocalizationService.instance.t('New tag'),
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
                controller: _nameController,
                autofocus: true,
                height: 38,
                hintText: LocalizationService.instance.t('Tag name'),
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
                textInputAction: TextInputAction.done,
                onChanged: (String value) {
                  final bool canCreate = value.trim().isNotEmpty;
                  if (canCreate != _canCreate) {
                    setState(() => _canCreate = canCreate);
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
              SizedBox(height: 12),
              Row(
                children: <Widget>[
                  HoverCheckButton(
                    value: _withMessage
                        ? CheckState.checked
                        : CheckState.unchecked,
                    size: 14,
                    radius: 3.5,
                    uncheckedBorderColor: ThemeService.instance.palette.value.border,
                    uncheckedHoverBorderColor:
                        ThemeService.instance.palette.value.accent,
                    uncheckedHoverBorderWidth: 1,
                    checkedBorderColor:
                        ThemeService.instance.palette.value.accent,
                    checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
                    checkedBackgroundColor:
                        ThemeService.instance.palette.value.accent,
                    checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
                    checkIconSize: 9,
                    mouseCursor: SystemMouseCursors.basic,
                    onChanged: (CheckState value) {
                      setState(
                        () => _withMessage = value == CheckState.checked,
                      );
                    },
                  ),
                  SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _withMessage = !_withMessage),
                    child: Text(LocalizationService.instance.t('Add a message'),
                      style: TextStyle(
                        fontSize: 12,
                        color: _withMessage
                            ? ThemeService.instance.palette.value.text
                            : ThemeService.instance.palette.value.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (_withMessage) ...[
                SizedBox(height: 8),
                InputBox(
                  controller: _messageController,
                  height: 84,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textAlignVertical: TextAlignVertical.top,
                  hintText: LocalizationService.instance.t('Tag message'),
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: ThemeService.instance.palette.value.muted,
                  ),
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
                  enabledBorderColor:
                      ThemeService.instance.palette.value.border,
                  hoverBorderColor: ThemeService.instance.palette.value.border,
                  focusColor: ThemeService.instance.palette.value.accent,
                  focusedBorderWidth: 1.2,
                  borderRadius: 6,
                ),
              ],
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
                    opacity: _canCreate ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !_canCreate,
                      child: HoverButton(
                        onPress: _submit,
                        text: LocalizationService.instance.t('Create'),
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
