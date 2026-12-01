import 'dart:math' as math;

import 'GitGraph.dart';

class GraphPoint {
  final double x;
  final double y;

  const GraphPoint(this.x, this.y);
}

class GitTreeEdge {
  final String parentHash;
  final String childHash;

  const GitTreeEdge({required this.parentHash, required this.childHash});
}

class GitTreeLayout {
  final Map<String, GraphPoint> positions;
  final List<GitTreeEdge> edges;
  final List<GitTreeEdge> crossEdges;
  final double width;
  final double height;

  final Map<String, int> colorByHash;

  final Map<String, int> colorByBranch;

  const GitTreeLayout({
    required this.positions,
    required this.edges,
    required this.crossEdges,
    required this.width,
    required this.height,
    this.colorByHash = const <String, int>{},
    this.colorByBranch = const <String, int>{},
  });

  int colorOf(String hash) => colorByHash[hash] ?? 0;

  int? branchColorOf(String branch) => colorByBranch[branch];

  static const double nodeRadius = 14;
  static const double badgeHeight = 15;
  static const double badgeFontSize = 9;
  static const double cloudBoxSize = 15;
  static const double tagIconSize = 9;
  static const double tagIconGap = 3;

  static const int maxBadgeChars = 26;

  static String badgeLabel(String ref) => ref.length <= maxBadgeChars
      ? ref
      : '${ref.substring(0, maxBadgeChars - 1)}…';

  static double estimateBadgeWidth(String text) {
    double width = 0;
    for (final int rune in text.runes) {
      width += rune > 0x2E7F ? badgeFontSize : badgeFontSize * 0.56;
    }
    return width + 10;
  }

