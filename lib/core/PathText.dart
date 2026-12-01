import 'package:flutter/material.dart';

import 'Fonts.dart';

String shortenPathToWidth(
  String text,
  double maxWidth, {
  double fontSize = 13,
  FontWeight fontWeight = FontWeight.w400,
}) {
  if (text.isEmpty || maxWidth <= 0) return text;

  final String normalized = text.replaceAll(RegExp(r'[\\/]+'), '/').trim();
  final List<String> segments = normalized
      .split('/')
      .where((String part) => part.isNotEmpty)
      .toList();
  if (segments.isEmpty) return text;

  final TextStyle style = TextStyle(
    fontFamily: kUiFontFamily,
    fontFamilyFallback: kUiFontFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
  );
  final TextPainter painter = TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: 1,
  );

  double widthOf(String value) {
    painter.text = TextSpan(text: value, style: style);
    painter.layout();
    return painter.width;
  }

  final String full = segments.join('/');
  if (widthOf(full) <= maxWidth) return full;

  for (int keep = segments.length - 1; keep >= 1; keep--) {
    final String candidate =
        '.../${segments.sublist(segments.length - keep).join('/')}';
    if (widthOf(candidate) <= maxWidth) return candidate;
  }

  return '.../${segments.last}';
}
