import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/HoverButton.dart';
import 'MenuTreeController.dart';
import 'ToolsMenu.dart';
import '../core/ThemeService.dart';

enum MenuButtonAlignment { left, center, right }

class MenuButton extends StatefulWidget {
  final String? text;
  final String? icon;
  final ToolsMenu menu;
  final MenuButtonAlignment alignment;
  final double? height;
  final double? width;
  final double fontSize;
  final double? iconWidth;
  final double? iconHeight;
  final Border? border;
  final EdgeInsetsGeometry? padding;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color hoverFontColor;
  final Color? iconColor;
  final Color? hoverIconColor;
  final MouseCursor cursor;
  final double radius;
  final Offset menuOffset;
  final VoidCallback? onPress;

  final Widget? trailing;
  final MainAxisAlignment contentAlignment;

  const MenuButton({
    super.key,
    this.text,
    required this.menu,
    this.icon,
    this.alignment = MenuButtonAlignment.left,
    this.height = 32,
    this.width,
    this.fontSize = 13,
    this.iconWidth,
    this.iconHeight,
    this.background = Colors.transparent,
    this.hoverBackground = const Color.fromARGB(102, 197, 197, 197),
    this.fontColor = Colors.black,
    this.hoverFontColor = Colors.black,
    this.iconColor,
    this.hoverIconColor,
    this.cursor = SystemMouseCursors.basic,
    this.radius = 6,
    this.menuOffset = const Offset(0, 2),
    this.onPress,
    this.border,
    this.padding,
    this.trailing,
    this.contentAlignment = MainAxisAlignment.center,
  });

  @override
  State<MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<MenuButton> {
  bool _isHovered = false;
  bool _isActive = false;
  bool _disposed = false;

  final LayerLink _layerLink = LayerLink();
  MenuTreeController? _ownedTreeController;
  OverlayEntry? _overlayEntry;

  MenuTreeController get _treeController =>
      MenuTreeScope.maybeOf(context) ??
      (_ownedTreeController ??= MenuTreeController());

  bool get _useHighlight => _isHovered || _isActive;

  EdgeInsetsGeometry get _effectivePadding {
    if (widget.padding != null) return widget.padding!;
    final hasText = widget.text != null && widget.text!.isNotEmpty;
    return hasText
        ? const EdgeInsets.symmetric(horizontal: 10)
        : EdgeInsets.zero;
  }

  Alignment get _targetAnchor {
    switch (widget.alignment) {
      case MenuButtonAlignment.left:
        return Alignment.bottomLeft;
      case MenuButtonAlignment.center:
        return Alignment.bottomCenter;
      case MenuButtonAlignment.right:
        return Alignment.bottomRight;
    }
  }

  Alignment get _followerAnchor {
    switch (widget.alignment) {
      case MenuButtonAlignment.left:
        return Alignment.topLeft;
      case MenuButtonAlignment.center:
        return Alignment.topCenter;
      case MenuButtonAlignment.right:
        return Alignment.topRight;
    }
  }

  Offset get _effectiveOffset {
    switch (widget.alignment) {
      case MenuButtonAlignment.left:
        return Offset(widget.menuOffset.dx.abs(), widget.menuOffset.dy);
      case MenuButtonAlignment.right:
        return Offset(-widget.menuOffset.dx.abs(), widget.menuOffset.dy);
      case MenuButtonAlignment.center:
        return Offset(0, widget.menuOffset.dy);
    }
  }

  void _showMenu() {
    if (_overlayEntry != null) return;

    final treeController = _treeController;
    treeController.closeAll();

    final theme = Theme.of(context);
    final textStyle = DefaultTextStyle.of(context).style;

    _overlayEntry = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          targetAnchor: _targetAnchor,
          followerAnchor: _followerAnchor,
          offset: _effectiveOffset,
          child: Theme(
            data: theme,
            child: DefaultTextStyle(
              style: textStyle,
              child: MenuTreeScope(
                controller: treeController,
                child: TapRegion(
                  groupId: treeController.groupId,
                  child: Material(
                    color: Colors.transparent,
                    child: widget.menu,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    treeController.register(_hideMenu);
    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);

    setState(() => _isActive = true);
  }

  void _hideMenu() {
    final entry = _overlayEntry;
    if (entry == null) return;
    _overlayEntry = null;
    _treeController.unregister(_hideMenu);
    entry.remove();
    entry.dispose();
    if (!_disposed && mounted) {
      setState(() => _isActive = false);
    }
  }

  void _handleTap() {
    if (_overlayEntry != null) {
      _hideMenu();
    } else {
      _showMenu();
    }
    widget.onPress?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    _ownedTreeController?.dispose();
    super.dispose();
  }

  AppPalette get _palette => ThemeService.instance.palette.value;

  Color get _baseFont =>
      widget.fontColor == Colors.black ? _palette.text : widget.fontColor;

  Color get _hoverFont => widget.hoverFontColor == Colors.black
      ? _palette.text
      : widget.hoverFontColor;

  @override
  Widget build(BuildContext context) {
    final treeController = _treeController;
    final hasIcon = widget.icon != null;
    final hasText = widget.text != null && widget.text!.isNotEmpty;
    final Color hoverBackground =
        widget.hoverBackground == const Color.fromARGB(102, 197, 197, 197)
        ? _palette.hover
        : widget.hoverBackground;

    return TapRegion(
      groupId: treeController.groupId,
      child: CompositedTransformTarget(
        link: _layerLink,
        child: MouseRegion(
          cursor: widget.cursor,
          onEnter: (_) {
            if (!_isHovered) setState(() => _isHovered = true);
            if (treeController.isAnyMenuOpen && !_isActive) _showMenu();
          },
          onExit: (_) {
            if (_isHovered) setState(() => _isHovered = false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _handleTap,
            child: HoverSurface(
              hovered: _useHighlight,
              background: widget.background,
              hoverBackground: hoverBackground,
              height: widget.height,
              width: widget.width,
              padding: _effectivePadding,
              borderRadius: BorderRadius.circular(widget.radius),
              border: widget.border,
              builder: (BuildContext context, double t) {
                final Color iconColor = hoverLerp(
                  widget.iconColor ?? _baseFont,
                  widget.hoverIconColor ?? _hoverFont,
                  t,
                );
                final Color textColor = hoverLerp(_baseFont, _hoverFont, t);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: widget.contentAlignment,
                  children: [
                    if (hasIcon) ...[
                      SvgPicture.asset(
                        widget.icon!,
                        width: widget.iconWidth ?? widget.iconHeight ?? 15,
                        height: widget.iconHeight ?? widget.iconWidth ?? 15,
                        colorFilter: ColorFilter.mode(
                          iconColor,
                          BlendMode.srcIn,
                        ),
                      ),
                      if (hasText) const SizedBox(width: 6),
                    ],
                    if (hasText)
                      widget.trailing == null
                          ? Flexible(
                              child: Text(
                                widget.text!,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: widget.fontSize,
                                  color: textColor,
                                ),
                              ),
                            )
                          : Expanded(
                              child: Text(
                                widget.text!,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: widget.fontSize,
                                  color: textColor,
                                ),
                              ),
                            ),
                    if (widget.trailing != null) widget.trailing!,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
