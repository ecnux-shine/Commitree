import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'ThemeService.dart';

class TreeIcons {
  const TreeIcons._();

  static Widget chevron({
    required bool expanded,
    double size = 14,
    Color? color,
  }) {
    return _svg(
      expanded ? 'res/icons/chevron-down.svg' : 'res/icons/chevron-right.svg',
      size: size,
      color: color,
    );
  }

  static Widget folder({
    required bool expanded,
    double size = 15,
    Color? color,
  }) {
    return _svg(
      expanded ? 'res/icons/folder-open.svg' : 'res/icons/folder.svg',
      size: size,
      color: color,
    );
  }

  static Widget file(String name, {double size = 15, Color? color}) {
    return _svg(fileAsset(name), size: size, color: color);
  }

  static Widget project({double size = 18, Color? color}) {
    return _svg('res/icons/project.svg', size: size, color: color);
  }

  static Widget delete({double size = 14, Color? color}) {
    return _svg('res/icons/delete.svg', size: size, color: color);
  }

  static Widget history({double size = 14, Color? color}) {
    return _svg('res/icons/history.svg', size: size, color: color);
  }

  static bool isImageFile(String name) {
    return _isImageExtension(_extension(name));
  }

  static bool isMarkdownPreviewFile(String name) {
    final String extension = _extension(name);
    if (extension == 'md' || extension == 'markdown') return true;
    if (_isReadme(name) || _isLicense(name) || _isCodeOfConduct(name)) {
      return true;
    }

    final String lower = name.toLowerCase();
    for (final String special in const <String>[
      'copying',
      'notice',
      'authors',
      'contributors',
      'changelog',
      'changes',
      'contributing',
    ]) {
      if (lower == special ||
          lower.startsWith('$special.') ||
          lower.startsWith('${special}_') ||
          lower.startsWith('${special}-') ||
          lower.startsWith('$special ')) {
        return true;
      }
    }
    return false;
  }

  static String fileAsset(String name) {
    final String extension = _extension(name);
    if (_isImageExtension(extension)) {
      return _imageAsset(extension);
    }
    final String? officeAsset = _officeAsset(extension);
    if (officeAsset != null) {
      return officeAsset;
    }
    final String? mediaAsset = _mediaAsset(extension);
    if (mediaAsset != null) {
      return mediaAsset;
    }
    if (_isYamlLikeExtension(extension)) {
      return 'res/icons/file-yaml.svg';
    }
    if (name == '.gitignore') {
      return 'res/icons/git.svg';
    }
    if (_isReadme(name)) {
      return 'res/icons/readme.svg';
    }
    if (_isLicense(name)) {
      return 'res/icons/license.svg';
    }
    if (_isCodeOfConduct(name)) {
      return 'res/icons/code_of_conduct.svg';
    }
    if (_isEngineeringFile(name, extension)) {
      return 'res/icons/engineering.svg';
    }
    if (_isCodeFileName(name)) {
      return 'res/icons/code.svg';
    }
    if (_isShellExtension(extension)) {
      return 'res/icons/shell.svg';
    }
    if (_isCodeExtension(extension)) {
      return 'res/icons/code.svg';
    }
    if (_isArchiveExtension(extension)) {
      return 'res/icons/zip.svg';
    }
    switch (extension) {
      case 'apk':
        return 'res/icons/apk.svg';
      case 'class':
      case 'bin':
        return 'res/icons/bin.svg';
      case 'dll':
      case 'lib':
      case 'so':
      case 'dylib':
        return 'res/icons/dll.svg';
      case 'exe':
        return 'res/icons/exe.svg';
      case 'jar':
        return 'res/icons/jar.svg';
      case 'yaml':
      case 'yml':
        return 'res/icons/file-yaml.svg';
      case 'md':
      case 'markdown':
        return 'res/icons/file-markdown.svg';
      case 'json':
        return 'res/icons/file-json.svg';
      default:
        return 'res/icons/file.svg';
    }
  }

