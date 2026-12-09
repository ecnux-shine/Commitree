import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/AppPopup.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../widgets/InputBox.dart';

class NewRepositoryRequest {
  final String parentDirectory;
  final bool createFolder;
  final String folderName;

  const NewRepositoryRequest({
    required this.parentDirectory,
    required this.createFolder,
    required this.folderName,
  });

  String get repositoryPath {
    if (!createFolder || folderName.isEmpty) return parentDirectory;
    return '$parentDirectory${Platform.pathSeparator}$folderName';
  }
}

Future<NewRepositoryRequest?> showNewRepositoryDialog(BuildContext context) {
  return showDialog<NewRepositoryRequest>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => const _NewRepositoryDialog(),
  );
}

class _NewRepositoryDialog extends StatefulWidget {
  const _NewRepositoryDialog();

  @override
  State<_NewRepositoryDialog> createState() => _NewRepositoryDialogState();
}

class _NewRepositoryDialogState extends State<_NewRepositoryDialog> {
  final TextEditingController _pathController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocus = FocusNode();

  bool _createFolder = true;
  bool _picking = false;

  bool get _canCreate {
    final String path = _pathController.text.trim();
    final String name = _nameController.text.trim();
    if (_picking || path.isEmpty) return false;
    if (_createFolder && name.isEmpty) return false;
    return true;
  }

  @override
  void dispose() {
    _pathController.dispose();
    _nameController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDirectory() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final String? directory = await FilePicker.getDirectoryPath(
        dialogTitle: 'Select directory',
      );
      if (!mounted) return;
      if (directory != null && directory.isNotEmpty) {
        _pathController.text = directory;
        if (_createFolder) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _nameFocus.requestFocus();
          });
        }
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
    if (!_canCreate) return;
    Navigator.of(context).pop(
      NewRepositoryRequest(
        parentDirectory: _pathController.text.trim(),
        createFolder: _createFolder,
        folderName: _createFolder ? _nameController.text.trim() : '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String path = _pathController.text.trim();
    final String name = _nameController.text.trim();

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
                    child: Text(LocalizationService.instance.t('New Repository'),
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
              Text(LocalizationService.instance.t('Initialize a Git repository in an existing folder or a new one.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              _label(_createFolder ? 'Parent directory' : 'Directory'),
              SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _input(
                      controller: _pathController,
                      hint: 'Select a folder',
                      autofocus: true,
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
              SizedBox(height: 14),
              Row(
                children: [
                  HoverCheckButton(
                    value: _createFolder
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
                      setState(() => _createFolder = !_createFolder);
                    },
                  ),
                  SizedBox(width: 9),
                  GestureDetector(
                    onTap: () => setState(() => _createFolder = !_createFolder),
                    child: Text(LocalizationService.instance.t('Create a new folder'),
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
                  child: _createFolder
                      ? Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _label('Project name'),
                              SizedBox(height: 6),
                              _input(
                                controller: _nameController,
                                hint: 'my-project',
                                focusNode: _nameFocus,
                                onChanged: (_) => setState(() {}),
                              ),
                              if (path.isNotEmpty && name.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Will create: $path${Platform.pathSeparator}$name',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: ThemeService
                                          .instance
                                          .palette
                                          .value
                                          .muted,
                                    ),
                                  ),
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
                    ignoring: !_canCreate,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _canCreate ? 1 : 0.45,
                      child: SizedBox(
                        width: 76,
                        height: 30,
                        child: HoverTextButton(
                          onPress: _submit,
                          str: LocalizationService.instance.t('Create'),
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
    FocusNode? focusNode,
    ValueChanged<String>? onChanged,
  }) {
    return InputBox(
      controller: controller,
      autofocus: autofocus,
      focusNode: focusNode,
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
