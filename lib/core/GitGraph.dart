import 'dart:convert';
import 'dart:io';

import 'GitExec.dart';

class GitGraphNode {
  final String hash;
  final String shortHash;
  final List<String> parents;
  final List<String> refs;

  final List<String> remoteRefs;

  final List<String> tags;
  final bool isHead;
  final bool remoteHead;
  final bool pushed;
  final String author;
  final String date;
  final String subject;
  final int row;
  final int lane;

  const GitGraphNode({
    required this.hash,
    required this.shortHash,
    required this.parents,
    required this.refs,
    this.remoteRefs = const <String>[],
    this.tags = const <String>[],
    required this.isHead,
    required this.remoteHead,
    required this.pushed,
    required this.author,
    required this.date,
    required this.subject,
    required this.row,
    required this.lane,
  });

  bool get isMerge => parents.length > 1;
  bool get isRoot => parents.isEmpty;

  List<String> get displayRefs => refs.isNotEmpty ? refs : remoteRefs;
}

class GitGraphPalette {
  GitGraphPalette._();

  static const List<int> argb = <int>[
    0xFF2EA043,
    0xFF408BF1,
    0xFFA371F7,
    0xFFD29922,
    0xFFDB61A2,
    0xFF1F9C93,
    0xFFE0603E,
    0xFF5865C8,
  ];

  static int at(int index) => argb[index % argb.length];
}

class GitGraphData {
  final List<GitGraphNode> nodes;
  final int laneCount;
  final String? error;

  final Map<String, int> colorByHash;

  const GitGraphData({
    required this.nodes,
    required this.laneCount,
    this.error,
    this.colorByHash = const <String, int>{},
  });

  bool get isEmpty => nodes.isEmpty;

  int colorOf(String hash) => colorByHash[hash] ?? 0;
}

class GitGraphLoader {
  static const int maxCommits = 1000;

  GitGraphLoader._();

