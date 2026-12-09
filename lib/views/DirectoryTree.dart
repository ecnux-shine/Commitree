import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../core/AppSettings.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../dialogs/GitignoreDialog.dart';
import '../dialogs/ImageViewerDialog.dart';
import '../dialogs/NameInputDialog.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/LoadingDialog.dart';
import '../dialogs/MarkdownViewerDialog.dart';
import '../core/RepoWatcher.dart';
import '../core/RepoCache.dart';
import '../core/GitignoreCache.dart';
import '../core/GitignoreEngine.dart' hide buildUpdatedGitignore;
import '../core/TreeIcons.dart';
import '../core/FileOpen.dart';
import '../core/AppPopup.dart';

class DirectoryTree extends StatefulWidget {
  const DirectoryTree({super.key});

  @override
  State<DirectoryTree> createState() => _DirectoryTreeState();
}

const int _textViewerLimit = 2 * 1024 * 1024;

class _DirectoryTreeState extends State<DirectoryTree> {
  final ScrollController _scrollController = ScrollController();

  final Set<String> _expanded = <String>{};

  late Directory _rootDirectory;
  late _TreeNode _repository;
  late String _rootPath;

  List<String>? _allFilesCache;

  String? _ignoredCachePath;
  int? _ignoredCacheMtime;
  Set<String>? _ignoredCache;

  List<_GitignoreRule> _rootIgnoreRules = const <_GitignoreRule>[];

