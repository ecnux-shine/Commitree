import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/HoverButton.dart';
import 'MenuTreeController.dart';
import '../core/ThemeService.dart';

class ToolButton extends StatefulWidget {
  final VoidCallback onPress;
  final String text;
  final String? icon;
  final String? shortcut;
  final String? hint;
  final Color hintColor;
  final Color hoverHintColor;
  final double hintFontSize;
  final FontStyle? hintFontStyle;
  final FontWeight? hintFontWeight;
  final double? height;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color hoverFontColor;
  final Color? iconColor;
  final Color? hoverIconColor;
  final double fontSize;
  final double iconSize;
  final MouseCursor cursor;
  final double radius;
  final TextAlign textAlign;

  const ToolButton({
    super.key,
    required this.onPress,
    required this.text,
    this.icon,
    this.shortcut,
    this.hint,
    this.hintColor = Colors.grey,
    this.hoverHintColor = Colors.grey,
    this.hintFontSize = 11,
    this.hintFontStyle,
    this.hintFontWeight,

    this.height = 32,
    this.background = Colors.transparent,
    this.hoverBackground = const Color(0xFFEAEAEA),
    this.fontColor = Colors.black,
    this.hoverFontColor = Colors.black,
    this.iconColor,
    this.hoverIconColor,
    this.fontSize = 13,
    this.iconSize = 15,
    this.cursor = SystemMouseCursors.basic,
    this.radius = 6,
    this.textAlign = TextAlign.start,
  });

  @override
  State<ToolButton> createState() => _ToolButtonState();
}

class _ToolButtonState extends State<ToolButton> {
  bool _isHovered = false;

  AppPalette get _palette => ThemeService.instance.palette.value;

  Color get _baseFont =>
      widget.fontColor == Colors.black ? _palette.text : widget.fontColor;

  Color get _hoverFont => widget.hoverFontColor == Colors.black
      ? _palette.text
      : widget.hoverFontColor;

  @override
  Widget build(BuildContext context) {
    final Color hoverBackground =
        widget.hoverBackground == const Color(0xFFEAEAEA)
        ? _palette.hover
        : widget.hoverBackground;
    return MouseRegion(
      cursor: widget.cursor,
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final MenuTreeController? tree = MenuTreeScope.maybeOf(context);
          widget.onPress();
          tree?.closeAll();
        },
        child: HoverSurface(
          hovered: _isHovered,
          background: widget.background,
          hoverBackground: hoverBackground,
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          borderRadius: BorderRadius.circular(widget.radius),
          builder: (BuildContext context, double t) {
            final Color iconColor = hoverLerp(
              widget.iconColor ?? _baseFont,
              widget.hoverIconColor ?? _hoverFont,
              t,
            );
            final Color textColor = hoverLerp(_baseFont, _hoverFont, t);
            final Color hintColor = hoverLerp(
              widget.hintColor,
              widget.hoverHintColor,
              t,
            );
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
                    textAlign: widget.textAlign,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      color: textColor,
                    ),
                  ),
                ),
                if (widget.shortcut != null) ...[
                  Text(
                    widget.shortcut!,
                    style: TextStyle(
                      fontSize: widget.fontSize - 1,
                      color: Colors.grey,
                    ),
                  ),
                ],
                if (widget.hint != null) ...[
                  if (widget.shortcut != null) const SizedBox(width: 10),
                  Text(
                    widget.hint!,
                    style: TextStyle(
                      fontSize: widget.hintFontSize,
                      fontStyle: widget.hintFontStyle,
                      fontWeight: widget.hintFontWeight,
                      color: hintColor,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
