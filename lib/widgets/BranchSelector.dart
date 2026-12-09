import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/AppPopup.dart';
import '../core/Localization.dart';
import '../core/RepoWatcher.dart';
import '../core/ThemeService.dart';
import '../core/TreeIcons.dart';
import '../menu/ToolsMenu.dart';
import '../widgets/HoverButton.dart';
import '../widgets/InputBox.dart';
import '../core/GitExec.dart';

class BranchSelector extends StatefulWidget {
  const BranchSelector({super.key, this.onSwitched, this.maxWidth});

  final ValueChanged<String>? onSwitched;

  final double? maxWidth;

  @override
  State<BranchSelector> createState() => _BranchSelectorState();

  static Future<String?> createBranch(
    BuildContext context, {
    String? fromCommit,
    String? fromLabel,
  }) => _BranchSelectorState.createBranch(
    context,
    fromCommit: fromCommit,
    fromLabel: fromLabel,
  );
}

class _BranchSelectorState extends State<BranchSelector> {
  AppPalette get _p => ThemeService.instance.palette.value;
  int _branchVersion = 0;
  List<String> _branches = const <String>[];
  String _branch = '';
  bool _busy = false;
  bool _branchHovered = false;

  final LayerLink _branchLink = LayerLink();
  final Object _branchTapGroup = Object();
  OverlayEntry? _branchOverlayEntry;
  bool _branchMenuOpen = false;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    _loadBranches();
  }

  @override
  void dispose() {
    _hideBranchMenu(notify: false);
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    super.dispose();
  }

  void _onRepositoryChanged() {
    _hideBranchMenu(notify: false);
    _loadBranches();
  }

  @override
  Widget build(BuildContext context) {
    final Widget selector = _buildBranchSelector();
    final double? maxWidth = widget.maxWidth;
    if (maxWidth == null) return selector;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: selector,
    );
  }

  Future<void> _loadBranches() async {
    final int version = ++_branchVersion;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (!RepoWatcher.instance.hasGitRepository) {
      if (_branches.isNotEmpty || _branch.isNotEmpty) {
        setState(() {
          _branches = const <String>[];
          _branch = '';
        });
      }
      return;
    }

    try {
      final ProcessResult branchResult = await GitExec.run(
        <String>['-C', root, 'branch', '--format=%(refname:short)'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final ProcessResult symbolicResult = await GitExec.run(
        <String>['-C', root, 'symbolic-ref', '--short', '-q', 'HEAD'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted || version != _branchVersion) return;

      if (branchResult.exitCode != 0) {
        if (_branches.isNotEmpty || _branch.isNotEmpty) {
          setState(() {
            _branches = const <String>[];
            _branch = '';
          });
        }
        return;
      }

      final List<String> branches = (branchResult.stdout as String)
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty && !line.startsWith('('))
          .toList();
      String current = symbolicResult.exitCode == 0
          ? (symbolicResult.stdout as String).trim()
          : 'HEAD';

      if (current.isNotEmpty &&
          current != 'HEAD' &&
          !branches.contains(current)) {
        branches.insert(0, current);
      }

      if (listEquals(_branches, branches) && _branch == current) return;
      setState(() {
        _branches = branches;
        _branch = current;
      });
    } on ProcessException {
      if (!mounted || version != _branchVersion) return;
      if (_branches.isNotEmpty || _branch.isNotEmpty) {
        setState(() {
          _branches = const <String>[];
          _branch = '';
        });
      }
    }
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

  Future<void> _switchBranch(String branch) async {
    if (_busy || branch == _branch) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    setState(() => _busy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'checkout', branch],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(_firstLine(result));
        return;
      }
      await _loadBranches();
      RepoWatcher.instance.refresh();
      widget.onSwitched?.call(branch);
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBranch(String branch) async {
    if (_busy) return;
    if (branch == _branch) {
      _showError('Cannot delete the current branch');
      return;
    }

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Delete branch'),
      message: LocalizationService.instance.t(
        'Delete branch "{branch}"? This cannot be undone.',
        <String, Object?>{'branch': branch},
      ),
      confirmLabel: LocalizationService.instance.t('Delete'),
      destructive: true,
    );
    if (!confirmed || !mounted || _busy) return;

    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;

    setState(() => _busy = true);
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'branch', '-D', branch],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!mounted) return;
      if (result.exitCode != 0) {
        _showError(_firstLine(result));
        return;
      }
      await _loadBranches();
      if (!mounted) return;
      _showInfo('Deleted branch $branch');
    } on ProcessException {
      if (mounted) _showError('Git is not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showCreateBranchDialog() async {
    if (_busy) return;
    final String? created = await createBranch(context);
    if (!mounted || created == null) return;
    await _loadBranches();
    widget.onSwitched?.call(created);
  }

  static Future<String?> createBranch(
    BuildContext context, {
    String? fromCommit,
    String? fromLabel,
  }) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) {
      AppPopup.error(context, 'Open a repository first');
      return null;
    }

    final String? name = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) =>
          _CreateBranchDialog(baseLabel: fromLabel),
    );
    if (!context.mounted || name == null || name.trim().isEmpty) return null;
    final String branchName = name.trim();

    try {
      final ProcessResult headResult = await GitExec.run(
        <String>['-C', root, 'rev-parse', '--verify', '--quiet', 'HEAD'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!context.mounted) return null;
      if (headResult.exitCode != 0) {
        AppPopup.error(
          context,
          'Create the first commit before creating a branch',
        );
        return null;
      }

      final ProcessResult existsResult = await GitExec.run(
        <String>[
          '-C',
          root,
          'show-ref',
          '--verify',
          '--quiet',
          'refs/heads/$branchName',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!context.mounted) return null;
      if (existsResult.exitCode == 0) {
        AppPopup.error(context, 'Branch $branchName already exists');
        return null;
      }

      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'checkout',
          '-b',
          branchName,
          if (fromCommit != null && fromCommit.isNotEmpty) fromCommit,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (!context.mounted) return null;
      if (result.exitCode != 0) {
        AppPopup.error(context, _firstLine(result));
        return null;
      }
      RepoWatcher.instance.refresh();
      AppPopup.info(context, 'Created branch $branchName');
      return branchName;
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
      return null;
    }
  }

  double _branchMenuWidth() {
    final TextScaler textScaler = MediaQuery.textScalerOf(context);
    double maxLabelWidth = 0;
    for (final String text in <String>[..._branches, 'New branch']) {
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: text == 'New branch'
                ? FontWeight.w500
                : FontWeight.w400,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      maxLabelWidth = math.max(maxLabelWidth, painter.width);
      painter.dispose();
    }
    return (maxLabelWidth + 66).clamp(112.0, 232.0).toDouble();
  }

  List<Widget> _buildBranchMenuChildren(double menuWidth) {
    final List<Widget> children = <Widget>[];
    for (final String branch in _branches) {
      children.add(
        _BranchMenuItem(
          label: branch,
          selected: branch == _branch,
          width: menuWidth,
          onTap: () {
            _hideBranchMenu();
            _switchBranch(branch);
          },
          onDelete: () {
            _hideBranchMenu();
            _deleteBranch(branch);
          },
        ),
      );
    }
    children.add(
      Divider(
        height: 1,
        thickness: 1,
        indent: 4,
        endIndent: 4,
        color: ThemeService.instance.palette.value.border,
      ),
    );
    children.add(
      _BranchMenuItem(
        label: LocalizationService.instance.t('New branch'),
        icon: Icons.add_rounded,
        textColor: ThemeService.instance.palette.value.accent,
        fontWeight: FontWeight.w500,
        width: menuWidth,
        onTap: () {
          _hideBranchMenu();
          _showCreateBranchDialog();
        },
      ),
    );
    return children;
  }

  void _showBranchMenu() {
    if (_branchOverlayEntry != null) return;

    final double menuWidth = _branchMenuWidth();
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;

    _branchOverlayEntry = OverlayEntry(
      builder: (BuildContext context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _branchLink,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomCenter,
          followerAnchor: Alignment.topCenter,
          offset: const Offset(0, 4),
          child: TapRegion(
            groupId: _branchTapGroup,
            onTapOutside: (_) => _hideBranchMenu(),
            child: Theme(
              data: theme,
              child: DefaultTextStyle(
                style: textStyle,
                child: Material(
                  color: Colors.transparent,
                  child: Focus(
                    autofocus: true,
                    onKeyEvent: (_, KeyEvent event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.escape) {
                        _hideBranchMenu();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: ToolsMenu(
                      width: menuWidth + 8,
                      animationDuration: const Duration(milliseconds: 120),
                      animationCurve: Curves.easeOutCubic,
                      scaleAlignment: Alignment.topCenter,
                      children: _buildBranchMenuChildren(menuWidth),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Overlay.of(context, rootOverlay: true).insert(_branchOverlayEntry!);
    setState(() => _branchMenuOpen = true);
  }

  void _hideBranchMenu({bool notify = true}) {
    final OverlayEntry? entry = _branchOverlayEntry;
    if (entry == null) return;
    _branchOverlayEntry = null;
    _branchMenuOpen = false;
    entry.remove();
    entry.dispose();
    if (notify && mounted) setState(() {});
  }

  Future<void> _openBranchMenu() async {
    if (_busy) return;
    if (_branchMenuOpen) {
      _hideBranchMenu();
      return;
    }
    await _loadBranches();
    if (!mounted || _branchMenuOpen) return;
    _showBranchMenu();
  }

  Widget _buildBranchSelector() {
    final String label = _branch.isEmpty
        ? LocalizationService.instance.t('Branch')
        : (_branch == 'HEAD'
              ? LocalizationService.instance.t('HEAD (detached)')
              : _branch);
    final bool active = _branchHovered || _branchMenuOpen;

    return TapRegion(
      groupId: _branchTapGroup,
      child: CompositedTransformTarget(
        link: _branchLink,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _branchHovered = true),
          onExit: (_) => setState(() => _branchHovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openBranchMenu,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: _busy
                    ? _p.surfaceAlt
                    : active
                    ? _p.hover
                    : _p.surfaceAlt,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: active && !_busy ? _p.muted : _p.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: _busy ? _p.muted : _p.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 13,
                    color: _p.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateBranchDialog extends StatefulWidget {
  const _CreateBranchDialog({this.baseLabel});

  final String? baseLabel;

  @override
  State<_CreateBranchDialog> createState() => _CreateBranchDialogState();
}

class _CreateBranchDialogState extends State<_CreateBranchDialog> {
  AppPalette get _p => ThemeService.instance.palette.value;
  final TextEditingController _controller = TextEditingController();
  bool _canCreate = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 380,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: BoxDecoration(
          color: _p.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LocalizationService.instance.t('New branch'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _p.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.baseLabel == null
                  ? 'Create a branch from the current HEAD.'
                  : 'Create a branch from "${widget.baseLabel}".',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: _p.muted),
            ),
            const SizedBox(height: 16),
            InputBox(
              controller: _controller,
              autofocus: true,
              height: 38,
              hintText: LocalizationService.instance.t('Branch name'),
              hintStyle: TextStyle(fontSize: 12.5, color: _p.muted),
              textInputAction: TextInputAction.done,
              onChanged: (String value) {
                final bool canCreate = value.trim().isNotEmpty;
                if (canCreate != _canCreate) {
                  setState(() => _canCreate = canCreate);
                }
              },
              onSubmitted: (_) => _submit(),
              textStyle: TextStyle(fontSize: 12.5, color: _p.text),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              fillColor: _p.surfaceAlt,
              enabledBorderColor: _p.border,
              focusColor: _p.accent,
              borderRadius: 6,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                HoverButton(
                  onPress: () => Navigator.of(context).pop(),
                  text: LocalizationService.instance.t('Cancel'),
                  width: 76,
                  height: 30,
                  radius: 6,
                  fontSize: 12,
                  fontColor: _p.muted,
                  hoverFontColor: _p.text,
                  hoverBackground: _p.hover,
                  cursor: SystemMouseCursors.basic,
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: _canCreate ? 1 : 0.45,
                  child: IgnorePointer(
                    ignoring: !_canCreate,
                    child: HoverButton(
                      onPress: _submit,
                      text: LocalizationService.instance.t('Create'),
                      width: 76,
                      height: 30,
                      radius: 6,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      background: _p.accent,
                      hoverBackground: _p.accent,
                      fontColor: Colors.white,
                      hoverFontColor: Colors.white,
                      cursor: SystemMouseCursors.basic,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BranchMenuItem extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Color? textColor;
  final bool selected;
  final FontWeight fontWeight;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const _BranchMenuItem({
    required this.label,
    required this.width,
    this.icon,
    this.textColor,
    this.selected = false,
    this.fontWeight = FontWeight.w400,
    this.onTap,
    this.onDelete,
  });

  @override
  State<_BranchMenuItem> createState() => _BranchMenuItemState();
}

class _BranchMenuItemState extends State<_BranchMenuItem> {
  AppPalette get _p => ThemeService.instance.palette.value;
  bool _hovered = false;
  bool _deleteHovered = false;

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
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: widget.selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: ThemeService.instance.palette.value.text,
                      )
                    : widget.icon == null
                    ? null
                    : Icon(widget.icon, size: 14, color: widget.textColor),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: widget.fontWeight,
                    color: widget.textColor,
                  ),
                ),
              ),
              if (widget.onDelete != null) ...[
                const SizedBox(width: 4),
                MouseRegion(
                  cursor: SystemMouseCursors.basic,
                  onEnter: (_) => setState(() => _deleteHovered = true),
                  onExit: (_) => setState(() => _deleteHovered = false),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDelete,
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: Center(
                        child: TreeIcons.delete(
                          size: 13,
                          color: _deleteHovered
                              ? ThemeService.instance.palette.value.danger
                              : _p.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
