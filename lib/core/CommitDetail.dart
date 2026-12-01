import 'dart:convert';
import 'dart:io';

import 'GitExec.dart';

class CommitFileChange {
  final String path;
  final int added;
  final int deleted;

  const CommitFileChange({
    required this.path,
    required this.added,
    required this.deleted,
  });

  bool get isBinary => added < 0 || deleted < 0;
}

class CommitDetail {
  final String hash;
  final String shortHash;
  final String author;
  final String email;
  final DateTime? date;
  final String subject;
  final String body;
  final List<String> tags;

  final List<String> localBranches;

  final List<String> remoteBranches;

  final List<String> containingLocalBranches;
  final List<String> containingRemoteBranches;

  final bool remoteHead;
  final List<CommitFileChange> files;

  const CommitDetail({
    required this.hash,
    required this.shortHash,
    required this.author,
    required this.email,
    required this.date,
    required this.subject,
    required this.body,
    required this.tags,
    required this.localBranches,
    required this.remoteBranches,
    this.containingLocalBranches = const <String>[],
    this.containingRemoteBranches = const <String>[],
    required this.remoteHead,
    required this.files,
  });

  int get filesChanged => files.length;

  int get insertions => files.fold<int>(
    0,
    (int sum, CommitFileChange f) => sum + (f.added > 0 ? f.added : 0),
  );

  int get deletions => files.fold<int>(
    0,
    (int sum, CommitFileChange f) => sum + (f.deleted > 0 ? f.deleted : 0),
  );

  static Future<CommitDetail> load(String root, String hash) async {
    final ProcessResult meta = await GitExec.run(
      <String>[
        '-C',
        root,
        'show',
        '-s',
        '--format=%H%x1f%h%x1f%an%x1f%ae%x1f%aI%x1f%s%x1f%b%x1f%D',
        hash,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (meta.exitCode != 0) {
      throw ProcessException(GitExec.executable, <String>[
        'show',
        hash,
      ], _firstLine(meta));
    }

    final List<String> fields = (meta.stdout as String).split('\u001f');
    String field(int index) => index < fields.length ? fields[index] : '';

    final ProcessResult numstat = await GitExec.run(
      <String>['-C', root, 'show', '--numstat', '--format=', hash],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

    final List<CommitFileChange> files = <CommitFileChange>[];
    if (numstat.exitCode == 0) {
      for (final String line in (numstat.stdout as String).split('\n')) {
        if (line.trim().isEmpty) continue;
        final List<String> parts = line.split('\t');
        if (parts.length < 3) continue;
        files.add(
          CommitFileChange(
            added: int.tryParse(parts[0]) ?? -1,
            deleted: int.tryParse(parts[1]) ?? -1,
            path: parts.sublist(2).join('\t'),
          ),
        );
      }
    }

    final ProcessResult contains = await GitExec.run(
      <String>[
        '-C',
        root,
        'for-each-ref',
        '--contains',
        hash,
        '--format=%(refname)',
        'refs/heads',
        'refs/remotes',
        'refs/tags',
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

    final _Decorations decorations = _parseDecorations(field(7));
    if (contains.exitCode == 0) {
      _mergeContaining(decorations, (contains.stdout as String).split('\n'));
    }

    return CommitDetail(
      hash: field(0),
      shortHash: field(1),
      author: field(2),
      email: field(3),
      date: DateTime.tryParse(field(4))?.toLocal(),
      subject: field(5),
      body: field(6).trim(),
      tags: decorations.tags,
      localBranches: decorations.localBranches,
      remoteBranches: decorations.remoteBranches,
      containingLocalBranches: decorations.containingLocal,
      containingRemoteBranches: decorations.containingRemote,
      remoteHead: decorations.remoteHead,
      files: files,
    );
  }

  static void _mergeContaining(_Decorations target, List<String> refNames) {
    for (final String raw in refNames) {
      final String name = raw.trim();
      if (name.isEmpty) continue;
      if (name.startsWith('refs/heads/')) {
        final String branch = name.substring('refs/heads/'.length);
        if (branch.isEmpty) continue;
        if (target.localBranches.contains(branch) ||
            target.containingLocal.contains(branch)) {
          continue;
        }
        target.containingLocal.add(branch);
      } else if (name.startsWith('refs/remotes/')) {
        final String branch = name.substring('refs/remotes/'.length);
        if (branch.isEmpty) continue;
        if (branch.endsWith('/HEAD')) {
          target.remoteHead = true;
          continue;
        }
        if (target.remoteBranches.contains(branch) ||
            target.containingRemote.contains(branch)) {
          continue;
        }
        target.containingRemote.add(branch);
      } else if (name.startsWith('refs/tags/')) {
        final String tag = name.substring('refs/tags/'.length);
        if (tag.isNotEmpty && !target.tags.contains(tag)) {
          target.tags.add(tag);
        }
      }
    }
  }

  static String _firstLine(ProcessResult result) {
    final String text = '${result.stderr}'.trim().isNotEmpty
        ? '${result.stderr}'.trim()
        : '${result.stdout}'.trim();
    if (text.isEmpty) return 'git show failed';
    return text.split('\n').first.trim();
  }

  static _Decorations _parseDecorations(String decorated) {
    final List<String> tags = <String>[];
    final List<String> local = <String>[];
    final List<String> remote = <String>[];
    bool remoteHead = false;

    for (final String rawPart in decorated.split(',')) {
      final String part = rawPart.trim();
      if (part.isEmpty) continue;
      if (part.startsWith('tag: ')) {
        final String tag = part.substring(5).trim();
        if (tag.isNotEmpty && !tags.contains(tag)) tags.add(tag);
        continue;
      }
      String name = part;
      if (name.startsWith('HEAD -> ')) {
        name = name.substring(8).trim();
      } else if (name == 'HEAD') {
        continue;
      }
      if (name.isEmpty) continue;
      if (name.contains('/')) {
        if (name.endsWith('/HEAD')) {
          remoteHead = true;
          continue;
        }
        if (!remote.contains(name)) remote.add(name);
      } else if (!local.contains(name)) {
        local.add(name);
      }
    }

    return _Decorations(
      tags: tags,
      localBranches: local,
      remoteBranches: remote,
      remoteHead: remoteHead,
    );
  }
}

class _Decorations {
  final List<String> tags;
  final List<String> localBranches;
  final List<String> remoteBranches;
  final List<String> containingLocal = <String>[];
  final List<String> containingRemote = <String>[];
  bool remoteHead;

  _Decorations({
    required this.tags,
    required this.localBranches,
    required this.remoteBranches,
    required this.remoteHead,
  });
}
