import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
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

  Future<String> importTheme(String sourcePath, String fileName) =>
      _importPackage(sourcePath, fileName, AppPaths.themesDir(), 'theme.json');

  Future<String> importExtension(String sourcePath, String fileName) =>
      _importPackage(sourcePath, fileName, AppPaths.pluginsDir(), 'plugin.json');

  Future<String> _importPackage(
    String sourcePath,
    String fileName,
    Directory target,
    String required,
  ) async {
    if (fileName.toLowerCase().endsWith('.zip')) {
      final String display = _displayName(_baseName(fileName));
      await _extract(File(sourcePath), target, display, required);
      await refresh();
      return display;
    }
    final String name = await _copy(target, sourcePath, fileName);
    await refresh();
    return name;
  }

  Future<void> _extract(
    File file,
    Directory target,
    String name,
    String required,
  ) async {
    final Archive archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    final List<ArchiveFile> files = archive.files
        .where((ArchiveFile entry) => entry.isFile)
        .toList();
    if (files.isEmpty) throw const FormatException('empty archive');

    final String root = _commonRoot(files);
    final Directory dir = Directory(
      <String>[target.path, name].join(Platform.pathSeparator),
    );
    if (dir.existsSync()) dir.deleteSync(recursive: true);

    for (final ArchiveFile entry in files) {
      final String relative = _stripRoot(entry.name, root);
      if (relative.isEmpty) continue;
      if (relative.split('/').contains('..')) continue;
      final File out = File(
        <String>[dir.path, ...relative.split('/')].join(Platform.pathSeparator),
      );
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(entry.content);
    }

    final File marker = File(
      <String>[dir.path, required].join(Platform.pathSeparator),
    );
    if (!marker.existsSync()) {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      throw FormatException('$required not found');
    }
  }

  String _commonRoot(List<ArchiveFile> files) {
    final String first = files.first.name.replaceAll('\\', '/');
    final int slash = first.indexOf('/');
    if (slash <= 0) return '';
    final String root = first.substring(0, slash + 1);
    for (final ArchiveFile entry in files) {
      if (!entry.name.replaceAll('\\', '/').startsWith(root)) return '';
    }
    return root;
  }

  String _stripRoot(String name, String root) {
    final String path = name.replaceAll('\\', '/');
    return root.isEmpty ? path : path.substring(root.length);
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

  Future<void> removeExtension(String display) async {
    final Directory dir = AppPaths.pluginsDir();
    if (!dir.existsSync()) return;
    for (final FileSystemEntity entity in dir.listSync()) {
      final String base = _baseName(entity.path);
      if (base.startsWith('.')) continue;
      if (displayNameOf(entity) != display) continue;
      if (entity is Directory) {
        entity.deleteSync(recursive: true);
      } else if (entity is File) {
        entity.deleteSync();
      }
      break;
    }
    await refresh();
  }

  String displayNameOf(FileSystemEntity entity) {
    final String base = _baseName(entity.path);
    final File manifest = entity is Directory
        ? File(<String>[entity.path, 'plugin.json'].join(Platform.pathSeparator))
        : File(entity.path);
    if (manifest.path.toLowerCase().endsWith('.json') && manifest.existsSync()) {
      try {
        final Object? decoded = jsonDecode(manifest.readAsStringSync());
        if (decoded is Map<String, dynamic>) {
          final Object? name = decoded['name'];
          if (name is String && name.trim().isNotEmpty) return name.trim();
        }
      } catch (_) {}
    }
    return entity is Directory ? base : _displayName(base);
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
      final String display = displayNameOf(entity);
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
