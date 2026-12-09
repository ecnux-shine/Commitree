import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/BranchSelector.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../widgets/InputBox.dart';
import '../core/AppPopup.dart';
import '../core/AppSettings.dart';
import '../core/Localization.dart';
import '../core/PushSettings.dart';
import '../core/RestoreService.dart';
import '../core/ThemeService.dart';
import '../dialogs/PushSettingsDialog.dart';
import '../dialogs/ConflictResolveDialog.dart';
import '../dialogs/DiffDialog.dart';
import '../core/RepoWatcher.dart';
import '../core/RemoteOperationProgress.dart';
import '../menu/MenuTreeController.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../core/GitExec.dart';

class StagingArea extends StatefulWidget {
  const StagingArea({super.key});

  @override
  State<StagingArea> createState() => _StagingAreaState();
}

class _StagingAreaState extends State<StagingArea> {
  AppPalette get _p => ThemeService.instance.palette.value;
  String _t(String key) => LocalizationService.instance.t(key);
  final ScrollController _scrollController = ScrollController();

  final Set<String> _selected = <String>{};

  List<_ChangeEntry> _changes = const <_ChangeEntry>[];
  Timer? _reloadTimer;
  int _reloadVersion = 0;
  String? _error;
  String? _rootPath;

  String? _inProgress;
  int get _conflictCount =>
      _changes.where((_ChangeEntry e) => e.status == 'U').length;

  final TextEditingController _messageController = TextEditingController();
  bool _busy = false;

  OverlayEntry? _rowMenuEntry;

  bool _hasRemote = false;

  bool _needsPush = false;

  bool _pendingPush = false;

  bool get _canPush => !_busy && _inProgress == null;

  static const double _messageMinHeight = 34;
  static const double _messageMaxHeight = 240;
  double _messageHeight = 66;
  bool _messageHandleHovered = false;
  bool _messageResizing = false;

  bool get _canCommit =>
      !_busy &&
      _selected.isNotEmpty &&
      _messageController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    ThemeService.instance.palette.addListener(_onAppearanceChanged);
    AppSettings.instance.language.addListener(_onAppearanceChanged);
    RepoWatcher.instance.ensureStarted();
    _rootPath = RepoWatcher.instance.rootPath;
    _reloadChanges();
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    ThemeService.instance.palette.removeListener(_onAppearanceChanged);
    AppSettings.instance.language.removeListener(_onAppearanceChanged);
    _reloadTimer?.cancel();
    _hideRowMenu();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onAppearanceChanged() {
    if (mounted) setState(() {});
  }

