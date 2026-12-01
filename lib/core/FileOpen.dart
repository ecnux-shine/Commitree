import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'TreeIcons.dart';

enum FileOpenKind {
  image,

  markdown,

  text,

  system,

  warning,
}

class FileOpen {
  const FileOpen._();

  static const Set<String> _executableExtensions = <String>{
    'exe',
    'dll',
    'so',
    'dylib',
    'lib',
    'bin',
    'class',
    'com',
    'scr',
    'msi',
    'ocx',
    'sys',
    'drv',
    'o',
    'obj',
    'a',
    'out',
    'elf',
    'wasm',
  };

  static const Set<String> _systemExtensions = <String>{
    'doc', 'docx', 'docm', 'dot', 'dotx', 'dotm', 'rtf', 'odt',
    'xls', 'xlsx', 'xlsm', 'xlsb', 'xlt', 'xltx', 'xltm', 'ods',
    'ppt', 'pptx', 'pptm', 'pps', 'ppsx', 'ppsm', 'pot', 'potx', 'potm', 'odp',
    'pdf', 'epub', 'mobi', 'azw3',
    'zip', 'zipx', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz', 'zst', 'tgz',
    'tbz', 'tbz2', 'txz', 'lz', 'lzma', 'cab', 'iso', 'z', 'dmg', 'vhd',
    'vmdk', 'vdi',
    'mp3', 'wav', 'flac', 'aac', 'ogg', 'oga', 'm4a', 'wma', 'opus', 'aiff',
    'aif', 'alac', 'mid', 'midi', 'amr', 'ape', 'ac3', 'dts',
    'mp4', 'm4v', 'avi', 'mkv', 'mov', 'wmv', 'flv', 'webm', 'mpg', 'mpeg',
    '3gp', '3g2', 'm2ts', 'rmvb', 'rm', 'ogv', 'vob', 'asf',
    'apk', 'aab', 'ipa', 'jar', 'war', 'db', 'sqlite', 'sqlite3', 'mdb',
    'psd', 'ai', 'sketch', 'fig', 'blend', 'max', 'fbx',
    'ttf', 'otf', 'woff', 'woff2', 'eot',
    'p12', 'pfx', 'jks', 'keystore', 'cer', 'der', 'crx', 'xpi',
  };

  static FileOpenKind classify(String name) {
    if (TreeIcons.isImageFile(name)) return FileOpenKind.image;
    if (TreeIcons.isMarkdownPreviewFile(name)) return FileOpenKind.markdown;

    final String extension = _extension(name);
    if (_executableExtensions.contains(extension)) return FileOpenKind.warning;
    if (_systemExtensions.contains(extension)) return FileOpenKind.system;
    return FileOpenKind.text;
  }

  static bool isProbablyText(File file) {
    const int probe = 8192;
    try {
      final RandomAccessFile handle = file.openSync();
      try {
        final int length = handle.lengthSync();
        final List<int> bytes = handle.readSync(
          length < probe ? length : probe,
        );
        if (bytes.contains(0)) return false;
        for (int trim = 0; trim <= 3 && trim <= bytes.length; trim++) {
          try {
            utf8.decode(
              bytes.sublist(0, bytes.length - trim),
              allowMalformed: false,
            );
            return true;
          } on FormatException {
            continue;
          }
        }
        return false;
      } finally {
        handle.closeSync();
      }
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> openWithSystem(String path) async {
    final String target = _canonical(path);
    try {
      if (Platform.isWindows) {
        final ProcessResult result = await Process.run('cmd', <String>[
          '/c',
          'start',
          '',
          target,
        ]);
        return result.exitCode == 0;
      }
      if (Platform.isMacOS) {
        await Process.start('open', <String>[
          target,
        ], mode: ProcessStartMode.detached);
        return true;
      }
      await Process.start('xdg-open', <String>[
        target,
      ], mode: ProcessStartMode.detached);
      return true;
    } on ProcessException {
      return false;
    }
  }

  static Future<bool> revealInExplorer(String path) async {
    final String target = _canonical(path);
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', <String>[
          '/select,',
          target,
        ], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', <String>[
          '-R',
          target,
        ], mode: ProcessStartMode.detached);
        return true;
      }
      await Process.start('xdg-open', <String>[
        File(target).parent.path,
      ], mode: ProcessStartMode.detached);
      return true;
    } on ProcessException {
      return false;
    }
  }

  static String _canonical(String path) => p.normalize(p.absolute(path));

  static String _extension(String name) {
    final int dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }
}
