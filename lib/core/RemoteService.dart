import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../dialogs/AddRemoteDialog.dart';
import '../dialogs/CloneCredentialsDialog.dart';
import 'AppPopup.dart';
import 'Localization.dart';
import 'CloneService.dart';
import 'PushSettings.dart';
import 'RemoteOperationProgress.dart';
import 'RepoWatcher.dart';
import 'GitExec.dart';

class RemoteService {
  RemoteService._();

  static String? _current;

  static String? get current => _current;

  static void select(String name) => _current = name;

  static Future<ProcessResult> _git(
    List<String> args, {
    Map<String, String>? env,
  }) {
    Future<ProcessResult> run() => GitExec.run(
      args,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
      environment: env == null
          ? null
          : <String, String>{
              ...Platform.environment,
              'GIT_TERMINAL_PROMPT': '0',
              'GCM_INTERACTIVE': 'never',
              ...env,
            },
    );
    final String? label = _progressLabel(args);
    return label == null ? run() : RemoteOperationProgress.run(label, run);
  }

  static String? _progressLabel(List<String> args) {
    for (final String arg in args) {
      switch (arg) {
        case 'fetch':
          return 'Fetching…';
        case 'pull':
          return 'Pulling…';
        case 'push':
          return 'Pushing…';
        case 'clone':
          return 'Cloning…';
        case 'ls-remote':
          return 'Checking remote…';
      }
    }
    return null;
  }

