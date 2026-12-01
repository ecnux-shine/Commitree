import 'dart:io';

import 'package:flutter/foundation.dart';

import 'AppPaths.dart';

class AssetStore {
  AssetStore._();

  static final AssetStore instance = AssetStore._();

  final ValueNotifier<List<String>> themes = ValueNotifier<List<String>>(
    <String>[],
  );
  final ValueNotifier<List<String>> extensions = ValueNotifier<List<String>>(
    <String>[],
  );

  Future<void> refresh() async {
    await Future<void>.delayed(Duration.zero);
    themes.value = _scan(
      AppPaths.themesDir(),
      excludeBuiltIn: true,
      onlyZip: true,
    );
    extensions.value = _scan(AppPaths.pluginsDir());
  }

  Future<String> importTheme(String sourcePath, String fileName) async {
    final String name = await _copy(AppPaths.themesDir(), sourcePath, fileName);
    await refresh();
    return name;
  }

  Future<String> importExtension(String sourcePath, String fileName) async {
    final String name = await _copy(
      AppPaths.pluginsDir(),
      sourcePath,
      fileName,
    );
    await refresh();
    return name;
  }

  Future<String> _copy(
    Directory target,
    String sourcePath,
    String fileName,
  ) async {
    target.createSync(recursive: true);
    final String safeName = _baseName(fileName);
    final String destination = <String>[
      target.path,
      safeName,
    ].join(Platform.pathSeparator);
    await File(sourcePath).copy(destination);
    return _displayName(safeName);
  }

  List<String> _scan(
    Directory directory, {
    bool excludeBuiltIn = false,
    bool onlyZip = false,
  }) {
    if (!directory.existsSync()) return const <String>[];
    final List<String> names = <String>[];
    for (final FileSystemEntity entity in directory.listSync()) {
      final String name = _baseName(entity.path);
      if (name.isEmpty || name.startsWith('.')) continue;
      if (onlyZip && entity is File && !name.toLowerCase().endsWith('.zip')) {
        continue;
      }
      final String display = entity is Directory ? name : _displayName(name);
      if (display.isEmpty) continue;
      if (excludeBuiltIn &&
          (display.toLowerCase() == 'light' ||
              display.toLowerCase() == 'dark')) {
        continue;
      }
      if (!names.contains(display)) names.add(display);
    }
    names.sort(
      (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
    );
    return names;
  }

  String _baseName(String path) {
    final int index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
  }

  String _displayName(String name) {
    final int dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }
}
