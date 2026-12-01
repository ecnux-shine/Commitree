import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/HoverButton.dart';
import '../core/ThemeService.dart';

class CheckButtonGroup extends StatefulWidget {
  final List<String> textList;
  final List<String>? shortcutList;
  final List<String>? hintList;
  final List<bool>? boolList;
  final List<int>? selected;
  final void Function(int index, List<bool> newList)? onPress;
  final double? height;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color hoverFontColor;
  final double fontSize;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final String? fontFamily;
  final TextStyle? textStyle;
  final Color? checkColor;
  final Color? hoverCheckColor;
  final Color hintColor;
  final Color hoverHintColor;
  final double hintFontSize;
  final FontStyle? hintFontStyle;
  final FontWeight? hintFontWeight;
  final double iconSize;
  final MouseCursor cursor;
  final double radius;
  final double spacing;

  const CheckButtonGroup({
    super.key,
    required this.textList,
    this.shortcutList,
    this.hintList,
    this.boolList,
    this.selected,
    this.onPress,
    this.height = 32,
    this.background = Colors.transparent,
    this.hoverBackground = const Color(0xFFEAEAEA),
    this.fontColor = Colors.black,
    this.hoverFontColor = Colors.black,
    this.fontSize = 13,
    this.fontWeight,
    this.fontStyle,
    this.fontFamily,
    this.textStyle,
    this.checkColor,
    this.hoverCheckColor,
    this.hintColor = Colors.grey,
    this.hoverHintColor = Colors.grey,
    this.hintFontSize = 11,
    this.hintFontStyle,
    this.hintFontWeight,
    this.iconSize = 15,
    this.cursor = SystemMouseCursors.basic,
    this.radius = 6,
    this.spacing = 5,
  }) : assert(
         boolList == null || boolList.length >= textList.length,
         'boolList 的长度不能小于 textList',
       );

  @override
  State<CheckButtonGroup> createState() => _CheckButtonGroupState();
}

class _CheckButtonGroupState extends State<CheckButtonGroup> {
  late List<bool> _internalBoolList;

  @override
  void initState() {
    super.initState();
    _internalBoolList = _getInitialBoolList();
  }

  @override
  void didUpdateWidget(covariant CheckButtonGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.boolList != oldWidget.boolList ||
        !listEquals(widget.selected, oldWidget.selected)) {
      _internalBoolList = _getInitialBoolList();
    }
  }

  List<bool> _getInitialBoolList() {
    if (widget.boolList != null) {
      return List<bool>.from(widget.boolList!);
    }
    final list = List<bool>.filled(widget.textList.length, false);
    if (widget.selected != null) {
      for (final index in widget.selected!) {
        if (index >= 0 && index < list.length) {
          list[index] = true;
        }
      }
    }
    return list;
  }

  void _handleTap(int index) {
    final newList = List<bool>.from(_internalBoolList);
    newList[index] = !newList[index];
    setState(() {
      _internalBoolList = newList;
    });
    widget.onPress?.call(index, newList);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < widget.textList.length; i++) ...[
          if (i > 0 && widget.spacing > 0) SizedBox(height: widget.spacing),
          _CheckGroupItem(
            text: widget.textList[i],
            shortcut:
                (widget.shortcutList != null && i < widget.shortcutList!.length)
                ? widget.shortcutList![i]
                : null,
            hint: (widget.hintList != null && i < widget.hintList!.length)
                ? widget.hintList![i]
                : null,
            isSelected: i < _internalBoolList.length && _internalBoolList[i],
            onPress: () => _handleTap(i),
            height: widget.height,
            background: widget.background,
            hoverBackground: widget.hoverBackground,
            fontColor: widget.fontColor,
            hoverFontColor: widget.hoverFontColor,
            fontSize: widget.fontSize,
            fontWeight: widget.fontWeight,
            fontStyle: widget.fontStyle,
            fontFamily: widget.fontFamily,
            textStyle: widget.textStyle,
            iconColor: widget.checkColor,
            hoverIconColor: widget.hoverCheckColor,
            hintColor: widget.hintColor,
            hoverHintColor: widget.hoverHintColor,
            hintFontSize: widget.hintFontSize,
            hintFontStyle: widget.hintFontStyle,
            hintFontWeight: widget.hintFontWeight,
            iconSize: widget.iconSize,
            cursor: widget.cursor,
            radius: widget.radius,
          ),
        ],
      ],
    );
  }
}

class _CheckGroupItem extends StatefulWidget {
  final String text;
  final String? shortcut;
  final String? hint;
  final bool isSelected;
  final VoidCallback onPress;
  final double? height;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color hoverFontColor;
  final double fontSize;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final String? fontFamily;
  final TextStyle? textStyle;
  final Color? iconColor;
  final Color? hoverIconColor;
  final Color hintColor;
  final Color hoverHintColor;
  final double hintFontSize;
  final FontStyle? hintFontStyle;
  final FontWeight? hintFontWeight;
  final double iconSize;
  final MouseCursor cursor;
  final double radius;
  const _CheckGroupItem({
    required this.text,
    this.shortcut,
    this.hint,
    required this.isSelected,
    required this.onPress,
    this.height = 32,
    required this.background,
    required this.hoverBackground,
    required this.fontColor,
    required this.hoverFontColor,
    required this.fontSize,
    this.fontWeight,
    this.fontStyle,
    this.fontFamily,
    this.textStyle,
    this.iconColor,
    this.hoverIconColor,
    required this.hintColor,
    required this.hoverHintColor,
    required this.hintFontSize,
    this.hintFontStyle,
    this.hintFontWeight,
    required this.iconSize,
    required this.cursor,
    required this.radius,
  });

  @override
  State<_CheckGroupItem> createState() => _CheckGroupItemState();
}

class _CheckGroupItemState extends State<_CheckGroupItem> {
  AppPalette get _palette => ThemeService.instance.palette.value;

  Color get _font =>
      widget.fontColor == Colors.black ? _palette.text : widget.fontColor;

  Color get _hoverFont => widget.hoverFontColor == Colors.black
      ? _palette.text
      : widget.hoverFontColor;
  bool _isHovered = false;

  TextStyle _getEffectiveTextStyle(Color color) {
    final baseStyle = widget.textStyle ?? const TextStyle();
    return baseStyle.copyWith(
      fontSize: baseStyle.fontSize ?? widget.fontSize,
      fontWeight: baseStyle.fontWeight ?? widget.fontWeight,
      fontStyle: baseStyle.fontStyle ?? widget.fontStyle,
      fontFamily: baseStyle.fontFamily ?? widget.fontFamily,
      color: color,
    );
  }

  @override
  Widget build(BuildContext context) {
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
        onTap: widget.onPress,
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
            final Color hintColor = hoverLerp(
              widget.hintColor,
              widget.hoverHintColor,
              t,
            );
            return Row(
              children: [
                Opacity(
                  opacity: widget.isSelected ? 1.0 : 0.0,
                  child: SvgPicture.asset(
                    "res/icons/check.svg",
                    width: widget.iconSize,
                    height: widget.iconSize,
                    colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.text,
                    style: _getEffectiveTextStyle(textColor),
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
