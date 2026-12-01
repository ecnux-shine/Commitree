import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../dialogs/CloneCredentialsDialog.dart';
import '../dialogs/CloneProgressDialog.dart';
import 'GitExec.dart';

class CloneService {
  CloneService._();

  static Future<CloneProcessResult> runGitClone({
    required String url,
    required String parent,
    required String name,
    required String remoteName,
    required ValueNotifier<CloneProgress> progress,
  }) async {
    try {
      final Process process = await GitExec.start(
        <String>[
          '-c',
          'credential.helper=',
          'clone',
          '--progress',
          '--origin',
          remoteName,
          '--',
          url,
          name,
        ],
        workingDirectory: parent,
        environment: <String, String>{
          ...Platform.environment,
          'GIT_TERMINAL_PROMPT': '0',
          'GCM_INTERACTIVE': 'never',
        },
      );
      final StringBuffer output = StringBuffer();
      final CloneOutputBuffer parser = CloneOutputBuffer(progress);
      final subscription = process.stderr.transform(utf8.decoder).listen((
        String chunk,
      ) {
        if (output.length < 20000) output.write(chunk);
        parser.add(chunk);
      });
      process.stdout.drain<void>();
      final int exitCode = await process.exitCode;
      await subscription.cancel();
      return CloneProcessResult(exitCode, output.toString());
    } on ProcessException {
      return const CloneProcessResult(-1, 'Git is not available');
    }
  }

  static bool isHttpUrl(String url) {
    final Uri? uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static String? authenticatedUrl(String url, CloneCredentials credentials) {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri
        .replace(
          userInfo:
              '${Uri.encodeComponent(credentials.username)}:${Uri.encodeComponent(credentials.password)}',
        )
        .toString();
  }

  static bool isAuthenticationFailure(String output) {
    final String text = output.toLowerCase();
    const List<String> markers = <String>[
      'authentication failed',
      'could not read username',
      'could not read password',
      'terminal prompts disabled',
      'access denied',
      'invalid username or password',
      'repository not found',
      'http 401',
      'http 403',
      'returned error: 401',
      'returned error: 403',
    ];
    return markers.any(text.contains);
  }

  static String cloneError(String output) {
    final List<String> lines = output
        .split(RegExp(r'[\r\n]'))
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    for (int i = lines.length - 1; i >= 0; i--) {
      final String line = lines[i];
      if (line.startsWith('fatal:') ||
          line.startsWith('error:') ||
          line.startsWith('remote:')) {
        return redactCloneOutput(line);
      }
    }
    return lines.isEmpty ? 'Git clone failed' : redactCloneOutput(lines.last);
  }

  static String redactCloneOutput(String text) {
    return text.replaceAll(RegExp(r'//[^/@\s]+@'), '//***@');
  }

  static Future<void> deleteCloneDirectory(String path) async {
    final Directory directory = Directory(path);
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {}
  }

  static Future<bool> clearRemoteCredentials(
    String destination,
    String remoteName,
    String cleanUrl,
  ) async {
    try {
      final ProcessResult result = await GitExec.run(
        <String>['-C', destination, 'remote', 'set-url', remoteName, cleanUrl],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      return result.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  static String firstLine(ProcessResult result) {
    final String output = (result.stderr as String).trim().isNotEmpty
        ? (result.stderr as String).trim()
        : (result.stdout as String).trim();
    if (output.isEmpty) return 'Git command failed';
    return output.split('\n').first.trim();
  }
}

class CloneProcessResult {
  final int exitCode;
  final String output;

  const CloneProcessResult(this.exitCode, this.output);
}

class CloneOutputBuffer {
  final ValueNotifier<CloneProgress> progress;
  String _pending = '';

  CloneOutputBuffer(this.progress);

  void add(String chunk) {
    _pending += chunk;
    final List<String> lines = _pending.split(RegExp(r'[\r\n]'));
    _pending = lines.removeLast();
    for (final String line in lines) {
      _update(line);
    }
  }

  void _update(String line) {
    final String text = line.trim();
    if (text.isEmpty) return;

    final String lower = text.toLowerCase();
    final RegExpMatch? match = RegExp(r'(\d+)%').firstMatch(text);
    final double? percent = match == null
        ? null
        : int.parse(match.group(1)!) / 100.0;

    double? value;
    if (lower.contains('enumerating') || lower.contains('counting')) {
      value = 0.03 + (percent ?? 0) * 0.12;
    } else if (lower.contains('compressing')) {
      value = 0.15 + (percent ?? 0) * 0.1;
    } else if (lower.contains('receiving')) {
      value = 0.25 + (percent ?? 0) * 0.55;
    } else if (lower.contains('resolving')) {
      value = 0.8 + (percent ?? 0) * 0.2;
    } else if (lower.contains('cloning into')) {
      value = 0.02;
    }
    if (value == null) return;

    String message = text;
    if (message.toLowerCase().startsWith('remote:')) {
      message = message.substring(7).trim();
    }
    final int colon = message.indexOf(':');
    if (colon > 0) {
      message = message.substring(0, colon).trim();
    }
    if (message.isEmpty) message = 'Cloning repository...';
    if (percent != null) {
      message = '$message ${(percent * 100).round()}%';
    }

    final CloneProgress next = CloneProgress(message, value);
    if (next.message != progress.value.message ||
        next.value != progress.value.value) {
      progress.value = next;
    }
  }
}