  static Future<List<String>> list() async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return const <String>[];
    try {
      final ProcessResult result = await _git(<String>['-C', root, 'remote']);
      if (result.exitCode != 0) return const <String>[];
      return (result.stdout as String)
          .split('\n')
          .map((String line) => line.trim())
          .where((String line) => line.isNotEmpty)
          .toList();
    } on ProcessException {
      return const <String>[];
    }
  }

  static Future<String?> primary() async {
    final List<String> remotes = await list();
    if (remotes.isEmpty) {
      _current = null;
      return null;
    }
    if (_current != null && remotes.contains(_current)) return _current;
    _current = remotes.first;
    return _current;
  }

  static Future<RemoteProbe> probeBranches(String url) async {
    try {
      final ProcessResult result = await _git(<String>[
        'ls-remote',
        '--heads',
        '--',
        url,
      ]);
      if (result.exitCode != 0) {
        return RemoteProbe(
          branches: const <String>[],
          error: CloneService.redactCloneOutput(CloneService.firstLine(result)),
          authFailed: CloneService.isAuthenticationFailure(
            '${result.stderr}${result.stdout}',
          ),
        );
      }
      return RemoteProbe(branches: _parseBranches(result.stdout as String));
    } on ProcessException {
      return const RemoteProbe(
        branches: <String>[],
        error: 'Git is not available',
      );
    }
  }

  static List<String> _parseBranches(String output) {
    final List<String> branches = <String>[];
    for (final String line in output.split('\n')) {
      final String text = line.trim();
      if (text.isEmpty) continue;
      final int tab = text.indexOf('\t');
      if (tab == -1) continue;
      final String ref = text.substring(tab + 1).trim();
      if (!ref.startsWith('refs/heads/')) continue;
      final String name = ref.substring('refs/heads/'.length);
      if (name.isNotEmpty && !branches.contains(name)) branches.add(name);
    }
    branches.sort();
    return branches;
  }

  static Future<void> addRemote(BuildContext context) async {
    if (RepoWatcher.instance.rootPath == null) {
      AppPopup.error(context, 'Open a repository first');
      return;
    }
    final List<String> existing = await list();
    if (!context.mounted) return;
    final AddRemoteRequest? request = await AddRemoteDialog.show(
      context,
      existingRemotes: existing,
    );
    if (request == null || !context.mounted) return;
    await _applyAdd(context, request: request, existingRemotes: existing);
  }

  static Future<void> _applyAdd(
    BuildContext context, {
    required AddRemoteRequest request,
    required List<String> existingRemotes,
  }) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (existingRemotes.contains(request.name)) {
      AppPopup.error(context, 'Remote "${request.name}" already exists');
      return;
    }

    try {
      final ProcessResult add = await _git(<String>[
        '-C',
        root,
        'remote',
        'add',
        request.name,
        request.url,
      ]);
      if (add.exitCode != 0) {
        if (!context.mounted) return;
        AppPopup.error(
          context,
          CloneService.redactCloneOutput(CloneService.firstLine(add)),
          title: LocalizationService.instance.t('Unable to add remote'),
        );
        return;
      }

      if (request.branches.isNotEmpty) {
        await _git(<String>[
          '-C',
          root,
          'remote',
          'set-branches',
          request.name,
          ...request.branches,
        ]);
      }

      final String? fetchError = await _fetchWithAuth(
        root: root,
        remote: request.name,
        cleanUrl: request.url,
        credentials: request.credentials,
        allTags: request.allTags,
      );
      if (!context.mounted) return;

      _current = request.name;
      RepoWatcher.instance.refresh();
      if (fetchError != null) {
        AppPopup.warning(
          context,
          'Remote "${request.name}" was added, but the first fetch failed://n'
          '$fetchError\n\nYou can retry with Fetch from the Remote menu.',
          title: LocalizationService.instance.t('Fetch failed'),
        );
        return;
      }
      AppPopup.info(
        context,
        request.branches.isEmpty
            ? 'Added ${request.name} and fetched all branches'
            : 'Added ${request.name} and fetched '
                  '${request.branches.length} branch(es)',
      );
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<String?> _fetchWithAuth({
    required String root,
    required String remote,
    required String cleanUrl,
    required bool allTags,
    CloneCredentials? credentials,
  }) async {
    Future<ProcessResult> run() =>
        _git(<String>['-C', root, 'fetch', if (allTags) '--tags', remote]);

    ProcessResult result;
    if (credentials != null) {
      final String? authUrl = CloneService.authenticatedUrl(
        cleanUrl,
        credentials,
      );
      if (authUrl != null) {
        await _git(<String>['-C', root, 'remote', 'set-url', remote, authUrl]);
      }
      result = await run();
      await _git(<String>['-C', root, 'remote', 'set-url', remote, cleanUrl]);
      return result.exitCode == 0
          ? null
          : CloneService.redactCloneOutput(CloneService.firstLine(result));
    }

    result = await run();
    return result.exitCode == 0
        ? null
        : CloneService.redactCloneOutput(CloneService.firstLine(result));
  }

  static Future<void> fetch(BuildContext context, String remote) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    try {
      final ProcessResult first = await _git(<String>[
        '-C',
        root,
        'fetch',
        remote,
      ]);
      if (first.exitCode == 0) {
        RepoWatcher.instance.refresh();
        if (context.mounted) AppPopup.info(context, 'Fetched $remote');
        return;
      }

      final String output = '${first.stderr}${first.stdout}';
      if (!CloneService.isAuthenticationFailure(output)) {
        if (context.mounted) {
          AppPopup.error(
            context,
            CloneService.redactCloneOutput(CloneService.firstLine(first)),
            title: LocalizationService.instance.t('Fetch failed'),
          );
        }
        return;
      }

      final String? url = await _remoteUrl(root, remote);
      if (!context.mounted) return;
      if (url == null) {
        AppPopup.error(context, 'Unable to read the URL of $remote');
        return;
      }
      final CloneCredentials? credentials = await showCloneCredentialsDialog(
        context,
        url: url,
      );
      if (credentials == null || !context.mounted) return;

      final String? authUrl = CloneService.authenticatedUrl(url, credentials);
      if (authUrl == null) return;
      await _git(<String>['-C', root, 'remote', 'set-url', remote, authUrl]);
      final ProcessResult retry = await _git(<String>[
        '-C',
        root,
        'fetch',
        remote,
      ]);
      await _git(<String>['-C', root, 'remote', 'set-url', remote, url]);
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (retry.exitCode != 0) {
        AppPopup.error(
          context,
          CloneService.redactCloneOutput(CloneService.firstLine(retry)),
          title: LocalizationService.instance.t('Fetch failed'),
        );
        return;
      }
      AppPopup.info(context, 'Fetched $remote');
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<String?> _remoteUrl(String root, String remote) async {
    final ProcessResult result = await _git(<String>[
      '-C',
      root,
      'remote',
      'get-url',
      remote,
    ]);
    if (result.exitCode != 0) return null;
    final String url = (result.stdout as String).trim();
    return url.isEmpty ? null : url;
  }

  static Future<void> pull(BuildContext context) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final String? remote = await primary();
    if (!context.mounted) return;
    if (remote == null) {
      AppPopup.error(context, 'No remote configured');
      return;
    }

    try {
      ProcessResult result = await _git(<String>[
        '-C',
        root,
        'pull',
        '--no-rebase',
      ]);
      String output = '${result.stderr}${result.stdout}';

      if (result.exitCode != 0 &&
          CloneService.isAuthenticationFailure(output)) {
        final String? url = await _remoteUrl(root, remote);
        if (!context.mounted) return;
        if (url == null) {
          AppPopup.error(context, 'Unable to read the URL of $remote');
          return;
        }
        final CloneCredentials? credentials = await showCloneCredentialsDialog(
          context,
          url: url,
        );
        if (credentials == null || !context.mounted) return;
        final String? authUrl = CloneService.authenticatedUrl(url, credentials);
        if (authUrl == null) return;
        await _git(<String>['-C', root, 'remote', 'set-url', remote, authUrl]);
        result = await _git(<String>['-C', root, 'pull', '--no-rebase']);
        await _git(<String>['-C', root, 'remote', 'set-url', remote, url]);
        output = '${result.stderr}${result.stdout}';
      }

      if (result.exitCode != 0) {
        final String lower = output.toLowerCase();
        final bool noUpstream =
            lower.contains('no tracking information') ||
            lower.contains('no upstream') ||
            lower.contains('not currently on a branch');
        if (noUpstream) {
          final String? branch = await _currentBranch(root);
          if (branch != null) {
            result = await _git(<String>[
              '-C',
              root,
              'pull',
              '--no-rebase',
              remote,
              branch,
            ]);
          }
        }
      }

      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (result.exitCode == 0) {
        AppPopup.info(context, 'Pulled from $remote');
        return;
      }

      final List<String> conflicts = await _conflictedPaths(root);
      if (!context.mounted) return;
      if (conflicts.isNotEmpty) {
        AppPopup.warning(
          context,
          'Pull stopped by conflicts in:\n${conflicts.take(6).join('\n')}'
          '${conflicts.length > 6 ? '\n...' : ''}\n\n'
          'Resolve them in the Staging tab, then commit the merge.',
          title: LocalizationService.instance.t('Pull conflicts'),
        );
        return;
      }
      AppPopup.error(
        context,
        CloneService.redactCloneOutput(CloneService.firstLine(result)),
        title: LocalizationService.instance.t('Pull failed'),
      );
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<String?> _currentBranch(String root) async {
    final ProcessResult result = await _git(<String>[
      '-C',
      root,
      'symbolic-ref',
      '--short',
      '-q',
      'HEAD',
    ]);
    if (result.exitCode != 0) return null;
    final String name = (result.stdout as String).trim();
    return name.isEmpty ? null : name;
  }

  static Future<List<String>> _conflictedPaths(String root) async {
    final ProcessResult result = await _git(<String>[
      '-C',
      root,
      'diff',
      '--name-only',
      '--diff-filter=U',
    ]);
    if (result.exitCode != 0) return const <String>[];
    return (result.stdout as String)
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
  }

  static Future<void> fetchDefault(BuildContext context) async {
    final String? remote = await primary();
    if (!context.mounted) return;
    if (remote == null) {
      AppPopup.error(context, 'No remote configured');
      return;
    }
    await fetch(context, remote);
  }

  static Future<void> push(BuildContext context) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final String? remote = await primary();
    if (!context.mounted) return;
    if (remote == null) {
      AppPopup.error(context, 'No remote configured');
      return;
    }
    try {
      final ProcessResult first = await _git(<String>[
        '-C',
        root,
        ...await PushSettings.pushArgs(root),
      ]);
      if (first.exitCode == 0) {
        RepoWatcher.instance.refresh();
        if (context.mounted) AppPopup.info(context, 'Pushed to $remote');
        return;
      }
      final String text = '${first.stderr}${first.stdout}'.toLowerCase();
      if (!text.contains('no upstream') && !text.contains('set-upstream')) {
        if (context.mounted) {
          AppPopup.error(
            context,
            CloneService.redactCloneOutput(CloneService.firstLine(first)),
            title: LocalizationService.instance.t('Push failed'),
          );
        }
        return;
      }
      final ProcessResult retry = await _git(<String>[
        '-C',
        root,
        'push',
        '-u',
        remote,
        'HEAD',
      ]);
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (retry.exitCode != 0) {
        AppPopup.error(
          context,
          CloneService.redactCloneOutput(CloneService.firstLine(retry)),
          title: LocalizationService.instance.t('Push failed'),
        );
        return;
      }
      AppPopup.info(context, 'Pushed to $remote');
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<void> forcePush(BuildContext context) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final String? remote = await primary();
    if (!context.mounted) return;
    if (remote == null) {
      AppPopup.error(context, 'No remote configured');
      return;
    }
    final String branch = await _currentBranch(root) ?? 'HEAD';
    if (!context.mounted) return;

    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Force push'),
      message:
          'Force push "$branch" to "$remote"?\n\n'
          'Uses --force-with-lease: it refuses when the remote has commits you '
          'have not fetched yet.\n\n'
          'Remote history will be overwritten by your local branch.',
      confirmLabel: LocalizationService.instance.t('Force push'),
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    try {
      ProcessResult result = await _git(<String>[
        '-C',
        root,
        'push',
        '--force-with-lease',
      ]);
      final String text = '${result.stderr}${result.stdout}'.toLowerCase();
      final bool noUpstream =
          text.contains('no upstream') || text.contains('set-upstream');
      if (result.exitCode != 0 && noUpstream) {
        result = await _git(<String>[
          '-C',
          root,
          'push',
          '--force-with-lease',
          '-u',
          remote,
          'HEAD',
        ]);
      }
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (result.exitCode != 0) {
        final String output = '${result.stderr}${result.stdout}'.toLowerCase();
        final String hint = output.contains('stale info')
            ? '\n\nThe remote has commits you have not fetched — pull first, '
                  'then force push again.'
            : '';
        AppPopup.error(
          context,
          '${CloneService.redactCloneOutput(CloneService.firstLine(result))}$hint',
          title: LocalizationService.instance.t('Force push failed'),
        );
        return;
      }
      AppPopup.info(context, 'Force pushed $branch to $remote');
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<void> syncTags(BuildContext context) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final String? remote = await primary();
    if (!context.mounted) return;
    if (remote == null) {
      AppPopup.error(context, 'No remote configured');
      return;
    }

    final int? direction = await AppPopup.choice(
      context,
      title: LocalizationService.instance.t('Sync tags'),
      message: LocalizationService.instance.t(
        'Which direction do you want to sync tags with {remote}?',
        <String, Object?>{'remote': remote},
      ),
      options: <String>[
        LocalizationService.instance.t('Push local tags to {remote}', <String, Object?>{'remote': remote}),
        LocalizationService.instance.t('Fetch tags from {remote}', <String, Object?>{'remote': remote}),
      ],
    );
    if (!context.mounted || direction == null) return;
    final bool pushing = direction == 0;

    try {
      final ProcessResult result = await _git(
        pushing
            ? <String>['-C', root, 'push', remote, '--tags']
            : <String>['-C', root, 'fetch', '--tags', remote],
      );
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;

      if (result.exitCode != 0) {
        if (pushing) {
          final String output = '${result.stderr}${result.stdout}'
              .toLowerCase();
          if (output.contains('already exists') ||
              output.contains('rejected')) {
            AppPopup.warning(
              context,
              'Some tags exist on $remote at a different commit and were not '
              'updated.\n\nDelete them on the remote (or locally) and retry if '
              'you really want to replace them.',
              title: LocalizationService.instance.t('Tags not updated'),
            );
            return;
          }
          AppPopup.error(
            context,
            CloneService.redactCloneOutput(CloneService.firstLine(result)),
            title: LocalizationService.instance.t('Push tags failed'),
          );
        } else {
          AppPopup.error(
            context,
            CloneService.redactCloneOutput(CloneService.firstLine(result)),
            title: LocalizationService.instance.t('Fetch tags failed'),
          );
        }
        return;
      }
      AppPopup.info(
        context,
        pushing ? 'Pushed tags to $remote' : 'Fetched tags from $remote',
      );
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<void> rename(
    BuildContext context, {
    required String from,
    required String to,
  }) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    if (from == to || to.trim().isEmpty) return;
    try {
      final ProcessResult result = await _git(<String>[
        '-C',
        root,
        'remote',
        'rename',
        from,
        to,
      ]);
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(
          context,
          CloneService.redactCloneOutput(CloneService.firstLine(result)),
          title: LocalizationService.instance.t('Rename failed'),
        );
        return;
      }
      if (_current == from) _current = to;
      AppPopup.info(context, 'Renamed $from to $to');
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }

  static Future<void> remove(BuildContext context, String name) async {
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null) return;
    final bool confirmed = await AppPopup.confirm(
      context,
      title: LocalizationService.instance.t('Remove remote'),
      message:
          'Remove remote "$name" from this repository?\n\n'
          'Only the local remote configuration and its remote-tracking '
          'branches are removed; the server is not touched.',
      confirmLabel: LocalizationService.instance.t('Remove'),
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final ProcessResult result = await _git(<String>[
        '-C',
        root,
        'remote',
        'remove',
        name,
      ]);
      RepoWatcher.instance.refresh();
      if (!context.mounted) return;
      if (result.exitCode != 0) {
        AppPopup.error(
          context,
          CloneService.redactCloneOutput(CloneService.firstLine(result)),
          title: LocalizationService.instance.t('Remove failed'),
        );
        return;
      }
      if (_current == name) _current = null;
      AppPopup.info(context, 'Removed $name');
    } on ProcessException {
      if (context.mounted) AppPopup.error(context, 'Git is not available');
    }
  }
}

class RemoteProbe {
  const RemoteProbe({
    required this.branches,
    this.error,
    this.authFailed = false,
  });

  final List<String> branches;
  final String? error;
  final bool authFailed;
}
