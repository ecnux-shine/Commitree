import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/HoverButton.dart';
import 'ToolsMenu.dart';
import 'MenuLevelController.dart';
import 'MenuTreeController.dart';
import '../core/ThemeService.dart';

enum MenuDirection { left, right }

class SubMenuButton extends StatefulWidget implements MenuSubmenuItem {
  final String text;
  final String? icon;
  final ToolsMenu menu;
  final double? height;
  final double fontSize;
  final double iconSize;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color hoverFontColor;
  final Color? iconColor;
  final Color? hoverIconColor;
  final MouseCursor cursor;
  final double radius;
  final IconData arrowIcon;
  final double arrowSize;
  final Color arrowColor;
  final Color hoverArrowColor;
  final bool showArrow;
  final Offset menuOffset;
  final double menuWidth;
  final bool openOnHover;
  final bool openOnPress;
  final VoidCallback? onHoverEnter;
  final VoidCallback? onHoverExit;
  final VoidCallback? onMenuHoverEnter;
  final VoidCallback? onMenuHoverExit;
  final MenuDirection menuDirection;

  const SubMenuButton({
    super.key,
    required this.text,
    required this.menu,
    this.icon,
    this.height = 32,
    this.fontSize = 13,
    this.iconSize = 15,
    this.background = Colors.transparent,
    this.hoverBackground = const Color(0xFFEAEAEA),
    this.fontColor = Colors.black,
    this.hoverFontColor = Colors.black,
    this.iconColor,
    this.hoverIconColor,
    this.cursor = SystemMouseCursors.basic,
    this.radius = 6,
    this.arrowIcon = Icons.chevron_right,
    this.arrowSize = 18,
    this.arrowColor = Colors.black,
    this.hoverArrowColor = Colors.black,
    this.showArrow = true,
    this.menuOffset = const Offset(2, 0),
    this.menuWidth = 200,
    this.openOnHover = true,
    this.openOnPress = false,
    this.onHoverEnter,
    this.onHoverExit,
    this.onMenuHoverEnter,
    this.onMenuHoverExit,
    this.menuDirection = MenuDirection.right,
  });

  @override
  State<SubMenuButton> createState() => _SubMenuButtonState();
}

class _SubMenuButtonState extends State<SubMenuButton> {
  AppPalette get _palette => ThemeService.instance.palette.value;

  Color get _font =>
      widget.fontColor == Colors.black ? _palette.text : widget.fontColor;

  Color get _hoverFont => widget.hoverFontColor == Colors.black
      ? _palette.text
      : widget.hoverFontColor;

  Color get _arrow => widget.arrowColor == Colors.black
      ? _palette.text
      : widget.arrowColor;

  Color get _hoverArrow => widget.hoverArrowColor == Colors.black
      ? _palette.text
      : widget.hoverArrowColor;
  bool _isHovered = false;
  final LayerLink _layerLink = LayerLink();
  final Object _menuId = Object();

  OverlayEntry? _overlayEntry;
  MenuLevelController? _levelController;
  MenuTreeController? _treeController;
  VoidCallback? _treeCloseCallback;

  void _showMenu() {
    if (_overlayEntry != null) return;

    _levelController ??= MenuLevelScope.of(context);
    _treeController ??= MenuTreeScope.of(context);

    final theme = Theme.of(context);
    final textStyle = DefaultTextStyle.of(context).style;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor: widget.menuDirection == MenuDirection.right
                ? Alignment.topRight
                : Alignment.topLeft,

            followerAnchor: widget.menuDirection == MenuDirection.right
                ? Alignment.topLeft
                : Alignment.topRight,

            offset: Offset(
              widget.menuDirection == MenuDirection.right
                  ? widget.menuOffset.dx
                  : -widget.menuOffset.dx,
              widget.menuOffset.dy,
            ),
            child: MenuTreeScope(
              controller: _treeController!,
              child: TapRegion(
                groupId: _treeController!.groupId,
                child: MouseRegion(
                  onEnter: (_) {
                    widget.onMenuHoverEnter?.call();
                  },
                  onExit: (_) {
                    widget.onMenuHoverExit?.call();
                  },
                  child: Theme(
                    data: theme,
                    child: DefaultTextStyle(
                      style: textStyle,
                      child: widget.menu,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    _treeCloseCallback = _hideMenu;
    _treeController!.register(_treeCloseCallback!);
    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  void _hideMenu() {
    final entry = _overlayEntry;
    if (entry == null) return;
    _overlayEntry = null;
    if (_treeCloseCallback != null) {
      _treeController?.unregister(_treeCloseCallback!);
      _treeCloseCallback = null;
    }
    _levelController?.release(_menuId);

    entry.remove();
    entry.dispose();
  }

  void _activateMenu() {
    _levelController ??= MenuLevelScope.of(context);
    _levelController!.activate(_menuId, _hideMenu);
    _showMenu();
  }

  void _toggleMenu() {
    if (_overlayEntry != null) {
      _levelController?.closeOwner(_menuId);
    } else {
      _activateMenu();
    }
  }

  @override
  void dispose() {
    _hideMenu();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        cursor: widget.cursor,

        onEnter: (_) {
          setState(() {
            _isHovered = true;
          });

          widget.onHoverEnter?.call();

          if (widget.openOnHover) {
            _activateMenu();
          }
        },

        onExit: (_) {
          setState(() {
            _isHovered = false;
          });

          widget.onHoverExit?.call();
        },

        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.openOnPress ? _toggleMenu : null,

          child: HoverSurface(
            hovered: _isHovered,
            background: widget.background,
            hoverBackground: widget.hoverBackground == const Color(0xFFEAEAEA)
                ? _palette.hover
                : widget.hoverBackground,
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            borderRadius: BorderRadius.circular(widget.radius),
            builder: (BuildContext context, double t) {
              final Color iconColor = hoverLerp(
                widget.iconColor ?? _font,
                widget.hoverIconColor ?? _hoverFont,
                t,
              );
              final Color textColor = hoverLerp(_font, _hoverFont, t);
              final Color arrowColor = hoverLerp(_arrow, _hoverArrow, t);
              return Row(
                children: [
                  if (widget.icon != null) ...[
                    SvgPicture.asset(
                      widget.icon!,
                      width: widget.iconSize,
                      height: widget.iconSize,
                      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    child: Text(
                      widget.text,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        color: textColor,
                      ),
                    ),
                  ),
                  if (widget.showArrow)
                    Icon(
                      widget.arrowIcon,
                      size: widget.arrowSize,
                      color: arrowColor,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
