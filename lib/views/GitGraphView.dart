import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/AppPaths.dart';
import '../core/AppPopup.dart';
import '../core/AppSettings.dart';
import '../core/Fonts.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../core/GitMenuAction.dart';
import '../core/GitGraph.dart';
import '../core/GitTreeLayout.dart';
import '../core/RepoWatcher.dart';
import '../core/RemoteService.dart';
import '../core/RestoreService.dart';
import '../dialogs/CommitAmendDialog.dart';
import '../dialogs/CommitPickerDialog.dart';
import '../dialogs/CherryPickDialog.dart';
import '../dialogs/CreateTagDialog.dart';
import '../dialogs/DeleteTagsDialog.dart';
import '../dialogs/EditCommitMessageDialog.dart';
import '../dialogs/InteractiveRebaseDialog.dart';
import '../dialogs/MergeBranchDialog.dart';
import '../dialogs/MoveBranchDialog.dart';
import '../dialogs/ResetDialog.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/BranchSelector.dart';
import '../widgets/HoverButton.dart';
import '../widgets/RemoteSelector.dart';
import 'CommitDetailPanel.dart';
import '../core/CommitSelection.dart';
import '../core/CommitContextMenu.dart';
import '../core/GitExec.dart';

class _WhiteColorMapper extends ColorMapper {
  const _WhiteColorMapper();

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) => const Color(0xFFFFFFFF);
}

final Map<String, double> _badgeWidthCache = <String, double>{};

