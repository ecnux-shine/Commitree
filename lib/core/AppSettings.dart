import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;

import 'AppPaths.dart';
import 'ThemeService.dart';

class AppSettings {
  AppSettings._();
  static final AppSettings instance = AppSettings._();
  static const String gitDownloadUrl = 'https://git-scm.com/downloads';
  final ValueNotifier<String> theme = ValueNotifier<String>('Light');

  ThemeMode get themeMode =>
      theme.value.toLowerCase() == 'dark' ? ThemeMode.dark : ThemeMode.light;

  final ValueNotifier<String?> gitExecutable = ValueNotifier<String?>(null);

  final ValueNotifier<String> language = ValueNotifier<String>('English');

  String? _skippedVersion;

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      File file = AppPaths.settingsFile();
      if (!file.existsSync()) {
        final File legacy = AppPaths.legacySettingsFile();
        if (!legacy.existsSync()) return;
        file = legacy;
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return;
      final String? executable = decoded['gitExecutable'] as String?;
      if (executable != null && File(executable).existsSync()) {
        gitExecutable.value = executable;
      }
      final Object? themeValue = decoded['theme'];
      if (themeValue is String && themeValue.isNotEmpty) {
        theme.value = _normalizeTheme(themeValue);
      }
      final String? language = decoded['language'] as String?;
      if (language != null && language.isNotEmpty) {
        this.language.value = language;
      }
      _skippedVersion = decoded['skippedVersion'] as String?;
      await ThemeService.instance.apply(theme.value);
    } catch (_) {
    }
  }

  Future<void> save() async {
    try {
      final File file = AppPaths.settingsFile();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object?>{
          'gitExecutable': gitExecutable.value,
          'theme': theme.value,
          'language': language.value,
          'skippedVersion': _skippedVersion,
        }),
        flush: true,
      );
    } catch (_) {
    }
  }

  Future<void> setTheme(String value) async {
    final String next = _normalizeTheme(value);
    if (theme.value == next) return;
    theme.value = next;
    await ThemeService.instance.apply(next);
    await save();
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      setTheme(mode == ThemeMode.dark ? 'Dark' : 'Light');

  String _normalizeTheme(String value) {
    final String trimmed = value.trim();
    if (trimmed.toLowerCase() == 'dark') return 'Dark';
    if (trimmed.toLowerCase() == 'light') return 'Light';
    return trimmed.isEmpty ? 'Light' : trimmed;
  }

  Future<void> setLanguage(String value) async {
    final String next = value.trim().isEmpty ? 'English' : value.trim();
    if (language.value == next) return;
    language.value = next;
    await save();
  }

  String? get skippedVersion => _skippedVersion;

  bool isVersionSkipped(String tag) => _skippedVersion == tag;

  Future<void> skipVersion(String tag) async {
    _skippedVersion = tag;
    await save();
  }

  Future<String?> detectGit({bool rescan = false}) async {
    final String? saved = gitExecutable.value;
    if (!rescan && saved != null && File(saved).existsSync()) return saved;

    final String? found = await _findGit();
    if (found != null) {
      gitExecutable.value = found;
      await save();
    }
    return found;
  }

  Future<String?> _findGit() async {
    for (final String candidate in _knownLocations()) {
      if (File(candidate).existsSync()) return candidate;
    }

    try {
      final ProcessResult result = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        <String>['git'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode == 0) {
        for (final String line in (result.stdout as String).split(
          RegExp(r'\r?\n'),
        )) {
          final String path = line.trim();
          if (path.isNotEmpty && File(path).existsSync()) return path;
        }
      }
    } catch (_) {
    }

    if (Platform.isWindows) {
      for (final String root in _scanRoots()) {
        final Directory directory = Directory(root);
        if (!directory.existsSync()) continue;
        final String? found = await _scanForGit(directory, 0);
        if (found != null) return found;
      }
    }
    return null;
  }

  List<String> _knownLocations() {
    final String sep = Platform.pathSeparator;
    final Map<String, String> env = Platform.environment;
    if (Platform.isWindows) {
      final String programFiles = env['PROGRAMFILES'] ?? r'C:\Program Files';
      final String programFilesX86 =
          env['PROGRAMFILES(X86)'] ?? r'C:\Program Files (x86)';
      final String localAppData =
          env['LOCALAPPDATA'] ??
          '${env['USERPROFILE'] ?? '.'}${sep}AppData${sep}Local';
      final String userProfile = env['USERPROFILE'] ?? '.';
      return <String>[
        '$programFiles${sep}Git${sep}cmd${sep}git.exe',
        '$programFiles${sep}Git${sep}bin${sep}git.exe',
        '$programFilesX86${sep}Git${sep}cmd${sep}git.exe',
        '$localAppData${sep}Programs${sep}Git${sep}cmd${sep}git.exe',
        '$userProfile${sep}scoop${sep}apps${sep}git${sep}current${sep}cmd${sep}git.exe',
        r'C:\ProgramData\chocolatey\bin\git.exe',
      ];
    }
    return <String>[
      '/usr/bin/git',
      '/usr/local/bin/git',
      '/opt/homebrew/bin/git',
      '/opt/local/bin/git',
    ];
  }

  List<String> _scanRoots() {
    final Map<String, String> env = Platform.environment;
    return <String>[
      env['PROGRAMFILES'] ?? r'C:\Program Files',
      env['PROGRAMFILES(X86)'] ?? r'C:\Program Files (x86)',
      '${env['LOCALAPPDATA'] ?? ''}${Platform.pathSeparator}Programs',
    ].where((String path) => path.isNotEmpty).toList();
  }

  Future<String?> _scanForGit(Directory directory, int depth) async {
    if (depth > 3) return null;
    try {
      await for (final FileSystemEntity entity in directory.list(
        followLinks: false,
      )) {
        final String name = entity.path.split(Platform.pathSeparator).last;
        if (entity is File && name.toLowerCase() == 'git.exe') {
          return entity.path;
        }
        if (entity is Directory &&
            !name.startsWith('.') &&
            name.toLowerCase() != 'windowsapps') {
          final String? found = await _scanForGit(entity, depth + 1);
          if (found != null) return found;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> readGitConfig(String key) async {
    try {
      final ProcessResult result = await Process.run(
        gitExecutable.value ?? 'git',
        <String>['config', '--global', '--get', key],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) return null;
      final String value = (result.stdout as String).trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  Future<String?> writeGitConfig(String key, String value) async {
    final String trimmed = value.trim();
    try {
      final ProcessResult result = await Process.run(
        gitExecutable.value ?? 'git',
        trimmed.isEmpty
            ? <String>['config', '--global', '--unset-all', key]
            : <String>['config', '--global', '--replace-all', key, trimmed],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode == 0) return null;
      final String output = '${result.stderr}${result.stdout}'.trim();
      if (trimmed.isEmpty && result.exitCode == 5) return null;
      return output.isEmpty ? 'git config failed' : output.split('\n').first;
    } catch (error) {
      return '$error';
    }
  }
}
