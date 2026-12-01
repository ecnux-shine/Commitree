import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

import 'package:flutter/services.dart';

import '../menu/ToolsMenu.dart';

class BranchDropdown extends StatefulWidget {
  const BranchDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.branches,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> branches;
  final ValueChanged<String> onChanged;

  @override
  State<BranchDropdown> createState() => BranchDropdownState();
}

class BranchDropdownState extends State<BranchDropdown> {
  final LayerLink _link = LayerLink();
  final Object _tapGroup = Object();
  OverlayEntry? _entry;
  bool _open = false;
  bool _hovered = false;

  @override
  void dispose() {
    _hide(notify: false);
    super.dispose();
  }

  void _hide({bool notify = true}) {
    final OverlayEntry? entry = _entry;
    if (entry == null) return;
    _entry = null;
    _open = false;
    entry.remove();
    entry.dispose();
    if (notify && mounted) setState(() {});
  }

  void _show() {
    if (_entry != null) return;
    final ThemeData theme = Theme.of(context);
    final TextStyle textStyle = DefaultTextStyle.of(context).style;
    const double menuWidth = 160;

    _entry = OverlayEntry(
      builder: (BuildContext context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(0, 4),
          child: TapRegion(
            groupId: _tapGroup,
            onTapOutside: (_) => _hide(),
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
                      for (final String branch in widget.branches)
                        DropdownItem(
                          label: branch,
                          selected: branch == widget.value,
                          width: menuWidth,
                          onTap: () {
                            _hide();
                            widget.onChanged(branch);
                          },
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
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final bool active = _hovered || _open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          widget.label,
          style: TextStyle(
            fontSize: 11,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
        const SizedBox(height: 5),
        TapRegion(
          groupId: _tapGroup,
          child: CompositedTransformTarget(
            link: _link,
            child: MouseRegion(
              cursor: SystemMouseCursors.basic,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_open) {
                    _hide();
                  } else {
                    _show();
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 100),
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ThemeService.instance.palette.value.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: active
                          ? ThemeService.instance.palette.value.accent
                          : ThemeService.instance.palette.value.border,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.value.isEmpty ? '—' : widget.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: ThemeService.instance.palette.value.text,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 14,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class DropdownItem extends StatefulWidget {
  const DropdownItem({
    super.key,
    required this.label,
    required this.selected,
    required this.width,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double width;
  final VoidCallback onTap;

  @override
  State<DropdownItem> createState() => DropdownItemState();
}

class DropdownItemState extends State<DropdownItem> {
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
          width: widget.width,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.hover
                : ThemeService.instance.palette.value.surface,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 16,
                child: widget.selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: ThemeService.instance.palette.value.text,
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: ThemeService.instance.palette.value.text,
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