  static Future<GitGraphData> load(String root) async {
    try {
      final ProcessResult result = await GitExec.run(
        <String>[
          '-C',
          root,
          'log',
          '--all',
          '--topo-order',
          '--date=format:%Y-%m-%d',
          '-n',
          '$maxCommits',
          '-z',
          '--pretty=format:%H%x1f%P%x1f%D%x1f%an%x1f%ad%x1f%s',
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

      if (result.exitCode != 0) {
        final String message = _firstLine(result);
        final String lower = message.toLowerCase();
        final bool noCommits =
            lower.contains('does not have any commits') ||
            lower.contains('bad default revision') ||
            lower.contains('unknown revision');
        return GitGraphData(
          nodes: const <GitGraphNode>[],
          laneCount: 0,
          error: noCommits ? null : message,
        );
      }

      return _parseAndLayout(result.stdout as String);
    } on ProcessException {
      return const GitGraphData(
        nodes: <GitGraphNode>[],
        laneCount: 0,
        error: 'Git is not available',
      );
    }
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  static GitGraphData _parseAndLayout(String output) {
    final List<_RawCommit> raw = <_RawCommit>[];
    for (final String record in output.split('\u0000')) {
      final String text = record.trimLeft();
      if (text.isEmpty) continue;
      final List<String> parts = text.split('\u001f');
      if (parts.length < 6) continue;
      raw.add(
        _RawCommit(
          hash: parts[0],
          parents: parts[1].isEmpty ? const <String>[] : parts[1].split(' '),
          decorated: parts[2],
          author: parts[3],
          date: parts[4],
          subject: parts[5],
        ),
      );
    }

    final List<String?> lanes = <String?>[];
    final List<GitGraphNode> nodes = <GitGraphNode>[];

    for (int row = 0; row < raw.length; row++) {
      final _RawCommit commit = raw[row];
      int lane = lanes.indexOf(commit.hash);
      if (lane == -1) {
        lane = lanes.indexOf(null);
        if (lane == -1) {
          lanes.add(null);
          lane = lanes.length - 1;
        }
      }

      if (commit.parents.isEmpty) {
        lanes[lane] = null;
      } else {
        lanes[lane] = commit.parents.first;
        for (int i = 1; i < commit.parents.length; i++) {
          final String parent = commit.parents[i];
          if (lanes.contains(parent)) continue;
          int free = lanes.indexOf(null);
          if (free == -1) {
            lanes.add(null);
            free = lanes.length - 1;
          }
          lanes[free] = parent;
        }
      }

      final _Refs parsed = _parseRefs(commit.decorated);
      nodes.add(
        GitGraphNode(
          hash: commit.hash,
          shortHash: commit.hash.length > 7
              ? commit.hash.substring(0, 7)
              : commit.hash,
          parents: commit.parents,
          refs: parsed.labels,
          remoteRefs: parsed.remoteLabels,
          tags: parsed.tags,
          isHead: parsed.isHead,
          remoteHead: parsed.remoteHead,
          pushed: parsed.pushed,
          author: commit.author,
          date: commit.date,
          subject: commit.subject,
          row: row,
          lane: lane,
        ),
      );
    }

    int laneCount = 0;
    for (final GitGraphNode node in nodes) {
      if (node.lane + 1 > laneCount) laneCount = node.lane + 1;
    }

    final Map<String, int> colorByHash = _assignColors(nodes);
    return GitGraphData(
      nodes: nodes,
      laneCount: laneCount,
      colorByHash: colorByHash,
    );
  }

  static const int paletteSize = 8;

  static int branchColorIndex(String key) {
    int hash = 0x811c9dc5;
    for (int i = 0; i < key.length; i++) {
      hash ^= key.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 1 + (hash.abs() % (paletteSize - 1));
  }

  static Map<String, int> _assignColors(List<GitGraphNode> nodes) {
    final Map<String, GitGraphNode> byHash = <String, GitGraphNode>{
      for (final GitGraphNode node in nodes) node.hash: node,
    };
    final Map<String, List<String>> children = <String, List<String>>{};
    for (final GitGraphNode node in nodes) {
      if (node.parents.isEmpty) continue;
      children.putIfAbsent(node.parents.first, () => <String>[]).add(node.hash);
    }

    final Map<String, int> colors = <String, int>{};
    final bool hasDefaultBranch = nodes.any(
      (GitGraphNode n) =>
          n.refs.any((String ref) => ref == 'main' || ref == 'master'),
    );

    int colorOfBranch(String name) =>
        (name == 'main' || name == 'master') ? 0 : _stableColor(name);

    String branchNameOf(GitGraphNode node) => node.refs.firstWhere(
      (String ref) => ref == 'main' || ref == 'master',
      orElse: () => node.refs.first,
    );

    final List<GitGraphNode> tips = nodes
        .where((GitGraphNode n) => n.refs.isNotEmpty)
        .toList();
    int rank(GitGraphNode n) {
      if (n.refs.any((String r) => r == 'main' || r == 'master')) return 0;
      return 1;
    }

    tips.sort((GitGraphNode a, GitGraphNode b) {
      final int byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return a.refs.first.compareTo(b.refs.first);
    });

    for (final GitGraphNode tip in tips) {
      final int color = colorOfBranch(branchNameOf(tip));
      String? cursor = tip.hash;
      final Set<String> seen = <String>{};
      while (cursor != null && seen.add(cursor)) {
        if (colors.containsKey(cursor)) break;
        colors[cursor] = color;
        final GitGraphNode? node = byHash[cursor];
        if (node == null || node.parents.isEmpty) break;
        final String first = node.parents.first;
        if (!byHash.containsKey(first)) break;
        cursor = first;
      }
    }

    int primaryColor = 0;
    if (!hasDefaultBranch) {
      int? headColor;
      for (final GitGraphNode node in nodes) {
        if (node.isHead == true && colors.containsKey(node.hash)) {
          headColor = colors[node.hash];
          break;
        }
      }
      primaryColor =
          headColor ?? (colors.values.isNotEmpty ? colors.values.first : 0);
    }

    int resolve(String hash, Set<String> stack) {
      final int? known = colors[hash];
      if (known != null) return known;
      if (!stack.add(hash)) return primaryColor;
      final List<String> kids = children[hash] ?? const <String>[];
      final int result = kids.length == 1
          ? resolve(kids.first, stack)
          : primaryColor;
      colors[hash] = result;
      stack.remove(hash);
      return result;
    }

    for (final GitGraphNode node in nodes) {
      resolve(node.hash, <String>{});
    }

    return colors;
  }

  static int _stableColor(String key) => branchColorIndex(key);

  static _Refs _parseRefs(String decorated) {
    if (decorated.trim().isEmpty) {
      return const _Refs(
        labels: <String>[],
        remoteLabels: <String>[],
        tags: <String>[],
        isHead: false,
        remoteHead: false,
        pushed: false,
      );
    }
    final List<String> labels = <String>[];
    final List<String> remoteLabels = <String>[];
    final List<String> tags = <String>[];
    bool isHead = false;
    bool remoteHead = false;
    bool pushed = false;
    for (final String part in decorated.split(',')) {
      final String ref = part.trim();
      if (ref.isEmpty) continue;
      if (ref.startsWith('HEAD -> ')) {
        isHead = true;
        final String branch = ref.substring(8).trim();
        if (branch.isNotEmpty &&
            !branch.contains('/') &&
            !labels.contains(branch)) {
          labels.add(branch);
        }
      } else if (ref == 'HEAD') {
        isHead = true;
      } else if (ref.contains('/')) {
        pushed = true;
        if (ref == 'origin/HEAD' || ref.endsWith('/HEAD')) {
          remoteHead = true;
        } else if (!remoteLabels.contains(ref)) {
          remoteLabels.add(ref);
        }
      } else if (ref.startsWith('tag: ')) {
        final String tag = ref.substring(5).trim();
        if (tag.isNotEmpty && !tags.contains(tag)) tags.add(tag);
      } else {
        if (!labels.contains(ref)) labels.add(ref);
      }
    }
    return _Refs(
      labels: labels,
      remoteLabels: remoteLabels,
      tags: tags,
      isHead: isHead,
      remoteHead: remoteHead,
      pushed: pushed,
    );
  }
}

class _Refs {
  final List<String> labels;
  final List<String> remoteLabels;
  final List<String> tags;
  final bool isHead;
  final bool remoteHead;
  final bool pushed;

  const _Refs({
    required this.labels,
    required this.remoteLabels,
    required this.tags,
    required this.isHead,
    required this.remoteHead,
    required this.pushed,
  });
}

class _RawCommit {
  final String hash;
  final List<String> parents;
  final String decorated;
  final String author;
  final String date;
  final String subject;

  const _RawCommit({
    required this.hash,
    required this.parents,
    required this.decorated,
    required this.author,
    required this.date,
    required this.subject,
  });
}