  OverlayEntry? _contextMenuEntry;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.ensureStarted();
    _rootPath = RepoWatcher.instance.rootPath ?? _findRepositoryRoot().path;
    _rootDirectory = Directory(_rootPath);
    final String rootName = _nameOf(_rootPath);
    _repository = _TreeNode(rootName, '', isFolder: true);
    _loadRootIgnoreRules();
    _repository.children = _readChildren('');
    _expanded.add(rootName);
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    ThemeService.instance.palette.addListener(_onPaletteChanged);
    AppSettings.instance.language.addListener(_onPaletteChanged);
  }

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  String _nameOf(String path) {
    final List<String> parts = path.split(RegExp(r'[\\/]'))
      ..removeWhere((part) => part.isEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  List<_TreeNode> _readChildren(String relativePath) {
    final String directoryPath = relativePath.isEmpty
        ? _rootDirectory.path
        : '${_rootDirectory.path}${Platform.pathSeparator}'
              '${relativePath.replaceAll('/', Platform.pathSeparator)}';

    List<FileSystemEntity> entities;
    try {
      entities = Directory(directoryPath).listSync(followLinks: false);
    } on FileSystemException {
      return [];
    }

    final List<_TreeNode> nodes = [];
    for (final FileSystemEntity entity in entities) {
      final String name = _nameOf(entity.path);
      if (name == '.git') continue;
      final String childPath = relativePath.isEmpty
          ? name
          : '$relativePath/$name';
      nodes.add(_TreeNode(name, childPath, isFolder: entity is Directory));
    }
    nodes.sort((a, b) {
      if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return nodes;
  }

  void _loadChildren(_TreeNode node) {
    node.children ??= _readChildren(node.relativePath);
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    AppSettings.instance.language.removeListener(_onPaletteChanged);
    _hideContextMenu();
    _scrollController.dispose();
    super.dispose();
  }

  void _onRepositoryChanged() {
    if (!mounted) return;
    final String? rootPath = RepoWatcher.instance.rootPath;
    if (rootPath == null) return;
    RepoCache.invalidate(rootPath);

    if (rootPath != _rootPath) {
      _rootPath = rootPath;
      _rootDirectory = Directory(rootPath);
      final String rootName = _nameOf(rootPath);
      _repository = _TreeNode(rootName, '', isFolder: true);
      _repository.children = _readChildren('');
      _expanded
        ..clear()
        ..add(rootName);
      _allFilesCache = null;
      _ignoredCachePath = null;
      _ignoredCacheMtime = null;
      _ignoredCache = null;
      _loadRootIgnoreRules();
      setState(() {});
      return;
    }

    _allFilesCache = null;
    _ignoredCachePath = null;
    _ignoredCacheMtime = null;
    _ignoredCache = null;
    _loadRootIgnoreRules();
    _repository.children = _readChildren('');

    void restore(_TreeNode node, String parentPath) {
      final String path = '$parentPath/${node.name}';
      if (!node.isFolder || !_expanded.contains(path)) {
        node.children = null;
        return;
      }
      node.children = _readChildren(node.relativePath);
      for (final child in node.children!) {
        restore(child, path);
      }
    }

    for (final child in _repository.children!) {
      restore(child, _repository.name);
    }
    setState(() {});
  }

  void _toggle(String path, _TreeNode node) {
    if (!node.isFolder) return;
    setState(() {
      if (_expanded.remove(path)) return;
      _loadChildren(node);
      _expanded.add(path);
    });
  }

  Directory _findRepositoryRoot() => RepoWatcher.findRepositoryRoot();

  void _loadRootIgnoreRules() {
    try {
      final File file = File(
        '${_rootDirectory.path}${Platform.pathSeparator}.gitignore',
      );
      _rootIgnoreRules = file.existsSync()
          ? _parseGitignoreRules(file.readAsStringSync())
          : const <_GitignoreRule>[];
    } on FileSystemException {
      _rootIgnoreRules = const <_GitignoreRule>[];
    }
  }


  Future<Set<String>?> _analyzeGitignore(
    String text,
    List<String> allFiles,
    String basePath,
  ) async {
    final Map<String, Object?> result = await compute(
      _analyzeGitignoreInBackground,
      <Object?>[text, allFiles, basePath],
    );
    if (result['hasRules']! as bool) {
      return (result['ignored']! as List).cast<String>().toSet();
    }
    return null;
  }

  Future<void> _openGitignorePicker(String treePath) async {
    final String rootPrefix = '${_repository.name}/';
    final String relativePath = treePath.startsWith(rootPrefix)
        ? treePath.substring(rootPrefix.length)
        : treePath;
    final int slash = relativePath.lastIndexOf('/');
    final String basePath = slash < 0 ? '' : relativePath.substring(0, slash);
    final File gitignore = File(
      '${_rootDirectory.path}${Platform.pathSeparator}'
      '${relativePath.replaceAll('/', Platform.pathSeparator)}',
    );

    String existingText = '';
    try {
      if (gitignore.existsSync()) existingText = await gitignore.readAsString();
    } catch (error) {
      if (!mounted) return;
      AppPopup.error(context, 'Failed to read .gitignore: $error');
      return;
    }
    if (!mounted) return;

    final int mtime = gitignore.existsSync()
        ? gitignore.lastModifiedSync().millisecondsSinceEpoch
        : -1;
    final List<String>? memoryFiles = _allFilesCache;

    if (memoryFiles != null &&
        _ignoredCachePath == gitignore.path &&
        _ignoredCacheMtime == mtime) {
      await _showGitignoreEditor(
        allFiles: memoryFiles,
        initial: _ignoredCache,
        existingText: existingText,
        basePath: basePath,
        relativePath: relativePath,
        gitignore: gitignore,
      );
      return;
    }

    final Map<String, Object?>? cached = gitignore.existsSync()
        ? await compute(_readGitignoreCacheInBackground, <Object?>[
            _rootDirectory.path,
            basePath,
            gitignore.path,
          ])
        : null;
    if (cached != null) {
      final List<String> files = (cached['files']! as List).cast<String>();
      final Set<String> ignored = (cached['ignored']! as List)
          .cast<String>()
          .toSet();
      _allFilesCache = files;
      _ignoredCachePath = gitignore.path;
      _ignoredCacheMtime = mtime;
      _ignoredCache = ignored;
      await _showGitignoreEditor(
        allFiles: files,
        initial: ignored,
        existingText: existingText,
        basePath: basePath,
        relativePath: relativePath,
        gitignore: gitignore,
      );
      return;
    }

    if (memoryFiles != null) {
      final Set<String>? initial = await _analyzeGitignore(
        existingText,
        memoryFiles,
        basePath,
      );
      _ignoredCachePath = gitignore.path;
      _ignoredCacheMtime = mtime;
      _ignoredCache = initial;
      await _showGitignoreEditor(
        allFiles: memoryFiles,
        initial: initial,
        existingText: existingText,
        basePath: basePath,
        relativePath: relativePath,
        gitignore: gitignore,
      );
      return;
    }

    if (!mounted) return;
    final LoadingDialogHandle loading = await showLoadingDialog(
      context,
      message: LocalizationService.instance.t('Loading .gitignore...'),
    );

    late List<String> allFiles;
    Set<String>? initial;
    try {
      final Map<String, Object?> prepared = await compute(
        _prepareGitignoreInBackground,
        <Object?>[_rootDirectory.path, basePath, gitignore.path, existingText],
      ).timeout(const Duration(seconds: 120));
      allFiles = (prepared['files']! as List).cast<String>();
      _allFilesCache = allFiles;
      initial = prepared['hasRules']! as bool
          ? (prepared['ignored']! as List).cast<String>().toSet()
          : null;
      _ignoredCachePath = gitignore.path;
      _ignoredCacheMtime = mtime;
      _ignoredCache = initial;
    } catch (error) {
      loading.close();
      if (!mounted) return;
      AppPopup.error(context, 'Failed to read .gitignore: $error');
      return;
    }
    loading.close();

    if (!mounted) return;
    await _showGitignoreEditor(
      allFiles: allFiles,
      initial: initial,
      existingText: existingText,
      basePath: basePath,
      relativePath: relativePath,
      gitignore: gitignore,
    );
  }

  Future<void> _showGitignoreEditor({
    required List<String> allFiles,
    required Set<String>? initial,
    required String existingText,
    required String basePath,
    required String relativePath,
    required File gitignore,
  }) async {
    final GitignoreDialogResult? result = await showGitignoreDialog(
      context,
      allFiles: allFiles,
      initialSelected: initial,
      initialText: existingText,
      basePath: basePath,
      gitignorePath: gitignore.path,
      onExternalEdit: () {
        if (!mounted) return;
        _loadRootIgnoreRules();
        _rebuildTree();
      },
    );
    if (result == null || !mounted) return;
    final Set<String> selected = result.selectedFiles;
    final String? editedText = result.editedText;

    try {
      if (editedText != null) {
        final Map<String, Object?> written = await compute(
          _writeEditedGitignoreInBackground,
          <Object?>[
            _rootDirectory.path,
            basePath,
            gitignore.path,
            editedText,
            allFiles,
          ],
        );
        final Set<String> ignored = (written['ignored']! as List)
            .cast<String>()
            .toSet();
        _loadRootIgnoreRules();
        _rebuildTree();
        _ignoredCachePath = gitignore.path;
        _ignoredCacheMtime = gitignore.existsSync()
            ? gitignore.lastModifiedSync().millisecondsSinceEpoch
            : -1;
        _ignoredCache = ignored;
        if (!mounted) return;
        AppPopup.info(
          context,
          'Updated $relativePath (${ignored.length} ignored files)',
        );
        return;
      }

      final Set<String> baseline = initial ?? const <String>{};
      if (selected.length == baseline.length &&
          selected.containsAll(baseline)) {
        return;
      }

      await compute(_applyGitignoreInBackground, <Object?>[
        _rootDirectory.path,
        basePath,
        gitignore.path,
        existingText,
        baseline.toList(),
        selected.toList(),
        allFiles,
      ]);
      _loadRootIgnoreRules();
      _rebuildTree();
      _ignoredCachePath = gitignore.path;
      _ignoredCacheMtime = gitignore.existsSync()
          ? gitignore.lastModifiedSync().millisecondsSinceEpoch
          : -1;
      _ignoredCache = selected;
      if (!mounted) return;
      AppPopup.info(
        context,
        'Updated $relativePath (${selected.length} ignored files)',
      );
    } catch (error) {
      if (!mounted) return;
      AppPopup.error(context, 'Failed to write .gitignore: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _scrollController,
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [_buildBranch(_repository, 0, '')],
      ),
    );
  }

  String _absolutePath(String relativePath) => p.normalize(
    '${_rootDirectory.path}${Platform.pathSeparator}'
    '${relativePath.replaceAll('/', Platform.pathSeparator)}',
  );

  void _rebuildTree() {
    if (!mounted) return;
    final String rootName = _nameOf(_rootPath);
    _repository = _TreeNode(rootName, '', isFolder: true);
    _repository.children = _readChildren('');
    _allFilesCache = null;
    _ignoredCachePath = null;
    _ignoredCache = null;
    setState(() {});
    RepoWatcher.instance.refresh();
  }

  void _hideContextMenu() {
    final OverlayEntry? entry = _contextMenuEntry;
    if (entry == null) return;
    _contextMenuEntry = null;
    entry.remove();
    entry.dispose();
  }

  void _showContextMenu(Offset global, _TreeNode node, String relativePath) {
    _hideContextMenu();
    final bool isRoot = relativePath.isEmpty;
    final List<Widget> items = <Widget>[
      if (!isRoot)
        _TreeMenuItem(
          label: LocalizationService.instance.t('Rename'),
          onTap: () => _renameNode(node, relativePath),
        ),
      if (!isRoot)
        _TreeMenuItem(
          label: LocalizationService.instance.t('Delete'),
          onTap: () => _deleteNode(node, relativePath),
        ),
      if (node.isFolder)
        _TreeMenuItem(
          label: LocalizationService.instance.t('New file'),
          onTap: () => _createEntry(relativePath, isFolder: false),
        ),
      if (node.isFolder)
        _TreeMenuItem(
          label: LocalizationService.instance.t('New folder'),
          onTap: () => _createEntry(relativePath, isFolder: true),
        ),
      if (isRoot && !File(_absolutePath('.gitignore')).existsSync())
        _TreeMenuItem(
          label: LocalizationService.instance.t('Create .gitignore'),
          onTap: () => _createGitignore(),
        ),
      if (!node.isFolder)
        _TreeMenuItem(
          label: LocalizationService.instance.t('Open with...'),
          onTap: () => _openWith(relativePath),
        ),
      _TreeMenuItem(
        label: LocalizationService.instance.t('Show in Explorer'),
        onTap: () {
          _hideContextMenu();
          FileOpen.revealInExplorer(_absolutePath(relativePath));
        },
      ),
    ];

    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    final Size screen = MediaQuery.of(context).size;
    const double menuWidth = 160;
    final Offset position = Offset(
      global.dx.clamp(0.0, math.max(0.0, screen.width - menuWidth - 12)),
      global.dy.clamp(
        0.0,
        math.max(0.0, screen.height - items.length * 32.0 - 12),
      ),
    );
    final Object tapGroup = Object();

    _contextMenuEntry = OverlayEntry(
      builder: (BuildContext context) => Positioned(
        left: position.dx,
        top: position.dy,
        child: TapRegion(
          groupId: tapGroup,
          onTapOutside: (_) => _hideContextMenu(),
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
                  children: items,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_contextMenuEntry!);
  }

  Future<void> _renameNode(_TreeNode node, String relativePath) async {
    _hideContextMenu();
    final String? name = await NameInputDialog.show(
      context,
      title: LocalizationService.instance.t('Rename'),
      hintText: LocalizationService.instance.t('New name'),
      initialText: node.name,
      confirmLabel: LocalizationService.instance.t('Rename'),
    );
    if (name == null || !mounted || name == node.name) return;
    if (name.contains('/') ||
        name.contains('\\') ||
        name == '.' ||
        name == '..') {
      AppPopup.error(context, 'Invalid name');
      return;
    }
    final int slash = relativePath.lastIndexOf(RegExp(r'[\\/]'));
    final String parent = slash == -1 ? '' : relativePath.substring(0, slash);
    final String newRelative = parent.isEmpty ? name : '$parent/$name';
    final String target = _absolutePath(newRelative);
    if (File(target).existsSync() || Directory(target).existsSync()) {
      AppPopup.error(context, 'A file or folder with that name already exists');
      return;
    }
    try {
      final String source = _absolutePath(relativePath);
      if (node.isFolder) {
        Directory(source).renameSync(target);
      } else {
        File(source).renameSync(target);
      }
      _rebuildTree();
    } on FileSystemException catch (e) {
      if (mounted) AppPopup.error(context, e.message);
    }
  }

  Future<void> _deleteNode(_TreeNode node, String relativePath) async {
    _hideContextMenu();
    final bool confirmed = await AppPopup.confirm(
      context,
      title: node.isFolder ? 'Delete folder' : 'Delete file',
      message: node.isFolder
          ? 'Delete "${node.name}" and everything inside it? This cannot be undone.'
          : 'Delete "${node.name}"? This cannot be undone.',
      confirmLabel: LocalizationService.instance.t('Delete'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final String source = _absolutePath(relativePath);
      if (node.isFolder) {
        Directory(source).deleteSync(recursive: true);
      } else {
        File(source).deleteSync();
      }
      _rebuildTree();
    } on FileSystemException catch (e) {
      if (mounted) AppPopup.error(context, e.message);
    }
  }

  Future<void> _createEntry(
    String folderRelativePath, {
    required bool isFolder,
  }) async {
    _hideContextMenu();
    final String? name = await NameInputDialog.show(
      context,
      title: isFolder ? 'New folder' : 'New file',
      hintText: isFolder ? 'Folder name' : 'File name',
      confirmLabel: LocalizationService.instance.t('Create'),
    );
    if (name == null || !mounted) return;
    if (name.contains('/') ||
        name.contains('\\') ||
        name == '.' ||
        name == '..') {
      AppPopup.error(context, 'Invalid name');
      return;
    }
    final String relative = folderRelativePath.isEmpty
        ? name
        : '$folderRelativePath/$name';
    final String target = _absolutePath(relative);
    if (File(target).existsSync() || Directory(target).existsSync()) {
      AppPopup.error(context, 'A file or folder with that name already exists');
      return;
    }
    try {
      if (isFolder) {
        Directory(target).createSync();
        _expanded.add('${_repository.name}/$relative');
      } else {
        File(target).createSync();
      }
      _rebuildTree();
    } on FileSystemException catch (e) {
      if (mounted) AppPopup.error(context, e.message);
    }
  }

  Future<void> _createGitignore() async {
    _hideContextMenu();
    final String target = _absolutePath('.gitignore');
    if (File(target).existsSync()) return;
    try {
      File(target).createSync();
      _rebuildTree();
    } on FileSystemException catch (e) {
      if (mounted) AppPopup.error(context, e.message);
    }
  }

  Future<void> _openWith(String relativePath) async {
    _hideContextMenu();
    final String path = _absolutePath(relativePath);
    if (!await FileOpen.openWithSystem(path)) {
      await FileOpen.revealInExplorer(path);
    }
  }

  Future<void> _openFile(String name, String relativePath) async {
    if (relativePath.isEmpty) return;
    final String absolutePath = _absolutePath(relativePath);
    final File file = File(absolutePath);
    if (!file.existsSync()) {
      if (!mounted) return;
      await AppPopup.error(context, 'File not found: $name');
      return;
    }

    switch (FileOpen.classify(name)) {
      case FileOpenKind.image:
        await showImageViewer(context, path: absolutePath, name: name);
      case FileOpenKind.markdown:
        await showMarkdownViewer(context, path: absolutePath, name: name);
      case FileOpenKind.text:
        if (file.lengthSync() > _textViewerLimit) {
          if (!await FileOpen.openWithSystem(absolutePath)) {
            await FileOpen.revealInExplorer(absolutePath);
          }
          return;
        }
        if (!FileOpen.isProbablyText(file)) {
          await FileOpen.revealInExplorer(absolutePath);
          return;
        }
        await showMarkdownViewer(
          context,
          path: absolutePath,
          name: name,
          markdown: false,
        );
      case FileOpenKind.system:
        if (!await FileOpen.openWithSystem(absolutePath)) {
          await FileOpen.revealInExplorer(absolutePath);
        }
      case FileOpenKind.warning:
        if (!mounted) return;
        final bool open = await AppPopup.confirm(
          context,
          title: LocalizationService.instance.t('Cannot open in Commitree'),
          message:
              '"$name" is a binary executable, so Commitree can\'t display it. '
              'Open its location in File Explorer instead?',
          confirmLabel: LocalizationService.instance.t('Open in Explorer'),
          cancelLabel: LocalizationService.instance.t('Cancel'),
        );
        if (open) await FileOpen.revealInExplorer(absolutePath);
    }
  }

  Widget _buildBranch(_TreeNode node, int depth, String parentPath) {
    final String path = parentPath.isEmpty
        ? node.name
        : '$parentPath/${node.name}';
    final bool expanded = node.isFolder && _expanded.contains(path);

    final String rootPrefix = '${_repository.name}/';
    final String relativePath = path.startsWith(rootPrefix)
        ? path.substring(rootPrefix.length)
        : '';
    final bool ignored =
        relativePath.isNotEmpty &&
        _isIgnoredByGitignore(
          relativePath,
          _rootIgnoreRules,
          isDirectory: node.isFolder,
        );

    VoidCallback? onTap;
    if (node.isFolder) {
      onTap = () => _toggle(path, node);
    } else if (node.name == '.gitignore') {
      onTap = () {
        _openGitignorePicker(path);
      };
    } else {
      onTap = () => _openFile(node.name, relativePath);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TreeRow(
          node: node,
          depth: depth,
          expanded: expanded,
          ignored: ignored,
          onTap: onTap,
          onSecondaryTapUp: (TapUpDetails details) =>
              _showContextMenu(details.globalPosition, node, relativePath),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 170),
          reverseDuration: const Duration(milliseconds: 150),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (Widget child, Animation<double> animation) {
            return SizeTransition(
              sizeFactor: animation,
              alignment: Alignment.topCenter,
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: expanded
              ? Column(
                  key: ValueKey<String>('children-$path'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final child in node.children ?? const <_TreeNode>[])
                      _buildBranch(child, depth + 1, path),
                  ],
                )
              : SizedBox(
                  key: ValueKey<String>('collapsed-$path'),
                  width: double.infinity,
                  height: 0,
                ),
        ),
      ],
    );
  }
}

class _TreeRow extends StatefulWidget {
  final _TreeNode node;
  final int depth;
  final bool expanded;
  final bool ignored;
  final VoidCallback? onTap;
  final void Function(TapUpDetails)? onSecondaryTapUp;

  const _TreeRow({
    required this.node,
    required this.depth,
    required this.expanded,
    required this.ignored,
    this.onTap,
    this.onSecondaryTapUp,
  });

  @override
  State<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<_TreeRow> {
  AppPalette get _p => ThemeService.instance.palette.value;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final bool isFolder = node.isFolder;
    final bool isRoot = widget.depth == 0;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: Container(
          height: isRoot ? 32 : 26,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: EdgeInsets.only(left: 6 + widget.depth * 14, right: 6),
          decoration: BoxDecoration(
            color: _hovered ? _p.hover : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: isRoot ? 16 : 14,
                child: isFolder
                    ? AnimatedRotation(
                        turns: widget.expanded ? 0 : -0.25,
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        child: TreeIcons.chevron(
                          expanded: true,
                          size: isRoot ? 15 : 14,
                          color: TreeIcons.chevronColor(widget.expanded),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 2),
              _buildTreeIcon(node, isFolder, isRoot),
              SizedBox(width: isRoot ? 8 : 6),
              Expanded(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isRoot ? 13.5 : 12.5,
                    fontWeight: isFolder ? FontWeight.w500 : FontWeight.w400,
                    color: widget.ignored
                        ? _p.muted
                        : (isRoot ? _p.text : _p.text.withValues(alpha: 0.82)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTreeIcon(_TreeNode node, bool isFolder, bool isRoot) {
    if (isRoot) {
      return TreeIcons.project(size: 19, color: TreeIcons.folderColor(true));
    }
    if (isFolder) {
      return TreeIcons.folder(
        expanded: widget.expanded,
        color: TreeIcons.folderColor(widget.expanded),
      );
    }
    return TreeIcons.file(node.name, color: TreeIcons.fileColor(node.name));
  }
}

class _TreeMenuItem extends StatefulWidget {
  const _TreeMenuItem({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_TreeMenuItem> createState() => _TreeMenuItemState();
}

class _TreeMenuItemState extends State<_TreeMenuItem> {
  AppPalette get _p => ThemeService.instance.palette.value;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 160,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? _p.hover : _p.surface,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.label,
              style: TextStyle(fontSize: 13, color: _p.text),
            ),
          ),
        ),
      ),
    );
  }
}

class _GitignoreRule {
  final bool negated;
  final bool directoryOnly;
  final RegExp regex;

  _GitignoreRule({
    required this.negated,
    required this.directoryOnly,
    required this.regex,
  });
}

List<_GitignoreRule> _parseGitignoreRules(String text) {
  final List<_GitignoreRule> rules = [];
  for (final String rawLine in text.split(RegExp(r'\r?\n'))) {
    String line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    bool negated = false;
    if (line.startsWith('!')) {
      negated = true;
      line = line.substring(1);
    }
    if (line.isEmpty) continue;

    final bool directoryOnly = line.endsWith('/');
    if (directoryOnly) line = line.substring(0, line.length - 1);

    bool anchored = line.startsWith('/');
    if (anchored) line = line.substring(1);
    if (line.isEmpty) continue;

    if (line.contains('/')) anchored = true;

    rules.add(
      _GitignoreRule(
        negated: negated,
        directoryOnly: directoryOnly,
        regex: RegExp(_gitignoreRegex(line, anchored: anchored)),
      ),
    );
  }
  return rules;
}

bool _isIgnoredByGitignore(
  String path,
  List<_GitignoreRule> rules, {
  bool isDirectory = false,
}) {
  final List<String> parts = path.split('/');
  final List<String> candidates = [];
  for (int i = 1; i < parts.length; i++) {
    candidates.add(parts.sublist(0, i).join('/'));
  }
  candidates.add(path);

  bool ignored = false;
  for (final _GitignoreRule rule in rules) {
    bool matched = false;
    for (int i = 0; i < candidates.length; i++) {
      final bool isLast = i == candidates.length - 1;
      if (rule.directoryOnly && isLast && !isDirectory) continue;
      if (rule.regex.hasMatch(candidates[i])) {
        matched = true;
        break;
      }
    }
    if (matched) ignored = !rule.negated;
  }
  if (!ignored && isDirectory) {
    ignored = _isIgnoredByGitignore('$path/__commitree_ignore_probe__', rules);
  }
  return ignored;
}

String _gitignoreRegex(String glob, {required bool anchored}) {
  final String body = _gitignoreGlobBody(glob);
  return anchored ? '^$body\$' : '(?:^|.*/)$body\$';
}

String _gitignoreGlobBody(String glob) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < glob.length; i++) {
    final String c = glob[i];
    if (c == '*') {
      if (i + 1 < glob.length && glob[i + 1] == '*') {
        i++;
        if (i + 1 < glob.length && glob[i + 1] == '/') {
          i++;
          out.write('(?:.*/)?');
        } else {
          out.write('.*');
        }
      } else {
        out.write('[^/]*');
      }
    } else if (c == '?') {
      out.write('[^/]');
    } else if (c == '[') {
      final int end = glob.indexOf(']', i + 1);
      if (end == -1) {
        out.write(r'\[');
      } else {
        String cls = glob.substring(i + 1, end);
        if (cls.startsWith('!')) cls = '^${cls.substring(1)}';
        out.write('[$cls]');
        i = end;
      }
    } else {
      out.write(RegExp.escape(c));
    }
  }
  return out.toString();
}

Map<String, Object?>? _readGitignoreCacheInBackground(List<Object?> args) {
  final GitignoreCacheData? data = GitignoreCache.read(
    rootPath: args[0]! as String,
    basePath: args[1]! as String,
    gitignore: File(args[2]! as String),
  );
  if (data == null) return null;
  return <String, Object?>{
    'files': data.files,
    'ignored': data.ignored.toList(),
  };
}

Map<String, Object?> _analyzeGitignoreInBackground(List<Object?> args) {
  final String text = args[0]! as String;
  final List<String> allFiles = (args[1]! as List).cast<String>();
  final String basePath = args[2]! as String;
  if (GitignoreEngine.parseRules(text).isEmpty) {
    return <String, Object?>{'hasRules': false, 'ignored': <String>[]};
  }
  return <String, Object?>{
    'hasRules': true,
    'ignored': GitignoreEngine.analyze(
      originalText: text,
      allFiles: allFiles,
      basePath: basePath,
    ).ignored.toList(),
  };
}

Map<String, Object?> _prepareGitignoreInBackground(List<Object?> args) {
  final String rootPath = args[0]! as String;
  final String basePath = args[1]! as String;
  final String gitignorePath = args[2]! as String;
  final String existingText = args[3]! as String;

  final List<String> allFiles = _scanRepositoryFiles(rootPath);
  final File gitignore = File(gitignorePath);
  bool hasRules = false;
  final Set<String> ignored = <String>{};
  if (gitignore.existsSync()) {
    if (GitignoreEngine.parseRules(existingText).isNotEmpty) {
      hasRules = true;
      ignored.addAll(
        GitignoreEngine.analyze(
          originalText: existingText,
          allFiles: allFiles,
          basePath: basePath,
        ).ignored,
      );
    }
    GitignoreCache.write(
      rootPath: rootPath,
      basePath: basePath,
      gitignore: gitignore,
      files: allFiles,
      ignored: ignored,
    );
  }
  return <String, Object?>{
    'files': allFiles,
    'hasRules': hasRules,
    'ignored': ignored.toList(),
  };
}

Map<String, Object?> _writeEditedGitignoreInBackground(List<Object?> args) {
  final String rootPath = args[0]! as String;
  final String basePath = args[1]! as String;
  final String gitignorePath = args[2]! as String;
  final String text = args[3]! as String;
  final List<String> allFiles = (args[4]! as List).cast<String>();

  final File gitignore = File(gitignorePath);
  final String existing = gitignore.existsSync()
      ? gitignore.readAsStringSync()
      : '';
  if (existing.replaceAll('\r\n', '\n').trimRight() !=
      text.replaceAll('\r\n', '\n').trimRight()) {
    gitignore.writeAsStringSync(text.isEmpty ? '' : '$text\n', flush: true);
  }
  final Set<String> ignored = GitignoreEngine.analyze(
    originalText: text,
    allFiles: allFiles,
    basePath: basePath,
  ).ignored;
  GitignoreCache.write(
    rootPath: rootPath,
    basePath: basePath,
    gitignore: gitignore,
    files: allFiles,
    ignored: ignored,
  );
  return <String, Object?>{'ignored': ignored.toList()};
}

Map<String, Object?> _applyGitignoreInBackground(List<Object?> args) {
  final String rootPath = args[0]! as String;
  final String basePath = args[1]! as String;
  final String gitignorePath = args[2]! as String;
  final String existingText = args[3]! as String;
  final Set<String> baseline = (args[4]! as List).cast<String>().toSet();
  final Set<String> selected = (args[5]! as List).cast<String>().toSet();
  final List<String> allFiles = (args[6]! as List).cast<String>();

  final String prefix = basePath.isEmpty ? '' : '$basePath/';
  final List<String> relativeFiles = <String>[];
  for (final String file in allFiles) {
    if (prefix.isNotEmpty && !file.startsWith(prefix)) continue;
    relativeFiles.add(prefix.isEmpty ? file : file.substring(prefix.length));
  }
  final Set<String> relativeBaseline = <String>{
    for (final String file in baseline)
      if (prefix.isEmpty || file.startsWith(prefix))
        prefix.isEmpty ? file : file.substring(prefix.length),
  };
  final Set<String> relativeSelected = <String>{
    for (final String file in selected)
      if (prefix.isEmpty || file.startsWith(prefix))
        prefix.isEmpty ? file : file.substring(prefix.length),
  };

  final String updated = buildUpdatedGitignore(
    originalText: existingText,
    initialSelected: relativeBaseline,
    selectedFiles: relativeSelected,
    allFiles: relativeFiles,
  );
  final File gitignore = File(gitignorePath);
  gitignore.writeAsStringSync('$updated\n', flush: true);
  GitignoreCache.write(
    rootPath: rootPath,
    basePath: basePath,
    gitignore: gitignore,
    files: allFiles,
    ignored: selected,
  );
  return <String, Object?>{'updated': updated};
}

List<String> _scanRepositoryFiles(String rootPath) {
  final List<String>? cached = RepoCache.readFileList(rootPath);
  if (cached != null) return cached;

  final Directory root = Directory(rootPath);
  final List<String> files = <String>[];
  final Set<String> visited = <String>{};

  void walk(Directory directory, String relativePath, int depth) {
    if (depth > 40) return;
    String realPath;
    try {
      realPath = directory.resolveSymbolicLinksSync().toLowerCase();
    } catch (_) {
      realPath = directory.path.toLowerCase();
    }
    if (!visited.add(realPath)) return;

    List<FileSystemEntity> entities;
    try {
      entities = directory.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final FileSystemEntity entity in entities) {
      final String name = entity.path.split(Platform.pathSeparator).last;
      if (name == '.git') continue;
      final String childPath = relativePath.isEmpty
          ? name
          : '$relativePath/$name';
      if (entity is Directory) {
        walk(entity, childPath, depth + 1);
      } else {
        files.add(childPath);
      }
    }
  }

  walk(root, '', 0);
  files.sort();
  RepoCache.writeFileList(rootPath, files);
  return files;
}

class _TreeNode {
  final String name;
  final String relativePath;
  final bool isFolder;
  List<_TreeNode>? children;

  _TreeNode(this.name, this.relativePath, {this.isFolder = false});
}
