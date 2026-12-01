import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';

enum InputBorderStyle { outline, underline, none }

class InputBox extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final TextStyle? hintStyle;
  final String? labelText;
  final TextStyle? labelStyle;
  final FloatingLabelBehavior? floatingLabelBehavior;
  final String? errorText;
  final TextStyle? errorStyle;
  final dynamic prefix;
  final BoxConstraints? prefixConstraints;
  final dynamic suffix;
  final BoxConstraints? suffixConstraints;
  final bool readOnly;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int? maxLines;
  final int? minLines;
  final bool expands;
  final int? maxLength;
  final bool hideCounter;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool isPassword;
  final bool showPasswordToggle;
  final String obscuringCharacter;
  final dynamic passwordVisibleIcon;
  final dynamic passwordHiddenIcon;
  final Color passwordIconColor;
  final double passwordIconSize;
  final double? width;
  final double? height;
  final InputBorderStyle borderStyle;
  final TextStyle? textStyle;
  final EdgeInsetsGeometry contentPadding;
  final MouseCursor mouseCursor;
  final Color cursorColor;
  final double cursorWidth;
  final double? cursorHeight;
  final Radius? cursorRadius;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final Color? fillColor;
  final Color? enabledFillColor;
  final Color? hoverFillColor;
  final Color? focusFillColor;
  final Color? errorFillColor;
  final Color? errorHoverFillColor;
  final Color? focusedErrorFillColor;
  final Color? disabledFillColor;
  final Color? enabledBorderColor;
  final double borderWidth;
  final double borderRadius;
  final Color? hoverBorderColor;
  final double? hoverBorderWidth;
  final double? hoverBorderRadius;
  final Color focusColor;
  final double? focusedBorderWidth;
  final double? focusedBorderRadius;
  final Color errorColor;
  final double? errorBorderWidth;
  final double? errorBorderRadius;
  final Color? errorHoverBorderColor;
  final double? errorHoverBorderWidth;
  final double? errorHoverBorderRadius;
  final Color? focusedErrorColor;
  final double? focusedErrorBorderWidth;
  final double? focusedErrorBorderRadius;
  final Color? disabledBorderColor;
  final double? disabledBorderWidth;
  final double? disabledBorderRadius;
  final double? underlineWidth;
  final double? hoverUnderlineWidth;
  final double? focusedUnderlineWidth;
  final double? errorUnderlineWidth;
  final double? errorHoverUnderlineWidth;
  final double? focusedErrorUnderlineWidth;

  const InputBox({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.hintStyle,
    this.labelText,
    this.labelStyle,
    this.floatingLabelBehavior,
    this.errorText,
    this.errorStyle,
    this.prefix,
    this.prefixConstraints = const BoxConstraints(maxHeight: 48, minWidth: 40),
    this.suffix,
    this.suffixConstraints = const BoxConstraints(maxHeight: 48, minWidth: 40),
    this.readOnly = false,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.maxLines = 1,
    this.minLines,
    this.expands = false,
    this.maxLength,
    this.hideCounter = true,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.isPassword = false,
    this.showPasswordToggle = true,
    this.obscuringCharacter = '•',
    this.passwordVisibleIcon,
    this.passwordHiddenIcon,
    this.passwordIconColor = Colors.grey,
    this.passwordIconSize = 20.0,
    this.width,
    this.height,
    this.borderStyle = InputBorderStyle.outline,
    this.textStyle,
    this.contentPadding = const EdgeInsets.all(0),
    this.mouseCursor = SystemMouseCursors.text,
    this.cursorColor = const Color.fromARGB(255, 0, 110, 255),
    this.cursorWidth = 2.0,
    this.cursorHeight,
    this.cursorRadius,
    this.textAlign = TextAlign.start,
    this.textAlignVertical = TextAlignVertical.center,
    this.fillColor,
    this.enabledFillColor,
    this.hoverFillColor,
    this.focusFillColor,
    this.errorFillColor,
    this.errorHoverFillColor,
    this.focusedErrorFillColor,
    this.disabledFillColor,
    this.enabledBorderColor,
    this.borderWidth = 1.0,
    this.borderRadius = 8.0,
    this.hoverBorderColor,
    this.hoverBorderWidth,
    this.hoverBorderRadius,
    this.focusColor = const Color.fromARGB(255, 0, 110, 255),
    this.focusedBorderWidth,
    this.focusedBorderRadius,
    this.errorColor = const Color.fromARGB(255, 255, 0, 0),
    this.errorBorderWidth,
    this.errorBorderRadius,
    this.errorHoverBorderColor,
    this.errorHoverBorderWidth,
    this.errorHoverBorderRadius,
    this.focusedErrorColor,
    this.focusedErrorBorderWidth,
    this.focusedErrorBorderRadius,
    this.disabledBorderColor,
    this.disabledBorderWidth,
    this.disabledBorderRadius,
    this.underlineWidth,
    this.hoverUnderlineWidth,
    this.focusedUnderlineWidth,
    this.errorUnderlineWidth,
    this.errorHoverUnderlineWidth,
    this.focusedErrorUnderlineWidth,
  });

  @override
  State<InputBox> createState() => _InputBoxState();
}

