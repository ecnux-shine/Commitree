import 'dart:async';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../widgets/HoverButton.dart';

class AppPopup {
  AppPopup._();

  static OverlayEntry? _infoEntry;
  static Timer? _infoTimer;

  static const Duration _infoDuration = Duration(milliseconds: 2400);
  static void info(BuildContext context, String message) {
    final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _removeInfoEntry();

    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext context) {
        return Positioned(
          top: 46,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(child: _InfoPopup(message: _translate(message))),
          ),
        );
      },
    );

    _infoEntry = entry;
    overlay.insert(entry);
    _infoTimer = Timer(_infoDuration, _removeInfoEntry);
  }

  static Future<void> error(
    BuildContext context,
    String message, {
    String? title,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return _PopupDialog(
          title: _translate(title ?? LocalizationService.instance.t('Warning')),
          message: _translate(message),
          confirmLabel: LocalizationService.instance.t('OK'),
          destructive: true,
          showCancel: false,
        );
      },
    );
  }

  static Future<void> warning(
    BuildContext context,
    String message, {
    String? title,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return _PopupDialog(
          title: _translate(title ?? LocalizationService.instance.t('Warning')),
          message: _translate(message),
          confirmLabel: LocalizationService.instance.t('OK'),
          warning: true,
          showCancel: false,
        );
      },
    );
  }

  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String? cancelLabel,
    String? confirmLabel,
    bool destructive = false,
    bool warning = false,
  }) async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return _PopupDialog(
          title: _translate(title),
          message: _translate(message),
          cancelLabel:
              _translate(cancelLabel ?? LocalizationService.instance.t('Cancel')),
          confirmLabel: _translate(
            confirmLabel ?? LocalizationService.instance.t('Confirm'),
          ),
          destructive: destructive,
          warning: warning,
          showCancel: true,
        );
      },
    );
    return result ?? false;
  }

  static Future<int?> choice(
    BuildContext context, {
    required String title,
    required String message,
    required List<String> options,
  }) {
    return showDialog<int>(
      context: context,
      builder: (BuildContext context) => _ChoiceDialog(
        title: _translate(title),
        message: _translate(message),
        options: options.map(_translate).toList(),
      ),
    );
  }

  static String _translate(String text) =>
      LocalizationService.instance.t(text.trim());

  static void _removeInfoEntry() {
    _infoTimer?.cancel();
    _infoTimer = null;
    final OverlayEntry? entry = _infoEntry;
    _infoEntry = null;
    if (entry == null) return;
    try {
      entry.remove();
      entry.dispose();
    } catch (_) {}
  }
}

class _InfoPopup extends StatelessWidget {
  const _InfoPopup({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double value, Widget? child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, -6 * (1 - value)),
            child: child,
          ),
        );
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 17,
                color: ThemeService.instance.palette.value.onTint(Color(0xFF2F855A)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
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

class _PopupDialog extends StatelessWidget {
  const _PopupDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.showCancel,
    this.cancelLabel = 'Cancel',
    this.destructive = false,
    this.warning = false,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final bool showCancel;
  final bool destructive;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return Dialog(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    destructive
                        ? Icons.warning_amber_rounded
                        : warning
                        ? Icons.warning_amber_rounded
                        : Icons.info_outline_rounded,
                    size: 20,
                    color: destructive
                        ? ThemeService.instance.palette.value.danger
                        : warning
                        ? const Color(0xFFD99A00)
                        : ThemeService.instance.palette.value.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: palette.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (showCancel) ...[
                    _DialogButton(
                      label: cancelLabel,
                      onPress: () => Navigator.of(context).pop(false),
                      background: palette.surfaceAlt,
                      hoverBackground: palette.hover,
                      fontColor: palette.text,
                      borderColor: palette.border,
                    ),
                    const SizedBox(width: 8),
                  ],
                  _DialogButton(
                    label: confirmLabel,
                    onPress: () =>
                        Navigator.of(context).pop(showCancel ? true : null),
                    background: destructive
                        ? ThemeService.instance.palette.value.danger
                        : ThemeService.instance.palette.value.accent,
                    hoverBackground: destructive
                        ? const Color(0xFFC13B3B)
                        : ThemeService.instance.palette.value.accent,
                    fontColor: Colors.white,
                    borderColor: Colors.transparent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceDialog extends StatelessWidget {
  const _ChoiceDialog({
    required this.title,
    required this.message,
    required this.options,
  });

  final String title;
  final String message;
  final List<String> options;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return Dialog(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: ThemeService.instance.palette.value.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              const SizedBox(height: 18),
              for (int i = 0; i < options.length; i++) ...<Widget>[
                _DialogButton(
                  label: options[i],
                  onPress: () => Navigator.of(context).pop(i),
                  background: ThemeService.instance.palette.value.accent,
                  hoverBackground: ThemeService.instance.palette.value.accent,
                  fontColor: Colors.white,
                  borderColor: Colors.transparent,
                ),
                if (i < options.length - 1) const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: _DialogButton(
                  label: LocalizationService.instance.t('Cancel'),
                  onPress: () => Navigator.of(context).pop(),
                  background: ThemeService.instance.palette.value.surfaceAlt,
                  hoverBackground: ThemeService.instance.palette.value.hover,
                  fontColor: ThemeService.instance.palette.value.text,
                  borderColor: ThemeService.instance.palette.value.border,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogButton extends StatelessWidget {
  const _DialogButton({
    required this.label,
    required this.onPress,
    required this.background,
    required this.hoverBackground,
    required this.fontColor,
    required this.borderColor,
  });

  final String label;
  final VoidCallback onPress;
  final Color background;
  final Color hoverBackground;
  final Color fontColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 76),
      child: HoverTextButton(
        onPress: onPress,
        str: label,
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        background: background,
        hoverBackground: hoverBackground,
        fontColor: fontColor,
        hoverFontColor: fontColor,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        radius: 6,
        border: Border.all(color: borderColor),
      ),
    );
  }
}