  static Color chevronColor(bool expanded) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final Color base = palette.isDark
        ? Color.lerp(palette.muted, palette.text, 0.45)!
        : palette.muted;
    return expanded ? base : base.withValues(alpha: 0.75);
  }

  static Color adapt(Color color) {
    final AppPalette palette = ThemeService.instance.palette.value;
    if (!palette.isDark) return color;
    return Color.lerp(color, Colors.white, 0.28)!;
  }

  static Color folderColor(bool expanded) {
    return adapt(expanded ? const Color(0xFFD6A34A) : const Color(0xFFC99A3E));
  }

  static Color fileColor(String name) {
    return adapt(_fileColor(name));
  }

  static Color _fileColor(String name) {
    final String extension = _extension(name);
    if (_isImageExtension(extension)) return const Color(0xFF6BAA75);
    final Color? officeColor = _officeColor(extension);
    if (officeColor != null) return officeColor;
    final Color? mediaColor = _mediaColor(extension);
    if (mediaColor != null) return mediaColor;
    if (_isYamlLikeExtension(extension)) return const Color(0xFFA56EC2);
    if (name == '.gitignore') return const Color(0xFFF05133);
    if (_isReadme(name)) return const Color(0xFF4B8BBE);
    if (_isLicense(name))
      return ThemeService.instance.palette.value.onTint(
        ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F)),
      );
    if (_isCodeOfConduct(name)) return const Color(0xFF7C3AED);
    if (_isEngineeringFile(name, extension)) {
      return const Color(0xFF7C8592);
    }
    if (_isCodeFileName(name) || _isCodeExtension(extension)) {
      return const Color(0xFF2F9BD8);
    }
    if (_isShellExtension(extension)) return const Color(0xFF6BAA75);
    if (_isArchiveExtension(extension))
      return ThemeService.instance.palette.value.onTint(
        ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F)),
      );
    switch (extension) {
      case 'class':
      case 'bin':
      case 'dll':
      case 'lib':
      case 'so':
      case 'dylib':
      case 'exe':
        return ThemeService.instance.palette.value.muted;
      case 'jar':
        return const Color(0xFFC59A21);
      case 'yaml':
      case 'yml':
        return const Color(0xFFA56EC2);
      case 'md':
      case 'markdown':
        return ThemeService.instance.palette.value.accent;
      case 'json':
        return const Color(0xFFC59A21);
      default:
        return ThemeService.instance.palette.value.muted;
    }
  }

  static const Set<String> _wordExtensions = <String>{
    'doc',
    'docx',
    'docm',
    'dot',
    'dotx',
    'dotm',
    'rtf',
    'odt',
  };

  static const Set<String> _excelExtensions = <String>{
    'xls',
    'xlsx',
    'xlsm',
    'xlsb',
    'xlt',
    'xltx',
    'xltm',
    'ods',
  };

  static const Set<String> _powerPointExtensions = <String>{
    'ppt',
    'pptx',
    'pptm',
    'pps',
    'ppsx',
    'ppsm',
    'pot',
    'potx',
    'potm',
    'odp',
  };

  static String? _officeAsset(String extension) {
    if (_wordExtensions.contains(extension)) {
      return 'res/icons/word.svg';
    }
    if (_excelExtensions.contains(extension)) {
      return 'res/icons/excel.svg';
    }
    if (_powerPointExtensions.contains(extension)) {
      return 'res/icons/ppt.svg';
    }
    return null;
  }

  static Color? _officeColor(String extension) {
    if (_wordExtensions.contains(extension)) {
      return const Color(0xFF2B579A);
    }
    if (_excelExtensions.contains(extension)) {
      return const Color(0xFF217346);
    }
    if (_powerPointExtensions.contains(extension)) {
      return const Color(0xFFD24726);
    }
    return null;
  }

  static const Set<String> _audioExtensions = <String>{
    'mp3',
    'wav',
    'flac',
    'aac',
    'ogg',
    'oga',
    'm4a',
    'wma',
    'opus',
    'aiff',
    'aif',
    'alac',
    'mid',
    'midi',
    'amr',
    'ape',
    'ac3',
    'dts',
  };

  static const Set<String> _videoExtensions = <String>{
    'mp4',
    'm4v',
    'avi',
    'mkv',
    'mov',
    'wmv',
    'flv',
    'webm',
    'mpg',
    'mpeg',
    '3gp',
    '3g2',
    'm2ts',
    'rmvb',
    'rm',
    'ogv',
    'vob',
    'asf',
  };

  static String? _mediaAsset(String extension) {
    if (_audioExtensions.contains(extension)) {
      return 'res/icons/music.svg';
    }
    if (_videoExtensions.contains(extension)) {
      return 'res/icons/video.svg';
    }
    return null;
  }

  static Color? _mediaColor(String extension) {
    if (_audioExtensions.contains(extension)) {
      return const Color(0xFFD946EF);
    }
    if (_videoExtensions.contains(extension)) {
      return const Color(0xFFE05A47);
    }
    return null;
  }

  static const Set<String> _yamlLikeExtensions = <String>{
    'yaml',
    'yml',
    'xml',
    'xsd',
    'xsl',
    'xslt',
    'dtd',
    'rss',
    'atom',
    'wsdl',
    'xaml',
  };

  static bool _isYamlLikeExtension(String extension) {
    return _yamlLikeExtensions.contains(extension);
  }

  static bool _isImageExtension(String extension) {
    switch (extension) {
      case 'svg':
      case 'ico':
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
        return true;
      default:
        return false;
    }
  }

  static String _imageAsset(String extension) {
    switch (extension) {
      case 'ico':
        return 'res/icons/icon.svg';
      case 'svg':
        return 'res/icons/svg.svg';
      default:
        return 'res/icons/file-image.svg';
    }
  }

  static const Set<String> _codeExtensions = <String>{
    'dart',
    'c',
    'h',
    'cc',
    'cpp',
    'cxx',
    'hpp',
    'hxx',
    'hh',
    'ino',
    'java',
    'kt',
    'kts',
    'scala',
    'groovy',
    'gradle',
    'clj',
    'cljs',
    'cljc',
    'edn',
    'cs',
    'csx',
    'fs',
    'fsx',
    'vb',
    'vbs',
    'js',
    'mjs',
    'cjs',
    'jsx',
    'ts',
    'tsx',
    'vue',
    'svelte',
    'astro',
    'html',
    'htm',
    'xhtml',
    'css',
    'scss',
    'sass',
    'less',
    'styl',
    'py',
    'pyw',
    'pyi',
    'rb',
    'php',
    'pl',
    'pm',
    'lua',
    'r',
    'rmd',
    'jl',
    'ex',
    'exs',
    'erl',
    'hrl',
    'tcl',
    'awk',
    'sed',
    'go',
    'rs',
    'swift',
    'm',
    'mm',
    'd',
    'zig',
    'nim',
    'asm',
    's',
    'sol',
    'v',
    'sv',
    'vhd',
    'vhdl',
    'ml',
    'mli',
    'hs',
    'lhs',
    'elm',
    'purs',
    'res',
    'resi',
    're',
    'cr',
    'sql',
    'graphql',
    'gql',
    'proto',
    'thrift',
    'ipynb',
    'ejs',
    'hbs',
    'mustache',
    'pug',
    'twig',
    'liquid',
    'njk',
    'cshtml',
    'razor',
    'aspx',
    'jsp',
    'jspx',
    'erb',
    'mdx',
    'qml',
    'qss',
    'qrc',
    'pro',
    'pri',
    'ui',
    'qt',
    'cmake',
    'mk',
    'make',
    'bazel',
    'bzl',
    'glsl',
    'hlsl',
    'wgsl',
    'shader',
    'pas',
    'pp',
    'f',
    'f90',
    'for',
    'cob',
    'cbl',
    'tf',
    'hcl',
    'tex',
    'cls',
    'sty',
  };

  static const Set<String> _shellExtensions = <String>{
    'sh',
    'bash',
    'zsh',
    'fish',
    'ksh',
    'csh',
    'tcsh',
    'bat',
    'cmd',
    'ps1',
    'psm1',
    'psd1',
  };

  static const Set<String> _archiveExtensions = <String>{
    'zip',
    'zipx',
    'rar',
    '7z',
    'tar',
    'gz',
    'bz2',
    'xz',
    'zst',
    'tgz',
    'tbz',
    'tbz2',
    'txz',
    'lz',
    'lzma',
    'cab',
    'iso',
    'z',
  };

  static const Set<String> _engineeringExtensions = <String>{
    'pro',
    'pri',
    'qrc',
    'ui',
    'sln',
    'slnx',
    'vcxproj',
    'vcproj',
    'csproj',
    'fsproj',
    'vbproj',
    'pbxproj',
    'xcworkspacedata',
    'gradle',
    'cmake',
    'mk',
    'make',
    'bazel',
    'bzl',
    'toml',
    'props',
    'targets',
    'podspec',
    'gemspec',
    'nuspec',
    'spec',
    'iss',
    'wxs',
    'wxi',
    'nsi',
    'dockerfile',
    'properties',
    'lock',
    'mod',
    'sum',
    'plist',
    'xcconfig',
    'entitlements',
  };

  static const Set<String> _engineeringFileNames = <String>{
    'cmakelists.txt',
    'cmakecache.txt',
    'cmakepresets.json',
    'cmakeuserpresets.json',
    'makefile',
    'gnumakefile',
    'dockerfile',
    'jenkinsfile',
    'procfile',
    'justfile',
    'gemfile',
    'rakefile',
    'vagrantfile',
    'podfile',
    'brewfile',
    'meson.build',
    'sconstruct',
    'sconscript',
    'build.bazel',
    'workspace.bazel',
    'package.json',
    'package-lock.json',
    'yarn.lock',
    'pnpm-lock.yaml',
    'pnpm-workspace.yaml',
    'pubspec.yaml',
    'pubspec.lock',
    'pubspec_overrides.yaml',
    'analysis_options.yaml',
    'cargo.toml',
    'cargo.lock',
    'go.mod',
    'go.sum',
    'go.work',
    'go.work.sum',
    'pyproject.toml',
    'requirements.txt',
    'requirements-dev.txt',
    'setup.py',
    'setup.cfg',
    'pipfile',
    'pipfile.lock',
    'poetry.lock',
    'uv.lock',
    'composer.json',
    'composer.lock',
    'tsconfig.json',
    'jsconfig.json',
    'angular.json',
    'nx.json',
    'turbo.json',
    'lerna.json',
    'webpack.config.js',
    'webpack.config.ts',
    'vite.config.js',
    'vite.config.ts',
    'rollup.config.js',
    'rollup.config.ts',
    'babel.config.js',
    'metro.config.js',
    'next.config.js',
    'next.config.ts',
    'nuxt.config.js',
    'nuxt.config.ts',
    'svelte.config.js',
    'astro.config.mjs',
    'pom.xml',
    'build.xml',
    'ivy.xml',
    'settings.gradle',
    'build.gradle',
    'gradle.properties',
    'gradlew',
    'gradlew.bat',
    'mvnw',
    'mvnw.cmd',
    'docker-compose.yml',
    'docker-compose.yaml',
    'compose.yml',
    'compose.yaml',
    '.metadata',
    '.editorconfig',
    '.flutter-plugins',
    '.flutter-plugins-dependencies',
    'androidmanifest.xml',
    'info.plist',
    'proguard-rules.pro',
    'consumer-rules.pro',
    'local.properties',
    'project.properties',
  };

  static bool _isEngineeringFile(String name, String extension) {
    if (_engineeringExtensions.contains(extension)) return true;
    final String lower = name.toLowerCase();
    if (_engineeringFileNames.contains(lower)) return true;
    return lower.startsWith('dockerfile.') ||
        lower.startsWith('makefile.') ||
        lower.startsWith('cmakelists.') ||
        lower.startsWith('build.gradle') ||
        lower.startsWith('settings.gradle');
  }

  static bool _isCodeExtension(String extension) {
    return _codeExtensions.contains(extension);
  }

  static bool _isShellExtension(String extension) {
    return _shellExtensions.contains(extension);
  }

  static bool _isArchiveExtension(String extension) {
    return _archiveExtensions.contains(extension);
  }

  static bool _isCodeFileName(String name) {
    final String lower = name.toLowerCase();
    return lower == 'cmakelists.txt' ||
        lower.startsWith('makefile') ||
        lower == 'gnumakefile' ||
        lower == 'dockerfile' ||
        lower.startsWith('dockerfile.') ||
        lower == 'jenkinsfile' ||
        lower == 'procfile' ||
        lower == 'justfile' ||
        lower == 'gemfile' ||
        lower == 'rakefile' ||
        lower == 'vagrantfile' ||
        lower == 'podfile' ||
        lower == 'brewfile' ||
        lower == 'sconstruct' ||
        lower == 'sconscript' ||
        lower == 'meson.build' ||
        lower == 'build.bazel' ||
        lower == 'workspace.bazel';
  }

  static String _extension(String name) {
    final int dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static bool _isReadme(String name) {
    final String lower = name.toLowerCase();
    if (lower == 'readme') return true;
    if (!lower.startsWith('readme') || lower.length == 6) return false;
    final String next = lower[6];
    return next == '.' || next == '_' || next == '-' || next == ' ';
  }

  static bool _isLicense(String name) {
    final String lower = name.toLowerCase();
    for (final String prefix in const <String>['license', 'licence']) {
      if (lower == prefix) return true;
      if (!lower.startsWith(prefix) || lower.length == prefix.length) {
        continue;
      }
      final String next = lower[prefix.length];
      if (next == '.' || next == '_' || next == '-' || next == ' ') {
        return true;
      }
    }
    return false;
  }

  static bool _isCodeOfConduct(String name) {
    final String lower = name.toLowerCase().replaceAll('-', '_');
    const String prefix = 'code_of_conduct';
    if (lower == prefix) return true;
    if (!lower.startsWith(prefix) || lower.length == prefix.length) {
      return false;
    }
    final String next = lower[prefix.length];
    return next == '.' || next == '_' || next == '-' || next == ' ';
  }

  static Widget _svg(String asset, {required double size, Color? color}) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? ThemeService.instance.palette.value.text,
        BlendMode.srcIn,
      ),
    );
  }
}
