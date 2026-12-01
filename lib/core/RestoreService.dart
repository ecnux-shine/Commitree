import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../dialogs/RestoreDialog.dart';
import 'AppPopup.dart';
import 'RepoWatcher.dart';
import 'GitExec.dart';

class RestoreService {
  RestoreService._();

  static Future<List<RestoreEntry>> loadEntries() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return const <RestoreEntry>[];
    try {
      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'status',
          '--porcelain=v1',
          '-z',
          '--untracked-files=all',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) return const <RestoreEntry>[];
      return _parse(result.stdout as String);
    } on ProcessException {
      return const <RestoreEntry>[];
    }
  }

  static List<RestoreEntry> _parse(String output) {
    final List<RestoreEntry> entries = <RestoreEntry>[];
    final List<String> records = output.split('\u0000');
    for (int i = 0; i < records.length; i++) {
      final String record = records[i];
      if (record.length < 4) continue;
      final String code = record.substring(0, 2);
      final String path = record.substring(3);
      if (code.contains('R') || code.contains('C')) {
        if (i + 1 < records.length) i++;
      }
      entries.add(RestoreEntry(path: path, code: code));
    }
    return entries;
  }

  static Future<bool> restore(
    BuildContext context, {
    required List<String> paths,
  }) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) {
      AppPopup.error(context, 'Open a repository first');
      return false;
    }
    if (paths.isEmpty) return false;

    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', root, 'restore', '--', ...paths],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      RepoWatcher.instance.refresh();
      if (!context.mounted) return result.exitCode == 0;
      if (result.exitCode != 0) {
        AppPopup.error(context, _firstLine(result));
        return false;
      }
      AppPopup.info(context, 'Restored ${paths.length} path(s)');
      return true;
    } on ProcessException {
      AppPopup.error(context, 'Git is not available');
      return false;
    }
  }

  static Future<void> pickAndRestore(BuildContext context) async {
    if (RepoWatcher.instance.rootPath == null) {
      AppPopup.error(context, 'Open a repository first');
      return;
    }
    final List<RestoreEntry> entries = await loadEntries();
    if (!context.mounted) return;
    if (entries.isEmpty) {
      AppPopup.info(context, 'No changes to restore');
      return;
    }
    final List<String>? paths = await RestoreDialog.show(
      context,
      entries: entries,
    );
    if (paths == null || paths.isEmpty || !context.mounted) return;
    await restore(context, paths: paths);
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }
}
