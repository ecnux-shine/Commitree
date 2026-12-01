import 'package:flutter/material.dart';

import 'MenuTreeController.dart';

class ToolsRow extends StatefulWidget {
  final List<Widget> children;
  final double spacing;

  const ToolsRow({super.key, required this.children, this.spacing = 0});

  @override
  State<ToolsRow> createState() => _ToolsRowState();
}

class _ToolsRowState extends State<ToolsRow> {
  final MenuTreeController _treeController = MenuTreeController();

  @override
  void dispose() {
    _treeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MenuTreeScope(
      controller: _treeController,
      child: TapRegion(
        groupId: _treeController.groupId,
        onTapOutside: (_) {
          _treeController.closeAll();
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < widget.children.length; i++) ...[
              if (i > 0 && widget.spacing > 0) SizedBox(width: widget.spacing),
              widget.children[i],
            ],
          ],
        ),
      ),
    );
  }
}
