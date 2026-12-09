import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/AboutInfo.dart';
import '../core/AppPopup.dart';
import '../core/AppSettings.dart';
import '../core/AssetStore.dart';
import '../core/Fonts.dart';
import '../core/GitExec.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../menu/DivLine.dart';
import '../menu/MenuButton.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/HoverButton.dart';
import 'UpdateDialog.dart';

Future<void> showSettingsDialog(
  BuildContext context, {
  SettingsSection initialSection = SettingsSection.options,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => SettingsDialog(initialSection: initialSection),
  );
}

enum SettingsSection { options, git, about }

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    this.initialSection = SettingsSection.options,
  });

  final SettingsSection initialSection;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late SettingsSection _section = widget.initialSection;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _gitPathController = TextEditingController();
  bool _identityLoading = false;
  String? _identityMessage;
  bool _identityError = false;
  bool _applying = false;

  String? _gitPath;
  bool _gitScanning = true;
  String? _gitError;
  Timer? _gitValidateTimer;
  bool _gitValid = false;
  bool _gitChecking = false;
  String? _gitValidationError;
  int _gitValidateToken = 0;

  AboutInfo? _aboutInfo;
  bool _aboutLoading = true;
  bool _checkingUpdate = false;

  late String _draftLanguage;
  late String _draftTheme;
  late List<String> _draftExtensions;

  AppPalette get _p => ThemeService.instance.palette.value;
  String _t(String key) => LocalizationService.instance.t(key);
  Color get _accent => _p.accent;
  Color get _text => _p.text;
  Color get _muted => _p.muted;
  Color get _border => _p.border;

  @override
  void initState() {
    super.initState();
    _draftLanguage = AppSettings.instance.language.value;
    _draftTheme = AppSettings.instance.theme.value;
    _draftExtensions = List<String>.of(AssetStore.instance.extensions.value);
    AssetStore.instance.refresh().then((_) {
      if (mounted) {
        setState(() {
          _draftExtensions = List<String>.of(
            AssetStore.instance.extensions.value,
          );
        });
      }
    });
    _initGitPath();
    _loadIdentity();
    _loadAbout();
    ThemeService.instance.palette.addListener(_onPaletteChanged);
  }

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _gitValidateTimer?.cancel();
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    _nameController.dispose();
    _emailController.dispose();
    _gitPathController.dispose();
    super.dispose();
  }

  Future<void> _initGitPath() async {
    await AppSettings.instance.load();
    if (!mounted) return;
    final String? saved = AppSettings.instance.gitExecutable.value;
    if (saved != null) {
      setState(() {
        _gitPath = saved;
        _gitPathController.text = saved;
        _gitScanning = false;
      });
      await _validateGit(saved);
      return;
    }
    await _scanGit(rescan: false);
  }

  Future<void> _validateGit(String path) async {
    final int token = ++_gitValidateToken;
    if (path.isEmpty) {
      setState(() {
        _gitPath = null;
        _gitValid = false;
        _gitChecking = false;
        _gitValidationError = null;
      });
      return;
    }
    if (!File(path).existsSync()) {
      setState(() {
        _gitPath = null;
        _gitValid = false;
        _gitChecking = false;
        _gitValidationError = _t('Git executable not found.');
      });
      return;
    }
    setState(() {
      _gitChecking = true;
      _gitValidationError = null;
    });
    try {
      final ProcessResult result = await Process.run(
        path,
        <String>['--version'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted || token != _gitValidateToken) return;
      final String output = '${result.stdout}${result.stderr}'.toLowerCase();
      final bool valid = result.exitCode == 0 && output.contains('git version');
      setState(() {
        _gitChecking = false;
        _gitValid = valid;
        _gitPath = valid ? path : null;
        _gitValidationError = valid
            ? null
            : _t('This executable is not Git. Select git.exe.');
      });
    } catch (_) {
      if (!mounted || token != _gitValidateToken) return;
      setState(() {
        _gitChecking = false;
        _gitValid = false;
        _gitPath = null;
        _gitValidationError = _t('This executable is not Git. Select git.exe.');
      });
    }
  }

  Future<void> _scanGit({required bool rescan}) async {
    setState(() {
      _gitScanning = true;
      _gitError = null;
    });
    final String? path = await AppSettings.instance.detectGit(rescan: rescan);
    if (!mounted) return;
    setState(() {
      _gitPath = path;
      if (path != null) _gitPathController.text = path;
      _gitScanning = false;
      _gitError = path == null ? _t('Git not found on this machine.') : null;
    });
    if (path != null) await _validateGit(path);
  }

  Future<void> _pickGitExecutable() async {
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: 'Select git executable',
      type: FileType.custom,
      allowedExtensions: const <String>['exe'],
    );
    final String? path = picked?.path;
    if (path == null) return;
    setState(() {
      _gitPathController.text = path;
      _gitError = null;
    });
    await _validateGit(path);
  }

  Future<void> _loadIdentity() async {
    setState(() => _identityLoading = true);
    final String? name = await AppSettings.instance.readGitConfig('user.name');
    final String? email = await AppSettings.instance.readGitConfig(
      'user.email',
    );
    if (!mounted) return;
    setState(() {
      _identityLoading = false;
      _nameController.text = name ?? '';
      _emailController.text = email ?? '';
    });
  }

  Future<void> _saveIdentity(String key, String value) async {
    final String? error = await AppSettings.instance.writeGitConfig(key, value);
    if (!mounted) return;
    setState(() {
      _identityError = error != null;
      _identityMessage = error ?? 'Saved to git config --global';
    });
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    final AboutInfo info = await AboutInfo.load(refresh: true);
    if (!mounted) return;
    setState(() {
      _aboutInfo = info;
      _checkingUpdate = false;
    });
    final String? tag = info.tag;
    if (!info.remote || tag == null) {
      await AppPopup.error(context, 'Unable to check for updates.');
      return;
    }
    if (!AboutInfo.isNewer(tag)) {
      AppPopup.info(context, 'You are up to date (latest $tag).');
      return;
    }
    if (!mounted) return;
    await showUpdateDialog(context, info);
  }

  Future<void> _loadAbout({bool refresh = false}) async {
    setState(() => _aboutLoading = true);
    final AboutInfo info = await AboutInfo.load(refresh: refresh);
    if (!mounted) return;
    setState(() {
      _aboutInfo = info;
      _aboutLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 620),
        child: Container(
          decoration: BoxDecoration(
            color: _p.surface,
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
            children: <Widget>[
              _buildHeader(),
              Divider(height: 1, color: _border),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(width: 190, child: _buildNav()),
                    VerticalDivider(width: 1, color: _border),
                    Expanded(
                      child: ClipRect(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder:
                              (
                                Widget? currentChild,
                                List<Widget> previousChildren,
                              ) => Stack(
                                fit: StackFit.expand,
                                alignment: Alignment.topLeft,
                                children: <Widget>[
                                  ...previousChildren,
                                  if (currentChild != null) currentChild,
                                ],
                              ),
                          transitionBuilder:
                              (Widget child, Animation<double> animation) {
                                final Animation<Offset> slide = Tween<Offset>(
                                  begin: const Offset(0.015, 0),
                                  end: Offset.zero,
                                ).animate(animation);
                                return FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: slide,
                                    child: child,
                                  ),
                                );
                              },
                          child: KeyedSubtree(
                            key: ValueKey<SettingsSection>(_section),
                            child: _buildContent(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Divider(height: 1, color: _border),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              HoverButton(
                onPress: () => Navigator.of(context).pop(),
                text: _t('Cancel'),
                width: 84,
                height: 32,
                radius: 6,
                fontSize: 12,
                fontColor: _text,
                hoverFontColor: _text,
                background: _p.surface,
                hoverBackground: _p.hover,
                border: Border.all(color: _border),
                cursor: SystemMouseCursors.basic,
              ),
              SizedBox(width: 10),
              HoverButton(
                onPress: _applyAndClose,
                text: _applying ? _t('Applying…') : _t('Apply'),
                width: 92,
                height: 32,
                radius: 6,
                fontSize: 12,
                fontColor: Colors.white,
                hoverFontColor: Colors.white,
                background: _accent,
                hoverBackground: _p.accent,
                cursor: SystemMouseCursors.basic,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _applyAndClose() async {
    if (_applying) return;
    final String path = _gitPathController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _section = SettingsSection.git;
        _gitPath = null;
        _gitValid = false;
        _gitError = null;
        _gitValidationError = _t('Select a valid Git executable.');
      });
      return;
    }
    if (!_gitValid || _gitPath != path) {
      await _validateGit(path);
      if (!_gitValid || _gitPath != path) {
        setState(() => _section = SettingsSection.git);
        return;
      }
    }
    setState(() => _applying = true);
    await AppSettings.instance.setLanguage(_draftLanguage);
    await AppSettings.instance.setTheme(_draftTheme);
    if (path != AppSettings.instance.gitExecutable.value) {
      AppSettings.instance.gitExecutable.value = path;
      await AppSettings.instance.save();
      GitExec.invalidate();
    }
    final String name = _nameController.text.trim();
    final String email = _emailController.text.trim();
    if (name.isNotEmpty) {
      await AppSettings.instance.writeGitConfig('user.name', name);
    }
    if (email.isNotEmpty) {
      await AppSettings.instance.writeGitConfig('user.email', email);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
      child: Row(
        children: <Widget>[
          Text(
            _t('Settings'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _text,
            ),
          ),
          const Spacer(),
          HoverIconButton(
            onPress: () => Navigator.of(context).pop(),
            svgPath: 'res/icons/close.svg',
            width: 28,
            height: 28,
            svgWidth: 12,
            svgHeight: 12,
            svgColor: _p.muted,
            hoverSvgColor: _text,
            hoverBackground: _p.hover,
            radius: 5,
            cursor: SystemMouseCursors.basic,
          ),
        ],
      ),
    );
  }

  Widget _buildNav() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _NavTile(
            icon: Icons.tune_rounded,
            label: _t('Options'),
            selected: _section == SettingsSection.options,
            onTap: () => setState(() => _section = SettingsSection.options),
          ),
          _NavTile(
            icon: Icons.terminal_rounded,
            label: _t('Git'),
            selected: _section == SettingsSection.git,
            onTap: () => setState(() => _section = SettingsSection.git),
          ),
          _NavTile(
            icon: Icons.info_outline_rounded,
            label: _t('About'),
            selected: _section == SettingsSection.about,
            onTap: () => setState(() => _section = SettingsSection.about),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    switch (_section) {
      case SettingsSection.options:
        return _buildOptions();
      case SettingsSection.git:
        return _buildGit();
      case SettingsSection.about:
        return _buildAbout();
    }
  }

  Widget _buildOptions() {
    final List<String> themes = <String>[
      'Light',
      'Dark',
      ...AssetStore.instance.themes.value,
    ];
    final String themeValue = themes.contains(_draftTheme)
        ? _draftTheme
        : 'Light';
    final List<String> extensions = _draftExtensions;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints viewport) {
        // Leave room for the title and the two settings above the plugin list
        final double maxListHeight = (viewport.maxHeight - 280).clamp(
          90.0,
          420.0,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _t('Options'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _text,
                ),
              ),
              SizedBox(height: 20),
              _SettingRow(
                label: _t('Language'),
                hint: _t('Interface language'),
                child: _MenuField(
                  value: _draftLanguage,
                  menu: ToolsMenu(
                    width: 240,
                    maxHeight: 240,
                    children: <Widget>[
                      for (final String option
                          in LocalizationService.instance.languageNames)
                        ToolButton(
                          onPress: () =>
                              setState(() => _draftLanguage = option),
                          text: option,
                          height: 34,
                          fontSize: 12.5,
                        ),
                    ],
                  ),
                ),
              ),
              _SettingRow(
                label: _t('Theme'),
                hint: _t('Also synced with the Theme menu'),
                action: HoverButton(
                  onPress: _pickTheme,
                  text: _t('Upload'),
                  svgPath: 'res/icons/add.svg',
                  svgWidth: 12,
                  svgHeight: 12,
                  spacing: 6,
                  width: 92,
                  height: 34,
                  radius: 6,
                  fontSize: 11.5,
                  fontColor: _text,
                  hoverFontColor: _accent,
                  background: _p.surface,
                  hoverBackground: _p.hover,
                  border: Border.all(color: _border),
                  cursor: SystemMouseCursors.basic,
                ),
                child: _MenuField(
                  value: themeValue,
                  menu: ToolsMenu(
                    width: 240,
                    maxHeight: 240,
                    children: <Widget>[
                      for (final String option in themes)
                        ToolButton(
                          onPress: () => setState(() => _draftTheme = option),
                          text: option,
                          height: 34,
                          fontSize: 12.5,
                        ),
                      const DivLine(),
                      ToolButton(
                        onPress: _pickTheme,
                        text: _t('+ Upload theme'),
                        height: 34,
                        fontSize: 12.5,
                        fontColor: _accent,
                        hoverFontColor: _accent,
                      ),
                    ],
                  ),
                ),
              ),
              _SettingRow(
                label: _t('Plugins'),
                hint: _t('Plugin set used by the workspace'),
                stack: true,
                action: HoverButton(
                  onPress: _pickExtensions,
                  text: _t('Upload'),
                  svgPath: 'res/icons/add.svg',
                  svgWidth: 12,
                  svgHeight: 12,
                  spacing: 6,
                  width: 92,
                  height: 34,
                  radius: 6,
                  fontSize: 11.5,
                  fontColor: _text,
                  hoverFontColor: _accent,
                  svgColor: _muted,
                  hoverSvgColor: _accent,
                  background: _p.surface,
                  hoverBackground: _p.hover,
                  border: Border.all(color: _border),
                  cursor: SystemMouseCursors.basic,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxListHeight),
                  child: SingleChildScrollView(
                    child: Container(
                      decoration: BoxDecoration(
                        color: _p.surfaceAlt,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: _border),
                      ),
                      child: extensions.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              child: Text(
                                _t('No plugins installed'),
                                style: TextStyle(fontSize: 12, color: _muted),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  for (final String name in extensions)
                                    _PluginRow(
                                      name: name,
                                      onRemove: () => _removeExtension(name),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _removeExtension(String name) async {
    final bool confirmed = await AppPopup.confirm(
      context,
      title: _t('Remove'),
      message: LocalizationService.instance.t('Remove {name}?', <String, Object?>{
        'name': name,
      }),
      confirmLabel: _t('Remove'),
      warning: true,
    );
    if (!confirmed || !mounted) return;
    await AssetStore.instance.removeExtension(name);
    await LocalizationService.instance.load(notify: false);
    if (!mounted) return;
    setState(() {
      _draftExtensions = List<String>.of(AssetStore.instance.extensions.value);
      if (!LocalizationService.instance.languageNames.contains(_draftLanguage)) {
        _draftLanguage = 'English';
      }
    });
  }

  Future<void> _pickTheme() async {
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: 'Select theme package',
      type: FileType.custom,
      allowedExtensions: const <String>['zip'],
    );
    final String? path = picked?.path;
    if (path == null) return;
    final String name;
    try {
      name = await AssetStore.instance.importTheme(path, picked!.name);
    } catch (_) {
      if (!mounted) return;
      await AppPopup.error(
        context,
        LocalizationService.instance.t('Unable to load this file.'),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _draftTheme = name);
  }

  Future<void> _pickExtensions() async {
    final List<PlatformFile> picked = await FilePicker.pickFiles(
      dialogTitle: 'Select extensions',
    );
    if (picked.isEmpty) return;
    bool failed = false;
    for (final PlatformFile file in picked) {
      final String? path = file.path;
      if (path == null || file.name.trim().isEmpty) continue;
      try {
        await AssetStore.instance.importExtension(path, file.name);
      } catch (_) {
        failed = true;
      }
    }
    if (!mounted) return;
    if (failed) {
      await AppPopup.error(
        context,
        LocalizationService.instance.t('Unable to load this file.'),
      );
      if (!mounted) return;
    }
    await LocalizationService.instance.load(notify: false);
    if (!mounted) return;
    setState(() {
      _draftExtensions = List<String>.of(AssetStore.instance.extensions.value);
    });
  }

  Widget _buildGit() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 22, 26, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            _t('Git'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _text,
            ),
          ),
          SizedBox(height: 20),
          _SettingRow(
            label: _t('Git directory'),
            hint: _t('All git commands run through this executable'),
            stack: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _gitPathController,
                        onChanged: (String value) {
                          final String trimmed = value.trim();
                          _gitValidateTimer?.cancel();
                          setState(() {
                            _gitPath = null;
                            _gitValid = false;
                            _gitError = null;
                            _gitValidationError = null;
                          });
                          if (trimmed.isEmpty) return;
                          _gitValidateTimer = Timer(
                            const Duration(milliseconds: 350),
                            () => _validateGit(trimmed),
                          );
                        },
                        style: TextStyle(
                          fontFamily: kMonoFontFamily,
                          fontFamilyFallback: kMonoFontFallback,
                          fontSize: 12,
                          color: _text,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: LocalizationService.instance.t(
                            'Path to git executable',
                          ),
                          hintStyle: TextStyle(fontSize: 12, color: _muted),
                          filled: true,
                          fillColor: _p.surfaceAlt,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: _border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: _border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: _accent),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 10),
                    HoverButton(
                      onPress: _pickGitExecutable,
                      text: _t('Browse'),
                      width: 88,
                      height: 36,
                      radius: 6,
                      fontSize: 11.5,
                      fontColor: _text,
                      hoverFontColor: _accent,
                      background: _p.surface,
                      hoverBackground: _p.hover,
                      border: Border.all(color: _border),
                      cursor: SystemMouseCursors.basic,
                    ),
                  ],
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: _gitValidationError == null
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('git-valid'),
                        )
                      : Padding(
                          key: const ValueKey<String>('git-invalid'),
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.error_outline_rounded,
                                size: 14,
                                color: _p.danger,
                              ),
                              SizedBox(width: 6),
                              Text(
                                _gitValidationError!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _p.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                if (_gitChecking)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _t('Checking Git executable…'),
                      style: TextStyle(fontSize: 11.5, color: _muted),
                    ),
                  ),
                if (_gitScanning)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text(
                          _t('Scanning for Git…'),
                          style: TextStyle(fontSize: 12.5, color: _muted),
                        ),
                      ],
                    ),
                  )
                else if (_gitPath == null && _gitValidationError == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _infoBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(
                                Icons.error_outline_rounded,
                                size: 17,
                                color: _p.danger,
                              ),
                              SizedBox(width: 8),
                              Text(
                                _gitError ?? 'Git not found',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _p.danger,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 10),
                          Text(
                            _t(
                              'Install Git from the official site, then rescan:',
                            ),
                            style: TextStyle(fontSize: 12, color: _muted),
                          ),
                          SizedBox(height: 6),
                          SelectableText(
                            AppSettings.gitDownloadUrl,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _accent,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                          SizedBox(height: 10),
                          HoverButton(
                            onPress: () => _openUrl(AppSettings.gitDownloadUrl),
                            text: _t('Open download page'),
                            width: 150,
                            height: 30,
                            radius: 6,
                            fontSize: 11.5,
                            fontColor: Colors.white,
                            hoverFontColor: Colors.white,
                            background: _accent,
                            hoverBackground: _p.accent,
                            cursor: SystemMouseCursors.basic,
                          ),
                        ],
                      ),
                    ),
                  ),
                SizedBox(height: 12),
                HoverButton(
                  onPress: () {
                    if (!_gitScanning) _scanGit(rescan: true);
                  },
                  text: _t('Rescan'),
                  width: 92,
                  height: 30,
                  radius: 6,
                  fontSize: 11.5,
                  fontColor: _text,
                  hoverFontColor: _accent,
                  background: _p.surface,
                  hoverBackground: _p.hover,
                  border: Border.all(color: _border),
                  cursor: SystemMouseCursors.basic,
                ),
              ],
            ),
          ),
          _SettingRow(
            label: _t('User name'),
            hint: 'git config --global user.name',
            stack: true,
            child: _identityEditor(
              key: 'user.name',
              controller: _nameController,
            ),
          ),
          _SettingRow(
            label: _t('Email'),
            hint: 'git config --global user.email',
            stack: true,
            child: _identityEditor(
              key: 'user.email',
              controller: _emailController,
            ),
          ),
          if (_identityMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _identityMessage!,
                style: TextStyle(
                  fontSize: 11.5,
                  color: _identityError
                      ? ThemeService.instance.palette.value.danger
                      : ThemeService.instance.palette.value.onTint(
                          ThemeService.instance.palette.value.onTint(
                            const Color(0xFF2EA043),
                          ),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _identityEditor({
    required String key,
    required TextEditingController controller,
  }) {
    return Row(
      children: <Widget>[
        Expanded(
          child: TextField(
            controller: controller,
            enabled: !_identityLoading,
            style: TextStyle(fontSize: 13, color: _text),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: _p.surfaceAlt,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide(color: _accent),
              ),
            ),
          ),
        ),
        SizedBox(width: 10),
        HoverButton(
          onPress: () => _saveIdentity(key, controller.text),
          text: _t('Save'),
          width: 72,
          height: 34,
          radius: 6,
          fontSize: 11.5,
          fontColor: Colors.white,
          hoverFontColor: Colors.white,
          background: _accent,
          hoverBackground: _p.accent,
          cursor: SystemMouseCursors.basic,
        ),
      ],
    );
  }

  Widget _buildAbout() {
    const String version = AboutInfo.currentVersion;
    final AboutInfo? info = _aboutInfo;
    final String commit = info?.commit ?? 'dev';
    final String date = info?.date ?? '';
    final String os = _osDescription();
    final String dart = Platform.version.split(' ').first;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 28, 26, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Image.asset(
              'res/img/logo.png',
              width: 76,
              height: 76,
              fit: BoxFit.contain,
            ),
          ),
          SizedBox(height: 12),
          Center(
            child: Text(
              'Commitree',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: _text,
              ),
            ),
          ),
          SizedBox(height: 4),
          Center(
            child: Text(
              LocalizationService.instance.t('A visual Git desktop tool'),
              style: TextStyle(fontSize: 11.5, color: _muted),
            ),
          ),
          SizedBox(height: 26),
          _aboutRow(_t('Version'), version),
          if (_aboutLoading)
            _aboutRow(_t('Commit'), _t('Loading…'))
          else ...<Widget>[
            _aboutRow(_t('Commit'), commit),
            _aboutRow(_t('Date'), date.isEmpty ? '-' : _formatDate(date)),
          ],
          _aboutRow(_t('Dart'), dart),
          _aboutRow(_t('Flutter'), AboutInfo.flutterVersion),
          _aboutRow(_t('Window Manager'), AboutInfo.windowManagerVersion),
          _aboutRow(_t('Terminal'), AboutInfo.terminalVersion),
          _aboutRow(_t('OS'), os),
          SizedBox(height: 14),
          Row(
            children: <Widget>[
              HoverButton(
                onPress: () {
                  if (!_aboutLoading) _loadAbout(refresh: true);
                },
                text: _t('Refresh'),
                width: 84,
                height: 28,
                radius: 6,
                fontSize: 11,
                fontColor: _muted,
                hoverFontColor: _accent,
                border: Border.all(color: _border),
                hoverBackground: _p.hover,
                cursor: SystemMouseCursors.basic,
              ),
              SizedBox(width: 10),
              HoverButton(
                onPress: _checkForUpdates,
                text: _checkingUpdate
                    ? _t('Checking…')
                    : _t('Check for updates'),
                width: 136,
                height: 28,
                radius: 6,
                fontSize: 11,
                fontColor: _accent,
                hoverFontColor: Colors.white,
                border: Border.all(color: _accent),
                background: _p.surface,
                hoverBackground: _accent,
                cursor: SystemMouseCursors.basic,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(String raw) {
    final DateTime? time = DateTime.tryParse(raw);
    return time == null ? raw : time.toUtc().toIso8601String();
  }

  String _osDescription() {
    final String raw = Platform.operatingSystemVersion;
    if (Platform.isWindows) {
      final RegExpMatch? match = RegExp(r'(\d+\.\d+)\s*\(Build\s+(\d+)\)')
          .firstMatch(raw);
      final String build = match == null
          ? raw
          : '${match.group(1)}.${match.group(2)}';
      final String arch = Platform.version.contains('arm64')
          ? 'arm64'
          : Platform.version.contains('x64')
          ? 'x64'
          : 'x86';
      return 'Windows_NT $arch $build';
    }
    if (Platform.isMacOS) return 'Darwin ${Platform.operatingSystemVersion}';
    return '${Platform.operatingSystem} $raw';
  }

  Widget _aboutRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 122,
            child: Text(
              '$label:',
              style: TextStyle(fontSize: 12, height: 1.5, color: _muted),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 12,
                height: 1.5,
                color: _text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoBox({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _p.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: child,
    );
  }

  Future<void> _openUrl(String url) async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', <String>['/c', 'start', '', url]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[url]);
      } else {
        await Process.start('xdg-open', <String>[url]);
      }
    } catch (_) {}
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.label,
    required this.hint,
    required this.child,
    this.stack = false,
    this.action,
  });

  final String label;
  final String hint;
  final Widget child;
  final bool stack;

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final Widget labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: palette.text,
          ),
        ),
        SizedBox(height: 3),
        Text(hint, style: TextStyle(fontSize: 11, color: palette.muted)),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: stack
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: labelBlock),
                    if (action != null) ...<Widget>[
                      SizedBox(width: 24),
                      action!,
                    ],
                  ],
                ),
                SizedBox(height: 8),
                child,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: labelBlock),
                SizedBox(width: 24),
                SizedBox(width: 240, child: child),
                if (action != null) ...<Widget>[SizedBox(width: 10), action!],
              ],
            ),
    );
  }
}

