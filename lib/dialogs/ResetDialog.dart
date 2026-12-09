import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../core/GitGraph.dart';
import '../widgets/HoverButton.dart';

enum ResetMode {
  soft('Soft', 'Move HEAD only. Changes stay staged.'),
  mixed('Mixed', 'Move HEAD and unstage. Changes stay in the working tree.'),
  hard('Hard', 'Move HEAD and discard all staged and unstaged changes.');

  const ResetMode(this.label, this.description);

  final String label;
  final String description;
  String get argument => name;
}

class ResetSelection {
  const ResetSelection({required this.node, required this.mode});

  final GitGraphNode node;
  final ResetMode mode;
}

class ResetDialog extends StatefulWidget {
  const ResetDialog({super.key, required this.commits, this.fixedNode});

  final List<GitGraphNode> commits;
  final GitGraphNode? fixedNode;

  static Future<ResetSelection?> show(
    BuildContext context, {
    required List<GitGraphNode> commits,
    GitGraphNode? fixedNode,
  }) {
    return showDialog<ResetSelection?>(
      context: context,
      builder: (BuildContext context) =>
          ResetDialog(commits: commits, fixedNode: fixedNode),
    );
  }

  @override
  State<ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<ResetDialog> {
  late GitGraphNode _selectedNode;
  ResetMode _selectedMode = ResetMode.mixed;

  @override
  void initState() {
    super.initState();
    _selectedNode = widget.fixedNode ?? widget.commits.first;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Reset'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('Pick a commit on the current branch and a reset mode.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 14),
              Text(LocalizationService.instance.t('Commit'),
                style: TextStyle(
                  fontSize: 11,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 5),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.commits.length,
                  separatorBuilder: (_, __) => SizedBox(height: 4),
                  itemBuilder: (BuildContext context, int index) {
                    final GitGraphNode node = widget.commits[index];
                    return _CommitTile(
                      node: node,
                      selected: node.hash == _selectedNode.hash,
                      onTap: () => setState(() => _selectedNode = node),
                    );
                  },
                ),
              ),
              SizedBox(height: 14),
              Text(LocalizationService.instance.t('Mode'),
                style: TextStyle(
                  fontSize: 11,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 6),
              for (final ResetMode mode in ResetMode.values) ...[
                _ModeOption(
                  mode: mode,
                  selected: mode == _selectedMode,
                  onTap: () => setState(() => _selectedMode = mode),
                ),
                SizedBox(height: 6),
              ],
              SizedBox(height: 14),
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
                    fontColor: ThemeService.instance.palette.value.muted,
                    hoverFontColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    cursor: SystemMouseCursors.basic,
                  ),
                  SizedBox(width: 8),
                  HoverButton(
                    onPress: () => Navigator.of(context).pop(
                      ResetSelection(node: _selectedNode, mode: _selectedMode),
                    ),
                    text: LocalizationService.instance.t('Next'),
                    width: 76,
                    height: 30,
                    radius: 6,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    background: ThemeService.instance.palette.value.accent,
                    hoverBackground: ThemeService.instance.palette.value.accent,
                    fontColor: Colors.white,
                    hoverFontColor: Colors.white,
                    cursor: SystemMouseCursors.basic,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommitTile extends StatefulWidget {
  const _CommitTile({
    required this.node,
    required this.selected,
    required this.onTap,
  });

  final GitGraphNode node;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CommitTile> createState() => _CommitTileState();
}

class _CommitTileState extends State<_CommitTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected
                ? ThemeService.instance.palette.value.selection
                : (_hovered
                      ? ThemeService.instance.palette.value.surfaceAlt
                      : ThemeService.instance.palette.value.surface),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: active
                  ? ThemeService.instance.palette.value.accent
                  : ThemeService.instance.palette.value.border,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: ThemeService.instance.palette.value.selection,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.node.shortHash,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                    color: ThemeService.instance.palette.value.accent,
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.node.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '${widget.node.author}  ·  ${widget.node.date}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.node.isHead)
                Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Text(
                    'HEAD',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: ThemeService.instance.palette.value.onTint(const Color(0xFF2F855A)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeOption extends StatefulWidget {
  const _ModeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ResetMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ModeOption> createState() => _ModeOptionState();
}

class _ModeOptionState extends State<_ModeOption> {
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? ThemeService.instance.palette.value.selection
                : (_hovered
                      ? ThemeService.instance.palette.value.surfaceAlt
                      : ThemeService.instance.palette.value.surface),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: widget.selected
                  ? ThemeService.instance.palette.value.accent
                  : ThemeService.instance.palette.value.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 15,
                height: 15,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected
                        ? ThemeService.instance.palette.value.accent
                        : ThemeService.instance.palette.value.border,
                    width: 1.5,
                  ),
                ),
                child: widget.selected
                    ? Center(
                        child: Icon(
                          Icons.circle,
                          size: 7,
                          color: ThemeService.instance.palette.value.accent,
                        ),
                      )
                    : null,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.mode.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      widget.mode.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
