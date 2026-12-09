import 'dart:io';
import 'dart:math';

class AppPaths {
  AppPaths._();

  static Directory appRoot() {
    final String? override = Platform.environment['COMMITREE_ROOT'];
    if (override != null && override.trim().isNotEmpty) {
      return Directory(override.trim());
    }
    return File(Platform.resolvedExecutable).parent;
  }

  static Directory cacheDir() => Directory(
    <String>[appRoot().path, '.tmp'].join(Platform.pathSeparator),
  );

  static File settingsFile() => File(
    <String>[cacheDir().path, 'settings.json'].join(Platform.pathSeparator),
  );

  static File legacySettingsFile() => File(
    <String>[
      Platform.environment['APPDATA'] ?? '.',
      'Commitree',
      'settings.json',
    ].join(Platform.pathSeparator),
  );

  static Future<Directory> createTempDir(String prefix) async {
    final Directory base = cacheDir();
    if (!base.existsSync()) base.createSync(recursive: true);
    final String name =
        '${prefix}_${DateTime.now().microsecondsSinceEpoch}_'
        '${Random().nextInt(0x7fffffff).toRadixString(16)}';
    final Directory directory = Directory(
      <String>[base.path, name].join(Platform.pathSeparator),
    );
    return directory.create(recursive: true);
  }

  static Directory themesDir() => Directory(
    <String>[appRoot().path, 'themes'].join(Platform.pathSeparator),
  );
  static Directory pluginsDir() => Directory(
    <String>[appRoot().path, 'plugins'].join(Platform.pathSeparator),
  );
}
