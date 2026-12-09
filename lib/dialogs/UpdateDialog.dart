import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/AboutInfo.dart';
import '../core/AppSettings.dart';
import '../widgets/HoverButton.dart';

Future<void> showUpdateDialog(BuildContext context, AboutInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    builder: (_) => _UpdateDialog(info: info),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.info});

  final AboutInfo info;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  AppPalette get _p => ThemeService.instance.palette.value;
  Color get _text => _p.text;
  Color get _muted => _p.muted;
  static Color _accent = ThemeService.instance.palette.value.accent;

  Future<void> _openReleases() async {
    final String tag = widget.info.tag ?? '';
    final String url = tag.isEmpty
        ? AboutInfo.releasesUrl
        : '${AboutInfo.releasesUrl}/tag/${Uri.encodeComponent(tag)}';
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', <String>['/c', 'start', '', url]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[url]);
      } else {
        await Process.start('xdg-open', <String>[url]);
      }
    } catch (_) {
    }
  }

  @override
  Widget build(BuildContext context) {
    final String tag = widget.info.tag ?? '';
    final String notes = widget.info.notes.trim().isEmpty
        ? 'No release notes were provided for this version.'
        : widget.info.notes.trim();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Container(
          decoration: BoxDecoration(
            color: ThemeService.instance.palette.value.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: ThemeService.instance.palette.value.selection,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.system_update_alt_rounded,
                        size: 21,
                        color: _accent,
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(LocalizationService.instance.t('Update available'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _text,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '$tag  ·  current ${AboutInfo.currentVersion}',
                            style: TextStyle(fontSize: 11.5, color: _muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
              Divider(
                height: 1,
                color: ThemeService.instance.palette.value.border,
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
                  child: SelectableText(
                    notes,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.65,
                      color: ThemeService.instance.palette.value.text,
                    ),
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: ThemeService.instance.palette.value.border,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    HoverButton(
                      onPress: () => Navigator.of(context).pop(),
                      text: LocalizationService.instance.t('Got it'),
                      width: 76,
                      height: 30,
                      radius: 6,
                      fontSize: 11.5,
                      fontColor: _text,
                      hoverFontColor: _text,
                      background: ThemeService.instance.palette.value.surface,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      border: Border.all(
                        color: ThemeService.instance.palette.value.border,
                      ),
                      cursor: SystemMouseCursors.click,
                    ),
                    SizedBox(width: 8),
                    HoverButton(
                      onPress: () async {
                        if (tag.isNotEmpty) {
                          await AppSettings.instance.skipVersion(tag);
                        }
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      text: LocalizationService.instance.t('Skip this version'),
                      width: 124,
                      height: 30,
                      radius: 6,
                      fontSize: 11.5,
                      fontColor: _muted,
                      hoverFontColor: _text,
                      background: ThemeService.instance.palette.value.surface,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      border: Border.all(
                        color: ThemeService.instance.palette.value.border,
                      ),
                      cursor: SystemMouseCursors.click,
                    ),
                    SizedBox(width: 8),
                    HoverButton(
                      onPress: () async {
                        await _openReleases();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      text: LocalizationService.instance.t('Update now'),
                      width: 104,
                      height: 30,
                      radius: 6,
                      fontSize: 11.5,
                      fontColor: Colors.white,
                      hoverFontColor: Colors.white,
                      background: _accent,
                      hoverBackground:
                          ThemeService.instance.palette.value.accent,
                      cursor: SystemMouseCursors.click,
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
