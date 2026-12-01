import 'package:flutter/material.dart';

enum RadioButtonTextPosition {
  left,

  right,
}

class HoverRadioButton extends StatefulWidget {
  final ValueChanged<bool>? onChanged;

  final bool? value;

  final double size;

  final bool initSelected;

  final MouseCursor mouseCursor;

  final bool allowUnselect;

  final bool unable;

  final String? text;

  final RadioButtonTextPosition textPosition;

  final double textSpacing;

  final TextStyle? textStyle;

  final bool textClickable;

  final double borderWidth;
  final Color borderColor;
  final Color pointColor;

  final double borderHoverWidth;
  final Color borderHoverColor;

  final Color enableBorderColor;
  final double enableBorderWidth;

  final Color enableBorderHoverColor;
  final double enableBorderHoverWidth;

  final Color enablePointHoverColor;

  final MouseCursor unableMouseCursor;

  final Color? unableBorderColor;

  final double? unableBorderWidth;

  final Color? unablePointColor;

  final TextStyle? unableTextStyle;

  final double unableOpacity;

  const HoverRadioButton({
    super.key,
    this.onChanged,
    this.value,
    this.size = 12,
    this.initSelected = false,
    this.mouseCursor = SystemMouseCursors.basic,
    this.allowUnselect = false,
    this.unable = false,
    this.text,
    this.textPosition = RadioButtonTextPosition.right,
    this.textSpacing = 8.0,
    this.textStyle,
    this.textClickable = true,
    this.borderWidth = 1.0,
    this.borderColor = Colors.black,
    this.pointColor = Colors.black,
    this.borderHoverWidth = 2.0,
    this.borderHoverColor = Colors.blue,
    this.enableBorderColor = Colors.black,
    this.enableBorderWidth = 1.0,
    this.enableBorderHoverColor = Colors.black,
    this.enableBorderHoverWidth = 1.0,
    this.enablePointHoverColor = Colors.black,

    this.unableMouseCursor = SystemMouseCursors.basic,
    this.unableBorderColor,
    this.unableBorderWidth,
    this.unablePointColor,
    this.unableTextStyle,
    this.unableOpacity = 0.5,
  });

  @override
  State<HoverRadioButton> createState() => _HoverRadioButtonState();
}

class _HoverRadioButtonState extends State<HoverRadioButton> {
  bool _hovered = false;

  late bool _internalSelected;

  bool get _selected => widget.value ?? _internalSelected;

  @override
  void initState() {
    super.initState();
    _internalSelected = widget.initSelected;
  }

  @override
  void didUpdateWidget(covariant HoverRadioButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != null && widget.value == null) {
      _internalSelected = oldWidget.value!;
    }
    if (widget.unable && _hovered) {
      _hovered = false;
    }
  }

  void _handleTap() {
    if (widget.unable) return;

    final current = _selected;

    if (current && !widget.allowUnselect) {
      return;
    }

    final next = !current;

    if (widget.value == null) {
      setState(() => _internalSelected = next);
    }

    widget.onChanged?.call(next);
  }

  Widget _wrapUnable(Widget child) {
    if (!widget.unable) return child;
    return Opacity(opacity: widget.unableOpacity, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;

    Color currentBorderColor;
    double currentBorderWidth;
    Color currentPointColor;

    if (widget.unable) {
      currentBorderColor = widget.unableBorderColor ?? widget.borderColor;
      currentBorderWidth = widget.unableBorderWidth ?? widget.borderWidth;
      currentPointColor = widget.unablePointColor ?? widget.pointColor;
    } else if (selected) {
      currentBorderColor = _hovered
          ? widget.enableBorderHoverColor
          : widget.enableBorderColor;
      currentBorderWidth = _hovered
          ? widget.enableBorderHoverWidth
          : widget.enableBorderWidth;
      currentPointColor = _hovered
          ? widget.enablePointHoverColor
          : widget.pointColor;
    } else {
      currentBorderColor = _hovered
          ? widget.borderHoverColor
          : widget.borderColor;
      currentBorderWidth = _hovered
          ? widget.borderHoverWidth
          : widget.borderWidth;
      currentPointColor = widget.pointColor;
    }

    final effectiveTextStyle =
        (widget.unable ? widget.unableTextStyle : null) ?? widget.textStyle;

    final effectiveCursor = widget.unable
        ? widget.unableMouseCursor
        : widget.mouseCursor;

    Widget pureCircle = Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: currentBorderColor,
          width: currentBorderWidth,
        ),
      ),
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        child: Container(
          width: widget.size - 5,
          height: widget.size - 5,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: currentPointColor,
              width: widget.size / 6,
            ),
          ),
        ),
      ),
    );

    Widget interactiveCircle = MouseRegion(
      cursor: effectiveCursor,
      onEnter: widget.unable ? null : (_) => setState(() => _hovered = true),
      onExit: widget.unable ? null : (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: pureCircle,
      ),
    );

    bool hasText = widget.text != null && widget.text!.isNotEmpty;

    if (!hasText) {
      return _wrapUnable(interactiveCircle);
    }

    Widget pureText = Flexible(
      child: Text(
        widget.text!,
        style: effectiveTextStyle,
        overflow: TextOverflow.ellipsis,
      ),
    );

    Widget textRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.textPosition == RadioButtonTextPosition.left) ...[
          pureText,
          SizedBox(width: widget.textSpacing),
          pureCircle,
        ] else ...[
          pureCircle,
          SizedBox(width: widget.textSpacing),
          pureText,
        ],
      ],
    );

    if (widget.textClickable) {
      return _wrapUnable(
        MouseRegion(
          cursor: effectiveCursor,
          onEnter: widget.unable
              ? null
              : (_) => setState(() => _hovered = true),
          onExit: widget.unable
              ? null
              : (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _handleTap,
            child: textRow,
          ),
        ),
      );
    }

    return _wrapUnable(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.textPosition == RadioButtonTextPosition.left) ...[
            pureText,
            SizedBox(width: widget.textSpacing),
            interactiveCircle,
          ] else ...[
            interactiveCircle,
            SizedBox(width: widget.textSpacing),
            pureText,
          ],
        ],
      ),
    );
  }
}