  static GitTreeLayout compute(
    GitGraphData data, {
    double levelHeight = 56,
    double laneSpacing = 110,
    double padding = 72,
    double Function(String text)? badgeWidth,
  }) {
    if (data.nodes.isEmpty) {
      return const GitTreeLayout(
        positions: <String, GraphPoint>{},
        edges: <GitTreeEdge>[],
        crossEdges: <GitTreeEdge>[],
        width: 0,
        height: 0,
      );
    }

    final children = <String, List<String>>{};
    final extraParents = <String, List<String>>{};

    for (final GitGraphNode node in data.nodes) {
      if (node.parents.isEmpty) continue;
      children.putIfAbsent(node.parents.first, () => <String>[]).add(node.hash);
      if (node.parents.length > 1) {
        extraParents[node.hash] = node.parents.skip(1).toList();
      }
    }

    final Set<String> nodeHashes = <String>{
      for (final GitGraphNode node in data.nodes) node.hash,
    };
    final Map<String, GitGraphNode> byHash = <String, GitGraphNode>{
      for (final GitGraphNode node in data.nodes) node.hash: node,
    };

    final Map<String, int> childCount = <String, int>{};
    for (final GitGraphNode node in data.nodes) {
      for (final String parent in node.parents) {
        childCount[parent] = (childCount[parent] ?? 0) + 1;
      }
    }

    final Map<String, int> depthOf = <String, int>{};
    final Set<String> resolving = <String>{};
    int depthOfHash(String hash) {
      final int? cached = depthOf[hash];
      if (cached != null) return cached;
      if (!nodeHashes.contains(hash)) return -1;
      if (!resolving.add(hash)) return 0;
      int depth = 0;
      final GitGraphNode? node = byHash[hash];
      if (node != null) {
        for (final String parent in node.parents) {
          if (!nodeHashes.contains(parent)) continue;
          final int pd = depthOfHash(parent);
          if (pd + 1 > depth) depth = pd + 1;
        }
      }
      resolving.remove(hash);
      depthOf[hash] = depth;
      return depth;
    }

    for (final GitGraphNode node in data.nodes) {
      depthOfHash(node.hash);
    }

    final Map<String, int> laneOf = <String, int>{};
    final Set<int> usedLanes = <int>{};
    int nextLane = 0;

    final Map<int, int> laneColor = <int, int>{};
    final Map<String, int> branchColor = <String, int>{};
    final Set<int> usedColors = <int>{};

    int allocateColor(String key) {
      final int preferred = GitGraphLoader.branchColorIndex(key);
      if (!usedColors.contains(preferred)) {
        usedColors.add(preferred);
        return preferred;
      }
      for (int i = 1; i < GitGraphLoader.paletteSize; i++) {
        if (!usedColors.contains(i)) {
          usedColors.add(i);
          return i;
        }
      }
      return preferred;
    }

    int allocateNear(int anchor) {
      if (!usedLanes.contains(anchor)) {
        usedLanes.add(anchor);
        return anchor;
      }
      for (int d = 1; d < 256; d++) {
        if (!usedLanes.contains(anchor + d)) {
          usedLanes.add(anchor + d);
          return anchor + d;
        }
        if (!usedLanes.contains(anchor - d)) {
          usedLanes.add(anchor - d);
          return anchor - d;
        }
      }
      final int fallback = nextLane++;
      usedLanes.add(fallback);
      return fallback;
    }

    List<String> claimChain(String start, {bool stopAtFork = false}) {
      final List<String> chain = <String>[];
      final Set<String> seen = <String>{};
      String? cursor = start;
      while (cursor != null &&
          nodeHashes.contains(cursor) &&
          !laneOf.containsKey(cursor) &&
          seen.add(cursor)) {
        if (stopAtFork && chain.isNotEmpty && (childCount[cursor] ?? 0) > 1) {
          break;
        }
        chain.add(cursor);
        final GitGraphNode? node = byHash[cursor];
        if (node == null || node.parents.isEmpty) break;
        final String first = node.parents.first;
        if (!nodeHashes.contains(first)) break;
        cursor = first;
      }
      return chain;
    }

    int forkAnchor(List<String> chain) {
      final GitGraphNode? tail = byHash[chain.last];
      if (tail != null && tail.parents.isNotEmpty) {
        final int? lane = laneOf[tail.parents.first];
        if (lane != null) return lane;
      }
      return 0;
    }

    final List<GitGraphNode> tips = <GitGraphNode>[
      for (final GitGraphNode node in data.nodes)
        if (node.refs.isNotEmpty) node,
    ];
    int tipRank(GitGraphNode node) =>
        node.refs.any((String ref) => ref == 'main' || ref == 'master') ? 0 : 1;
    tips.sort((GitGraphNode a, GitGraphNode b) {
      final int rank = tipRank(a).compareTo(tipRank(b));
      if (rank != 0) return rank;
      return a.refs.first.compareTo(b.refs.first);
    });

    usedColors.add(0);
    for (final GitGraphNode tip in tips) {
      for (final String ref in tip.refs) {
        final bool isDefault = ref == 'main' || ref == 'master';
        branchColor[ref] = isDefault ? 0 : allocateColor(ref);
      }
    }

    if (tips.isNotEmpty) {
      final List<String> spine = claimChain(tips.first.hash, stopAtFork: false);
      if (spine.isNotEmpty) {
        final int lane = allocateNear(0);
        laneColor[lane] = 0;
        for (final String hash in spine) {
          laneOf[hash] = lane;
        }
      }
    }

    for (final GitGraphNode tip in tips) {
      if (laneOf.containsKey(tip.hash)) continue;
      final List<String> chain = claimChain(tip.hash);
      final int color =
          branchColor[tip.refs.first] ?? allocateColor(tip.refs.first);
      for (final String ref in tip.refs) {
        branchColor[ref] = color;
      }
      if (chain.isEmpty) continue;
      final int lane = allocateNear(forkAnchor(chain));
      laneColor[lane] ??= color;
      for (final String hash in chain) {
        laneOf[hash] = lane;
      }
    }

    for (final GitGraphNode node in data.nodes) {
      if (laneOf.containsKey(node.hash)) continue;
      final List<String> chain = claimChain(node.hash);
      if (chain.isEmpty) continue;
      int anchor = 0;
      for (final String child in children[node.hash] ?? const <String>[]) {
        final int? lane = laneOf[child];
        if (lane != null) {
          anchor = lane;
          break;
        }
      }
      final int lane = allocateNear(anchor);
      laneColor[lane] ??= allocateColor(chain.first);
      for (final String hash in chain) {
        laneOf[hash] = lane;
      }
    }

    final double Function(String text) measure =
        badgeWidth ?? estimateBadgeWidth;
    double widestRow = 0;
    for (final GitGraphNode node in data.nodes) {
      final List<String> labels = node.displayRefs;
      double width = nodeRadius * 2 + 6;
      for (final String ref in labels) {
        width += measure(badgeLabel(ref)) + 4;
      }
      for (final String tag in node.tags) {
        if (tag.isEmpty) continue;
        width += measure(badgeLabel(tag)) + tagIconSize + tagIconGap + 4;
      }
      if (node.pushed == true) {
        width += cloudBoxSize + 4;
      }
      if (width > widestRow) widestRow = width;
    }
    final double spacing = math.max(laneSpacing, widestRow + 24);

    final Map<String, List<String>> displayChildren = <String, List<String>>{};
    for (final GitGraphNode node in data.nodes) {
      for (final String parent in node.parents) {
        if (!nodeHashes.contains(parent)) continue;
        displayChildren.putIfAbsent(parent, () => <String>[]).add(node.hash);
      }
    }

    final Map<String, double> xOf = <String, double>{};
    final List<GitGraphNode> byDepthDesc = List<GitGraphNode>.of(data.nodes)
      ..sort(
        (GitGraphNode a, GitGraphNode b) =>
            (depthOf[b.hash] ?? 0).compareTo(depthOf[a.hash] ?? 0),
      );
    for (final GitGraphNode node in byDepthDesc) {
      final double laneX = (laneOf[node.hash] ?? 0) * spacing;
      final List<String> kids = displayChildren[node.hash] ?? const <String>[];
      double x = laneX;
      final int nodeLane = laneOf[node.hash] ?? 0;
      final bool continuesSameLane = kids.any(
        (String kid) => (laneOf[kid] ?? 0) == nodeLane,
      );
      bool centered = false;
      if (!continuesSameLane && kids.length >= 2) {
        double sum = 0;
        int count = 0;
        for (final String kid in kids) {
          final double? kidX = xOf[kid];
          if (kidX == null) continue;
          sum += kidX;
          count++;
        }
        if (count >= 2) {
          x = sum / count;
          centered = true;
        }
      } else if (kids.length == 1) {
        final String kid = kids.first;
        final double? kidX = xOf[kid];
        final double kidLaneX = (laneOf[kid] ?? 0) * spacing;
        if (kidX != null && (kidX - kidLaneX).abs() > 0.01) {
          x = kidX;
        }
      }
      final double half = spacing / 2;
      int steps = (x / half).round();
      if (centered && steps.isEven) steps += 1;
      x = steps * half;
      xOf[node.hash] = x;
    }

    final Map<String, GraphPoint> raw = <String, GraphPoint>{};
    final Set<String> occupied = <String>{};
    for (final GitGraphNode node in data.nodes) {
      final int depth = depthOf[node.hash] ?? 0;
      double x = xOf[node.hash] ?? (laneOf[node.hash] ?? 0) * spacing;
      int guard = 0;
      while (occupied.contains('$depth@${x.round()}') && guard < 8) {
        x += spacing * 0.5;
        guard++;
      }
      occupied.add('$depth@${x.round()}');
      raw[node.hash] = GraphPoint(x, depth * levelHeight);
    }

    if (raw.isEmpty) {
      return const GitTreeLayout(
        positions: <String, GraphPoint>{},
        edges: <GitTreeEdge>[],
        crossEdges: <GitTreeEdge>[],
        width: 0,
        height: 0,
      );
    }

    double minX = double.infinity;
    double maxX = -double.infinity;
    double maxY = 0;
    for (final GraphPoint p in raw.values) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    final Map<String, GraphPoint> positions = <String, GraphPoint>{};
    for (final MapEntry<String, GraphPoint> entry in raw.entries) {
      positions[entry.key] = GraphPoint(
        entry.value.x - minX + padding,
        entry.value.y + padding,
      );
    }

    final List<GitTreeEdge> edges = <GitTreeEdge>[];
    for (final MapEntry<String, List<String>> entry in children.entries) {
      for (final String child in entry.value) {
        edges.add(GitTreeEdge(parentHash: entry.key, childHash: child));
      }
    }
    final List<GitTreeEdge> crossEdges = <GitTreeEdge>[];
    for (final MapEntry<String, List<String>> entry in extraParents.entries) {
      for (final String parent in entry.value) {
        crossEdges.add(GitTreeEdge(parentHash: parent, childHash: entry.key));
      }
    }

    return GitTreeLayout(
      positions: positions,
      edges: edges,
      crossEdges: crossEdges,
      width: maxX - minX + padding * 2,
      height: maxY + padding * 2,
      colorByHash: <String, int>{
        for (final MapEntry<String, int> entry in laneOf.entries)
          entry.key:
              laneColor[entry.value] ??
              GitGraphLoader.branchColorIndex(entry.key),
      },
      colorByBranch: branchColor,
    );
  }
}
