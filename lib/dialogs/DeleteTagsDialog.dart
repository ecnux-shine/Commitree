import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';

class DeleteTagsDialog extends StatefulWidget {
  const DeleteTagsDialog({super.key, required this.tags});

  final List<String> tags;

  static Future<List<String>?> show(
    BuildContext context, {
    required List<String> tags,
  }) {
    return showDialog<List<String>?>(
      context: context,
      builder: (BuildContext context) => DeleteTagsDialog(tags: tags),
    );
  }

  @override
  State<DeleteTagsDialog> createState() => _DeleteTagsDialogState();
}

class _DeleteTagsDialogState extends State<DeleteTagsDialog> {
  final Set<int> _selected = <int>{};

  AppPalette get _p => ThemeService.instance.palette.value;

  void _toggle(int index) {
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
  }

  void _submit() {
    final List<String> picked = <String>[
      for (int i = 0; i < widget.tags.length; i++)
        if (_selected.contains(i)) widget.tags[i],
    ];
    if (picked.isEmpty) return;
    Navigator.of(context).pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    final bool canDelete = _selected.isNotEmpty;
    return Dialog(
      backgroundColor: _p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                LocalizationService.instance.t('Delete tags'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _p.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                LocalizationService.instance.t(
                  'Selected tags are removed locally. The commits are kept.',
                ),
                style: TextStyle(fontSize: 11.5, color: _p.muted),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (int i = 0; i < widget.tags.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: HoverCheckButton(
                            value: _selected.contains(i)
                                ? CheckState.checked
                                : CheckState.unchecked,
                            text: widget.tags[i],
                            size: 14,
                            radius: 3.5,
                            textSpacing: 8,
                            textStyle: TextStyle(
                              fontSize: 12.5,
                              color: _p.text,
                            ),
                            uncheckedBorderColor: _p.border,
                            uncheckedHoverBorderColor: _p.accent,
                            uncheckedHoverBorderWidth: 1,
                            checkedBorderColor: _p.accent,
                            checkedHoverBorderColor: _p.accent,
                            checkedBackgroundColor: _p.accent,
                            checkedHoverBackgroundColor: _p.accent,
                            checkIconSize: 9,
                            mouseCursor: SystemMouseCursors.basic,
                            onChanged: (CheckState value) => _toggle(i),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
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
                    fontColor: _p.muted,
                    hoverFontColor: _p.text,
                    hoverBackground: _p.hover,
                    cursor: SystemMouseCursors.basic,
                  ),
                  const SizedBox(width: 8),
                  Opacity(
                    opacity: canDelete ? 1 : 0.45,
                    child: IgnorePointer(
                      ignoring: !canDelete,
                      child: HoverButton(
                        onPress: _submit,
                        text: LocalizationService.instance.t('Delete'),
                        width: 76,
                        height: 30,
                        radius: 6,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        background: _p.accent,
                        hoverBackground: _p.accent,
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
