import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'AppPaths.dart';
import 'Fonts.dart';

class AppPalette {
  const AppPalette({
    required this.name,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.hover,
    required this.selection,
    required this.danger,
    required this.isDark,
  });

  final String name;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color text;
  final Color muted;
  final Color accent;
  final Color hover;
  final Color selection;
  final Color danger;
  final bool isDark;

  Color tint(Color light, {double alpha = 0.16}) {
    if (!isDark) return light;
    return Color.alphaBlend(light.withValues(alpha: alpha), surface);
  }

  Color onTint(Color light, {double whiten = 0.35}) {
    if (!isDark) return light;
    return Color.lerp(light, Colors.white, whiten)!;
  }

  static const AppPalette light = AppPalette(
    name: 'Light',
    background: Color(0xFFECECEC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF7F8FA),
    border: Color(0xFFE4E6EA),
    text: Color(0xFF1F2329),
    muted: Color(0xFF6B7280),
    accent: Color(0xFF006EFF),
    hover: Color(0xFFF2F4F7),
    selection: Color(0xFFEAF2FF),
    danger: Color(0xFFD64545),
    isDark: false,
  );

  static const AppPalette dark = AppPalette(
    name: 'Dark',
    background: Color(0xFF1E1F22),
    surface: Color(0xFF2B2D30),
    surfaceAlt: Color(0xFF232529),
    border: Color(0xFF3C3F44),
    text: Color(0xFFE6E8EB),
    muted: Color(0xFF9AA0A6),
    accent: Color(0xFF4C9AFF),
    hover: Color(0xFF35383D),
    selection: Color(0xFF2F4B73),
    danger: Color(0xFFFF6B6B),
    isDark: true,
  );
}

class ThemeService {
  ThemeService._();

  static final ThemeService instance = ThemeService._();

  final ValueNotifier<AppPalette> palette = ValueNotifier<AppPalette>(
    AppPalette.light,
  );

  final Map<String, AppPalette> _custom = <String, AppPalette>{};

  Future<void> apply(String name) async {
    final String target = name.trim().isEmpty ? 'Light' : name.trim();
    if (target.toLowerCase() == 'light') {
      palette.value = AppPalette.light;
      return;
    }
    if (target.toLowerCase() == 'dark') {
      palette.value = AppPalette.dark;
      return;
    }
    final AppPalette? cached = _custom[target];
    if (cached != null) {
      palette.value = cached;
      return;
    }
    final AppPalette? loaded = await _loadCustom(target);
    if (loaded != null) {
      _custom[target] = loaded;
      palette.value = loaded;
      return;
    }
    palette.value = AppPalette.light;
  }

  Future<AppPalette?> _loadCustom(String name) async {
    final String sep = Platform.pathSeparator;
    final List<File> candidates = <File>[
      File(<String>[AppPaths.themesDir().path, name, 'theme.json'].join(sep)),
      File(<String>[AppPaths.themesDir().path, '$name.json'].join(sep)),
    ];
    for (final File file in candidates) {
      if (!file.existsSync()) continue;
      try {
        final Object? decoded = jsonDecode(await file.readAsString());
        if (decoded is! Map<String, dynamic>) continue;
        final Object? colors = decoded['colors'];
        if (colors is! Map<String, dynamic>) continue;
        final AppPalette? palette = _fromJson(name, colors);
        if (palette != null) return palette;
      } catch (_) {
      }
    }
    return null;
  }

  AppPalette? _fromJson(String name, Map<String, dynamic> colors) {
    Color? read(String key) {
      final Object? value = colors[key];
      if (value is! String) return null;
      final String text = value.replaceFirst('#', '');
      final int? parsed = int.tryParse(text, radix: 16);
      if (parsed == null) return null;
      return Color(text.length <= 6 ? 0xFF000000 | parsed : parsed);
    }

    final Color? background = read('background');
    final Color? surface = read('surface');
    final Color? text = read('text');
    if (background == null || surface == null || text == null) return null;
    final bool isDark =
        (background.computeLuminance() < text.computeLuminance());
    return AppPalette(
      name: name,
      background: background,
      surface: surface,
      surfaceAlt: read('surfaceAlt') ?? surface,
      border:
          read('border') ??
          (isDark ? AppPalette.dark.border : AppPalette.light.border),
      text: text,
      muted:
          read('muted') ??
          (isDark ? AppPalette.dark.muted : AppPalette.light.muted),
      accent: read('accent') ?? AppPalette.light.accent,
      hover:
          read('hover') ??
          (isDark ? AppPalette.dark.hover : AppPalette.light.hover),
      selection:
          read('selection') ??
          (isDark ? AppPalette.dark.selection : AppPalette.light.selection),
      danger: read('danger') ?? AppPalette.light.danger,
      isDark: isDark,
    );
  }

  ThemeData themeData(AppPalette palette) {
    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: palette.isDark ? Brightness.dark : Brightness.light,
          surface: palette.surface,
        ).copyWith(
          primary: palette.accent,
          onPrimary: Colors.white,
          surface: palette.surface,
          onSurface: palette.text,
          error: palette.danger,
        );
    return ThemeData(
      colorScheme: scheme,
      brightness: scheme.brightness,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.surface,
      dividerColor: palette.border,
      fontFamily: kUiFontFamily,
      fontFamilyFallback: kUiFontFallback,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.selection,
        selectionHandleColor: palette.accent,
      ),
      dialogTheme: DialogThemeData(backgroundColor: palette.surface),
    );
  }
}