class _InputBoxState extends State<InputBox> {
  bool _obscureText = false;
  bool _isHovered = false;

  final FocusNode _internalFocusNode = FocusNode();
  FocusNode get _currentFocusNode => widget.focusNode ?? _internalFocusNode;

  @override
  void initState() {
    super.initState();
    _obscureText = widget.isPassword;
    _currentFocusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant InputBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPassword != oldWidget.isPassword) {
      _obscureText = widget.isPassword;
    }
    if (widget.focusNode != oldWidget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode).removeListener(
        _onFocusChange,
      );
      _currentFocusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    _currentFocusNode.removeListener(_onFocusChange);
    _internalFocusNode.dispose();
    super.dispose();
  }

  Widget? _buildIcon(dynamic icon, BoxConstraints? constraints) {
    if (icon == null) return null;

    Widget child;
    if (icon is String) {
      child = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SvgPicture.asset(icon, fit: BoxFit.contain),
      );
    } else if (icon is Widget) {
      child = icon;
    } else {
      return null;
    }

    return ConstrainedBox(
      constraints: constraints ?? const BoxConstraints(),
      child: child,
    );
  }

  Widget _buildPasswordToggle() {
    final dynamic customIcon = _obscureText
        ? widget.passwordHiddenIcon
        : widget.passwordVisibleIcon;

    Widget iconWidget;
    if (customIcon is String) {
      iconWidget = SvgPicture.asset(
        customIcon,
        width: widget.passwordIconSize,
        height: widget.passwordIconSize,
        colorFilter: ColorFilter.mode(
          widget.passwordIconColor,
          BlendMode.srcIn,
        ),
      );
    } else if (customIcon is Widget) {
      iconWidget = customIcon;
    } else {
      iconWidget = Icon(
        _obscureText ? Icons.visibility_off : Icons.visibility,
        color: widget.passwordIconColor,
        size: widget.passwordIconSize,
      );
    }

    return IconButton(
      icon: iconWidget,
      onPressed: () => setState(() => _obscureText = !_obscureText),
    );
  }

  InputBorder _getBorder({
    required Color color,
    required double width,
    required BorderRadius borderRadius,
  }) {
    if (widget.borderStyle == InputBorderStyle.none) {
      return InputBorder.none;
    }
    if (widget.borderStyle == InputBorderStyle.underline) {
      return UnderlineInputBorder(
        borderRadius: borderRadius,
        borderSide: BorderSide(color: color, width: width),
      );
    }
    return OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: color, width: width),
    );
  }

  double _resolveWidth({
    required double baseWidth,
    double? customOutlineWidth,
    double? customUnderlineWidth,
    double fallbackAdd = 0,
  }) {
    final isUnderline = widget.borderStyle == InputBorderStyle.underline;
    if (isUnderline) {
      return customUnderlineWidth ??
          customOutlineWidth ??
          (baseWidth + fallbackAdd);
    } else {
      return customOutlineWidth ?? (baseWidth + fallbackAdd);
    }
  }

  Color? _resolveFillColor(bool isError, bool isFocused) {
    final Color fallback =
        widget.fillColor ?? ThemeService.instance.palette.value.surfaceAlt;
    if (!widget.enabled) return widget.disabledFillColor ?? fallback;

    if (isError) {
      if (isFocused)
        return widget.focusedErrorFillColor ??
            widget.errorFillColor ??
            fallback;
      if (_isHovered)
        return widget.errorHoverFillColor ?? widget.errorFillColor ?? fallback;
      return widget.errorFillColor ?? fallback;
    }

    if (isFocused) return widget.focusFillColor ?? fallback;
    if (_isHovered) return widget.hoverFillColor ?? fallback;

    return widget.enabledFillColor ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    Widget? finalSuffix = _buildIcon(widget.suffix, widget.suffixConstraints);
    if (widget.isPassword && finalSuffix == null && widget.showPasswordToggle) {
      finalSuffix = _buildPasswordToggle();
    }

    final bool isError =
        widget.errorText != null && widget.errorText!.isNotEmpty;
    final bool isFocused = _currentFocusNode.hasFocus;

    final bool rawHover = _isHovered && widget.enabled && !isFocused;
    final bool isErrorHovered = rawHover && isError;
    final bool isNormalHovered = rawHover && !isError;

    final currentFillColor = _resolveFillColor(isError, isFocused);
    final hasFill = currentFillColor != null && currentFillColor.alpha > 0;

    final normalRadius = BorderRadius.circular(widget.borderRadius);
    final hoverRadius = BorderRadius.circular(
      widget.hoverBorderRadius ?? widget.borderRadius,
    );
    final focusRadius = BorderRadius.circular(
      widget.focusedBorderRadius ?? widget.borderRadius,
    );
    final errorRadius = BorderRadius.circular(
      widget.errorBorderRadius ?? widget.borderRadius,
    );
    final errorHoverRadius = BorderRadius.circular(
      widget.errorHoverBorderRadius ??
          widget.errorBorderRadius ??
          widget.borderRadius,
    );
    final focusedErrorRadius = BorderRadius.circular(
      widget.focusedErrorBorderRadius ??
          widget.focusedBorderRadius ??
          widget.borderRadius,
    );
    final disabledRadius = BorderRadius.circular(
      widget.disabledBorderRadius ?? widget.borderRadius,
    );

    final normalWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customUnderlineWidth: widget.underlineWidth,
    );
    final hoverWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth: widget.hoverBorderWidth,
      customUnderlineWidth: widget.hoverUnderlineWidth,
      fallbackAdd: 0,
    );
    final focusWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth: widget.focusedBorderWidth,
      customUnderlineWidth: widget.focusedUnderlineWidth,
      fallbackAdd: 1,
    );
    final errorWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth: widget.errorBorderWidth,
      customUnderlineWidth: widget.errorUnderlineWidth,
      fallbackAdd: 0,
    );
    final errorHoverWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth:
          widget.errorHoverBorderWidth ?? widget.errorBorderWidth,
      customUnderlineWidth:
          widget.errorHoverUnderlineWidth ?? widget.errorUnderlineWidth,
      fallbackAdd: 0,
    );
    final focusedErrorWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth: widget.focusedErrorBorderWidth,
      customUnderlineWidth: widget.focusedErrorUnderlineWidth,
      fallbackAdd: 1,
    );
    final disabledWidth = _resolveWidth(
      baseWidth: widget.borderWidth,
      customOutlineWidth: widget.disabledBorderWidth,
    );

    final effectiveNormalBorderColor = isNormalHovered
        ? (widget.hoverBorderColor ?? widget.focusColor)
        : widget.enabledBorderColor ??
              ThemeService.instance.palette.value.border;
    final effectiveNormalWidth = isNormalHovered ? hoverWidth : normalWidth;
    final effectiveNormalRadius = isNormalHovered ? hoverRadius : normalRadius;

    final effectiveErrorBorderColor = isErrorHovered
        ? (widget.errorHoverBorderColor ?? widget.errorColor)
        : widget.errorColor;
    final effectiveErrorWidth = isErrorHovered ? errorHoverWidth : errorWidth;
    final effectiveErrorRadius = isErrorHovered
        ? errorHoverRadius
        : errorRadius;
    final TextStyle baseTextStyle = DefaultTextStyle.of(context).style;

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: MouseRegion(
        cursor: widget.mouseCursor,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: TextField(
          controller: widget.controller,
          focusNode: _currentFocusNode,
          obscureText: _obscureText,
          obscuringCharacter: widget.obscuringCharacter,
          readOnly: widget.readOnly,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          maxLines: widget.maxLines,
          minLines: widget.minLines,
          expands: widget.expands,
          maxLength: widget.maxLength,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onTap: widget.onTap,
          style: baseTextStyle.merge(
            widget.textStyle ?? const TextStyle(fontSize: 14),
          ),
          cursorColor: widget.cursorColor,
          cursorWidth: widget.cursorWidth,
          cursorHeight: widget.cursorHeight,
          cursorRadius: widget.cursorRadius,
          textAlign: widget.textAlign,
          textAlignVertical: widget.textAlignVertical,

          decoration: InputDecoration(
            contentPadding: widget.contentPadding,

            filled: hasFill,
            fillColor: currentFillColor,

            hintText: widget.hintText,
            hintStyle: baseTextStyle.merge(
              widget.hintStyle ??
                  const TextStyle(color: Colors.grey, fontSize: 14),
            ),
            labelText: widget.labelText,
            labelStyle: baseTextStyle.merge(
              widget.labelStyle ??
                  const TextStyle(color: Colors.grey, fontSize: 14),
            ),
            floatingLabelBehavior: widget.floatingLabelBehavior,
            errorText: widget.errorText,
            errorStyle: baseTextStyle.merge(
              widget.errorStyle ??
                  TextStyle(color: widget.errorColor, fontSize: 12),
            ),

            prefixIcon: _buildIcon(widget.prefix, widget.prefixConstraints),
            prefixIconConstraints: widget.prefix == null
                ? null
                : const BoxConstraints(),
            suffixIcon: finalSuffix,
            suffixIconConstraints: (finalSuffix == null)
                ? null
                : const BoxConstraints(),
            counterText: widget.hideCounter ? "" : null,

            enabledBorder: _getBorder(
              color: effectiveNormalBorderColor,
              width: effectiveNormalWidth,
              borderRadius: effectiveNormalRadius,
            ),

            focusedBorder: _getBorder(
              color: widget.focusColor,
              width: focusWidth,
              borderRadius: focusRadius,
            ),

            errorBorder: _getBorder(
              color: effectiveErrorBorderColor,
              width: effectiveErrorWidth,
              borderRadius: effectiveErrorRadius,
            ),

            focusedErrorBorder: _getBorder(
              color: widget.focusedErrorColor ?? widget.errorColor,
              width: focusedErrorWidth,
              borderRadius: focusedErrorRadius,
            ),

            disabledBorder: _getBorder(
              color:
                  widget.disabledBorderColor ??
                  ThemeService.instance.palette.value.border,
              width: disabledWidth,
              borderRadius: disabledRadius,
            ),
          ),
        ),
      ),
    );
  }
}
