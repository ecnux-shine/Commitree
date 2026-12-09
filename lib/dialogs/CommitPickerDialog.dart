import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../core/GitGraph.dart';
import '../widgets/HoverButton.dart';

class CommitPickerDialog extends StatelessWidget {
  const CommitPickerDialog({
    super.key,
    required this.title,
    required this.commits,
  });

  final String title;
  final List<GitGraphNode> commits;

  static Future<GitGraphNode?> show(
    BuildContext context, {
    required String title,
    required List<GitGraphNode> commits,
  }) {
    return showDialog<GitGraphNode?>(
      context: context,
      builder: (BuildContext context) =>
          CommitPickerDialog(title: title, commits: commits),
    );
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
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('Pick a commit on the current branch.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 14),
              Flexible(
                child: commits.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(LocalizationService.instance.t('No commits available'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: commits.length,
                        separatorBuilder: (_, __) => SizedBox(height: 4),
                        itemBuilder: (BuildContext context, int index) {
                          final GitGraphNode node = commits[index];
                          return _CommitOption(
                            node: node,
                            onTap: () => Navigator.of(context).pop(node),
                          );
                        },
                      ),
              ),
              SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: HoverButton(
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommitOption extends StatefulWidget {
  const _CommitOption({required this.node, required this.onTap});

  final GitGraphNode node;
  final VoidCallback onTap;

  @override
  State<_CommitOption> createState() => _CommitOptionState();
}

class _CommitOptionState extends State<_CommitOption> {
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.selection
                : ThemeService.instance.palette.value.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _hovered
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