class _MenuField extends StatelessWidget {
  const _MenuField({required this.value, required this.menu});

  final String value;
  final ToolsMenu menu;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = ThemeService.instance.palette.value;
    return MenuButton(
      text: value,
      menu: menu,
      width: 240,
      height: 34,
      alignment: MenuButtonAlignment.left,
      background: p.surfaceAlt,
      hoverBackground: p.hover,
      fontColor: p.text,
      hoverFontColor: p.text,
      fontSize: 12.5,
      radius: 7,
      padding: const EdgeInsets.only(left: 10, right: 6),
      border: Border.all(color: p.border),
      contentAlignment: MainAxisAlignment.spaceBetween,
      trailing: Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
      cursor: SystemMouseCursors.basic,
    );
  }
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = ThemeService.instance.palette.value;
    final Color color = widget.selected ? p.accent : p.text;
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 32,
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.selection
                : _hovered
                ? p.hover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: <Widget>[
              Icon(widget.icon, size: 15, color: color),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PluginRow extends StatefulWidget {
  const _PluginRow({required this.name, required this.onRemove});

  final String name;
  final VoidCallback onRemove;

  @override
  State<_PluginRow> createState() => _PluginRowState();
}

class _PluginRowState extends State<_PluginRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = ThemeService.instance.palette.value;
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        height: 32,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        padding: const EdgeInsets.only(left: 8, right: 2),
        decoration: BoxDecoration(
          color: _hovered ? p.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: <Widget>[
            SvgPicture.asset(
              'res/icons/check.svg',
              width: 13,
              height: 13,
              colorFilter: ColorFilter.mode(p.accent, BlendMode.srcIn),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.text),
              ),
            ),
            HoverIconButton(
              onPress: widget.onRemove,
              width: 26,
              height: 26,
              svgWidth: 11,
              svgHeight: 11,
              radius: 5,
              svgPath: 'res/icons/close.svg',
              svgColor: _hovered ? p.muted : Colors.transparent,
              hoverSvgColor: Colors.white,
              hoverBackground: p.danger,
              cursor: SystemMouseCursors.basic,
            ),
          ],
        ),
      ),
    );
  }
}
