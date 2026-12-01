import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

import 'package:flutter_svg/svg.dart';

enum CheckState {
  unchecked,

  indeterminate,

  checked,
}

enum CheckButtonTextPosition {
  left,

  right,
}

class HoverCheckButton extends StatefulWidget {
  final ValueChanged<CheckState>? onChanged;

  final CheckState? value;

  final CheckState initState;

  final double size;
  final double radius;
  final double borderWidth;

  final bool tristate;

  final bool enabled;

  final MouseCursor mouseCursor;

  final String? text;

  final CheckButtonTextPosition textPosition;

  final double textSpacing;

  final TextStyle? textStyle;

  final bool textClickable;

  final double uncheckedBorderWidth;
  final Color uncheckedBorderColor;
  final double uncheckedHoverBorderWidth;
  final Color uncheckedHoverBorderColor;

  final Color uncheckedBackgroundColor;
  final Color uncheckedHoverBackgroundColor;

  final double indeterminateBorderWidth;
  final Color indeterminateBorderColor;
  final double indeterminateHoverBorderWidth;
  final Color indeterminateHoverBorderColor;

  final Color indeterminateBackgroundColor;
  final Color indeterminateHoverBackgroundColor;

  final Color indeterminateInnerColor;
  final Color indeterminateHoverInnerColor;

  final double? indeterminateGap;

  final double checkedBorderWidth;
  final Color checkedBorderColor;
  final double checkedHoverBorderWidth;
  final Color checkedHoverBorderColor;

  final Color checkedBackgroundColor;
  final Color checkedHoverBackgroundColor;

  final Color? checkedInnerColor;
  final Color? checkedHoverInnerColor;

  final double? checkIconSize;
  final String checkIconPath;

  final double unableBorderWidth;
  final Color unableBorderColor;
  final double unableHoverBorderWidth;
  final Color unableHoverBorderColor;

  final Color? unableBackgroundColor;
  final Color? unableHoverBackgroundColor;

  final MouseCursor unableMouseCursor;

  final Color unableInnerColor;
  final Color unableHoverInnerColor;
  final String unableIconPath;

  const HoverCheckButton({
    super.key,
    this.onChanged,
    this.value,
    this.initState = CheckState.unchecked,
    this.size = 12,
    this.radius = 3,
    this.borderWidth = 1.0,
    this.tristate = false,
    this.enabled = true,
    this.mouseCursor = SystemMouseCursors.basic,

    this.text,
    this.textPosition = CheckButtonTextPosition.right,
    this.textSpacing = 8.0,
    this.textStyle,
    this.textClickable = true,
    this.uncheckedBorderWidth = 1.0,
    this.uncheckedBorderColor = Colors.black,
    this.uncheckedHoverBorderWidth = 1.5,
    this.uncheckedHoverBorderColor = Colors.blue,
    this.uncheckedBackgroundColor = Colors.transparent,
    this.uncheckedHoverBackgroundColor = Colors.transparent,

    this.indeterminateBorderWidth = 1.0,
    this.indeterminateBorderColor = Colors.black,
    this.indeterminateHoverBorderWidth = 1.5,
    this.indeterminateHoverBorderColor = Colors.blue,
    this.indeterminateBackgroundColor = Colors.transparent,
    this.indeterminateHoverBackgroundColor = Colors.transparent,
    this.indeterminateInnerColor = Colors.black,
    this.indeterminateHoverInnerColor = Colors.blue,
    this.indeterminateGap,

    this.checkedBorderWidth = 1.0,
    this.checkedBorderColor = Colors.black,
    this.checkedHoverBorderWidth = 1.5,
    this.checkedHoverBorderColor = Colors.blue,
    this.checkedBackgroundColor = Colors.black,
    this.checkedHoverBackgroundColor = Colors.blue,
    this.checkedInnerColor,
    this.checkedHoverInnerColor,
    this.checkIconSize,
    this.checkIconPath = "res/icons/check.svg",

    this.unableBorderWidth = 1.0,
    this.unableBorderColor = const Color(0xFFBDBDBD),
    this.unableHoverBorderWidth = 1.5,
    this.unableHoverBorderColor = const Color(0xFF9E9E9E),
    this.unableBackgroundColor,
    this.unableHoverBackgroundColor,
    this.unableInnerColor = const Color(0xFF9E9E9E),
    this.unableHoverInnerColor = const Color(0xFF757575),
    this.unableIconPath = "res/icons/minisize.svg",
    this.unableMouseCursor = SystemMouseCursors.basic,
  });

