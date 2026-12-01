import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/ThemeService.dart';

enum HoverButtonAlignment { left, center, right }

extension HoverButtonAlignmentExt on HoverButtonAlignment {
  Alignment get value {
    switch (this) {
      case HoverButtonAlignment.left:
        return Alignment.centerLeft;
      case HoverButtonAlignment.center:
        return Alignment.center;
      case HoverButtonAlignment.right:
        return Alignment.centerRight;
    }
  }
}

Color hoverLerp(Color base, Color hover, double t) =>
    Color.lerp(base, hover, t)!;

class HoverSurface extends StatelessWidget {
  final bool hovered;
  final Color background;
  final Color hoverBackground;
  final Widget Function(BuildContext context, double t) builder;
  final Duration duration;
  final Curve curve;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry? alignment;
  final BorderRadius? borderRadius;
  final Border? border;
  final List<BoxShadow>? shadow;

  const HoverSurface({
    super.key,
    required this.hovered,
    required this.background,
    required this.hoverBackground,
    required this.builder,
    this.duration = const Duration(milliseconds: 100),
    this.curve = Curves.easeInOut,
    this.width,
    this.height,
    this.padding,
    this.alignment,
    this.borderRadius,
    this.border,
    this.shadow,
  });

  @override
  Widget build(BuildContext context) {
    final double t = hovered ? 1 : 0;
    return Container(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      decoration: BoxDecoration(
        color: Color.lerp(background, hoverBackground, t),
        borderRadius: borderRadius,
        border: border,
        boxShadow: shadow,
      ),
      child: builder(context, t),
    );
  }
}

class HoverColorTween extends StatelessWidget {
  final bool hovered;
  final Color color;
  final Color hoverColor;
  final Duration duration;
  final Curve curve;
  final Widget Function(Color color) builder;

  const HoverColorTween({
    super.key,
    required this.hovered,
    required this.color,
    required this.hoverColor,
    required this.builder,
    this.duration = const Duration(milliseconds: 100),
    this.curve = Curves.easeInOut,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: hovered ? 1 : 0),
      duration: duration,
      curve: curve,
      builder: (BuildContext context, double t, Widget? child) {
        return builder(hoverLerp(color, hoverColor, t));
      },
    );
  }
}

class HoverIconButton extends StatefulWidget {
  final VoidCallback onPress;
  final double? height;
  final double? width;
  final Color background;
  final Color hoverBackground;
  final String svgPath;
  final double? svgHeight;
  final double? svgWidth;
  final Color svgColor;
  final Color hoverSvgColor;
  final double radius;
  final Border? border;
  final MouseCursor cursor;
  final List<BoxShadow>? shadow;
  final HoverButtonAlignment alignment;
  final EdgeInsetsGeometry? padding;

  const HoverIconButton({
    super.key,
    required this.onPress,
    this.height,
    this.width,
    this.background = Colors.transparent,
    this.hoverBackground = Colors.transparent,
    required this.svgPath,
    this.svgHeight,
    this.svgWidth,
    this.svgColor = Colors.black,
    this.hoverSvgColor = Colors.black,
    this.radius = 0,
    this.border,
    this.cursor = SystemMouseCursors.basic,
    this.shadow,
    this.alignment = HoverButtonAlignment.center,
    this.padding,
  });

  @override
  State<HoverIconButton> createState() => _HoverIconButtonState();
}

class _HoverIconButtonState extends State<HoverIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final Color iconColor = widget.svgColor == Colors.black
        ? palette.text
        : widget.svgColor;
    final Color hoverIconColor = widget.hoverSvgColor == Colors.black
        ? palette.text
        : widget.hoverSvgColor;
    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      cursor: widget.cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPress,
        child: HoverSurface(
          hovered: _isHovered,
          background: widget.background,
          hoverBackground: widget.hoverBackground,
          width: widget.width,
          height: widget.height,
          padding: widget.padding,
          alignment: widget.alignment.value,
          borderRadius: BorderRadius.circular(widget.radius),
          border: widget.border,
          shadow: widget.shadow,
          builder: (BuildContext context, double t) => SvgPicture.asset(
            widget.svgPath,
            colorFilter: ColorFilter.mode(
              hoverLerp(iconColor, hoverIconColor, t),
              BlendMode.srcIn,
            ),
            height: widget.svgHeight,
            width: widget.svgWidth,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

class HoverTextButton extends StatefulWidget {
  final VoidCallback onPress;
  final double? height;
  final double? width;
  final Color background;
  final Color hoverBackground;
  final String str;
  final Color? hoverFontColor;
  final Color fontColor;
  final FontWeight? fontWeight;
  final double? fontSize;
  final FontStyle? fontStyle;
  final double radius;
  final Border? border;
  final MouseCursor cursor;
  final HoverButtonAlignment alignment;
  final EdgeInsetsGeometry? padding;

  const HoverTextButton({
    super.key,
    required this.onPress,
    this.height,
    this.width,
    this.background = Colors.transparent,
    this.hoverBackground = Colors.transparent,
    required this.str,
    this.hoverFontColor,
    this.fontColor = Colors.black,
    this.fontWeight,
    this.fontSize,
    this.fontStyle,
    this.radius = 0,
    this.border,
    this.cursor = SystemMouseCursors.basic,
    this.alignment = HoverButtonAlignment.center,
    this.padding,
  });

  @override
  State<HoverTextButton> createState() => _HoverButtonTextState();
}

class _HoverButtonTextState extends State<HoverTextButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      cursor: widget.cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPress,
        child: HoverSurface(
          hovered: _isHovered,
          background: widget.background,
          hoverBackground: widget.hoverBackground,
          width: widget.width,
          height: widget.height,
          padding: widget.padding,
          alignment: widget.alignment.value,
          borderRadius: BorderRadius.circular(widget.radius),
          border: widget.border,
          builder: (BuildContext context, double t) => Text(
            widget.str,
            style: TextStyle(
              color: hoverLerp(
                widget.fontColor,
                widget.hoverFontColor ?? widget.fontColor,
                t,
              ),
              fontWeight: widget.fontWeight,
              fontSize: widget.fontSize,
              fontStyle: widget.fontStyle,
            ),
          ),
        ),
      ),
    );
  }
}

