import 'dart:convert';
import 'dart:io';

import 'RepoWatcher.dart';
import 'GitExec.dart';

class PushSettings {
  PushSettings._();

  static String? _explicitTarget;

  static String? get explicitTarget => _explicitTarget;

  static void setTarget(String? target) {
    final String value = (target ?? '').trim();
    _explicitTarget = value.isEmpty ? null : value;
  }

  static String effectiveTarget(String currentBranch) =>
      _explicitTarget ?? currentBranch;

  static Future<String?> currentBranch(String root) async {
    final ProcessResult result = await GitExec.run(
      <String>['-C', root, 'symbolic-ref', '--short', '-q', 'HEAD'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    final String name = (result.stdout as String).trim();
    return name.isEmpty ? null : name;
  }

  static Future<String?> primaryRemote(String root) async {
    final ProcessResult result = await GitExec.run(
      <String>['-C', root, 'remote'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    return (result.stdout as String)
        .split('\n')
        .map((String line) => line.trim())
        .firstWhere((String line) => line.isNotEmpty, orElse: () => '');
  }

  static Future<List<String>> pushArgs(String root) async {
    final String current = await currentBranch(root) ?? 'HEAD';
    final String target = effectiveTarget(current);
    if (target == current) return <String>['push'];
    final String? remote = await primaryRemote(root);
    if (remote == null) return <String>['push'];
    return <String>['push', remote, 'HEAD:refs/heads/$target'];
  }

  static Future<String> currentTarget() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return _explicitTarget ?? '';
    final String current = await currentBranch(root) ?? 'HEAD';
    return effectiveTarget(current);
  }
}
