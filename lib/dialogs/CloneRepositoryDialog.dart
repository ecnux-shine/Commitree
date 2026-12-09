import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/AppPopup.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../widgets/InputBox.dart';

class CloneRepositoryRequest {
  final String url;
  final String parentDirectory;
  final String remoteName;

  const CloneRepositoryRequest({
    required this.url,
    required this.parentDirectory,
    required this.remoteName,
  });
}

String cloneDirectoryName(String url) {
  String value = url.trim();
  while (value.endsWith('/') || value.endsWith('\\')) {
    value = value.substring(0, value.length - 1);
  }

  int split = value.lastIndexOf(RegExp(r'[/\\]'));
  if (split < 0) split = value.lastIndexOf(':');
  String name = split >= 0 ? value.substring(split + 1) : value;

  if (name.toLowerCase().endsWith('.git')) {
    name = name.substring(0, name.length - 4);
  }
  name = name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
  if (name.isEmpty || name == '.' || name == '..') return 'repository';
  return name;
}

Future<CloneRepositoryRequest?> showCloneRepositoryDialog(
  BuildContext context,
) {
  return showDialog<CloneRepositoryRequest>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => const _CloneRepositoryDialog(),
  );
}

class _CloneRepositoryDialog extends StatefulWidget {
  const _CloneRepositoryDialog();

  @override
  State<_CloneRepositoryDialog> createState() => _CloneRepositoryDialogState();
}

class _CloneRepositoryDialogState extends State<_CloneRepositoryDialog> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _directoryController = TextEditingController();
  final TextEditingController _remoteController = TextEditingController(
    text: 'origin',
  );

  bool _customRemote = false;
  bool _picking = false;

  bool get _canClone {
    final String url = _urlController.text.trim();
    final String directory = _directoryController.text.trim();
    final String remote = _remoteController.text.trim();
    return !_picking &&
        url.isNotEmpty &&
        directory.isNotEmpty &&
        (!_customRemote || remote.isNotEmpty);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _directoryController.dispose();
    _remoteController.dispose();
    super.dispose();
  }

  Future<void> _pickDirectory() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final String? directory = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select parent directory',
      );
      if (!mounted) return;
      if (directory != null && directory.isNotEmpty) {
        _directoryController.text = directory;
      }
    } catch (_) {
      if (mounted) {
        AppPopup.error(context, 'Unable to select a directory');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _submit() {
    if (!_canClone) return;
    Navigator.of(context).pop(
      CloneRepositoryRequest(
        url: _urlController.text.trim(),
        parentDirectory: _directoryController.text.trim(),
        remoteName: _customRemote ? _remoteController.text.trim() : 'origin',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String url = _urlController.text.trim();
    final String name = cloneDirectoryName(url);
    final String parent = _directoryController.text.trim();

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(LocalizationService.instance.t('Clone Repository'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ),
                  HoverIconButton(
                    onPress: () => Navigator.of(context).pop(),
                    width: 28,
                    height: 28,
                    svgPath: 'res/icons/close.svg',
                    svgWidth: 13,
                    svgHeight: 13,
                    svgColor: ThemeService.instance.palette.value.muted,
                    hoverSvgColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    radius: 5,
                  ),
                ],
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('Clone a remote repository into a new folder.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              _label('Repository URL'),
              SizedBox(height: 6),
              _input(
                controller: _urlController,
                hint: 'https://github.com/user/repository.git',
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(height: 12),
              _label('Parent directory'),
              SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _input(
                      controller: _directoryController,
                      hint: 'Select a folder',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  SizedBox(width: 8),
                  SizedBox(
                    width: 74,
                    height: 38,
                    child: HoverTextButton(
                      onPress: _pickDirectory,
                      str: LocalizationService.instance.t('Browse'),
                      height: 38,
                      background: ThemeService.instance.palette.value.hover,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      border: Border.all(
                        color: ThemeService.instance.palette.value.border,
                      ),
                      fontColor: ThemeService.instance.palette.value.text,
                      hoverFontColor: ThemeService.instance.palette.value.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      radius: 6,
                    ),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: parent.isEmpty || url.isEmpty
                    ? SizedBox(width: double.infinity, height: 0)
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Will clone into: $parent${Platform.pathSeparator}$name',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      ),
              ),
              SizedBox(height: 14),
              Row(
                children: [
                  HoverCheckButton(
                    value: _customRemote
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
                    onChanged: (_) {
                      setState(() => _customRemote = !_customRemote);
                    },
                  ),
                  SizedBox(width: 9),
                  GestureDetector(
                    onTap: () => setState(() => _customRemote = !_customRemote),
                    child: Text(LocalizationService.instance.t('Use a custom remote name'),
                      style: TextStyle(
                        fontSize: 12,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ),
                ],
              ),
              ClipRect(
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _customRemote
                      ? Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _label('Remote name'),
                              SizedBox(height: 6),
                              _input(
                                controller: _remoteController,
                                hint: 'origin',
                                onChanged: (_) => setState(() {}),
                              ),
                            ],
                          ),
                        )
                      : SizedBox(width: double.infinity, height: 0),
                ),
              ),
              SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 76,
                    height: 30,
                    child: HoverTextButton(
                      onPress: () => Navigator.of(context).pop(),
                      str: LocalizationService.instance.t('Cancel'),
                      height: 30,
                      background: ThemeService.instance.palette.value.hover,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      border: Border.all(
                        color: ThemeService.instance.palette.value.border,
                      ),
                      fontColor: ThemeService.instance.palette.value.text,
                      hoverFontColor: ThemeService.instance.palette.value.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      radius: 6,
                    ),
                  ),
                  SizedBox(width: 8),
                  IgnorePointer(
                    ignoring: !_canClone,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _canClone ? 1 : 0.45,
                      child: SizedBox(
                        width: 76,
                        height: 30,
                        child: HoverTextButton(
                          onPress: _submit,
                          str: LocalizationService.instance.t('Clone'),
                          height: 30,
                          background:
                              ThemeService.instance.palette.value.accent,
                          hoverBackground:
                              ThemeService.instance.palette.value.accent,
                          fontColor: Colors.white,
                          hoverFontColor: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          radius: 6,
                        ),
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

  Widget _label(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: ThemeService.instance.palette.value.text,
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String hint,
    bool autofocus = false,
    ValueChanged<String>? onChanged,
  }) {
    return InputBox(
      controller: controller,
      autofocus: autofocus,
      height: 38,
      hintText: hint,
      onChanged: onChanged,
      textStyle: TextStyle(
        fontSize: 12.5,
        color: ThemeService.instance.palette.value.text,
      ),
      hintStyle: TextStyle(
        fontSize: 11.5,
        color: ThemeService.instance.palette.value.muted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      fillColor: ThemeService.instance.palette.value.surface,
      enabledFillColor: ThemeService.instance.palette.value.surface,
      hoverFillColor: ThemeService.instance.palette.value.surfaceAlt,
      focusFillColor: ThemeService.instance.palette.value.surface,
      enabledBorderColor: ThemeService.instance.palette.value.border,
      hoverBorderColor: ThemeService.instance.palette.value.border,
      focusColor: ThemeService.instance.palette.value.accent,
      borderRadius: 6,
      focusedBorderWidth: 1.2,
    );
  }
}