class HoverButton extends StatefulWidget {
  final VoidCallback onPress;
  final double? height;
  final double? width;
  final Color background;
  final Color hoverBackground;
  final String? svgPath;
  final String? text;
  final double spacing;
  final double? svgHeight;
  final double? svgWidth;
  final Color svgColor;
  final Color hoverSvgColor;
  final Color fontColor;
  final Color? hoverFontColor;
  final FontWeight? fontWeight;
  final double? fontSize;
  final FontStyle? fontStyle;
  final double radius;
  final Border? border;
  final List<BoxShadow>? shadow;
  final MouseCursor cursor;
  final HoverButtonAlignment alignment;
  final EdgeInsetsGeometry? padding;
  const HoverButton({
    super.key,
    required this.onPress,
    this.height,
    this.width,
    this.background = Colors.transparent,
    this.hoverBackground = Colors.transparent,
    this.svgPath,
    this.text,
    this.spacing = 8.0,
    this.svgHeight,
    this.svgWidth,
    this.svgColor = Colors.black,
    this.hoverSvgColor = Colors.black,
    this.fontColor = Colors.black,
    this.hoverFontColor,
    this.fontWeight,
    this.fontSize,
    this.fontStyle,
    this.radius = 0,
    this.border,
    this.shadow,
    this.cursor = SystemMouseCursors.basic,
    this.alignment = HoverButtonAlignment.center,
    this.padding,
  });

  @override
  State<HoverButton> createState() => _HoverButtonState();
}

class _HoverButtonState extends State<HoverButton> {
  bool _isHovered = false;

  AppPalette get _palette => ThemeService.instance.palette.value;

  Color get _svgColor =>
      widget.svgColor == Colors.black ? _palette.text : widget.svgColor;

  Color get _hoverSvgColor => widget.hoverSvgColor == Colors.black
      ? _palette.text
      : widget.hoverSvgColor;

  Color get _fontColor =>
      widget.fontColor == Colors.black ? _palette.text : widget.fontColor;

  Color get _hoverFontColor =>
      (widget.hoverFontColor ?? widget.fontColor) == Colors.black
      ? _palette.text
      : widget.hoverFontColor ?? widget.fontColor;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      cursor: widget.cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPress,
        child: HoverSurface(
          hovered: _isHovered,
          background: widget.background,
          hoverBackground: widget.hoverBackground,
          width: widget.width,
          height: widget.height,
          padding: widget.padding,
          alignment: widget.alignment.value,
          borderRadius: BorderRadius.circular(widget.radius),
          border: widget.border,
          shadow: widget.shadow,
          builder: (BuildContext context, double t) {
            final bool hasIcon = widget.svgPath != null;
            final bool hasText = widget.text != null && widget.text!.isNotEmpty;
            if (hasIcon && hasText) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _icon(t),
                  SizedBox(width: widget.spacing),
                  _text(t),
                ],
              );
            }
            if (hasIcon) return _icon(t);
            if (hasText) return _text(t);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }

  Widget _icon(double t) {
    return SvgPicture.asset(
      widget.svgPath!,
      colorFilter: ColorFilter.mode(
        hoverLerp(_svgColor, _hoverSvgColor, t),
        BlendMode.srcIn,
      ),
      height: widget.svgHeight,
      width: widget.svgWidth,
      fit: BoxFit.contain,
    );
  }

  Widget _text(double t) {
    return Text(
      widget.text!,
      style: TextStyle(
        color: hoverLerp(_fontColor, _hoverFontColor, t),
        fontWeight: widget.fontWeight,
        fontSize: widget.fontSize,
        fontStyle: widget.fontStyle,
      ),
    );
  }
}
