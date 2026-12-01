import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

class DivLine extends StatelessWidget {
  final Color? color;
  final double height;
  final double? width;
  final double horizontalMargin;

  const DivLine({
    super.key,
    this.color,
    this.height = 1,
    this.width,
    this.horizontalMargin = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      margin: EdgeInsets.symmetric(horizontal: horizontalMargin),
      color: color ?? ThemeService.instance.palette.value.border,
    );
  }
}