  void _onRepositoryChanged() {
    final String? root = RepoWatcher.instance.rootPath;
    if (root != _rootPath) {
      _rootPath = root;
      _reloadTimer?.cancel();
      _messageController.clear();
      _selected.clear();
      _changes = const <_ChangeEntry>[];
      _error = null;
      _hasRemote = false;
      _needsPush = false;
      _pendingPush = false;
      if (mounted) setState(() {});
    }
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 120), _reloadChanges);
  }

  Future<void> _reloadChanges() async {
    final int version = ++_reloadVersion;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!RepoWatcher.instance.hasGitRepository) {
      if (_changes.isNotEmpty || _selected.isNotEmpty || _error != null) {
        setState(() {
          _changes = const <_ChangeEntry>[];
          _selected.clear();
          _error = null;
        });
      }
      return;
    }

    RepoWatcher.instance.beginGitStatus();
    try {
      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'status',
          '--porcelain=v1',
          '-z',
          '--untracked-files=all',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted || version != _reloadVersion) return;
      if (result.exitCode != 0) {
        setState(() {
          _changes = const <_ChangeEntry>[];
          _selected.clear();
          _error = 'Unable to read Git status';
        });
        return;
      }

      final List<_ChangeEntry> changes = _parseStatus(result.stdout as String);
      final String? inProgress = await _detectInProgress(root);
      final _RemoteInfo remote = await _detectRemoteInfo(root);
      if (!mounted || version != _reloadVersion) return;
      final Set<String> paths = changes.map((entry) => entry.path).toSet();
      setState(() {
        _changes = changes;
        _selected.retainWhere(paths.contains);
        _error = null;
        _inProgress = inProgress;
        _hasRemote = remote.hasRemote;
        _needsPush = remote.needsPush;
      });
    } on ProcessException {
      if (!mounted || version != _reloadVersion) return;
      setState(() {
        _changes = const <_ChangeEntry>[];
        _selected.clear();
        _error = 'Git is not available';
      });
    } finally {
      RepoWatcher.instance.endGitStatus();
    }
  }

  Future<String?> _detectInProgress(String root) async {
    Future<bool> exists(String name) async {
      final ProcessResult r = await GitExec.run(
        <String>['-C', root, 'rev-parse', '--git-path', name],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (r.exitCode != 0) return false;
      final String raw = (r.stdout as String).trim();
      if (raw.isEmpty) return false;
      final String path = File(raw).isAbsolute ? raw : '$root/$raw';
      return FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
    }

    if (await exists('MERGE_HEAD')) return 'merge';
    if (await exists('rebase-merge') || await exists('rebase-apply')) {
      return 'rebase';
    }
    if (await exists('CHERRY_PICK_HEAD')) return 'cherry-pick';
    if (await exists('REVERT_HEAD')) return 'revert';
    return null;
  }

  Future<_RemoteInfo> _detectRemoteInfo(String root) async {
    final ProcessResult remotes = await GitExec.run(
      <String>['-C', root, 'remote'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    final bool hasRemote =
        remotes.exitCode == 0 &&
        (remotes.stdout as String)
            .split('\n')
            .any((String line) => line.trim().isNotEmpty);
    if (!hasRemote) {
      _pendingPush = false;
      return const _RemoteInfo(hasRemote: false, needsPush: false);
    }

    final ProcessResult upstream = await GitExec.run(
      <String>[
        '-C',
        root,
        'rev-parse',
        '--abbrev-ref',
        '--symbolic-full-name',
        '@{u}',
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (upstream.exitCode != 0) {
      return _RemoteInfo(hasRemote: true, needsPush: _pendingPush);
    }

    final ProcessResult ahead = await GitExec.run(
      <String>['-C', root, 'rev-list', '--count', '@{u}..HEAD'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    final int count = ahead.exitCode == 0
        ? (int.tryParse((ahead.stdout as String).trim()) ?? 0)
        : 0;
    return _RemoteInfo(hasRemote: true, needsPush: count > 0);
  }

  Future<ProcessResult> _runPush(String root) async {
    final ProcessResult result = await RemoteOperationProgress.run(
      'Pushing…',
      () async => GitExec.run(
        <String>['-C', root, ...await PushSettings.pushArgs(root)],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ),
    );
    if (result.exitCode == 0) return result;
    final String text = '${result.stderr}\n${result.stdout}'.toLowerCase();
    if (!text.contains('no upstream') && !text.contains('set-upstream')) {
      return result;
    }
    final ProcessResult remotes = await GitExec.run(
      <String>['-C', root, 'remote'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    final String remote = (remotes.stdout as String)
        .split('\n')
        .map((String line) => line.trim())
        .firstWhere((String line) => line.isNotEmpty, orElse: () => 'origin');
    return RemoteOperationProgress.run(
      'Pushing…',
      () => GitExec.run(
        <String>['-C', root, 'push', '-u', remote, 'HEAD'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ),
    );
  }

  Future<void> _openConflictResolver(_ChangeEntry entry) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final bool saved = await ConflictResolveDialog.show(
      context,
      rootPath: root,
      path: entry.path,
    );
    if (saved && mounted) await _reloadChanges();
  }

  double _pushMenuWidth(List<String> labels) {
    double widest = 0;
    for (final String label in labels) {
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(fontFamily: 'Microsoft YaHei UI', fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return (widest + 20 + 12).clamp(148.0, 264.0).toDouble();
  }

  void _showPushMenu(Offset global) {
    _hideRowMenu();
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    final BuildContext hostContext = context;
    final Object tapGroup = Object();
    final Size screen = MediaQuery.of(context).size;
    final bool hasOverride = PushSettings.explicitTarget != null;
    final double menuWidth = _pushMenuWidth(<String>[
      'Push settings…',
      if (hasOverride) _t('Follow current branch'),
    ]);
    final double menuHeight = hasOverride ? 72 : 40;
    final Offset position = Offset(
      global.dx.clamp(0.0, math.max(0.0, screen.width - menuWidth - 12)),
      global.dy.clamp(0.0, math.max(0.0, screen.height - menuHeight - 12)),
    );

    _rowMenuEntry = OverlayEntry(
      builder: (BuildContext overlayContext) => Positioned(
        left: position.dx,
        top: position.dy,
        child: TapRegion(
          groupId: tapGroup,
          onTapOutside: (_) => _hideRowMenu(),
          child: Theme(
            data: theme,
            child: DefaultTextStyle(
              style: textStyle,
              child: Material(
                color: Colors.transparent,
                child: ToolsMenu(
                  width: menuWidth + 8,
                  animationDuration: const Duration(milliseconds: 120),
                  animationCurve: Curves.easeOutCubic,
                  scaleAlignment: Alignment.topLeft,
                  children: <Widget>[
                    ToolButton(
                      onPress: () {
                        _hideRowMenu();
                        showPushSettingsDialog(hostContext, root: root);
                      },
                      text: 'Push settings…',
                    ),
                    if (hasOverride)
                      ToolButton(
                        onPress: () {
                          _hideRowMenu();
                          PushSettings.setTarget(null);
                          _showInfo('Push target follows the current branch');
                        },
                        text: _t('Follow current branch'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_rowMenuEntry!);
  }

  Future<void> _pickAndRestore() async {
    if (_busy) return;
    await RestoreService.pickAndRestore(context);
    if (mounted) await _reloadChanges();
  }

  Future<void> _restorePaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final String preview = paths.take(5).join('\n');
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Restore files'),
      message:
          'Discard working tree changes in ${paths.length} file(s)?\n\n'
          '$preview${paths.length > 5 ? '\n...' : ''}\n\n'
          'This cannot be undone.',
      confirmLabel: _t('Restore'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await RestoreService.restore(context, paths: paths);
    if (mounted) await _reloadChanges();
  }

  void _showRowMenu(Offset global, _ChangeEntry entry) {
    _hideRowMenu();
    final List<String> targets =
        (_selected.contains(entry.path) && _selected.isNotEmpty)
        ? (_selected.toList()..sort())
        : <String>[entry.path];
    final bool hasUntracked = _changes
        .where((_ChangeEntry e) => targets.contains(e.path))
        .any((_ChangeEntry e) => e.code == '??');

    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    final MenuTreeController tree = MenuTreeController();
    final Size screen = MediaQuery.of(context).size;
    const double menuWidth = 176;
    final Offset position = Offset(
      global.dx.clamp(0.0, math.max(0.0, screen.width - menuWidth - 12)),
      global.dy.clamp(0.0, math.max(0.0, screen.height - 3 * 32.0 - 12)),
    );

    void run() {
      _hideRowMenu();
      _restorePaths(targets);
    }

    final BuildContext hostContext = context;

    _rowMenuEntry = OverlayEntry(
      builder: (BuildContext overlayContext) => Positioned(
        left: position.dx,
        top: position.dy,
        child: MenuTreeScope(
          controller: tree,
          child: TapRegion(
            groupId: tree.groupId,
            onTapOutside: (_) => _hideRowMenu(),
            child: Theme(
              data: theme,
              child: DefaultTextStyle(
                style: textStyle,
                child: Material(
                  color: Colors.transparent,
                  child: ToolsMenu(
                    width: menuWidth + 8,
                    animationDuration: const Duration(milliseconds: 120),
                    animationCurve: Curves.easeOutCubic,
                    scaleAlignment: Alignment.topLeft,
                    children: <Widget>[
                      ToolButton(
                        onPress: () {
                          _hideRowMenu();
                          _openDiff(entry);
                        },
                        text: _t('Open diff'),
                      ),
                      ToolButton(
                        onPress: run,
                        text: _t('Restore'),
                        fontColor: ThemeService.instance.palette.value.danger,
                        hoverFontColor: const Color(0xFFC13B3B),
                      ),
                      if (hasUntracked)
                        ToolButton(
                          onPress: () {
                            _hideRowMenu();
                            AppPopup.warning(
                              hostContext,
                              'Untracked files cannot be restored by git; '
                              'delete them manually if they are not needed.',
                              title: LocalizationService.instance.t('Untracked file'),
                            );
                          },
                          text: 'Untracked file…',
                          fontColor: ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F))),
                          hoverFontColor: const Color(0xFF9A6500),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_rowMenuEntry!);
  }

  void _hideRowMenu() {
    final OverlayEntry? entry = _rowMenuEntry;
    if (entry == null) return;
    _rowMenuEntry = null;
    entry.remove();
    entry.dispose();
  }

  Future<void> _resolveAllWithWorkspace() async {
    if (_busy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final List<String> conflicts = _changes
        .where((_ChangeEntry e) => e.status == 'U')
        .map((_ChangeEntry e) => e.path)
        .toList();
    if (conflicts.isEmpty) return;
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Mark all resolved'),
      message: LocalizationService.instance.t(
        'Mark {count} conflicted file(s) as resolved using their current working-tree content?',
        <String, Object?>{'count': conflicts.length},
      ),
      confirmLabel: LocalizationService.instance.t('Mark resolved'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'add', '--', ...conflicts],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(_firstLine(result));
        return;
      }
      await _reloadChanges();
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const Map<String, String> _nonInteractiveGitEnv = <String, String>{
    'GIT_EDITOR': ':',
    'GIT_SEQUENCE_EDITOR': ':',
    'GIT_MERGE_AUTOEDIT': 'no',
    'GIT_TERMINAL_PROMPT': '0',
  };

  static Future<ProcessResult> _runGit(
    List<String> args, {
    bool nonInteractive = false,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final Process process = await GitExec.start(
      args,
      environment: nonInteractive
          ? <String, String>{...Platform.environment, ..._nonInteractiveGitEnv}
          : null,
    );
    final Future<String> stdoutText = const Utf8Decoder(allowMalformed: true)
        .bind(process.stdout)
        .join();
    final Future<String> stderrText = const Utf8Decoder(allowMalformed: true)
        .bind(process.stderr)
        .join();
    int code;
    try {
      code = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      process.kill();
      code = -1;
    }
    return ProcessResult(process.pid, code, await stdoutText, await stderrText);
  }

  Future<void> _continueOperation() async {
    if (_busy || _inProgress == null) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() => _busy = true);
    try {
      final List<String> args = switch (_inProgress) {
        'merge' => <String>['-C', root, 'merge', '--continue'],
        'rebase' => <String>['-C', root, 'rebase', '--continue'],
        'revert' => <String>['-C', root, 'revert', '--continue'],
        'cherry-pick' => <String>['-C', root, 'cherry-pick', '--continue'],
        _ => <String>[],
      };
      if (args.isEmpty) return;
      final ProcessResult result = await _runGit(args, nonInteractive: true);
      await _reloadChanges();
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(
          result.exitCode == -1
              ? 'Git $_inProgress --continue timed out'
              : _firstLine(result),
        );
        return;
      }
      _showInfo('Continued ${_inProgress}');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _abortOperation() async {
    if (_busy || _inProgress == null) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final bool confirmed = await AppPopup.confirm(
      context,
      title: 'Abort ${_inProgress}?',
      message:
          'Discard the in-progress ${_inProgress} and its unresolved '
          'conflicts? This cannot be undone.',
      confirmLabel: LocalizationService.instance.t('Abort'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final List<String> args = switch (_inProgress) {
        'merge' => <String>['-C', root, 'merge', '--abort'],
        'rebase' => <String>['-C', root, 'rebase', '--abort'],
        'revert' => <String>['-C', root, 'revert', '--abort'],
        'cherry-pick' => <String>['-C', root, 'cherry-pick', '--abort'],
        _ => <String>[],
      };
      if (args.isEmpty) return;
      final ProcessResult result = await _runGit(args, nonInteractive: true);
      await _reloadChanges();
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(
          result.exitCode == -1
              ? 'Git $_inProgress --abort timed out'
              : _firstLine(result),
        );
        return;
      }
      _showInfo('Aborted ${_inProgress}');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _initializeRepository() async {
    if (_busy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    setState(() => _busy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'init'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(_firstLine(result));
        return;
      }
      RepoWatcher.instance.openDirectory(Directory(root));
      await _reloadChanges();
      if (!mounted) return;
      _showInfo('Initialized Git repository');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _commit({required bool push}) async {
    if (!_canCommit) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    final String message = _messageController.text.trim();
    final List<String> paths = _selected.toList()..sort();
    setState(() => _busy = true);

    try {
      final List<ProcessResult> probes = await Future.wait<ProcessResult>([
        GitExec.run(
          <String>['-C', root, 'diff', '--name-only', '-z', '--', ...paths],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ),
        GitExec.run(
          <String>[
            '-C',
            root,
            'diff',
            '--cached',
            '--name-only',
            '-z',
            '--',
            ...paths,
          ],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ),
        GitExec.run(
          <String>[
            '-C',
            root,
            'ls-files',
            '--others',
            '--exclude-standard',
            '-z',
            '--',
            ...paths,
          ],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ),
      ]);
      if (!mounted) return;
      final Set<String> unstaged = _nulPaths(probes[0]);
      final Set<String> staged = _nulPaths(probes[1]);
      final Set<String> untracked = _nulPaths(probes[2]);
      final List<String> toAdd = paths
          .where(
            (String path) =>
                unstaged.contains(path) ||
                untracked.contains(path) ||
                !staged.contains(path),
          )
          .toList();

      if (toAdd.isNotEmpty) {
        final ProcessResult addResult = await GitExec.run(
          <String>['-C', root, 'add', '-A', '--', ...toAdd],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (!mounted) return;
        if (addResult.exitCode != 0) {
          _showError(_firstLine(addResult));
          return;
        }
      }

      final ProcessResult commitResult = await GitExec.run(
        <String>['-C', root, 'commit', '-m', message, '--', ...paths],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (commitResult.exitCode != 0) {
        _showError(_firstLine(commitResult));
        return;
      }

      if (push) {
        final ProcessResult pushResult = await _runPush(root);
        if (!mounted) return;
        if (pushResult.exitCode != 0) {
          _pendingPush = true;
          _messageController.clear();
          await _reloadChanges();
          if (!mounted) return;
          _showError('Committed, but push failed: ${_firstLine(pushResult)}');
          return;
        }
        _pendingPush = false;
      } else if (_hasRemote) {
        _pendingPush = true;
      }

      _messageController.clear();
      await _reloadChanges();
      if (!mounted) return;
      _showInfo(push ? 'Committed and pushed' : 'Committed');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _push() async {
    if (_busy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    setState(() => _busy = true);
    try {
      final ProcessResult result = await _runPush(root);
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(_firstLine(result));
        return;
      }
      _pendingPush = false;
      await _reloadChanges();
      if (!mounted) return;
      _showInfo('Pushed');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static Set<String> _nulPaths(ProcessResult result) {
    if (result.exitCode != 0) return <String>{};
    return (result.stdout as String)
        .split('\u0000')
        .where((String path) => path.isNotEmpty)
        .toSet();
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  void _showError(String message) {
    if (!mounted) return;
    AppPopup.error(context, message);
  }

  void _showInfo(String message) {
    if (!mounted) return;
    AppPopup.info(context, message);
  }

  static List<_ChangeEntry> _parseStatus(String output) {
    final List<String> records = output.split('\u0000');
    final List<_ChangeEntry> changes = <_ChangeEntry>[];
    for (int i = 0; i < records.length; i++) {
      final String record = records[i];
      if (record.length < 4) continue;

      final String code = record.substring(0, 2);
      final String path = record.substring(3);
      if (code.contains('R') || code.contains('C')) {
        if (i + 1 < records.length) i++;
      }
      changes.add(_ChangeEntry(path, _statusFor(code), code));
    }
    return changes;
  }

  static String _statusFor(String code) {
    if (code.contains('U') || code == 'AA' || code == 'DD') return 'U';
    if (code.contains('D')) return 'D';
    if (code.contains('R') || code.contains('C')) return 'R';
    if (code.contains('A') || code == '??') return 'A';
    return 'M';
  }

  CheckState get _selectAllState {
    if (_selected.isEmpty) return CheckState.unchecked;
    if (_selected.length == _changes.length) return CheckState.checked;
    return CheckState.indeterminate;
  }

  void _toggleFile(String path) {
    if (_busy) return;
    setState(() {
      if (!_selected.remove(path)) _selected.add(path);
    });
  }

  void _toggleAll() {
    if (_busy) return;
    setState(() {
      if (_selected.length == _changes.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(_changes.map((entry) => entry.path));
      }
    });
  }

  void _openDiff(_ChangeEntry entry) {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    showDiffDialog(
      context,
      rootPath: root,
      path: entry.path,
      status: entry.status,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!RepoWatcher.instance.hasGitRepository) {
      return _buildNoRepositoryState();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_inProgress != null || _conflictCount > 0) _buildConflictBanner(),
        _buildSelectAllHeader(),
        Divider(
          height: 1,
          thickness: 1,
          color: ThemeService.instance.palette.value.border,
          indent: 8,
          endIndent: 8,
        ),
        Expanded(
          child: _changes.isEmpty
              ? _buildEmptyState()
              : Scrollbar(
                  controller: _scrollController,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    itemCount: _changes.length,
                    itemBuilder: (context, index) {
                      final entry = _changes[index];
                      return _ChangeRow(
                        key: ValueKey<String>(entry.path),
                        entry: entry,
                        selected: _selected.contains(entry.path),
                        onToggle: () => _toggleFile(entry.path),
                        onOpenDiff: () => entry.status == 'U'
                            ? _openConflictResolver(entry)
                            : _openDiff(entry),
                        onSecondaryTap: (Offset global) =>
                            _showRowMenu(global, entry),
                      );
                    },
                  ),
                ),
        ),
        _buildCommitPanel(),
      ],
    );
  }

  Widget _buildConflictBanner() {
    final String title = _conflictCount > 0
        ? '$_conflictCount conflicted file(s)'
        : '${_inProgress} in progress';
    return Container(
      margin: const EdgeInsets.fromLTRB(6, 6, 6, 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _p.tint(const Color(0xFFFDF3DA), alpha: 0.20),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: _p.tint(const Color(0xFFF0D99A), alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.warning_amber_rounded,
                size: 15,
                color: ThemeService.instance.palette.value.onTint(Color(0xFFB7791F)),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF8A5A00),
                  ),
                ),
              ),
            ],
          ),
          if (_conflictCount > 0) ...[
            const SizedBox(height: 4),
            Text(LocalizationService.instance.t('Open a conflicted file to resolve it, or mark all as resolved.'),
              style: const TextStyle(fontSize: 11, color: Color(0xFF8A5A00)),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              if (_conflictCount > 0)
                _BannerAction(
                  label: LocalizationService.instance.t('Mark all resolved'),
                  enabled: !_busy,
                  onTap: _resolveAllWithWorkspace,
                ),
              if (_inProgress != null)
                _BannerAction(
                  label: '${LocalizationService.instance.t('Continue')} $_inProgress',
                  enabled: !_busy && _conflictCount == 0,
                  onTap: _continueOperation,
                ),
              if (_inProgress != null)
                _BannerAction(
                  label: '${LocalizationService.instance.t('Abort')} $_inProgress',
                  enabled: !_busy,
                  onTap: _abortOperation,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoRepositoryState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.folder_outlined,
              size: 26,
              color: Color(0xFFB9BEC6),
            ),
            const SizedBox(height: 8),
            Text(LocalizationService.instance.t('Not a Git repository'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: ThemeService.instance.palette.value.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _t('Initialize Git in this folder to track changes.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: 166,
              child: _buildActionButton(
                label: LocalizationService.instance.t('Initialize Git Repository'),
                primary: true,
                enabled: !_busy,
                onPress: _initializeRepository,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommitPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: ThemeService.instance.palette.value.border),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildMessageResizeHandle(),
          InputBox(
            controller: _messageController,
            enabled: !_busy,
            height: _messageHeight,
            expands: true,
            minLines: null,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            hintText: _t('Commit message'),
            hintStyle: TextStyle(
              fontSize: 11.5,
              color: ThemeService.instance.palette.value.muted,
            ),
            textStyle: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: ThemeService.instance.palette.value.text,
            ),
            textAlignVertical: TextAlignVertical.top,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 7,
            ),
            fillColor: _p.surfaceAlt,
            enabledFillColor: _p.surfaceAlt,
            hoverFillColor: _p.hover,
            focusFillColor: _p.surfaceAlt,
            disabledFillColor: _p.surfaceAlt,
            enabledBorderColor: _p.border,
            hoverBorderColor: ThemeService.instance.palette.value.border,
            focusColor: ThemeService.instance.palette.value.accent,
            focusedBorderWidth: 1.2,
            borderRadius: 6,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!_hasRemote)
                Expanded(
                  child: _buildActionButton(
                    label: _t('Commit'),
                    primary: true,
                    enabled: _canCommit,
                    onPress: () => _commit(push: false),
                  ),
                )
              else if (_needsPush)
                Expanded(
                  child: _buildActionButton(
                    label: LocalizationService.instance.t('Push'),
                    primary: true,
                    enabled: _canPush,
                    onPress: _push,
                    onSecondaryTap: _showPushMenu,
                  ),
                )
              else ...[
                Expanded(
                  child: _buildActionButton(
                    label: _t('Commit'),
                    primary: false,
                    enabled: _canCommit,
                    onPress: () => _commit(push: false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildActionButton(
                    label: _t('Commit & Push'),
                    primary: true,
                    enabled: _canCommit,
                    onPress: () => _commit(push: true),
                    onSecondaryTap: _showPushMenu,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMessageResizeHandle() {
    final bool active = _messageHandleHovered || _messageResizing;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      onEnter: (_) => setState(() => _messageHandleHovered = true),
      onExit: (_) => setState(() => _messageHandleHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => setState(() => _messageResizing = true),
        onVerticalDragUpdate: (DragUpdateDetails details) {
          setState(() {
            _messageHeight = (_messageHeight - details.delta.dy).clamp(
              _messageMinHeight,
              _messageMaxHeight,
            );
          });
        },
        onVerticalDragEnd: (_) => setState(() => _messageResizing = false),
        onVerticalDragCancel: () => setState(() => _messageResizing = false),
        child: SizedBox(
          height: 10,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              width: 32,
              height: 3,
              decoration: BoxDecoration(
                color: active
                    ? const Color(0xFF9DBEF5)
                    : ThemeService.instance.palette.value.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required bool primary,
    required bool enabled,
    required VoidCallback onPress,
    ValueChanged<Offset>? onSecondaryTap,
  }) {
    final Color background = !enabled
        ? _p.surfaceAlt
        : primary
        ? _p.accent
        : _p.surface;
    final Color hoverBackground = !enabled
        ? background
        : primary
        ? _p.accent
        : _p.hover;
    final Color fontColor = !enabled
        ? _p.muted
        : primary
        ? _p.surface
        : _p.text;

    final Widget button = IgnorePointer(
      ignoring: !enabled,
      child: HoverTextButton(
        onPress: onPress,
        str: label,
        height: 30,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        radius: 6,
        background: background,
        hoverBackground: hoverBackground,
        fontColor: fontColor,
        hoverFontColor: fontColor,
        border: primary
            ? null
            : Border.all(
                color: enabled
                    ? ThemeService.instance.palette.value.border
                    : _p.surfaceAlt,
              ),
      ),
    );
    if (onSecondaryTap == null) return button;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (TapUpDetails details) =>
          onSecondaryTap(details.globalPosition),
      child: button,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Text(
        _error ?? _t('No changes'),
        style: TextStyle(
          fontSize: 12,
          color: ThemeService.instance.palette.value.muted,
        ),
      ),
    );
  }

  Widget _buildSelectAllHeader() {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            HoverCheckButton(
              value: _selectAllState,
              tristate: true,
              size: 14,
              radius: 3.5,
              uncheckedBorderColor: _p.border,
              uncheckedHoverBorderColor: _p.accent,
              uncheckedHoverBorderWidth: 1,
              indeterminateBorderColor:
                  ThemeService.instance.palette.value.accent,
              indeterminateHoverBorderColor:
                  ThemeService.instance.palette.value.accent,
              indeterminateInnerColor:
                  ThemeService.instance.palette.value.accent,
              indeterminateHoverInnerColor: ThemeService.instance.palette.value.accent,
              checkedBorderColor: _p.accent,
              checkedHoverBorderColor: _p.accent,
              checkedBackgroundColor: _p.accent,
              checkedHoverBackgroundColor: _p.accent,
              checkIconSize: 9,
              mouseCursor: SystemMouseCursors.basic,
              onChanged: (_) => _toggleAll(),
            ),
            const SizedBox(width: 9),
            Text(
              _t('Select All'),
              style: TextStyle(fontSize: 12.5, color: _p.muted),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${_selected.length}/${_changes.length}',
                    style: TextStyle(
                      fontSize: 11,
                      color: ThemeService.instance.palette.value.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: BranchSelector(maxWidth: 104)),
                  const SizedBox(width: 6),
                  Opacity(
                    opacity: _busy || _changes.isEmpty ? 0.45 : 1,
                    child: IgnorePointer(
                      ignoring: _busy || _changes.isEmpty,
                      child: HoverTextButton(
                        onPress: _pickAndRestore,
                        str: _t('Restore'),
                        width: 56,
                        height: 22,
                        fontSize: 11,
                        radius: 5,
                        background: _p.surfaceAlt,
                        hoverBackground: _p.hover,
                        fontColor: _p.text,
                        hoverFontColor: _p.accent,
                        border: Border.all(color: _p.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerAction extends StatefulWidget {
  const _BannerAction({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_BannerAction> createState() => _BannerActionState();
}

class _BannerActionState extends State<_BannerAction> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 100),
          opacity: widget.enabled ? 1 : 0.4,
          child: Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered && widget.enabled ? _p.hover : _p.surface,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: _p.border),
            ),
            child: Text(
              widget.label,
              style: TextStyle(fontSize: 11, color: _p.text),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangeRow extends StatefulWidget {
  final _ChangeEntry entry;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onOpenDiff;

  final ValueChanged<Offset> onSecondaryTap;

  const _ChangeRow({
    super.key,
    required this.entry,
    required this.selected,
    required this.onToggle,
    required this.onOpenDiff,
    required this.onSecondaryTap,
  });

  @override
  State<_ChangeRow> createState() => _ChangeRowState();
}

class _ChangeRowState extends State<_ChangeRow> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final int slash = entry.path.lastIndexOf('/');
    final String name = slash == -1
        ? entry.path
        : entry.path.substring(slash + 1);
    final String directory = slash == -1 ? '' : entry.path.substring(0, slash);

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpenDiff,
        onSecondaryTapUp: (TapUpDetails details) =>
            widget.onSecondaryTap(details.globalPosition),
        child: Container(
          height: 32,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _hovered ? _p.hover : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              HoverCheckButton(
                value: widget.selected
                    ? CheckState.checked
                    : CheckState.unchecked,
                size: 14,
                radius: 3.5,
                uncheckedBorderColor: _p.border,
                uncheckedHoverBorderColor: _p.accent,
                uncheckedHoverBorderWidth: 1,
                checkedBorderColor: _p.accent,
                checkedHoverBorderColor: _p.accent,
                checkedBackgroundColor: _p.accent,
                checkedHoverBackgroundColor: _p.accent,
                checkIconSize: 9,
                mouseCursor: SystemMouseCursors.basic,
                onChanged: (_) => widget.onToggle(),
              ),
              const SizedBox(width: 8),
              _StatusBadge(status: entry.status),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: _p.text,
                    ),
                    children: [
                      if (directory.isNotEmpty)
                        TextSpan(
                          text: '  $directory',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: _p.muted,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final (Color lightFg, Color lightBg) = switch (status) {
      'A' => (ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2F855A))), const Color(0xFFE6F4EA)),
      'D' => (
        ThemeService.instance.palette.value.danger,
        const Color(0xFFFDECEC),
      ),
      'R' => (ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF6B46C1))), const Color(0xFFF0E9FC)),
      'U' => (ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFF2B6CB0))), const Color(0xFFE8F0FE)),
      _ => (ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F))), const Color(0xFFFDF3DA)),
    };
    final Color foreground = palette.onTint(lightFg, whiten: 0.45);
    final Color background = palette.tint(lightBg, alpha: 0.18);

    return Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class _ChangeEntry {
  final String path;
  final String status;

  final String code;

  const _ChangeEntry(this.path, this.status, this.code);
}

class _RemoteInfo {
  final bool hasRemote;
  final bool needsPush;

  const _RemoteInfo({required this.hasRemote, required this.needsPush});
}
