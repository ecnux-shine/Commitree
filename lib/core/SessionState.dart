import 'dart:convert';
import 'dart:io';

import 'RecentProjects.dart';

class SessionState {
  SessionState._();

  static final SessionState instance = SessionState._();

  static File _file() => File(
    '${RecentProjects.toolRoot().path}${Platform.pathSeparator}.tmp'
    '${Platform.pathSeparator}session.json',
  );

  String? loadProject() {
    final File file = _file();
    if (!file.existsSync()) return null;
    try {
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['welcome'] == true) return null;
      final String? path = decoded['path'] as String?;
      if (path == null || path.isEmpty) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  void rememberProject(String path) =>
      _write(<String, Object?>{'welcome': false, 'path': path});

  void rememberWelcome() => _write(<String, Object?>{'welcome': true});

  void _write(Map<String, Object?> value) {
    try {
      final File file = _file();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(value), flush: true);
    } catch (_) {
    }
  }
}