double _measureBadgeWidth(String text) {
  final double? cached = _badgeWidthCache[text];
  if (cached != null) return cached;
  final TextPainter painter = TextPainter(
    text: TextSpan(
      text: GitTreeLayout.badgeLabel(text),
      style: TextStyle(
        fontFamily: kUiFontFamily,
        fontFamilyFallback: kUiFontFallback,
        fontSize: GitTreeLayout.badgeFontSize,
        fontWeight: FontWeight.w600,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final double width = painter.width + 10;
  painter.dispose();
  _badgeWidthCache[text] = width;
  return width;
}

class GitGraphView extends StatefulWidget {
  const GitGraphView({super.key});

  @override
  State<GitGraphView> createState() => _GitGraphViewState();
}

class _GitGraphViewState extends State<GitGraphView> {
  AppPalette get _p => ThemeService.instance.palette.value;
  String _t(String key, [Map<String, Object?>? params]) =>
      LocalizationService.instance.t(key, params);

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  final TransformationController _transform = TransformationController();

  GitGraphData _data = const GitGraphData(
    nodes: <GitGraphNode>[],
    laneCount: 0,
  );
  bool _loading = true;
  bool _movingHead = false;
  bool _branchOperationBusy = false;
  bool _hoveringNode = false;

  bool _needsInitialLocate = true;

  GitTreeLayout? _lastLayout;

  double _panelWidth = 0;

  GitGraphNode? _selected;
  String? _rootPath;
  Timer? _reloadTimer;
  int _reloadVersion = 0;
  Size? _viewport;
  ui.Picture? _cloudPicture;
  ui.Picture? _tagsPicture;
  OverlayEntry? _nodeMenuEntry;

  bool _gitMenuListenerAttached = false;

  void _ensureGitMenuListener() {
    if (_gitMenuListenerAttached) return;
    GitMenuActions.events.addListener(_onGitMenuAction);
    _gitMenuListenerAttached = true;
  }

  @override
  void initState() {
    super.initState();
    ThemeService.instance.palette.addListener(_onPaletteChanged);
    AppSettings.instance.language.addListener(_onPaletteChanged);
    _loadCloudPicture();
    _loadTagPicture();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    RepoWatcher.instance.historyRevision.addListener(_onHistoryChanged);
    CommitSelection.events.addListener(_onCommitSelected);
    CommitContextMenu.events.addListener(_onCommitContextMenu);
    _ensureGitMenuListener();
    RepoWatcher.instance.ensureStarted();
    _rootPath = RepoWatcher.instance.rootPath;
    _reload();
  }

  Future<ui.Picture?> _loadWhitePicture(
    String asset, {
    bool inheritWhiteFill = false,
  }) async {
    try {
      late final SvgLoader loader;
      if (inheritWhiteFill) {
        final String raw = await rootBundle.loadString(asset);
        final String svg = raw
            .replaceFirst('<svg ', '<svg fill="#FFFFFF" ')
            .replaceFirst('<path ', '<path fill="#FFFFFF" ');
        loader = SvgStringLoader(svg, colorMapper: const _WhiteColorMapper());
      } else {
        loader = SvgAssetLoader(asset, colorMapper: const _WhiteColorMapper());
      }
      final PictureInfo info = await vg.loadPicture(loader, null);
      if (!mounted) {
        info.picture.dispose();
        return null;
      }
      return info.picture;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadCloudPicture() async {
    final ui.Picture? picture = await _loadWhitePicture('res/icons/cloud.svg');
    if (picture != null && mounted) setState(() => _cloudPicture = picture);
  }

  Future<void> _loadTagPicture() async {
    final ui.Picture? picture = await _loadWhitePicture(
      'res/icons/tags.svg',
      inheritWhiteFill: true,
    );
    if (picture != null && mounted) setState(() => _tagsPicture = picture);
  }

  @override
  void dispose() {
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    AppSettings.instance.language.removeListener(_onPaletteChanged);
    _reloadTimer?.cancel();
    _hideNodeMenu();
    _transform.dispose();
    _cloudPicture?.dispose();
    _tagsPicture?.dispose();
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    RepoWatcher.instance.historyRevision.removeListener(_onHistoryChanged);
    CommitSelection.events.removeListener(_onCommitSelected);
    CommitContextMenu.events.removeListener(_onCommitContextMenu);
    if (_gitMenuListenerAttached) {
      GitMenuActions.events.removeListener(_onGitMenuAction);
      _gitMenuListenerAttached = false;
    }
    super.dispose();
  }

  void _onRepositoryChanged() => _scheduleReload();

  void _onHistoryChanged() => _scheduleReload();

  void _onCommitSelected() {
    if (_syncingSelection) return;
    final CommitSelectionRequest? request = CommitSelection.events.value;
    if (request == null || !mounted) return;

    GitGraphNode? hit;
    for (final GitGraphNode candidate in _data.nodes) {
      if (candidate.hash == request.hash) {
        hit = candidate;
        break;
      }
    }
    if (hit == null) return;
    final GitGraphNode target = hit;

    setState(() => _selected = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selected?.hash != target.hash) return;
      _centerOn(target);
    });
  }

  bool _syncingSelection = false;

  void _syncSelection(GitGraphNode? node) {
    if (_selected?.hash == node?.hash) return;
    setState(() => _selected = node);
    _syncingSelection = true;
    if (node == null) {
      CommitSelection.clear();
    } else {
      CommitSelection.select(node.hash);
    }
    _syncingSelection = false;
  }

  String? _currentBranchName() {
    for (final GitGraphNode node in _data.nodes) {
      if (node.isHead && node.refs.isNotEmpty) return node.refs.first;
    }
    return null;
  }

  void _hideNodeMenu() {
    final OverlayEntry? entry = _nodeMenuEntry;
    if (entry == null) return;
    _nodeMenuEntry = null;
    entry.remove();
    entry.dispose();
  }

  void _onNodeSecondaryTap(Offset local, Offset global, GitTreeLayout layout) {
    final GitGraphNode? node = _nodeAt(local, layout);
    if (node == null) {
      _hideNodeMenu();
      return;
    }
    final String? current = _currentBranchName();
    final List<String> candidates = node.refs
        .where((String ref) => ref.isNotEmpty && ref != current)
        .toList();
    if (candidates.isNotEmpty) {
      _showNodeMenu(
        global: global,
        node: node,
        branch: candidates.first,
        current: current,
      );
      return;
    }
    if (_isInCurrentBranchHistory(node)) {
      _showResetRevertMenu(global, node);
      return;
    }
    _showMoveOnlyMenu(global, node);
  }

  void _showMoveOnlyMenu(Offset global, GitGraphNode node) {
    _showActionsMenu(global, <Widget>[
      _newBranchItem(node),
      _createTagItem(node),
      ..._deleteTagItems(node),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Move branch'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _moveBranchPointer(node);
        },
      ),
    ]);
  }

  bool _isInCurrentBranchHistory(GitGraphNode node) {
    GitGraphNode? head;
    for (final GitGraphNode candidate in _data.nodes) {
      if (candidate.isHead) {
        head = candidate;
        break;
      }
    }
    if (head == null) return false;
    if (head.hash == node.hash) return true;

    final Map<String, GitGraphNode> byHash = <String, GitGraphNode>{
      for (final GitGraphNode n in _data.nodes) n.hash: n,
    };
    final Set<String> visited = <String>{};
    final List<String> queue = <String>[head.hash];
    while (queue.isNotEmpty) {
      final String hash = queue.removeLast();
      if (!visited.add(hash)) continue;
      if (hash == node.hash) return true;
      final GitGraphNode? parent = byHash[hash];
      if (parent != null) queue.addAll(parent.parents);
    }
    return false;
  }

  void _onCommitContextMenu() {
    final CommitContextMenuRequest? request = CommitContextMenu.events.value;
    if (request == null || !mounted) return;
    for (final GitGraphNode node in _data.nodes) {
      if (node.hash != request.hash) continue;
      if (_isInCurrentBranchHistory(node)) {
        _showResetRevertMenu(request.position, node);
      } else {
        _showMoveOnlyMenu(request.position, node);
      }
      break;
    }
  }

  void _onGitMenuAction() {
    final GitMenuActionRequest? request = GitMenuActions.events.value;
    if (request == null || !mounted) return;
    switch (request.action) {
      case GitMenuAction.newBranch:
        BranchSelector.createBranch(context);
      case GitMenuAction.commitAmend:
        _commitAmend();
      case GitMenuAction.restore:
        RestoreService.pickAndRestore(context);
      case GitMenuAction.rebase:
        _rebaseBranches();
      case GitMenuAction.interactiveRebase:
        _interactiveRebase();
      case GitMenuAction.cherryPick:
        _cherryPickCommits();
      case GitMenuAction.merge:
        _mergeBranches();
      case GitMenuAction.revert:
        _pickAndRun(
          title: LocalizationService.instance.t('Revert commit'),
          action: (GitGraphNode node) => _revertCommit(node),
        );
      case GitMenuAction.reset:
        _startReset();
      case GitMenuAction.moveBranch:
        final GitGraphNode? head = _headNode();
        if (head == null) {
          AppPopup.error(context, 'No HEAD commit available');
          return;
        }
        _moveBranchPointer(head);
    }
  }

  Future<void> _startReset({GitGraphNode? fixedNode}) async {
    final List<GitGraphNode> candidates = fixedNode != null
        ? <GitGraphNode>[fixedNode]
        : _data.nodes
              .where((GitGraphNode node) => _isInCurrentBranchHistory(node))
              .toList();
    if (candidates.isEmpty) {
      AppPopup.error(context, 'No commit on the current branch');
      return;
    }
    final ResetSelection? selection = await ResetDialog.show(
      context,
      commits: candidates,
      fixedNode: fixedNode,
    );
    if (selection == null || !mounted) return;
    await _resetTo(selection.node, selection.mode);
  }

  Future<void> _pickAndRun({
    required String title,
    required void Function(GitGraphNode) action,
  }) async {
    final List<GitGraphNode> candidates = _data.nodes
        .where((GitGraphNode node) => _isInCurrentBranchHistory(node))
        .toList();
    if (candidates.isEmpty) {
      AppPopup.error(context, 'No commit on the current branch');
      return;
    }
    final GitGraphNode? node = await CommitPickerDialog.show(
      context,
      title: title,
      commits: candidates,
    );
    if (node == null || !mounted) return;
    action(node);
  }

  GitGraphNode? _headNode() {
    for (final GitGraphNode node in _data.nodes) {
      if (node.isHead) return node;
    }
    return null;
  }

  Widget _newBranchItem(GitGraphNode node) {
    return _NodeMenuItem(
      label: LocalizationService.instance.t('New branch'),
      width: 150,
      onTap: () {
        _hideNodeMenu();
        BranchSelector.createBranch(
          context,
          fromCommit: node.hash,
          fromLabel: '${node.shortHash}  ${node.subject}',
        );
      },
    );
  }

  Widget _createTagItem(GitGraphNode node) {
    return _NodeMenuItem(
      label: LocalizationService.instance.t('New tag'),
      width: 150,
      onTap: () {
        _hideNodeMenu();
        _createTag(node);
      },
    );
  }

  List<Widget> _deleteTagItems(GitGraphNode node) {
    if (node.tags.isEmpty) return const <Widget>[];
    return <Widget>[
      _NodeMenuItem(
        label: _t('Delete tags'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _deleteTags(node);
        },
      ),
    ];
  }

  void _showNodeMenu({
    required Offset global,
    required GitGraphNode node,
    required String branch,
    required String? current,
  }) {
    _showActionsMenu(global, <Widget>[
      _newBranchItem(node),
      _createTagItem(node),
      ..._deleteTagItems(node),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Rebase'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _rebaseBranches(source: branch, target: current);
        },
      ),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Merge'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _mergeBranches(source: branch, target: current);
        },
      ),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Move branch'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _moveBranchPointer(node);
        },
      ),
    ]);
  }

  void _showResetRevertMenu(Offset global, GitGraphNode node) {
    final List<Widget> items = <Widget>[
      _newBranchItem(node),
      _createTagItem(node),
      ..._deleteTagItems(node),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Edit message'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _editCommitMessage(node);
        },
      ),
      if (!node.isHead)
        _NodeMenuItem(
          label: LocalizationService.instance.t('Reset'),
          width: 150,
          onTap: () {
            _hideNodeMenu();
            _startReset(fixedNode: node);
          },
        ),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Revert'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _revertCommit(node);
        },
      ),
      _NodeMenuItem(
        label: LocalizationService.instance.t('Move branch'),
        width: 150,
        onTap: () {
          _hideNodeMenu();
          _moveBranchPointer(node);
        },
      ),
    ];
    _showActionsMenu(global, items);
  }

  void _showActionsMenu(Offset global, List<Widget> children) {
    _hideNodeMenu();
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    final Size screen = MediaQuery.of(context).size;
    const double menuWidth = 150;
    final Offset position = Offset(
      global.dx.clamp(0.0, math.max(0.0, screen.width - menuWidth - 12)),
      global.dy.clamp(
        0.0,
        math.max(0.0, screen.height - children.length * 32.0 - 12),
      ),
    );
    final Object tapGroup = Object();

    _nodeMenuEntry = OverlayEntry(
      builder: (BuildContext context) => Positioned(
        left: position.dx,
        top: position.dy,
        child: TapRegion(
          groupId: tapGroup,
          onTapOutside: (_) => _hideNodeMenu(),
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
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_nodeMenuEntry!);
  }

  void _centerOn(GitGraphNode node) {
    final Size? viewport = _viewport;
    if (viewport == null) return;
    final GitTreeLayout layout =
        _lastLayout ??
        GitTreeLayout.compute(_data, badgeWidth: _measureBadgeWidth);
    _lastLayout = layout;
    final GraphPoint? pos = layout.positions[node.hash];
    if (pos == null) return;

    final double scale = _transform.value.getMaxScaleOnAxis();
    final double panel = _selected != null ? _panelWidth : 0;
    final double visibleWidth = viewport.width - panel;
    final Offset targetPoint = Offset(visibleWidth / 2, viewport.height * 0.45);
    final Offset translation =
        targetPoint - Offset(pos.x * scale, pos.y * scale);
    _transform.value = Matrix4.identity()
      ..translateByDouble(translation.dx, translation.dy, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  void _scheduleReload() {
    if (!mounted) return;
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 120), _reload);
  }

  Future<void> _reload() async {
    final int version = ++_reloadVersion;
    final String? root = RepoWatcher.instance.rootPath;
    final bool hasGit = RepoWatcher.instance.hasGitRepository;

    if (!mounted) return;
    final bool rootChanged = root != _rootPath;
    if (rootChanged) {
      setState(() => _rootPath = root);
      _needsInitialLocate = true;
    }

    if (root == null || !hasGit) {
      _needsInitialLocate = false;
      setState(() {
        _loading = false;
        _selected = null;
        _data = const GitGraphData(nodes: <GitGraphNode>[], laneCount: 0);
      });
      CommitSelection.clear();
      return;
    }

    setState(() => _loading = true);
    try {
      final GitGraphData data = await GitGraphLoader.load(root);
      if (!mounted || version != _reloadVersion) return;
      final bool selectionGone =
          _selected != null &&
          !data.nodes.any((GitGraphNode n) => n.hash == _selected!.hash);
      setState(() {
        _loading = false;
        if (selectionGone) _selected = null;
        _data = data;
      });
      if (selectionGone) CommitSelection.clear();
    } on ProcessException {
      if (!mounted || version != _reloadVersion) return;
      setState(() {
        _loading = false;
        _data = const GitGraphData(
          nodes: <GitGraphNode>[],
          laneCount: 0,
          error: 'Git is not available',
        );
      });
    }
  }

  void _locate() {
    final Size? viewport = _viewport;
    if (viewport == null || _data.nodes.isEmpty) return;
    final GitTreeLayout layout =
        _lastLayout ??
        GitTreeLayout.compute(_data, badgeWidth: _measureBadgeWidth);
    _lastLayout = layout;

    GitGraphNode? target = _headNode();
    target ??= _data.nodes.first;
    final GraphPoint? pos = layout.positions[target.hash];
    if (pos == null) return;

    const double scale = 1.8;
    final double visibleWidth =
        viewport.width - (_selected != null ? _panelWidth : 0);
    final Offset targetPoint = Offset(visibleWidth / 2, viewport.height * 0.45);
    final Offset translation =
        targetPoint - Offset(pos.x * scale, pos.y * scale);
    _transform.value = Matrix4.identity()
      ..translateByDouble(translation.dx, translation.dy, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  GitGraphNode? _nodeAt(
    Offset local,
    GitTreeLayout layout, {
    double radius = 22,
  }) {
    GitGraphNode? hit;
    double best = radius;
    for (final GitGraphNode node in _data.nodes) {
      final GraphPoint? pos = layout.positions[node.hash];
      if (pos == null) continue;
      final double distance = (Offset(pos.x, pos.y) - local).distance;
      if (distance < best) {
        best = distance;
        hit = node;
      }
    }
    return hit;
  }

  void _onCanvasHover(Offset local, GitTreeLayout layout) {
    final bool hovering = _nodeAt(local, layout) != null;
    if (hovering != _hoveringNode) {
      setState(() => _hoveringNode = hovering);
    }
  }

  Future<void> _onCanvasTap(Offset local, GitTreeLayout layout) async {
    final GitGraphNode? hit = _nodeAt(local, layout);
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final bool withModifier =
        keyboard.isControlPressed || keyboard.isMetaPressed;

    if (hit == null) {
      if (_selected != null && !withModifier) {
        _syncSelection(null);
      }
      return;
    }
    if (withModifier) {
      if (_movingHead) return;
      if (_selected != null && _selected!.hash != hit.hash) {
        _syncSelection(hit);
      }
      await _moveHeadTo(hit);
      return;
    }
    _syncSelection(hit);
  }

  Future<void> _moveHeadTo(GitGraphNode node) async {
    if (node.isHead == true) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    String? branchTarget;
    if (node.refs.isNotEmpty) {
      branchTarget = node.refs.firstWhere(
        (String ref) => ref == 'main' || ref == 'master',
        orElse: () => node.refs.first,
      );
    }
    final String target = branchTarget ?? node.hash;

    setState(() => _movingHead = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'checkout', target],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (result.exitCode != 0) {
        await _handleCheckoutFailure(root, result);
        return;
      }
      RepoWatcher.instance.refresh();
      AppPopup.info(
        context,
        branchTarget != null
            ? 'Switched to branch $branchTarget'
            : 'HEAD → ${node.shortHash}  ${node.subject}',
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _movingHead = false);
    }
  }

  Future<void> _mergeBranches({String? source, String? target}) async {
    if (_branchOperationBusy) return;
    final MergeSelection? selection = await MergeBranchDialog.show(
      context,
      source: source,
      target: target,
    );
    if (selection == null || !mounted) return;

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm merge'),
      message:
          'Merge branch "${selection.source}" into "${selection.target}"?\n\n'
          'Git will switch to "${selection.target}" and create a merge commit. '
          'Your working tree will be updated.',
      confirmLabel: LocalizationService.instance.t('Merge'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult checkout = await GitExec.run(
        <String>['-C', root, 'checkout', selection.target],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (checkout.exitCode != 0) {
        await _handleCheckoutFailure(root, checkout);
        return;
      }

      final ProcessResult merge = await GitExec.run(
        <String>['-C', root, 'merge', '--no-edit', selection.source],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (merge.exitCode != 0) {
        final List<String> conflicts = await _conflictedPaths(root);
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        if (conflicts.isNotEmpty) {
          AppPopup.warning(
            context,
            'Merge stopped by conflicts in:\n${conflicts.take(6).join('\n')}'
            '${conflicts.length > 6 ? '\n...' : ''}\n\n'
            'Resolve them in the Staging tab, then click "Continue merge".',
            title: LocalizationService.instance.t('Merge conflicts'),
          );
          return;
        }
        await GitExec.run(
          <String>['-C', root, 'merge', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _gitErrorSummary(merge),
          title: LocalizationService.instance.t('Merge failed (aborted)'),
        );
        return;
      }
      AppPopup.info(
        context,
        'Merged ${selection.source} into ${selection.target}',
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _rebaseBranches({String? source, String? target}) async {
    if (_branchOperationBusy) return;
    final MergeSelection? selection = await MergeBranchDialog.show(
      context,
      operation: BranchOperation.rebase,
      source: source,
      target: target,
    );
    if (selection == null || !mounted) return;

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm rebase'),
      message:
          'Rebase branch "${selection.source}" onto "${selection.target}"?\n\n'
          'This rewrites commit hashes on "${selection.source}" and may change '
          'your working tree. Make sure you have a backup before continuing.',
      confirmLabel: LocalizationService.instance.t('Rebase'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult checkout = await GitExec.run(
        <String>['-C', root, 'checkout', selection.source],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (checkout.exitCode != 0) {
        await _handleCheckoutFailure(root, checkout);
        return;
      }

      final ProcessResult rebase = await GitExec.run(
        <String>['-C', root, 'rebase', selection.target],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (rebase.exitCode != 0) {
        final List<String> conflicts = await _conflictedPaths(root);
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        if (conflicts.isNotEmpty) {
          AppPopup.warning(
            context,
            'Rebase stopped by conflicts in:\n${conflicts.take(6).join('\n')}'
            '${conflicts.length > 6 ? '\n...' : ''}\n\n'
            'Resolve them in the Staging tab, then click "Continue rebase".',
            title: LocalizationService.instance.t('Rebase conflicts'),
          );
          return;
        }
        await GitExec.run(
          <String>['-C', root, 'rebase', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _gitErrorSummary(rebase),
          title: LocalizationService.instance.t('Rebase failed (aborted)'),
        );
        return;
      }
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      AppPopup.info(
        context,
        'Rebased ${selection.source} onto ${selection.target}',
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _cherryPickCommits() async {
    if (_branchOperationBusy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!RepoWatcher.instance.hasGitRepository) {
      AppPopup.error(context, 'No Git repository is open');
      return;
    }
    final String current = _currentBranchName() ?? 'HEAD';

    final CherryPickRequest? request = await CherryPickDialog.show(
      context,
      currentBranch: current,
      layout: _lastLayout,
    );
    if (request == null || !mounted) return;
    if (request.commits.isEmpty) return;

    final List<CherryPickCommit> commits = request.commits;
    final bool needSwitch =
        request.branch.isNotEmpty && request.branch != current;
    final String preview = commits
        .take(6)
        .map((CherryPickCommit c) => '• ${c.shortHash}  ${c.subject}')
        .join('\n');
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm cherry-pick'),
      message:
          '${needSwitch ? 'Switch to "${request.branch}" and cherry-pick' : 'Cherry-pick'} '
          '${commits.length} commit(s)?\n\n'
          '$preview${commits.length > 6 ? '\n...' : ''}\n\n'
          '${needSwitch ? 'Your working tree will be updated by the checkout. ' : ''}'
          'New commits will be created on "${needSwitch ? request.branch : current}".',
      confirmLabel: LocalizationService.instance.t('Cherry pick'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _branchOperationBusy = true);
    try {
      if (needSwitch) {
        final ProcessResult checkout = await GitExec.run(
          <String>['-C', root, 'checkout', request.branch],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (!mounted) return;
        if (checkout.exitCode != 0) {
          await _handleCheckoutFailure(root, checkout);
          return;
        }
        RepoWatcher.instance.refresh();
      }

      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'cherry-pick',
          ...commits.map((CherryPickCommit c) => c.hash),
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        final List<String> conflicts = await _conflictedPaths(root);
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        if (conflicts.isNotEmpty) {
          AppPopup.warning(
            context,
            'Cherry-pick stopped by conflicts in:\n'
            '${conflicts.take(6).join('\n')}'
            '${conflicts.length > 6 ? '\n...' : ''}\n\n'
            'Resolve them in the Staging tab, then click '
            '"Continue cherry-pick".',
            title: LocalizationService.instance.t('Cherry-pick conflicts'),
          );
          return;
        }
        await GitExec.run(
          <String>['-C', root, 'cherry-pick', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _gitErrorSummary(result),
          title: LocalizationService.instance.t('Cherry-pick failed (aborted)'),
        );
        return;
      }
      AppPopup.info(
        context,
        'Cherry-picked ${commits.length} commit(s) onto '
        '${needSwitch ? request.branch : current}',
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _editCommitMessage(GitGraphNode node) async {
    if (_branchOperationBusy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    final bool isHead = _headNode()?.hash == node.hash;
    ProcessResult body;
    try {
      body = await GitExec.run(
        <String>['-C', root, 'log', '-1', '--format=%B', node.hash],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
      return;
    }
    if (!mounted) return;
    if (body.exitCode != 0) {
      AppPopup.error(context, _firstGitLine(body));
      return;
    }

    final String original = (body.stdout as String).trimRight();
    final String? message = await EditCommitMessageDialog.show(
      context,
      commitLabel: '${node.shortHash}  ${node.subject}',
      initialMessage: original,
    );
    if (message == null || !mounted) return;
    final String trimmed = message.trim();
    if (trimmed.isEmpty || trimmed == original.trim()) return;

    if (!isHead) {
      final bool confirmed = await AppPopup.confirm(
        context,
        title: LocalizationService.instance.t('Confirm message edit'),
        message:
            'Editing the message of ${node.shortHash} rewrites that commit and '
            'every commit above it on the current branch.\n\n'
            'Commit hashes will change. Continue?',
        confirmLabel: LocalizationService.instance.t('Edit'),
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _branchOperationBusy = true);
    Directory? tmp;
    try {
      tmp = await AppPaths.createTempDir('commitree_msg');
      final File msgFile = File('${tmp.path}${Platform.pathSeparator}msg');
      await msgFile.writeAsString('$trimmed\n', flush: true);

      if (isHead) {
        final ProcessResult amend = await GitExec.run(
          <String>[
            '-C',
            root,
            'commit',
            '--amend',
            '--only',
            '-F',
            msgFile.path,
          ],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        if (amend.exitCode != 0) {
          AppPopup.error(
            context,
            _gitErrorSummary(amend),
            title: LocalizationService.instance.t('Unable to edit commit message'),
          );
          return;
        }
        AppPopup.info(context, 'Updated commit message');
        return;
      }

      final List<String> baseArgs = node.parents.isEmpty
          ? <String>['--root']
          : <String>[node.parents.first];
      final ProcessResult rangeMerges = await GitExec.run(
        <String>[
          '-C',
          root,
          'rev-list',
          '--merges',
          '${node.parents.isEmpty ? node.hash : node.parents.first}..HEAD',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (rangeMerges.exitCode == 0 &&
          (rangeMerges.stdout as String).trim().isNotEmpty) {
        AppPopup.warning(
          context,
          'This range contains merge commits; rewording it is not supported yet.',
          title: LocalizationService.instance.t('Cannot edit message'),
        );
        return;
      }

      final ProcessResult range = await GitExec.run(
        <String>[
          '-C',
          root,
          'rev-list',
          '--reverse',
          ...node.parents.isEmpty
              ? <String>['HEAD']
              : <String>['${node.parents.first}..HEAD'],
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (range.exitCode != 0) {
        AppPopup.error(context, _gitErrorSummary(range));
        return;
      }
      final List<String> hashes = (range.stdout as String)
          .split('\n')
          .map((String line) => line.trim())
          .where((String line) => line.isNotEmpty)
          .toList();
      if (hashes.isEmpty) {
        AppPopup.error(context, 'No commits found for this rebase');
        return;
      }

      final StringBuffer todo = StringBuffer();
      for (final String hash in hashes) {
        final String action = hash == node.hash ? 'reword' : 'pick';
        todo.writeln('$action $hash');
      }
      final File todoFile = File('${tmp.path}${Platform.pathSeparator}todo');
      await todoFile.writeAsString(todo.toString(), flush: true);

      final ProcessResult reword = await GitExec.run(
        <String>['-C', root, 'rebase', '-i', '--autostash', ...baseArgs],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: <String, String>{
          ...Platform.environment,
          'GIT_SEQUENCE_EDITOR': 'cp ${_shellQuote(todoFile.path)}',
          'GIT_EDITOR': 'cp ${_shellQuote(msgFile.path)}',
          'GIT_MERGE_AUTOEDIT': 'no',
          'GIT_TERMINAL_PROMPT': '0',
        },
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (reword.exitCode != 0) {
        final List<String> conflicts = await _conflictedPaths(root);
        if (!mounted) return;
        if (conflicts.isNotEmpty) {
          AppPopup.warning(
            context,
            'Rewording stopped by conflicts in:\n${conflicts.take(6).join('\n')}'
            '${conflicts.length > 6 ? '\n...' : ''}\n\n'
            'Resolve them in the Staging tab, then click "Continue rebase".',
            title: LocalizationService.instance.t('Rebase conflicts'),
          );
          return;
        }
        await GitExec.run(
          <String>['-C', root, 'rebase', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _gitErrorSummary(reword),
          title: LocalizationService.instance.t('Unable to edit commit message'),
        );
        return;
      }
      AppPopup.info(context, 'Updated commit message');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (tmp != null) {
        try {
          await tmp.delete(recursive: true);
        } catch (_) {
        }
      }
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _interactiveRebase() async {
    if (_branchOperationBusy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!RepoWatcher.instance.hasGitRepository) {
      AppPopup.error(context, 'No Git repository is open');
      return;
    }

    final InteractiveRebasePlan? plan = await InteractiveRebaseDialog.show(
      context,
      layout: _lastLayout,
    );
    if (plan == null || !mounted) return;
    if (plan.isEmpty) return;

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm interactive rebase'),
      message:
          'Rewrite ${plan.steps.length} commit(s) on "${plan.branch}" '
          'above ${plan.baseLabel}?\n\n'
          '${plan.summary}\n\n'
          'Commit hashes on "${plan.branch}" will be rewritten. '
          'This cannot be undone except through the reflog.',
      confirmLabel: LocalizationService.instance.t('Rebase'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _branchOperationBusy = true);
    Directory? tmp;
    try {
      tmp = await AppPaths.createTempDir('commitree_rebase');
      final File todo = File('${tmp.path}${Platform.pathSeparator}todo');
      await todo.writeAsString(plan.toTodo(), flush: true);

      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'rebase', '-i', '--autostash', plan.base],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: <String, String>{
          ...Platform.environment,
          'GIT_SEQUENCE_EDITOR': 'cp ${_shellQuote(todo.path)}',
          'GIT_EDITOR': ':',
          'GIT_MERGE_AUTOEDIT': 'no',
          'GIT_TERMINAL_PROMPT': '0',
        },
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        final List<String> conflicts = await _conflictedPaths(root);
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        if (conflicts.isNotEmpty) {
          AppPopup.warning(
            context,
            'Rebase stopped by conflicts in:\n${conflicts.take(6).join('\n')}'
            '${conflicts.length > 6 ? '\n...' : ''}\n\n'
            'Resolve them in the Staging tab, then click "Continue rebase".',
            title: LocalizationService.instance.t('Rebase conflicts'),
          );
          return;
        }
        await GitExec.run(
          <String>['-C', root, 'rebase', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _gitErrorSummary(result),
          title: LocalizationService.instance.t('Interactive rebase failed (aborted)'),
        );
        return;
      }
      AppPopup.info(context, 'Interactive rebase finished: ${plan.summary}');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (tmp != null) {
        try {
          await tmp.delete(recursive: true);
        } catch (_) {
        }
      }
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  static String _shellQuote(String path) =>
      "'${path.replaceAll('\\', '/').replaceAll("'", r"'\''")}'";

  Future<void> _createTag(GitGraphNode node) async {
    if (_branchOperationBusy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    final TagRequest? request = await CreateTagDialog.show(
      context,
      commitLabel: '${node.shortHash}  ${node.subject}',
    );
    if (request == null || !mounted) return;

    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult exists = await GitExec.run(
        <String>[
          '-C',
          root,
          'rev-parse',
          '--verify',
          '--quiet',
          'refs/tags/${request.name}',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (exists.exitCode == 0) {
        AppPopup.error(context, 'Tag "${request.name}" already exists');
        return;
      }

      final String? message = request.message;
      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'tag',
          if (message != null) ...<String>['-a', '-m', message],
          request.name,
          node.hash,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(context, _gitErrorSummary(result), title: LocalizationService.instance.t('Tag failed'));
        return;
      }
      AppPopup.info(
        context,
        message == null
            ? 'Created tag ${request.name}'
            : 'Created annotated tag ${request.name}',
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _deleteTags(GitGraphNode node) async {
    if (_branchOperationBusy) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    final List<String>? picked = await DeleteTagsDialog.show(
      context,
      tags: node.tags,
    );
    if (picked == null || picked.isEmpty || !mounted) return;

    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'tag', '-d', ...picked],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(
          context,
          _gitErrorSummary(result),
          title: LocalizationService.instance.t('Unable to delete tag'),
        );
        return;
      }
      AppPopup.info(
        context,
        _t('Deleted tags: {tags}', <String, Object?>{'tags': picked.join(', ')}),
      );
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _moveBranchPointer(GitGraphNode node) async {
    if (_branchOperationBusy) return;
    final String? current = _currentBranchName();
    String? preset;
    for (final String ref in node.refs) {
      if (ref.isNotEmpty && ref != current) {
        preset = ref;
        break;
      }
    }
    final String? branch = await MoveBranchDialog.show(
      context,
      commitHash: node.hash,
      commitLabel: node.subject,
      currentBranch: current,
      initialBranch: preset,
    );
    if (branch == null || !mounted) return;
    final bool movingCurrent = branch == current;

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm branch move'),
      message:
          'Force ${movingCurrent ? 'the current branch' : 'branch'} "$branch" '
          'to point at "${node.shortHash}" (${node.subject})?\n\n'
          'Commits currently unique to "$branch" may become unreachable. '
          'This cannot be undone.',
      confirmLabel: LocalizationService.instance.t('Move'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() => _branchOperationBusy = true);
    try {
      final List<String> args = movingCurrent
          ? <String>['-C', root, 'update-ref', 'refs/heads/$branch', node.hash]
          : <String>['-C', root, 'branch', '-f', branch, node.hash];
      final ProcessResult result = await GitExec.run(
        args,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(
          context,
          _firstGitLine(result),
          title: LocalizationService.instance.t('Move branch failed'),
        );
        return;
      }
      AppPopup.info(context, 'Moved $branch to ${node.shortHash}');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _resetTo(GitGraphNode node, ResetMode mode) async {
    if (_branchOperationBusy) return;

    final String warning = switch (mode) {
      ResetMode.soft => 'Changes stay staged in the index.',
      ResetMode.mixed => 'Changes stay in the working tree but are unstaged.',
      ResetMode.hard =>
        'This discards all later commits and uncommitted changes. '
            'This cannot be undone.',
    };
    final bool confirmed = await AppPopup.confirm(
      context,
      title: 'Confirm ${mode.name} reset',
      message:
          '${mode.label} reset the current branch to "${node.shortHash}" '
          '(${node.subject})?\n\n$warning',
      confirmLabel: LocalizationService.instance.t('Reset'),
      destructive: mode == ResetMode.hard,
    );
    if (!confirmed || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!await _ensureNoUnfinishedOperation(root)) return;
    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'reset', '--${mode.argument}', node.hash],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(context, _firstGitLine(result), title: LocalizationService.instance.t('Reset failed'));
        return;
      }
      _syncSelection(null);
      AppPopup.info(context, '${mode.label} reset to ${node.shortHash}');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _revertCommit(GitGraphNode node) async {
    if (_branchOperationBusy) return;
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Confirm revert'),
      message:
          'Revert "${node.shortHash}" (${node.subject})?\n\n'
          'A new commit will be created on the current branch that undoes '
          'this commit. History is preserved.',
      confirmLabel: LocalizationService.instance.t('Revert'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!await _ensureNoUnfinishedOperation(root)) return;
    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'revert', '--no-edit', node.hash],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) {
        await GitExec.run(
          <String>['-C', root, 'revert', '--abort'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        RepoWatcher.instance.refresh();
        if (!mounted) return;
        AppPopup.error(
          context,
          _firstGitLine(result),
          title: LocalizationService.instance.t('Revert failed (aborted)'),
        );
        return;
      }
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      AppPopup.info(context, 'Reverted ${node.shortHash}');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<void> _commitAmend() async {
    if (_branchOperationBusy) return;
    final String lastMessage = await loadLastCommitMessage();
    if (!mounted) return;
    if (lastMessage.isEmpty) {
      AppPopup.error(context, 'No commit to amend');
      return;
    }
    final String? message = await CommitAmendDialog.show(
      context,
      initialMessage: lastMessage,
    );
    if (message == null || !mounted) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    setState(() => _branchOperationBusy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'commit', '--amend', '-m', message],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(context, _firstGitLine(result), title: LocalizationService.instance.t('Amend failed'));
        return;
      }
      AppPopup.info(context, 'Amended the last commit');
    } on ProcessException {
      if (mounted) AppPopup.error(context, 'Git is not available');
    } finally {
      if (mounted) setState(() => _branchOperationBusy = false);
    }
  }

  Future<bool> _ensureNoUnfinishedOperation(String root) async {
    final String? abortCommand = await _unfinishedOperationAbort(root);
    if (abortCommand == null) return true;
    if (!mounted) return false;
    final bool abort = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Unfinished Git operation'),
      message:
          '${_t('The repository has an unfinished operation')} '
          '($abortCommand).\n\n${_t('Abort it before continuing?')}',
      confirmLabel: LocalizationService.instance.t('Abort'),
      destructive: true,
    );
    if (!abort || !mounted) return false;
    await _runAbort(root, abortCommand);
    return false;
  }

  Future<void> _runAbort(String root, String abortCommand) async {
    await GitExec.run(
      <String>['-C', root, ...abortCommand.split(' ')],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    RepoWatcher.instance.refresh();
    if (!mounted) return;
    AppPopup.info(context, 'Aborted the unfinished operation');
  }

  Future<void> _handleCheckoutFailure(String root, ProcessResult result) async {
    if (!mounted) return;
    final String message = _firstGitLine(result);
    final bool isConflictState =
        message.contains('resolve your current index') ||
        message.contains('unmerged changes') ||
        message.contains('merge is in progress') ||
        message.contains('rebase is in progress') ||
        message.contains('revert is in progress');

    if (!isConflictState) {
      AppPopup.error(context, message, title: LocalizationService.instance.t('Checkout failed'));
      return;
    }

    final String? abortCommand = await _unfinishedOperationAbort(root);
    if (!mounted) return;
    final String recovery = abortCommand == null
        ? '$message\n\nResolve the conflict (or abort it in a terminal) before switching branches.'
        : '$message\n\nThe repository has an unfinished operation. Abort it to get back to a clean state?';
    final bool abort = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Unfinished Git operation'),
      message: recovery,
      confirmLabel: LocalizationService.instance.t('Abort'),
      destructive: true,
    );
    if (!abort || abortCommand == null || !mounted) {
      if (!abort && mounted) {
        AppPopup.error(context, message, title: LocalizationService.instance.t('Checkout failed'));
      }
      return;
    }
    await _runAbort(root, abortCommand);
  }

  Future<String?> _unfinishedOperationAbort(String root) async {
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

    if (await exists('MERGE_HEAD')) return 'merge --abort';
    if (await exists('rebase-merge') || await exists('rebase-apply')) {
      return 'rebase --abort';
    }
    if (await exists('CHERRY_PICK_HEAD')) return 'cherry-pick --abort';
    if (await exists('REVERT_HEAD')) return 'revert --abort';
    return null;
  }

  Future<List<String>> _conflictedPaths(String root) async {
    final ProcessResult result = await GitExec.run(
      <String>['-C', root, 'diff', '--name-only', '--diff-filter=U'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return const <String>[];
    return (result.stdout as String)
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
  }

  String _gitErrorSummary(ProcessResult result) {
    final List<String> lines = '${result.stderr}\n${result.stdout}'
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return 'Git command failed';
    const List<String> keys = <String>[
      'conflict',
      'fatal',
      'error',
      'not possible',
      'would be overwritten',
      'cannot ',
    ];
    for (final String line in lines) {
      final String lower = line.toLowerCase();
      if (keys.any(lower.contains)) return line;
    }
    return lines.first;
  }

  String _firstGitLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  @override
  Widget build(BuildContext context) {
    _ensureGitMenuListener();
    final bool hasGit = RepoWatcher.instance.hasGitRepository;
    return Container(
      color: _p.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildToolbar(hasGit),
          Expanded(child: _buildCanvas(hasGit)),
        ],
      ),
    );
  }

  Widget _buildToolbar(bool hasGit) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _p.surfaceAlt,
        border: Border(bottom: BorderSide(color: _p.border)),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double width = constraints.maxWidth;
          final bool narrow = width < 840;
          final bool tiny = width < 700;

          return Row(
            children: <Widget>[
              Text(
                _t('Git Graph'),
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontFamilyFallback: kUiFontFallback,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _p.text,
                ),
              ),
              if (!tiny) ...[
                const SizedBox(width: 10),
                Text(
                  '${_data.nodes.length} ${_t('commits')}',
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontFamilyFallback: kUiFontFallback,
                    fontSize: 10,
                    color: _p.muted,
                  ),
                ),
              ],
              const Spacer(flex: 1),
              if (!tiny) ...[
                Text(
                  '${_t('Branches')}: ',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontFamilyFallback: kUiFontFallback,
                    fontSize: 11,
                    color: _p.muted,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              BranchSelector(maxWidth: narrow ? 88 : 104),
              SizedBox(width: narrow ? 8 : 12),
              if (!narrow) ...[
                Text(
                  '${_t('Remote')}: ',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontFamilyFallback: kUiFontFallback,
                    fontSize: 11,
                    color: _p.muted,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              RemoteSelector(maxWidth: narrow ? 76 : 96),
              const Spacer(flex: 2),
              _buildBranchAction(_t('Pull'), () => RemoteService.pull(context)),
              const SizedBox(width: 6),
              _buildBranchAction(_t('Rebase'), _rebaseBranches),
              const SizedBox(width: 6),
              _buildBranchAction(_t('Merge'), _mergeBranches),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBranchAction(String label, VoidCallback onPress) {
    return Opacity(
      opacity: _branchOperationBusy ? 0.45 : 1,
      child: IgnorePointer(
        ignoring: _branchOperationBusy,
        child: HoverButton(
          onPress: onPress,
          text: label,
          width: 62,
          height: 22,
          radius: 5,
          fontSize: 11,
          fontColor: _p.text,
          hoverFontColor: _p.accent,
          background: _p.surfaceAlt,
          hoverBackground: _p.hover,
          border: Border.all(color: _p.border),
        ),
      ),
    );
  }

  Widget _buildCanvas(bool hasGit) {
    if (!hasGit) {
      return Center(
        child: Text(
          _t('Open a Git repository to see its commit tree'),
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 11,
            color: _p.muted,
          ),
        ),
      );
    }
    if (_loading && _data.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_data.error != null) {
      return Center(
        child: Text(
          _data.error!,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 11,
            color: _p.danger,
          ),
        ),
      );
    }
    if (_data.isEmpty) {
      return Center(
        child: Text(
          _t('No commits yet'),
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 11,
            color: _p.muted,
          ),
        ),
      );
    }

    final GitTreeLayout layout = GitTreeLayout.compute(
      _data,
      badgeWidth: _measureBadgeWidth,
    );
    _lastLayout = layout;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        if (_needsInitialLocate && !_loading && _data.nodes.isNotEmpty) {
          _needsInitialLocate = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _locate();
          });
        }
        final double panelWidth = (constraints.maxWidth * 0.34).clamp(
          240.0,
          340.0,
        );
        _panelWidth = panelWidth;
        return Stack(
          children: <Widget>[
            InteractiveViewer(
              transformationController: _transform,
              boundaryMargin: const EdgeInsets.all(4000),
              minScale: 0.08,
              maxScale: 3.5,
              constrained: false,
              child: SizedBox(
                width: layout.width,
                height: layout.height,
                child: MouseRegion(
                  cursor: _hoveringNode
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  onHover: (PointerHoverEvent event) =>
                      _onCanvasHover(event.localPosition, layout),
                  onExit: (_) {
                    if (_hoveringNode) {
                      setState(() => _hoveringNode = false);
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (TapUpDetails details) =>
                        _onCanvasTap(details.localPosition, layout),
                    onSecondaryTapUp: (TapUpDetails details) =>
                        _onNodeSecondaryTap(
                          details.localPosition,
                          details.globalPosition,
                          layout,
                        ),
                    child: CustomPaint(
                      painter: _GitTreePainter(
                        background: _p.surface,
                        isDark: _p.isDark,
                        data: _data,
                        layout: layout,
                        cloudPicture: _cloudPicture,
                        tagPicture: _tagsPicture,
                      ),
                      size: Size(layout.width, layout.height),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              bottom: 8,
              child: IgnorePointer(
                child: Text(
                  _t('Scroll to zoom · drag to pan'),
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontFamilyFallback: kUiFontFallback,
                    fontSize: 9,
                    color: _p.muted.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
            Positioned(
              right: (_selected != null ? panelWidth : 0) + 14,
              bottom: 12,
              child: _LocateButton(onTap: _locate),
            ),
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: panelWidth,
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  reverseDuration: const Duration(milliseconds: 170),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder:
                      (Widget? currentChild, List<Widget> previousChildren) {
                        return Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            for (final Widget child in previousChildren)
                              IgnorePointer(child: child),
                            ?currentChild,
                          ],
                        );
                      },
                  transitionBuilder:
                      (Widget child, Animation<double> animation) {
                        final Animation<Offset> slide = Tween<Offset>(
                          begin: const Offset(1, 0),
                          end: Offset.zero,
                        ).animate(animation);
                        return SlideTransition(
                          position: slide,
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        );
                      },
                  child: _selected == null
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('commit-detail-none'),
                        )
                      : CommitDetailPanel(
                          key: ValueKey<String>(
                            'commit-detail-${_selected!.hash}',
                          ),
                          node: _selected!,
                          rootPath:
                              RepoWatcher.instance.rootPath ?? _rootPath ?? '',
                          onClose: () => _syncSelection(null),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NodeMenuItem extends StatefulWidget {
  const _NodeMenuItem({
    required this.label,
    required this.width,
    required this.onTap,
  });

  final String label;
  final double width;
  final VoidCallback onTap;

  @override
  State<_NodeMenuItem> createState() => _NodeMenuItemState();
}

class _NodeMenuItemState extends State<_NodeMenuItem> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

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
          width: widget.width,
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: _p.text),
            ),
          ),
        ),
      ),
    );
  }
}

class _GitTreePainter extends CustomPainter {
  static const double nodeRadius = GitTreeLayout.nodeRadius;
  static const double badgeHeight = GitTreeLayout.badgeHeight;
  static const double cloudSize = 11;
  static const double cloudBoxSize = GitTreeLayout.cloudBoxSize;
  static const Color _cloudBoxColor = Color(0xFF8B5CF6);
  static Color _tagBadgeColor = ThemeService.instance.palette.value.onTint(const Color(0xFF8250DF));

  final GitGraphData data;
  final GitTreeLayout layout;
  final ui.Picture? cloudPicture;
  final ui.Picture? tagPicture;
  final Color background;
  final bool isDark;

  _GitTreePainter({
    required this.background,
    required this.isDark,
    required this.data,
    required this.layout,
    this.cloudPicture,
    this.tagPicture,
  });

  Color _colorOf(String hash) {
    final Color base = Color(GitGraphPalette.at(layout.colorOf(hash)));
    return isDark ? Color.lerp(base, background, 0.30)! : base;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    _drawCrossEdges(canvas);
    _drawEdges(canvas);
    _drawNodes(canvas);
  }

  void _drawCrossEdges(Canvas canvas) {
    for (final GitTreeEdge edge in layout.crossEdges) {
      final GraphPoint? parent = layout.positions[edge.parentHash];
      final GraphPoint? child = layout.positions[edge.childHash];
      if (parent == null || child == null) continue;

      _drawEdgeCurve(
        canvas,
        from: Offset(parent.x, parent.y),
        to: Offset(child.x, child.y),
        color: _colorOf(edge.parentHash),
        strokeWidth: 1.6,
        arriveOffsetX: parent.x <= child.x
            ? -nodeRadius * 0.9
            : nodeRadius * 0.9,
      );
    }
  }

  void _drawEdges(Canvas canvas) {
    for (final GitTreeEdge edge in layout.edges) {
      final GraphPoint? child = layout.positions[edge.childHash];
      final GraphPoint? parent = layout.positions[edge.parentHash];
      if (child == null || parent == null) continue;

      _drawEdgeCurve(
        canvas,
        from: Offset(parent.x, parent.y),
        to: Offset(child.x, child.y),
        color: _colorOf(edge.childHash),
        strokeWidth: 2,
      );
    }
  }

  void _drawEdgeCurve(
    Canvas canvas, {
    required Offset from,
    required Offset to,
    required Color color,
    required double strokeWidth,
    double arriveOffsetX = 0,
  }) {
    final double dy = to.dy - from.dy;
    final Offset cp1 = Offset(from.dx, from.dy + dy * 0.45);
    final Offset cp2 = Offset(to.dx + arriveOffsetX, to.dy - dy * 0.45);

    final Offset inVec = to - cp2;
    final double inLen = inVec.distance;
    final Offset end = inLen < 0.001
        ? Offset(to.dx, to.dy - nodeRadius)
        : to - inVec / inLen * nodeRadius;

    final Offset outVec = cp1 - from;
    final double outLen = outVec.distance;
    final Offset start = outLen < 0.001
        ? Offset(from.dx, from.dy + nodeRadius)
        : from + outVec / outLen * nodeRadius;

    final Path path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, end.dx, end.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  void _drawNodes(Canvas canvas) {
    for (final GitGraphNode node in data.nodes) {
      final GraphPoint? pos = layout.positions[node.hash];
      if (pos == null) continue;
      final Color color = _colorOf(node.hash);

      if (node.isHead == true) {
        canvas.drawCircle(
          Offset(pos.x, pos.y),
          nodeRadius + 5,
          Paint()..color = color.withValues(alpha: isDark ? 0.12 : 0.20),
        );
      }
      canvas.drawCircle(
        Offset(pos.x, pos.y),
        nodeRadius,
        Paint()..color = color,
      );
      canvas.drawCircle(
        Offset(pos.x, pos.y),
        nodeRadius,
        Paint()
          ..color = isDark
              ? Color.lerp(
                  background,
                  ThemeService.instance.palette.value.muted,
                  0.45,
                )!
              : const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      double badgeX = pos.x + nodeRadius + 6;
      for (final String ref in node.displayRefs) {
        final int refColor =
            layout.branchColorOf(ref) ?? GitGraphLoader.branchColorIndex(ref);
        badgeX += _drawBadge(
          canvas,
          ref,
          badgeX,
          pos.y,
          Color(GitGraphPalette.at(refColor)),
        );
        badgeX += 4;
      }

      for (final String tag in node.tags) {
        if (tag.isEmpty) continue;
        badgeX += _drawTagBadge(canvas, tag, badgeX, pos.y);
        badgeX += 4;
      }

      if (node.pushed == true && cloudPicture != null) {
        final double boxLeft = badgeX;
        final double boxTop = pos.y - cloudBoxSize / 2;
        final Offset cloudCenter = Offset(
          boxLeft + cloudBoxSize / 2,
          boxTop + cloudBoxSize / 2,
        );
        if (node.remoteHead == true) {
          canvas.drawCircle(
            cloudCenter,
            badgeHeight / 2,
            Paint()..color = _cloudBoxColor.withValues(alpha: 0.18),
          );
        }
        canvas.drawCircle(
          cloudCenter,
          cloudBoxSize / 2,
          Paint()..color = _cloudBoxColor,
        );
        final double scale = cloudSize / 1024;
        final double iconOffset = (cloudBoxSize - cloudSize) / 2;
        canvas.save();
        canvas.translate(boxLeft + iconOffset, boxTop + iconOffset);
        canvas.scale(scale);
        canvas.drawPicture(cloudPicture!);
        canvas.restore();
      }
    }
  }

  double _drawBadge(
    Canvas canvas,
    String text,
    double x,
    double y,
    Color color,
  ) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: GitTreeLayout.badgeLabel(text),
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontFamilyFallback: kUiFontFallback,
          fontSize: GitTreeLayout.badgeFontSize,
          fontWeight: FontWeight.w600,
          color: Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final double boxWidth = painter.width + 10;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y - badgeHeight / 2, boxWidth, badgeHeight),
        const Radius.circular(4),
      ),
      Paint()..color = color,
    );
    painter.paint(canvas, Offset(x + 5, y - painter.height / 2));
    return boxWidth;
  }

  double _drawTagBadge(Canvas canvas, String tag, double x, double y) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: GitTreeLayout.badgeLabel(tag),
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontFamilyFallback: kUiFontFallback,
          fontSize: GitTreeLayout.badgeFontSize,
          fontWeight: FontWeight.w600,
          color: Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    const double leftPad = 5;
    const double rightPad = 5;
    final double iconSize = GitTreeLayout.tagIconSize;
    final double boxWidth =
        leftPad +
        iconSize +
        GitTreeLayout.tagIconGap +
        painter.width +
        rightPad;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y - badgeHeight / 2, boxWidth, badgeHeight),
        const Radius.circular(4),
      ),
      Paint()..color = _tagBadgeColor,
    );
    if (tagPicture != null) {
      final double scale = iconSize / 1024;
      canvas.save();
      canvas.translate(x + leftPad, y - iconSize / 2);
      canvas.scale(scale);
      canvas.drawPicture(tagPicture!);
      canvas.restore();
    }
    painter.paint(
      canvas,
      Offset(
        x + leftPad + iconSize + GitTreeLayout.tagIconGap,
        y - painter.height / 2,
      ),
    );
    painter.dispose();
    return boxWidth;
  }

  @override
  bool shouldRepaint(covariant _GitTreePainter oldDelegate) {
    return oldDelegate.background != background ||
        oldDelegate.isDark != isDark ||
        oldDelegate.data != data ||
        oldDelegate.layout != layout ||
        oldDelegate.cloudPicture != cloudPicture ||
        oldDelegate.tagPicture != tagPicture;
  }
}

class _LocateButton extends StatefulWidget {
  final VoidCallback onTap;

  const _LocateButton({required this.onTap});

  @override
  State<_LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends State<_LocateButton> {
  bool _hovered = false;

  AppPalette get _p => ThemeService.instance.palette.value;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: LocalizationService.instance.t('Locate latest main commit'),
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _hovered ? _p.hover : _p.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _hovered ? _p.muted : _p.border),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: SvgPicture.asset(
                'res/icons/posision.svg',
                width: 15,
                height: 15,
                colorFilter: ColorFilter.mode(
                  _hovered ? _p.accent : _p.muted,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