  @override
  State<HoverCheckButton> createState() => _HoverCheckButtonState();
}

class _HoverCheckButtonState extends State<HoverCheckButton> {
  bool _hovered = false;

  late CheckState _internalState;

  CheckState get _currentState => widget.value ?? _internalState;

  @override
  void initState() {
    super.initState();
    _internalState = widget.initState;
  }

  @override
  void didUpdateWidget(covariant HoverCheckButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != null && widget.value == null) {
      _internalState = oldWidget.value!;
    }
  }

  CheckState _nextState(CheckState current) {
    if (widget.tristate) {
      switch (current) {
        case CheckState.unchecked:
          return CheckState.indeterminate;
        case CheckState.indeterminate:
          return CheckState.checked;
        case CheckState.checked:
          return CheckState.unchecked;
      }
    }
    return current == CheckState.unchecked
        ? CheckState.checked
        : CheckState.unchecked;
  }

  void _handleTap() {
    if (!widget.enabled) return;

    final next = _nextState(_currentState);

    if (widget.value == null) {
      setState(() => _internalState = next);
    }

    widget.onChanged?.call(next);
  }

  ({Color border, double borderWidth, Color background, Color inner}) _styleFor(
    bool hover,
  ) {
    if (!widget.enabled) {
      return (
        border: hover
            ? widget.unableHoverBorderColor
            : widget.unableBorderColor,
        borderWidth: hover
            ? widget.unableHoverBorderWidth
            : widget.unableBorderWidth,
        background: hover
            ? widget.unableHoverBackgroundColor ??
                  ThemeService.instance.palette.value.border
            : widget.unableBackgroundColor ??
                  ThemeService.instance.palette.value.border,
        inner: hover ? widget.unableHoverInnerColor : widget.unableInnerColor,
      );
    }
    switch (_currentState) {
      case CheckState.checked:
        return (
          border: hover
              ? widget.checkedHoverBorderColor
              : widget.checkedBorderColor,
          borderWidth: hover
              ? widget.checkedHoverBorderWidth
              : widget.checkedBorderWidth,
          background: hover
              ? widget.checkedHoverBackgroundColor
              : widget.checkedBackgroundColor,
          inner: hover
              ? widget.checkedHoverInnerColor ?? Colors.white
              : widget.checkedInnerColor ?? Colors.white,
        );
      case CheckState.indeterminate:
        return (
          border: hover
              ? widget.indeterminateHoverBorderColor
              : widget.indeterminateBorderColor,
          borderWidth: hover
              ? widget.indeterminateHoverBorderWidth
              : widget.indeterminateBorderWidth,
          background: hover
              ? widget.indeterminateHoverBackgroundColor
              : widget.indeterminateBackgroundColor,
          inner: hover
              ? widget.indeterminateHoverInnerColor
              : widget.indeterminateInnerColor,
        );
      case CheckState.unchecked:
        return (
          border: hover
              ? widget.uncheckedHoverBorderColor
              : widget.uncheckedBorderColor,
          borderWidth: hover
              ? widget.uncheckedHoverBorderWidth
              : widget.uncheckedBorderWidth,
          background: hover
              ? widget.uncheckedHoverBackgroundColor
              : widget.uncheckedBackgroundColor,
          inner: widget.indeterminateInnerColor,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isEnabled = widget.enabled;
    final bool activeHover = _hovered;

    final double effectiveGap = widget.indeterminateGap ?? (widget.size / 6.0);
    final double effectiveCheckIconSize =
        widget.checkIconSize ?? (widget.size * 2.0 / 3.0);

    final ({Color border, double borderWidth, Color background, Color inner})
    base = _styleFor(false);
    final ({Color border, double borderWidth, Color background, Color inner})
    hover = _styleFor(true);

    Widget buildInner(double t) {
      final Color innerColor = Color.lerp(base.inner, hover.inner, t)!;
      if (!isEnabled) {
        if (_currentState == CheckState.unchecked) {
          return const KeyedSubtree(
            key: ValueKey<String>('empty'),
            child: SizedBox.shrink(),
          );
        }
        return KeyedSubtree(
          key: const ValueKey<String>('unable_icon'),
          child: SvgPicture.asset(
            widget.unableIconPath,
            width: effectiveCheckIconSize,
            height: effectiveCheckIconSize,
            colorFilter: ColorFilter.mode(innerColor, BlendMode.srcIn),
          ),
        );
      }
      if (_currentState == CheckState.checked) {
        return KeyedSubtree(
          key: const ValueKey<String>('checked_icon'),
          child: SvgPicture.asset(
            widget.checkIconPath,
            width: effectiveCheckIconSize,
            height: effectiveCheckIconSize,
            colorFilter: ColorFilter.mode(innerColor, BlendMode.srcIn),
          ),
        );
      }
      if (_currentState == CheckState.indeterminate) {
        final double innerSize = widget.size - (effectiveGap * 2);
        final double innerRadius = widget.radius * 2 / 3;
        return KeyedSubtree(
          key: const ValueKey<String>('indeterminate_box'),
          child: Container(
            width: innerSize > 0 ? innerSize : 0,
            height: innerSize > 0 ? innerSize : 0,
            decoration: BoxDecoration(
              color: innerColor,
              borderRadius: BorderRadius.circular(innerRadius),
            ),
          ),
        );
      }
      return const KeyedSubtree(
        key: ValueKey<String>('empty'),
        child: SizedBox.shrink(),
      );
    }

    final double t = activeHover ? 1 : 0;
    final double borderWidth =
        base.borderWidth + (hover.borderWidth - base.borderWidth) * t;
    final Widget pureCheckBox = Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(base.background, hover.background, t),
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: Color.lerp(base.border, hover.border, t)!,
          width: borderWidth,
        ),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (Widget child, Animation<double> animation) {
          return ScaleTransition(
            scale: animation,
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: buildInner(t),
      ),
    );

    Widget interactiveCheckBox = MouseRegion(
      cursor: isEnabled ? widget.mouseCursor : widget.unableMouseCursor,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: pureCheckBox,
      ),
    );

    bool hasText = widget.text != null && widget.text!.isNotEmpty;

    if (!hasText) {
      return interactiveCheckBox;
    }

    TextStyle? effectiveTextStyle = widget.textStyle;
    if (!isEnabled && effectiveTextStyle == null) {
      effectiveTextStyle = const TextStyle(color: Colors.grey);
    }

    Widget pureText = Flexible(
      child: Text(
        widget.text!,
        style: effectiveTextStyle,
        overflow: TextOverflow.ellipsis,
      ),
    );

    if (widget.textClickable) {
      Widget rowWithPureBox = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.textPosition == CheckButtonTextPosition.left) ...[
            pureText,
            SizedBox(width: widget.textSpacing),
            pureCheckBox,
          ] else ...[
            pureCheckBox,
            SizedBox(width: widget.textSpacing),
            pureText,
          ],
        ],
      );

      return MouseRegion(
        cursor: isEnabled ? widget.mouseCursor : widget.unableMouseCursor,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: rowWithPureBox,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.textPosition == CheckButtonTextPosition.left) ...[
          pureText,
          SizedBox(width: widget.textSpacing),
          interactiveCheckBox,
        ] else ...[
          interactiveCheckBox,
          SizedBox(width: widget.textSpacing),
          pureText,
        ],
      ],
    );
  }
}
