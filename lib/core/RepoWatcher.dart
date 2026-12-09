import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

class RepoWatcher extends ChangeNotifier {
  RepoWatcher._();

  static final RepoWatcher instance = RepoWatcher._();

  Directory? _root;
  StreamSubscription<FileSystemEvent>? _subscription;
  Timer? _debounceTimer;
  int _generation = 0;
  bool _historyDirty = false;

  final ValueNotifier<int> historyRevision = ValueNotifier<int>(0);

  int _gitStatusDepth = 0;
  DateTime? _muteGitEventsUntil;

  String? get rootPath => _root?.path;

  Directory? get rootDirectory => _root;

  int get generation => _generation;

  bool welcomeVisible = true;

  bool get hasGitRepository {
    final Directory? root = _root;
    if (root == null) return false;
    final String gitPath = '${root.path}${Platform.pathSeparator}.git';
    return Directory(gitPath).existsSync() || File(gitPath).existsSync();
  }

  void openDirectory(Directory directory) {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _root = directory;
    _generation++;
    _startWatching();
    _historyDirty = false;
    historyRevision.value++;
    notifyListeners();
  }

  void closeRepository() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _root = null;
    _generation++;
    _historyDirty = false;
    historyRevision.value++;
    notifyListeners();
  }

  void _startWatching() {
    final Directory? root = _root;
    if (root == null) return;
    try {
      _subscription = root
          .watch(recursive: true)
          .listen(_onEvent, onError: (Object error, StackTrace stackTrace) {});
    } on FileSystemException {
      _subscription = null;
    }
  }

  void beginGitStatus() {
    _gitStatusDepth++;
  }

  void endGitStatus() {
    if (_gitStatusDepth > 0) _gitStatusDepth--;
    if (_gitStatusDepth == 0) {
      _muteGitEventsUntil = DateTime.now().add(const Duration(seconds: 1));
    }
  }

  void ensureStarted() {
    if (_subscription != null) return;
    _root ??= findRepositoryRoot();
    _startWatching();
  }

  void _onEvent(FileSystemEvent event) {
    final String path = event.path.replaceAll('\\', '/');

    if (path.contains('/.tmp/') || path.endsWith('/.tmp')) return;

    if (path == '.git' || path.endsWith('/.git')) return;

    if (_isGitRefEvent(path)) {
      _historyDirty = true;
    }

    final bool isStatusArtifact =
        path == '.git/index' ||
        path == '.git/index.lock' ||
        path.endsWith('/.git/index') ||
        path.endsWith('/.git/index.lock');
    if (isStatusArtifact) {
      final DateTime? mutedUntil = _muteGitEventsUntil;
      if (_gitStatusDepth > 0 ||
          (mutedUntil != null && mutedUntil.isAfter(DateTime.now()))) {
        return;
      }
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), _notify);
  }

  static bool _isGitRefEvent(String path) {
    return path == '.git/HEAD' ||
        path.endsWith('/.git/HEAD') ||
        path == '.git/packed-refs' ||
        path.endsWith('/.git/packed-refs') ||
        path.startsWith('.git/refs/') ||
        path.contains('/.git/refs/') ||
        path == '.git/logs/HEAD' ||
        path.endsWith('/.git/logs/HEAD');
  }

  void _notify() {
    if (_historyDirty) {
      _historyDirty = false;
      historyRevision.value++;
    }
    notifyListeners();
  }

  void refresh() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _historyDirty = false;
    historyRevision.value++;
    notifyListeners();
  }

  static Directory findRepositoryRoot() {
    Directory directory = Directory.current;
    for (int i = 0; i < 12; i++) {
      final String gitPath = '${directory.path}/.git';
      if (Directory(gitPath).existsSync() || File(gitPath).existsSync()) {
        return directory;
      }
      final Directory parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }

    directory = Directory.current;
    for (int i = 0; i < 12; i++) {
      if (File('${directory.path}/pubspec.yaml').existsSync()) {
        return directory;
      }
      final Directory parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }
    return Directory.current;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
