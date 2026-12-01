import 'dart:convert';
import 'dart:io';

import 'AppPaths.dart';
import 'GitExec.dart';

class AboutInfo {
  const AboutInfo({
    required this.commit,
    required this.date,
    this.tag,
    this.notes = '',
    this.remote = false,
  });

  final String commit;
  final String date;
  final String? tag;
  final String notes;
  final bool remote;
  static const String currentVersion = '0.1.0+1';
  static const String flutterVersion = '3.47.9';
  static const String windowManagerVersion = '0.6.0';
  static const String terminalVersion = 'xterm3 6.6.0';

  static const String ownerRepo = 'ecnux-shine/Commitree';
  static const String remoteUrl =
      'https://github.com/ecnux-shine/Commitree.git';
  static String get releasesUrl => 'https://github.com/$ownerRepo/releases';

  static AboutInfo? _cached;

  static AboutInfo get fallback => AboutInfo(
    commit: const String.fromEnvironment(
      'COMMITREE_COMMIT',
      defaultValue: 'dev',
    ),
    date: const String.fromEnvironment('COMMITREE_BUILD_DATE'),
  );

  static File _cacheFile() => File(
    <String>[
      AppPaths.appRoot().path,
      '.tmp',
      'about.json',
    ].join(Platform.pathSeparator),
  );

  static Future<AboutInfo> load({bool refresh = false}) async {
    final AboutInfo? cached = _cached ?? _readCache();
    if (!refresh && cached != null) {
      _cached = cached;
      return cached;
    }
    try {
      final Map<String, dynamic>? latest = await _latestTag();
      if (latest != null) {
        final String commit =
            (latest['commit'] as Map<String, dynamic>)['sha'] as String;
        final String tag = latest['name'] as String;
        final String? date = await _commitDate(commit);
        final String notes = await _tagNotes(tag, commit);
        return _remember(
          AboutInfo(
            commit: commit,
            date: date ?? fallback.date,
            tag: tag,
            notes: notes,
            remote: true,
          ),
        );
      }
    } catch (_) {}
    final AboutInfo? fromGit = await _fromGitRemote();
    if (fromGit != null) return _remember(fromGit);
    if (cached != null) return cached;
    return fallback;
  }

  static AboutInfo _remember(AboutInfo info) {
    _cached = info;
    if (info.remote) _writeCache(info);
    return info;
  }

  static AboutInfo? _readCache() {
    try {
      final File file = _cacheFile();
      if (!file.existsSync()) return null;
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return null;
      final String? commit = decoded['commit'] as String?;
      final String? date = decoded['date'] as String?;
      if (commit == null || commit.isEmpty || date == null) return null;
      return AboutInfo(
        commit: commit,
        date: date,
        tag: decoded['tag'] as String?,
        notes: decoded['notes'] as String? ?? '',
        remote: true,
      );
    } catch (_) {
      return null;
    }
  }

