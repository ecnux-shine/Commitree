import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class RepoCache {
  RepoCache._();

  static const int _version = 7;
  static const Duration _maxAge = Duration(seconds: 30);

  static Directory _toolRoot() {
    Directory directory = File(Platform.resolvedExecutable).parent;
    for (int i = 0; i < 8; i++) {
      if (File('${directory.path}/pubspec.yaml').existsSync()) {
        return directory;
      }
      final Directory parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }
    return File(Platform.resolvedExecutable).parent;
  }

  static String _keyFor(String rootPath) {
    return sha256
        .convert(utf8.encode(rootPath.replaceAll('\\', '/')))
        .toString();
  }

  static Directory cacheRoot() =>
      Directory('${_toolRoot().path}${Platform.pathSeparator}.tmp');

  static Directory projectCacheDir(String rootPath) {
    return Directory(
      '${cacheRoot().path}${Platform.pathSeparator}repos'
      '${Platform.pathSeparator}${_keyFor(rootPath)}',
    );
  }

  static File _fileListFile(String rootPath) {
    return File(
      '${projectCacheDir(rootPath).path}${Platform.pathSeparator}files.json',
    );
  }

  static List<String>? readFileList(String rootPath) {
    try {
      final File file = _fileListFile(rootPath);
      if (!file.existsSync()) return null;
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['version'] != _version) return null;
      final Object? root = decoded['root'];
      final Object? updatedAt = decoded['updatedAt'];
      if (root is! String) return null;
      if (root != rootPath) return null;
      if (updatedAt is! int) return null;
      final DateTime time = DateTime.fromMillisecondsSinceEpoch(updatedAt);
      if (DateTime.now().difference(time) > _maxAge) return null;
      final Object? files = decoded['files'];
      if (files is! List) return null;
      return files.whereType<String>().toList();
    } catch (_) {
      return null;
    }
  }

  static bool _legacyCleaned = false;

  static void cleanupLegacyLayout() {
    if (_legacyCleaned) return;
    _legacyCleaned = true;
    try {
      final Directory root = cacheRoot();
      if (!root.existsSync()) return;
      final RegExp hex = RegExp(r'^[0-9a-f]{64}$');
      for (final FileSystemEntity entity in root.listSync()) {
        if (entity is! Directory) continue;
        final String name = entity.path.split(Platform.pathSeparator).last;
        if (!hex.hasMatch(name)) continue;
        if (!File('${entity.path}${Platform.pathSeparator}gitignore.json')
            .existsSync()) {
          continue;
        }
        entity.deleteSync(recursive: true);
      }
    } catch (_) {
    }
  }

  static void writeFileList(String rootPath, List<String> files) {
    try {
      cleanupLegacyLayout();
      final File file = _fileListFile(rootPath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object>{
          'version': _version,
          'root': rootPath,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'files': files,
        }),
        flush: true,
      );
    } catch (_) {
    }
  }

  static void invalidate(String rootPath) {
    try {
      final File file = _fileListFile(rootPath);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
    }
  }
}
