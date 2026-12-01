import 'dart:convert';
import 'dart:io';

import 'GitExec.dart';

class RecentProject {
  final String path;
  final String name;

  final String? remote;

  const RecentProject({required this.path, required this.name, this.remote});

  String get displayName => name;

  String get displayPath => remote ?? path;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'path': path,
    'name': name,
    'remote': remote,
  };

  factory RecentProject.fromJson(Map<String, dynamic> json) => RecentProject(
    path: json['path'] as String? ?? '',
    name: json['name'] as String? ?? '',
    remote: json['remote'] as String?,
  );
}

class RecentProjects {
  RecentProjects._();

  static final RecentProjects instance = RecentProjects._();

  static const int _maxCount = 20;

  List<RecentProject> _items = <RecentProject>[];
  bool _loaded = false;

  List<RecentProject> get items => List<RecentProject>.unmodifiable(_items);

  static Directory toolRoot() {
    Directory directory = File(Platform.resolvedExecutable).parent;
    for (int i = 0; i < 8; i++) {
      if (File('${directory.path}${Platform.pathSeparator}pubspec.yaml')
          .existsSync()) {
        return directory;
      }
      final Directory parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }
    return File(Platform.resolvedExecutable).parent;
  }

  static File _file() => File(
    '${toolRoot().path}${Platform.pathSeparator}.tmp'
    '${Platform.pathSeparator}recent.json',
  );

  List<RecentProject> load() {
    if (_loaded) return items;
    _loaded = true;
    final File file = _file();
    if (!file.existsSync()) return items;
    try {
      final dynamic decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! List) return items;
      _items = decoded
          .whereType<Map<String, dynamic>>()
          .map(RecentProject.fromJson)
          .where((RecentProject item) => item.path.isNotEmpty)
          .toList();
    } catch (_) {
      _items = <RecentProject>[];
    }
    return items;
  }

  void _save() {
    final File file = _file();
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(_items.map((RecentProject item) => item.toJson()).toList()),
      );
    } catch (_) {
    }
  }

  Future<void> add(Directory directory) async {
    final String path = directory.path.replaceAll('\\', '/');
    final String name = directory.uri.pathSegments
        .where((String segment) => segment.isNotEmpty)
        .lastWhere((String segment) => true, orElse: () => path);
    final String? remote = await _readRemote(path);

    _items.removeWhere((RecentProject item) => item.path == path);
    _items.insert(0, RecentProject(path: path, name: name, remote: remote));
    if (_items.length > _maxCount) {
      _items = _items.sublist(0, _maxCount);
    }
    _save();
  }

  void remove(String path) {
    _items.removeWhere((RecentProject item) => item.path == path);
    _save();
  }

  static Future<String?> _readRemote(String path) async {
    try {
      final ProcessResult names = await GitExec.run(
        <String>['-C', path, 'remote'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (names.exitCode != 0) return null;
      final List<String> remotes = (names.stdout as String)
          .split('\n')
          .map((String line) => line.trim())
          .where((String line) => line.isNotEmpty)
          .toList();
      if (remotes.isEmpty) return null;
      final String remote = remotes.contains('origin')
          ? 'origin'
          : remotes.first;

      final ProcessResult urlResult = await GitExec.run(
        <String>['-C', path, 'remote', 'get-url', remote],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (urlResult.exitCode != 0) return null;
      return _formatRemote(remote, (urlResult.stdout as String).trim());
    } on ProcessException {
      return null;
    }
  }

  static String? _formatRemote(String name, String raw) {
    if (raw.isEmpty) return null;

    String host = '';
    String path = raw;
    final Uri? uri = Uri.tryParse(raw);
    if (uri != null && uri.host.isNotEmpty) {
      host = uri.host;
      path = uri.path;
    } else {
      final int at = raw.indexOf('@');
      final int colon = at >= 0 ? raw.indexOf(':', at + 1) : -1;
      if (at >= 0 && colon > at + 1) {
        host = raw.substring(at + 1, colon);
        path = raw.substring(colon + 1);
      }
    }

    if (host.isEmpty) return null;
    path = path.replaceAll('\\', '/');
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.isEmpty) return null;
    if (!path.endsWith('.git')) path = '$path.git';
    return '$name@$host:$path';
  }
}