  static void _writeCache(AboutInfo info) {
    try {
      final File file = _cacheFile();
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode(<String, Object?>{
          'commit': info.commit,
          'date': info.date,
          'tag': info.tag,
          'notes': info.notes,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  static bool isNewer(String latestTag) =>
      compareVersions(latestTag, currentVersion) > 0;
  static int compareVersions(String a, String b) {
    List<int> parts(String value) {
      final String core = value.split(RegExp(r'[+-]')).first;
      return RegExp(r'\d+')
          .allMatches(core)
          .map((RegExpMatch m) => int.parse(m.group(0)!))
          .toList();
    }

    final List<int> left = parts(a);
    final List<int> right = parts(b);
    for (int i = 0; i < left.length && i < right.length; i++) {
      if (left[i] != right[i]) return left[i].compareTo(right[i]);
    }
    return left.length.compareTo(right.length);
  }

  static Future<Map<String, dynamic>?> _latestTag() async {
    final Object? decoded = await _getJson(
      'https://api.github.com/repos/$ownerRepo/tags?per_page=100',
    );
    if (decoded is! List || decoded.isEmpty) return null;
    final List<Map<String, dynamic>> tags = decoded
        .whereType<Map<String, dynamic>>()
        .toList();
    if (tags.isEmpty) return null;
    tags.sort(
      (Map<String, dynamic> a, Map<String, dynamic> b) => compareVersions(
        a['name'] as String? ?? '',
        b['name'] as String? ?? '',
      ),
    );
    return tags.last;
  }

  static Future<String?> _commitDate(String sha) async {
    final Object? decoded = await _getJson(
      'https://api.github.com/repos/$ownerRepo/commits/$sha',
    );
    if (decoded is! Map<String, dynamic>) return null;
    final Object? commit = decoded['commit'];
    if (commit is! Map<String, dynamic>) return null;
    final Object? committer = commit['committer'];
    if (committer is! Map<String, dynamic>) return null;
    final Object? date = committer['date'];
    return date is String ? date : null;
  }

  static Future<String> _tagNotes(String tag, String commit) async {
    try {
      final Object? ref = await _getJson(
        'https://api.github.com/repos/$ownerRepo/git/ref/tags/'
        '${Uri.encodeComponent(tag)}',
      );
      if (ref is Map<String, dynamic>) {
        final Object? object = ref['object'];
        if (object is Map<String, dynamic> &&
            object['type'] == 'tag' &&
            object['sha'] is String) {
          final Object? tagObject = await _getJson(
            'https://api.github.com/repos/$ownerRepo/git/tags/'
            '${object['sha']}',
          );
          if (tagObject is Map<String, dynamic> &&
              tagObject['message'] is String) {
            return (tagObject['message'] as String).trim();
          }
        }
      }
    } catch (_) {}
    try {
      final Object? decoded = await _getJson(
        'https://api.github.com/repos/$ownerRepo/commits/$commit',
      );
      if (decoded is Map<String, dynamic>) {
        final Object? body = decoded['commit'];
        if (body is Map<String, dynamic> && body['message'] is String) {
          return (body['message'] as String).trim();
        }
      }
    } catch (_) {}
    return '';
  }

  static Future<AboutInfo?> _fromGitRemote() async {
    Directory? temp;
    try {
      final ProcessResult refs = await GitExec.run(
        <String>['ls-remote', '--tags', '--refs', remoteUrl],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: _gitEnv(),
      ).timeout(const Duration(seconds: 6));
      if (refs.exitCode != 0) return null;

      final List<({String tag, String sha})> entries =
          <({String tag, String sha})>[];
      for (final String line in (refs.stdout as String).split('\n')) {
        final String text = line.trim();
        if (text.isEmpty) continue;
        final int tab = text.indexOf('\t');
        if (tab <= 0) continue;
        final String sha = text.substring(0, tab);
        final String ref = text.substring(tab + 1).trim();
        if (!ref.startsWith('refs/tags/')) continue;
        final String tag = ref.substring('refs/tags/'.length);
        if (tag.isEmpty || tag.endsWith('^{}')) continue;
        entries.add((tag: tag, sha: sha));
      }
      if (entries.isEmpty) return null;
      entries.sort(
        (({String tag, String sha}) a, ({String tag, String sha}) b) =>
            compareVersions(a.tag, b.tag),
      );
      final ({String tag, String sha}) latest = entries.last;

      temp = await Directory.systemTemp.createTemp('commitree_about_');
      await GitExec.run(
        <String>['init', '--bare', temp.path],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final ProcessResult fetch = await GitExec.run(
        <String>[
          '-C',
          temp.path,
          'fetch',
          '--depth=1',
          remoteUrl,
          'refs/tags/${latest.tag}:refs/tags/${latest.tag}',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: _gitEnv(),
      ).timeout(const Duration(seconds: 12));
      if (fetch.exitCode != 0) {
        final ProcessResult retry = await GitExec.run(
          <String>[
            '-C',
            temp.path,
            'fetch',
            '--depth=1',
            remoteUrl,
            latest.tag,
          ],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
          environment: _gitEnv(),
        ).timeout(const Duration(seconds: 12));
        if (retry.exitCode != 0) return null;
      }

      final ProcessResult refInfo = await GitExec.run(
        <String>[
          '-C',
          temp.path,
          'for-each-ref',
          '--format=%(contents)%00%(objectname)%00%(*objectname)',
          'refs/tags/${latest.tag}',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 10));
      if (refInfo.exitCode != 0) return null;
      final List<String> fields = (refInfo.stdout as String).split('\u0000');
      final String notes = fields.isNotEmpty ? fields[0].trim() : '';
      final String objectSha = fields.length > 1 ? fields[1].trim() : '';
      final String peeled = fields.length > 2 ? fields[2].trim() : '';
      final String commit = peeled.isNotEmpty ? peeled : objectSha;
      if (commit.isEmpty) return null;

      final ProcessResult log = await GitExec.run(
        <String>['-C', temp.path, 'log', '-1', '--format=%aI', commit],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 10));
      final String date = log.exitCode == 0
          ? (log.stdout as String).trim()
          : '';
      return AboutInfo(
        commit: commit,
        date: date,
        tag: latest.tag,
        notes: notes,
        remote: true,
      );
    } catch (_) {
      return null;
    } finally {
      if (temp != null) {
        try {
          temp.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  static Map<String, String> _gitEnv() => <String, String>{
    ...Platform.environment,
    'GIT_TERMINAL_PROMPT': '0',
    'GCM_INTERACTIVE': 'never',
  };

  static Future<Object?> _getJson(String url) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'Commitree');
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final String? token =
          Platform.environment['GITHUB_TOKEN'] ??
          Platform.environment['GH_TOKEN'];
      if (token != null && token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final String body = await response.transform(utf8.decoder).join();
      return jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }
}
