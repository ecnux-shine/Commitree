import 'dart:convert';
import 'dart:io';

import 'RepoCache.dart';

class GitignoreCache {
  GitignoreCache._();

  static const int _version = 5;
  static const Duration _maxAge = Duration(minutes: 5);

  static File fileFor(String rootPath) {
    return File(
      '${RepoCache.projectCacheDir(rootPath).path}'
      '${Platform.pathSeparator}gitignore.json',
    );
  }

  static GitignoreCacheData? read({
    required String rootPath,
    required String basePath,
    required File gitignore,
  }) {
    try {
      final File file = fileFor(rootPath);
      if (!file.existsSync()) return null;
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['version'] != _version) return null;
      if (decoded['root'] != rootPath) return null;
      if (decoded['basePath'] != basePath) return null;
      final Object? updatedAt = decoded['updatedAt'];
      if (updatedAt is! int) return null;
      if (DateTime.now().difference(
            DateTime.fromMillisecondsSinceEpoch(updatedAt),
          ) >
          _maxAge) {
        return null;
      }
      final Object? mtime = decoded['gitignoreMtime'];
      if (mtime is! int ||
          mtime != gitignore.lastModifiedSync().millisecondsSinceEpoch) {
        return null;
      }
      final Object? files = decoded['files'];
      final Object? ignored = decoded['ignored'];
      if (files is! List || ignored is! List) return null;
      return GitignoreCacheData(
        files: files.whereType<String>().toList(),
        ignored: ignored.whereType<String>().toSet(),
      );
    } catch (_) {
      return null;
    }
  }

  static void write({
    required String rootPath,
    required String basePath,
    required File gitignore,
    required List<String> files,
    required Set<String> ignored,
  }) {
    try {
      RepoCache.cleanupLegacyLayout();
      final File file = fileFor(rootPath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object>{
          'version': _version,
          'root': rootPath,
          'basePath': basePath,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'gitignoreMtime': gitignore.lastModifiedSync().millisecondsSinceEpoch,
          'files': files,
          'ignored': ignored.toList(),
        }),
        flush: true,
      );
    } catch (_) {
    }
  }
}

class GitignoreCacheData {
  const GitignoreCacheData({required this.files, required this.ignored});

  final List<String> files;
  final Set<String> ignored;
}
