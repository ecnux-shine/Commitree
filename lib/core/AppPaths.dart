import 'dart:io';

class AppPaths {
  AppPaths._();
  static File settingsFile() {
    final String sep = Platform.pathSeparator;
    if (Platform.isWindows) {
      final String base =
          Platform.environment['APPDATA'] ??
          <String>[
            Platform.environment['USERPROFILE'] ?? '.',
            'AppData',
            'Roaming',
          ].join(sep);
      return File(<String>[base, 'Commitree', 'settings.json'].join(sep));
    }
    final String home = Platform.environment['HOME'] ?? '.';
    return File(
      <String>[home, '.config', 'commitree', 'settings.json'].join(sep),
    );
  }

  static Directory appRoot() {
    final String? override = Platform.environment['COMMITREE_ROOT'];
    if (override != null && override.trim().isNotEmpty) {
      return Directory(override.trim());
    }
    final Directory cwd = Directory.current;
    Directory probe = cwd;
    for (int i = 0; i < 6; i++) {
      if (File(
            <String>[probe.path, 'pubspec.yaml'].join(Platform.pathSeparator),
          ).existsSync() ||
          Directory(<String>[probe.path, 'res'].join(Platform.pathSeparator))
              .existsSync()) {
        return probe;
      }
      final Directory parent = probe.parent;
      if (parent.path == probe.path) break;
      probe = parent;
    }
    return File(Platform.resolvedExecutable).parent;
  }

  static Directory themesDir() => Directory(
    <String>[appRoot().path, 'themes'].join(Platform.pathSeparator),
  );
  static Directory pluginsDir() => Directory(
    <String>[appRoot().path, 'Plugins'].join(Platform.pathSeparator),
  );
}
