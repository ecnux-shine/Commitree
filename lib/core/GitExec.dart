import 'dart:convert';
import 'dart:io';

import 'AppPaths.dart';

class GitExec {
  GitExec._();

  static String? _cached;
  static DateTime? _cachedMtime;
  static bool _resolved = false;

  static String get executable {
    _refresh();
    return _cached ?? 'git';
  }

  static void invalidate() {
    _resolved = false;
    _cached = null;
    _cachedMtime = null;
  }

  static void _refresh() {
    try {
      final File file = AppPaths.settingsFile();
      if (!file.existsSync()) {
        _cached = null;
        _resolved = true;
        return;
      }
      final DateTime mtime = file.lastModifiedSync();
      if (_resolved && _cachedMtime == mtime) return;
      final Object? decoded = jsonDecode(file.readAsStringSync());
      final String? path = decoded is Map<String, dynamic>
          ? decoded['gitExecutable'] as String?
          : null;
      _cached = path != null && File(path).existsSync() ? path : null;
      _cachedMtime = mtime;
      _resolved = true;
    } catch (_) {
      _cached = null;
      _resolved = true;
    }
  }

  static Future<ProcessResult> run(
    List<String> args, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    bool runInShell = false,
    Encoding? stdoutEncoding = systemEncoding,
    Encoding? stderrEncoding = systemEncoding,
  }) {
    return Process.run(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: includeParentEnvironment,
      runInShell: runInShell,
      stdoutEncoding: stdoutEncoding,
      stderrEncoding: stderrEncoding,
    );
  }

  static Future<Process> start(
    List<String> args, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    bool runInShell = false,
    ProcessStartMode mode = ProcessStartMode.normal,
  }) {
    return Process.start(
      executable,
      args,
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: includeParentEnvironment,
      runInShell: runInShell,
      mode: mode,
    );
  }
}
