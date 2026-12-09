import 'dart:io';

import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/HoverButton.dart';
import '../core/TreeIcons.dart';

Future<void> showImageViewer(
  BuildContext context, {
  required String path,
  required String name,
  Color barrierColor = const Color(0x66000000),
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Image viewer',
    barrierColor: barrierColor,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return _ImageViewerDialog(path: path, name: name);
        },
    transitionBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          final Animation<double> curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
              alignment: Alignment.center,
              child: child,
            ),
          );
        },
  );
}

class _ImageViewerDialog extends StatelessWidget {
  const _ImageViewerDialog({required this.path, required this.name});

  final String path;
  final String name;

  bool get _isSvg => name.toLowerCase().endsWith('.svg');

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 820,
        height: 560,
        decoration: BoxDecoration(
          color: ThemeService.instance.palette.value.surface,
          borderRadius: BorderRadius.circular(10),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _buildHeader(context),
            Divider(
              height: 1,
              thickness: 1,
              color: ThemeService.instance.palette.value.border,
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return SizedBox(
      height: 46,
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 8),
        child: Row(
          children: [
            TreeIcons.file(name),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
            ),
            SizedBox(width: 8),
            HoverIconButton(
              onPress: () => Navigator.of(context).pop(),
              width: 28,
              height: 28,
              svgPath: 'res/icons/close.svg',
              svgWidth: 13,
              svgHeight: 13,
              svgColor: ThemeService.instance.palette.value.muted,
              hoverSvgColor: ThemeService.instance.palette.value.text,
              hoverBackground: ThemeService.instance.palette.value.hover,
              radius: 5,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final File file = File(path);
    if (!file.existsSync()) {
      return _ImageMessage(text: LocalizationService.instance.t('File not found.'));
    }

    if (_isSvg) {
      return FutureBuilder<String>(
        future: file.readAsString(),
        builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          if (snapshot.hasError || snapshot.data == null) {
            return _ImageMessage(
              text: LocalizationService.instance.t(
                'Unable to load this image.',
              ),
            );
          }
          try {
            return _imageFrame(
              SvgPicture.string(
                snapshot.data!,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
              ),
            );
          } catch (_) {
            return _ImageMessage(
              text: LocalizationService.instance.t(
                'Unable to load this image.',
              ),
            );
          }
        },
      );
    }

    return _imageFrame(
      Image.file(
        file,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) {
          return _ImageMessage(
            text: LocalizationService.instance.t('Unable to load this image.'),
          );
        },
      ),
    );
  }

  Widget _imageFrame(Widget image) {
    return Container(
      color: ThemeService.instance.palette.value.surfaceAlt,
      padding: const EdgeInsets.all(20),
      child: Center(child: image),
    );
  }
}

class _ImageMessage extends StatelessWidget {
  const _ImageMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: ThemeService.instance.palette.value.muted,
        ),
      ),
    );
  }
}
