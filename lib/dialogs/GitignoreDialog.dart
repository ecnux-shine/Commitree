import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/AppPaths.dart';
import '../core/ThemeService.dart';

import 'package:flutter/scheduler.dart';

import '../core/Fonts.dart';
import '../core/GitignoreEngine.dart';
import '../core/Localization.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../core/TreeIcons.dart';
import 'MarkdownViewerDialog.dart';

class GitignoreDialogResult {
  final Set<String> selectedFiles;

  final String? editedText;

  const GitignoreDialogResult({required this.selectedFiles, this.editedText});
}

Future<GitignoreDialogResult?> showGitignoreDialog(
  BuildContext context, {
  required List<String> allFiles,
  required Set<String>? initialSelected,
  required String initialText,
  required String basePath,
  required String gitignorePath,
  VoidCallback? onExternalEdit,
}) {
  return showDialog<GitignoreDialogResult>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => GitignoreDialog(
      allFiles: allFiles,
      initialSelected: initialSelected,
      initialText: initialText,
      basePath: basePath,
      gitignorePath: gitignorePath,
      onExternalEdit: onExternalEdit,
    ),
  );
}

List<String> _analyzeGitignoreInBackground(List<Object?> args) {
  return GitignoreEngine.analyze(
    originalText: args[0]! as String,
    allFiles: (args[1]! as List).cast<String>(),
    basePath: args[2]! as String,
  ).ignored.toList();
}

String buildGitignoreRules(Set<String> selectedFiles, List<String> allFiles) {
  final Set<String> universe = _fileSet(allFiles);
  final List<String> picked = <String>[
    for (final String file in selectedFiles)
      if (universe.contains(file)) file,
  ]..sort();
  if (picked.isEmpty) return '';

  if (picked.length == 1) {
    return picked.map((String file) => '/$file').join('\n');
  }

  final Set<String> selected = picked.toSet();
  final _RuleNode root = _cachedRuleTree(allFiles);
  _primeSelectedCounts(root, selected);
  return _buildGitignoreLines(root, selected, isRoot: true).join('\n');
}

List<String>? _ruleTreeCacheFiles;
_RuleNode? _ruleTreeCacheRoot;
List<String>? _fileSetCacheFiles;
Set<String>? _fileSetCache;

Set<String> _fileSet(List<String> allFiles) {
  if (identical(_fileSetCacheFiles, allFiles) && _fileSetCache != null) {
    return _fileSetCache!;
  }
  final Set<String> set = allFiles.toSet();
  _fileSetCacheFiles = allFiles;
  _fileSetCache = set;
  return set;
}

_RuleNode _cachedRuleTree(List<String> allFiles) {
  if (identical(_ruleTreeCacheFiles, allFiles) && _ruleTreeCacheRoot != null) {
    return _ruleTreeCacheRoot!;
  }
  final _RuleNode root = _buildRuleTree(allFiles);
  _ruleTreeCacheFiles = allFiles;
  _ruleTreeCacheRoot = root;
  return root;
}

_RuleNode _buildRuleTree(List<String> allFiles) {
  final _RuleNode root = _RuleNode(name: '', path: '', isFolder: true);
  for (final String file in allFiles) {
    final List<String> parts = file.split('/');
    _RuleNode node = root;
    for (int i = 0; i < parts.length; i++) {
      final String part = parts[i];
      final bool isFile = i == parts.length - 1;
      final String path = node.path.isEmpty ? part : '${node.path}/$part';
      node = node.children.putIfAbsent(
        part,
        () => _RuleNode(name: part, path: path, isFolder: !isFile),
      );
    }
  }
  return root;
}

int _primeSelectedCounts(_RuleNode node, Set<String> selected) {
  if (!node.isFolder) {
    return selected.contains(node.path) ? 1 : 0;
  }
  int count = 0;
  for (final _RuleNode child in node.children.values) {
    count += _primeSelectedCounts(child, selected);
  }
  node.selectedCount = count;
  return count;
}

List<String> _buildGitignoreLines(
  _RuleNode node,
  Set<String> selected, {
  bool isRoot = false,
}) {
  if (!node.isFolder) {
    return selected.contains(node.path)
        ? <String>['/${node.path}']
        : <String>[];
  }

  final int total = _countRuleFiles(node);
  final int selectedCount = _countRuleSelected(node, selected);
  if (!isRoot && selectedCount > 0 && selectedCount == total) {
    return <String>['/${node.path}/'];
  }
  if (selectedCount == 0) return <String>[];

  if (!isRoot) {
    final int unselectedCount = total - selectedCount;
    if (unselectedCount > 0 && unselectedCount * 2 < total) {
      final List<String> candidate = <String>['/${node.path}/'];
      for (final String file in _collectUnselectedFiles(node, selected)) {
        candidate.add('!/$file');
      }
      return candidate;
    }
  }
  return _recursiveGitignoreLines(node, selected);
}

List<String> _recursiveGitignoreLines(_RuleNode node, Set<String> selected) {
  final List<String> lines = <String>[];
  final List<_RuleNode> children = node.children.values.toList()
    ..sort(
      (_RuleNode a, _RuleNode b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

  final Map<String, List<_RuleNode>> groups = <String, List<_RuleNode>>{};
  for (final _RuleNode child in children) {
    if (child.isFolder) continue;
    final String extension = _fileExtension(child.name);
    groups.putIfAbsent(extension, () => <_RuleNode>[]).add(child);
  }

  final List<String> extensions = groups.keys.toList()..sort();
  for (final String extension in extensions) {
    final List<_RuleNode> group = groups[extension]!
      ..sort(
        (_RuleNode a, _RuleNode b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    final List<_RuleNode> selectedGroup = group
        .where((_RuleNode file) => selected.contains(file.path))
        .toList();
    if (selectedGroup.isEmpty) continue;
    final List<_RuleNode> unselectedGroup = group
        .where((_RuleNode file) => !selected.contains(file.path))
        .toList();

    if (extension.isNotEmpty && selectedGroup.length > 1) {
      final int wildcardLineCount = 1 + unselectedGroup.length;
      if (wildcardLineCount <= selectedGroup.length) {
        lines.add(
          node.path.isEmpty ? '/*.$extension' : '/${node.path}/*.$extension',
        );
        for (final _RuleNode file in unselectedGroup) {
          lines.add('!/${file.path}');
        }
        continue;
      }
    }

    for (final _RuleNode file in selectedGroup) {
      lines.add('/${file.path}');
    }
  }

  for (final _RuleNode child in children) {
    if (!child.isFolder) continue;
    if (_countRuleSelected(child, selected) == 0) continue;
    lines.addAll(_buildGitignoreLines(child, selected));
  }
  return lines;
}

List<String> _collectUnselectedFiles(_RuleNode node, Set<String> selected) {
  final List<String> files = <String>[];
  void walk(_RuleNode current) {
    if (!current.isFolder) {
      if (!selected.contains(current.path)) files.add(current.path);
      return;
    }
    for (final _RuleNode child in current.children.values) {
      walk(child);
    }
  }

  walk(node);
  files.sort();
  return files;
}

int _countRuleFiles(_RuleNode node) {
  if (!node.isFolder) return 1;
  final int? cached = node.fileCount;
  if (cached != null) return cached;
  int count = 0;
  for (final _RuleNode child in node.children.values) {
    count += _countRuleFiles(child);
  }
  node.fileCount = count;
  return count;
}

int _countRuleSelected(_RuleNode node, Set<String> selected) {
  if (!node.isFolder) return selected.contains(node.path) ? 1 : 0;
  final int? cached = node.selectedCount;
  if (cached != null) return cached;
  int count = 0;
  for (final _RuleNode child in node.children.values) {
    count += _countRuleSelected(child, selected);
  }
  node.selectedCount = count;
  return count;
}

String _fileExtension(String name) {
  final int dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1);
}

String buildUnignoreRules(Set<String> removedFiles, List<String> allFiles) {
  final Set<String> universe = _fileSet(allFiles);
  final List<String> picked = <String>[
    for (final String file in removedFiles)
      if (universe.contains(file)) file,
  ]..sort();
  if (picked.isEmpty) return '';

  if (picked.length == 1) {
    return picked.map((String file) => '!/$file').join('\n');
  }

  final Set<String> removed = picked.toSet();
  final _RuleNode root = _cachedRuleTree(allFiles);
  _primeSelectedCounts(root, removed);
  final List<String> lines = <String>[];
  _emitUnignoreRules(root, removed, lines, isRoot: true);
  return lines.join('\n');
}

void _emitUnignoreRules(
  _RuleNode node,
  Set<String> removed,
  List<String> lines, {
  bool isRoot = false,
}) {
  if (!node.isFolder) {
    if (removed.contains(node.path)) lines.add('!/${node.path}');
    return;
  }

  final int total = _countRuleFiles(node);
  final int removedCount = _countRuleSelected(node, removed);
  if (!isRoot && removedCount > 0 && removedCount == total) {
    lines.add('!/${node.path}/');
    return;
  }
  if (removedCount == 0) return;

  final List<_RuleNode> children = node.children.values.toList()
    ..sort(
      (_RuleNode a, _RuleNode b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

  final Map<String, List<_RuleNode>> byExtension = <String, List<_RuleNode>>{};
  for (final _RuleNode child in children) {
    if (child.isFolder) continue;
    final String ext = _fileExtension(child.name);
    if (ext.isEmpty) continue;
    byExtension.putIfAbsent(ext, () => <_RuleNode>[]).add(child);
  }
  final Set<String> wildcarded = <String>{};
  final String dirPrefix = node.path.isEmpty ? '' : '${node.path}/';
  for (final MapEntry<String, List<_RuleNode>> entry in byExtension.entries) {
    final List<_RuleNode> group = entry.value;
    if (group.length < 2) continue;
    if (!group.every((_RuleNode f) => removed.contains(f.path))) continue;
    final String ext = entry.key;
    lines.add('!/$dirPrefix*.$ext');
    wildcarded.addAll(group.map((_RuleNode f) => f.path));
  }

  for (final _RuleNode child in children) {
    if (!child.isFolder) {
      if (wildcarded.contains(child.path)) continue;
      if (removed.contains(child.path)) lines.add('!/${child.path}');
      continue;
    }
    if (_countRuleSelected(child, removed) == 0) continue;
    _emitUnignoreRules(child, removed, lines);
  }
}

class _PreviewFileIndex {
  _PreviewFileIndex(this.files)
    : _candidates = <List<String>>[
        for (final String file in files) _makeCandidates(file),
      ] {
    for (int i = 0; i < files.length; i++) {
      final int slash = files[i].lastIndexOf('/');
      final String dir = slash < 0 ? '' : files[i].substring(0, slash);
      (_direct[dir] ??= <int>[]).add(i);
      _pathToIndex[files[i]] = i;
    }
  }

  final List<String> files;
  final List<List<String>> _candidates;
  final Map<String, List<int>> _direct = <String, List<int>>{};
  final Map<String, int> _pathToIndex = <String, int>{};

  static List<String> _makeCandidates(String path) {
    final List<String> parts = path.split('/');
    final List<String> out = <String>[];
    for (int i = 1; i < parts.length; i++) {
      out.add(parts.sublist(0, i).join('/'));
    }
    out.add(path);
    return out;
  }

  int? indexOf(String path) => _pathToIndex[path];

  List<int> directFiles(String dir) => _direct[dir] ?? const <int>[];

  Iterable<int> descendants(String dir) sync* {
    final String prefix = dir.isEmpty ? '' : '$dir/';
    for (int i = 0; i < files.length; i++) {
      if (prefix.isEmpty || files[i].startsWith(prefix)) yield i;
    }
  }

  final Map<String, Set<int>> _matchedByLine = <String, Set<int>>{};

  Set<int> matchedFor(String line, _GitignoreTextRule rule) =>
      _matchedByLine[line] ??= matched(rule);

  void warmUp() {
    _sorted;
    _extensions;
  }

  bool matches(int fileIndex, _GitignoreTextRule rule) {
    final String file = files[fileIndex];

    final String? exact = rule.exactPath;
    if (exact != null) return file == exact;

    final String? dir = rule.dirPrefix;
    if (dir != null) return file.startsWith('$dir/');

    final List<String> candidates = _candidates[fileIndex];

    final String? base = rule.baseName;
    if (base != null) {
      final bool asAncestor =
          file.startsWith('$base/') || file.contains('/$base/');
      if (asAncestor) return true;
      if (rule.directoryOnly) return false;
      return file == base || file.endsWith('/$base');
    }

    final String? ext = rule.extSuffix;
    if (ext != null) return file.endsWith(ext);

    final int last = candidates.length - 1;
    for (int i = 0; i <= last; i++) {
      if (rule.directoryOnly && i == last) continue;
      if (rule.regex.hasMatch(candidates[i])) return true;
    }
    return false;
  }

  List<int>? _sortedOrder;
  Map<String, Set<int>>? _byExtension;

  List<int> get _sorted {
    final List<int>? cached = _sortedOrder;
    if (cached != null) return cached;
    final List<int> order = List<int>.generate(files.length, (int i) => i);
    order.sort((int a, int b) => files[a].compareTo(files[b]));
    return _sortedOrder = order;
  }

  Map<String, Set<int>> get _extensions {
    final Map<String, Set<int>>? cached = _byExtension;
    if (cached != null) return cached;
    final Map<String, Set<int>> map = <String, Set<int>>{};
    for (int i = 0; i < files.length; i++) {
      final String file = files[i];
      final int slash = file.lastIndexOf('/');
      final int dot = file.lastIndexOf('.');
      if (dot <= slash) continue;
      final String ext = file.substring(dot + 1);
      (map[ext] ??= <int>{}).add(i);
    }
    return _byExtension = map;
  }

  Set<int> filesUnder(String dir) {
    final List<int> order = _sorted;
    final String lower = '$dir/';
    final String upper = '${dir}0';
    int lo = 0;
    int hi = order.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (files[order[mid]].compareTo(lower) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final int start = lo;
    hi = order.length;
    while (lo < hi) {
      final int mid = (lo + hi) >> 1;
      if (files[order[mid]].compareTo(upper) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final Set<int> hit = <int>{};
    for (int i = start; i < lo; i++) {
      hit.add(order[i]);
    }
    return hit;
  }

  Set<int> matched(_GitignoreTextRule rule) {
    final String? exact = rule.exactPath;
    if (exact != null) {
      final int? i = _pathToIndex[exact];
      return i == null ? const <int>{} : <int>{i};
    }
    final String? dir = rule.dirPrefix;
    if (dir != null) return filesUnder(dir);
    final String? ext = rule.extSuffix;
    if (ext != null) {
      return _extensions[ext.substring(1)] ?? const <int>{};
    }

    final Set<int> hit = <int>{};
    for (int i = 0; i < files.length; i++) {
      if (matches(i, rule)) hit.add(i);
    }
    return hit;
  }
}

String buildUpdatedGitignore({
  required String originalText,
  required Set<String> initialSelected,
  required Set<String> selectedFiles,
  required List<String> allFiles,
}) {
  return _buildUpdatedGitignoreWithIndex(
    originalText.replaceAll('\r\n', '\n').trimRight(),
    initialSelected,
    selectedFiles,
    allFiles,
    _PreviewFileIndex(allFiles),
  );
}

String _buildUpdatedGitignoreWithIndex(
  String original,
  Set<String> initialSelected,
  Set<String> selectedFiles,
  List<String> allFiles,
  _PreviewFileIndex index,
) {
  final Set<String> added = selectedFiles.difference(initialSelected);
  final Set<String> removed = initialSelected.difference(selectedFiles);

  final Set<int> selectedIdx = _toIndices(selectedFiles, index);
  final Set<int> initialIdx = _toIndices(initialSelected, index);

  final String filtered = _removeCoveredRules(original, selectedIdx, index);
  final String withoutSelectedNegations = _removeSelectedNegations(
    filtered,
    selectedIdx,
    index,
  );
  final String cleaned = _removeObsoleteNegations(
    _removeRedundantNegations(withoutSelectedNegations, selectedIdx, index),
    selectedIdx,
    index,
  );
  final bool noSelectionChange =
      added.isEmpty &&
      removed.isEmpty &&
      initialIdx.length == selectedIdx.length;
  if (noSelectionChange && cleaned == original) return original;

  final List<_GitignoreTextRule> remainingRules = _parseGitignoreTextRules(
    cleaned,
  );
  final Set<String> actuallyAdded = added
      .where((String file) => !_ignoredBy(file, remainingRules, index))
      .toSet();
  final Set<String> stillIgnored = removed
      .where((String file) => _ignoredBy(file, remainingRules, index))
      .toSet();

  final String unignore = buildUnignoreRules(stillIgnored, allFiles);
  final String ignore = buildGitignoreRules(actuallyAdded, allFiles);
  final List<String> newRules = <String>[
    if (unignore.isNotEmpty) ...unignore.split('\n'),
    if (ignore.isNotEmpty) ...ignore.split('\n'),
  ];
  final Set<String> positivePaths = <String>{
    for (final String rule in newRules)
      if (!rule.trimLeft().startsWith('!'))
        if (_pathOfRule(rule) case final String path) path,
  };
  final List<String> effectiveRules = <String>[
    for (final String rule in newRules)
      if (!(rule.trimLeft().startsWith('!') &&
          positivePaths.contains(_pathOfRule(rule))))
        rule,
  ];
  final String cleanedOpposites = _removeOppositeRules(cleaned, effectiveRules);
  return _applyRulesInPlace(cleanedOpposites, effectiveRules);
}

class _PreviewWorker {
  Isolate? _isolate;
  SendPort? _commands;
  final ReceivePort _results = ReceivePort();
  StreamSubscription<Object?>? _subscription;
  int _revision = 0;

  final void Function(String?) _onResult;

  final List<List<Object?>> _pending = <List<Object?>>[];
  final Completer<void> _ready = Completer<void>();
  bool _started = false;

  _PreviewWorker(this._onResult);

  Future<void> start({
    required String initialText,
    required List<String> allFiles,
    required Set<String> initialSelected,
  }) async {
    final ReceivePort ready = ReceivePort();
    _subscription = _results.listen((Object? message) {
      if (message is List && message.isNotEmpty && message[0] == 'ready') {
        if (!_ready.isCompleted) _ready.complete();
        return;
      }
      if (message is! List || message.length != 2 || message[0] is! int) {
        return;
      }
      if (message[0] == _revision) _onResult(message[1] as String?);
    });
    _isolate = await Isolate.spawn(_previewWorkerEntry, ready.sendPort);
    _commands = await ready.first as SendPort;
    _commands!.send(<Object?>[
      'init',
      initialText,
      allFiles,
      initialSelected.toList(),
      _results.sendPort,
    ]);
    try {
      await _ready.future.timeout(const Duration(seconds: 10));
    } catch (_) {
    }
    _started = true;
    for (final List<Object?> update in _pending) {
      _commands!.send(update);
    }
    _pending.clear();
  }

  void update(Set<String> added, Set<String> removed) {
    final int revision = ++_revision;
    final List<Object?> message = <Object?>[
      'compute',
      added.toList(),
      removed.toList(),
      revision,
    ];
    final SendPort? commands = _commands;
    if (commands == null || !_started) {
      _pending.add(message);
      return;
    }
    commands.send(message);
  }

  void updateRange(String prefix, bool select) {
    final int revision = ++_revision;
    final List<Object?> message = <Object?>['range', prefix, select, revision];
    final SendPort? commands = _commands;
    if (commands == null || !_started) {
      _pending.add(message);
      return;
    }
    commands.send(message);
  }

  void dispose() {
    _commands?.send(const <Object?>['dispose']);
    _subscription?.cancel();
    _results.close();
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _commands = null;
  }
}

void _previewWorkerEntry(SendPort readyPort) {
  final ReceivePort commands = ReceivePort();
  readyPort.send(commands.sendPort);

  late String initialText;
  late List<String> allFiles;
  late _PreviewFileIndex index;
  late Set<String> initialSelected;
  late Set<String> currentSelected;
  SendPort? results;

  void respond(int revision) {
    String? text;
    try {
      text = _buildUpdatedGitignoreWithIndex(
        initialText.replaceAll('\r\n', '\n').trimRight(),
        initialSelected,
        currentSelected,
        allFiles,
        index,
      );
    } catch (_) {
      text = null;
    }
    results?.send(<Object?>[revision, text]);
  }

  commands.listen((Object? message) {
    if (message is! List || message.isEmpty) return;
    final String kind = message[0] as String;
    if (kind == 'init') {
      initialText = message[1] as String;
      allFiles = (message[2] as List).cast<String>();
      initialSelected = (message[3] as List).cast<String>().toSet();
      results = message[4] as SendPort;
      index = _PreviewFileIndex(allFiles);
      try {
        index.warmUp();
      } catch (_) {
      }
      currentSelected = Set<String>.from(initialSelected);
      results?.send(const <Object?>['ready']);
      return;
    }
    if (kind == 'compute') {
      final Set<String> added = (message[1] as List).cast<String>().toSet();
      final Set<String> removed = (message[2] as List).cast<String>().toSet();
      final int revision = message[3] as int;
      currentSelected.addAll(added);
      currentSelected.removeAll(removed);
      respond(revision);
      return;
    }
    if (kind == 'range') {
      final String prefix = message[1] as String;
      final bool select = message[2] as bool;
      final int revision = message[3] as int;
      for (final String file in allFiles) {
        if (!file.startsWith(prefix)) continue;
        if (select) {
          currentSelected.add(file);
        } else {
          currentSelected.remove(file);
        }
      }
      respond(revision);
      return;
    }
    if (kind == 'dispose') {
      commands.close();
    }
  });
}

Set<int> _toIndices(Set<String> paths, _PreviewFileIndex index) {
  final Set<int> out = <int>{};
  for (final String path in paths) {
    final int? i = index.indexOf(path);
    if (i != null) out.add(i);
  }
  return out;
}

bool _ignoredBy(
  String file,
  List<_GitignoreTextRule> rules,
  _PreviewFileIndex index,
) {
  final int? i = index.indexOf(file);
  if (i == null) return false;
  bool ignored = false;
  for (final _GitignoreTextRule rule in rules) {
    if (index.matches(i, rule)) ignored = !rule.negated;
  }
  return ignored;
}

String _removeSelectedNegations(
  String text,
  Set<int> selectedIdx,
  _PreviewFileIndex index,
) {
  final List<String> lines = text.split('\n');
  if (!lines.any((String line) => line.trimLeft().startsWith('!'))) {
    return text;
  }
  final List<String> kept = <String>[];
  for (final String line in lines) {
    final _GitignoreTextRule? rule = _parseGitignoreTextRule(line);
    if (rule == null || !rule.negated) {
      kept.add(line);
      continue;
    }
    final Set<int> matched = index.matchedFor(line, rule);
    if (matched.isNotEmpty && matched.every(selectedIdx.contains)) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n');
}

String _removeRedundantNegations(
  String text,
  Set<int> selectedIdx,
  _PreviewFileIndex index,
) {
  final List<String> lines = text.split('\n');
  if (!lines.any((String line) => line.trimLeft().startsWith('!'))) {
    return text.trimRight();
  }
  final List<_GitignoreTextRule?> parsed = <_GitignoreTextRule?>[
    for (final String line in lines) _parseGitignoreTextRule(line),
  ];
  final Map<int, List<int>> hitsByFile = <int, List<int>>{};
  for (int r = 0; r < parsed.length; r++) {
    final _GitignoreTextRule? rule = parsed[r];
    if (rule == null) continue;
    for (final int fileIdx in index.matchedFor(lines[r], rule)) {
      (hitsByFile[fileIdx] ??= <int>[]).add(r);
    }
  }

  final List<String> kept = <String>[];
  for (int lineNo = 0; lineNo < lines.length; lineNo++) {
    final String line = lines[lineNo];
    final _GitignoreTextRule? rule = parsed[lineNo];
    if (rule == null || !rule.negated) {
      kept.add(line);
      continue;
    }

    final Set<int> matched = index.matchedFor(line, rule);
    if (matched.isEmpty || matched.any(selectedIdx.contains)) {
      kept.add(line);
      continue;
    }

    bool stillNeeded = false;
    for (final int fileIdx in matched) {
      final List<int>? hits = hitsByFile[fileIdx];
      if (hits == null) continue;
      for (int k = hits.length - 1; k >= 0; k--) {
        final int r = hits[k];
        if (r == lineNo) continue;
        final _GitignoreTextRule? other = parsed[r];
        if (other == null) continue;
        if (!other.negated) stillNeeded = true;
        break;
      }
      if (stillNeeded) break;
    }
    if (!stillNeeded) continue;
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

String _removeOppositeRules(String text, List<String> newRules) {
  if (text.isEmpty || newRules.isEmpty) return text;

  final List<String> positives = <String>[];
  final List<String> negatives = <String>[];
  for (final String rule in newRules) {
    final String? path = _pathOfRule(rule);
    if (path == null) continue;
    if (rule.trimLeft().startsWith('!')) {
      negatives.add(path);
    } else {
      positives.add(path);
    }
  }
  if (positives.isEmpty && negatives.isEmpty) return text;

  bool isUnder(String path, String parent) =>
      path == parent || path.startsWith('$parent/');

  final List<String> kept = <String>[];
  for (final String line in text.split('\n')) {
    final String? path = _pathOfRule(line);
    if (path == null) {
      kept.add(line);
      continue;
    }
    final bool isNegative = line.trimLeft().startsWith('!');
    final bool conflicts = isNegative
        ? positives.any((String positive) => isUnder(path, positive))
        : negatives.any((String negative) => isUnder(path, negative));
    if (!conflicts) kept.add(line);
  }
  return kept.join('\n');
}

String _applyRulesInPlace(String text, List<String> newRules) {
  final List<String> lines = text.isEmpty ? <String>[] : text.split('\n');
  final List<String> pending = <String>[];
  final List<String> directoryRules = newRules
      .where(_isPositiveDirectoryRule)
      .toList();

  for (final String rule in directoryRules) {
    final String? dir = _pathOfRule(rule);
    if (dir == null) {
      pending.add(rule);
      continue;
    }

    int? insertAt;
    final List<String> kept = <String>[];
    for (final String line in lines) {
      final String? path = _pathOfRule(line);
      if (path != null && (path == dir || path.startsWith('$dir/'))) {
        insertAt ??= kept.length;
        continue;
      }
      kept.add(line);
    }

    if (insertAt != null) {
      kept.insert(insertAt, rule);
      lines
        ..clear()
        ..addAll(kept);
      continue;
    }

    final String root = dir.split('/').first;
    int similar = -1;
    for (int i = 0; i < lines.length; i++) {
      final String? path = _pathOfRule(lines[i]);
      if (path != null && path.split('/').first == root) {
        similar = i + 1;
        break;
      }
    }
    if (similar >= 0) {
      lines.insert(similar, rule);
    } else {
      pending.add(rule);
    }
  }

  for (final String rule in newRules.where(
    (String rule) => !_isPositiveDirectoryRule(rule),
  )) {
    if (lines.any((String line) => line.trim() == rule)) continue;
    final String? key = _pathOfRule(rule);
    if (key == null) {
      pending.add(rule);
      continue;
    }

    int insertAt = -1;
    if (rule.trimLeft().startsWith('!')) {
      for (int i = 0; i < lines.length; i++) {
        final _GitignoreTextRule? existing = _parseGitignoreTextRule(lines[i]);
        if (existing == null || existing.negated) continue;
        if (_matchesGitignoreTextRule(key, existing)) {
          insertAt = i + 1;
          break;
        }
      }
    }
    final String root = key.split('/').first;
    if (insertAt < 0) {
      for (int i = 0; i < lines.length; i++) {
        final String? path = _pathOfRule(lines[i]);
        if (path == null) continue;
        if (path == key ||
            path.startsWith('$key/') ||
            key.startsWith('$path/') ||
            path.split('/').first == root) {
          insertAt = i + 1;
          break;
        }
      }
    }
    if (insertAt >= 0) {
      lines.insert(insertAt, rule);
    } else {
      pending.add(rule);
    }
  }

  final String result = lines.join('\n').trimRight();
  if (pending.isEmpty) return result;

  final int headerIndex = lines.lastIndexWhere(
    (String line) => line.trim() == '# Commitree changes',
  );
  if (headerIndex >= 0) {
    if (headerIndex > 0 && lines[headerIndex - 1].trim().isNotEmpty) {
      lines.insert(headerIndex, '');
    }
    lines.addAll(pending);
    return lines.join('\n').trimRight();
  }

  final List<String> sections = <String>[];
  if (result.isNotEmpty) {
    sections.add(result);
    sections.add('');
  }
  sections.add('# Commitree changes');
  sections.addAll(pending);
  return sections.join('\n');
}

bool _isPositiveDirectoryRule(String rule) {
  final String line = rule.trim();
  return line.length > 1 &&
      !line.startsWith('!') &&
      !line.startsWith('#') &&
      line.endsWith('/');
}

String? _pathOfRule(String rawLine) {
  String line = rawLine.trim();
  if (line.isEmpty || line.startsWith('#')) return null;
  if (line.startsWith('!')) line = line.substring(1);
  if (line.endsWith('/')) line = line.substring(0, line.length - 1);
  if (line.startsWith('/')) line = line.substring(1);
  return line.isEmpty ? null : line;
}

String _removeObsoleteNegations(
  String text,
  Set<int> selectedIdx,
  _PreviewFileIndex index,
) {
  final List<String> lines = text.split('\n');
  if (!lines.any((String line) => line.trimLeft().startsWith('!'))) {
    return text.trimRight();
  }
  final List<String> kept = <String>[];
  for (final String line in lines) {
    if (!line.trimLeft().startsWith('!')) {
      kept.add(line);
      continue;
    }
    final String? path = _pathOfRule(line);
    if (path == null || path.contains('*') || path.contains('?')) {
      kept.add(line);
      continue;
    }
    final Set<int> under = index.filesUnder(path);
    bool any = false;
    bool hasSelected = false;
    for (final int i in under) {
      any = true;
      if (selectedIdx.contains(i)) {
        hasSelected = true;
        break;
      }
    }
    if (any && !hasSelected) continue;
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

String _removeCoveredRules(
  String text,
  Set<int> selectedIdx,
  _PreviewFileIndex index,
) {
  final List<String> kept = <String>[];
  for (final String line in text.split('\n')) {
    final _GitignoreTextRule? rule = _parseGitignoreTextRule(line);
    if (rule == null) {
      kept.add(line);
      continue;
    }

    final String? rulePath = _pathOfRule(line);
    if (rulePath != null &&
        !rulePath.contains('*') &&
        !rulePath.contains('?')) {
      final Set<int> under = index.filesUnder(rulePath);
      bool any = false;
      bool allUnselected = true;
      for (final int i in under) {
        any = true;
        if (selectedIdx.contains(i)) {
          allUnselected = false;
          break;
        }
      }
      if (any && allUnselected) continue;
    }

    final Set<int> matched = index.matchedFor(line, rule);
    if (matched.isNotEmpty &&
        matched.every((int i) => !selectedIdx.contains(i))) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

class _GitignoreTextRule {
  final bool negated;
  final bool directoryOnly;
  final RegExp regex;

  final String? exactPath;
  final String? dirPrefix;
  final String? baseName;
  final String? extSuffix;

  _GitignoreTextRule({
    required this.negated,
    required this.directoryOnly,
    required this.regex,
    this.exactPath,
    this.dirPrefix,
    this.baseName,
    this.extSuffix,
  });
}

List<_GitignoreTextRule> _parseGitignoreTextRules(String text) {
  final List<_GitignoreTextRule> rules = <_GitignoreTextRule>[];
  for (final String line in text.split('\n')) {
    final _GitignoreTextRule? rule = _parseGitignoreTextRule(line);
    if (rule != null) rules.add(rule);
  }
  return rules;
}

_GitignoreTextRule? _parseGitignoreTextRule(String rawLine) {
  String line = rawLine.trim();
  if (line.isEmpty || line.startsWith('#')) return null;

  bool negated = false;
  if (line.startsWith('!')) {
    negated = true;
    line = line.substring(1);
  }
  if (line.isEmpty) return null;

  final bool directoryOnly = line.endsWith('/');
  if (directoryOnly) line = line.substring(0, line.length - 1);

  bool anchored = line.startsWith('/');
  if (anchored) line = line.substring(1);
  if (line.isEmpty) return null;

  if (line.contains('/')) anchored = true;

  bool hasWildcard = false;
  for (int i = 0; i < line.length; i++) {
    final String c = line[i];
    if (c == '*' || c == '?' || c == '[') {
      hasWildcard = true;
      break;
    }
  }

  String? exactPath;
  String? dirPrefix;
  String? baseName;
  String? extSuffix;
  if (!hasWildcard) {
    if (anchored) {
      if (directoryOnly) {
        dirPrefix = line;
      } else {
        exactPath = line;
      }
    } else {
      baseName = line;
    }
  } else if (!anchored &&
      !directoryOnly &&
      line.length > 2 &&
      line[0] == '*' &&
      line[1] == '.') {
    bool pureSuffix = true;
    for (int i = 2; i < line.length; i++) {
      final String c = line[i];
      if (c == '*' || c == '?' || c == '[') {
        pureSuffix = false;
        break;
      }
    }
    if (pureSuffix) extSuffix = line.substring(1);
  }

  return _GitignoreTextRule(
    negated: negated,
    directoryOnly: directoryOnly,
    regex: RegExp(_textGitignoreRegex(line, anchored: anchored)),
    exactPath: exactPath,
    dirPrefix: dirPrefix,
    baseName: baseName,
    extSuffix: extSuffix,
  );
}

bool _matchesGitignoreTextRule(String path, _GitignoreTextRule rule) {
  final List<String> parts = path.split('/');
  final List<String> candidates = <String>[];
  for (int i = 1; i < parts.length; i++) {
    candidates.add(parts.sublist(0, i).join('/'));
  }
  candidates.add(path);

  for (int i = 0; i < candidates.length; i++) {
    if (rule.directoryOnly && i == candidates.length - 1) continue;
    if (rule.regex.hasMatch(candidates[i])) return true;
  }
  return false;
}

String _textGitignoreRegex(String glob, {required bool anchored}) {
  final String body = _textGitignoreGlobBody(glob);
  return anchored ? '^$body\$' : '(?:^|.*/)$body\$';
}

String _textGitignoreGlobBody(String glob) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < glob.length; i++) {
    final String c = glob[i];
    if (c == '*') {
      if (i + 1 < glob.length && glob[i + 1] == '*') {
        i++;
        if (i + 1 < glob.length && glob[i + 1] == '/') {
          i++;
          out.write('(?:.*/)?');
        } else {
          out.write('.*');
        }
      } else {
        out.write('[^/]*');
      }
    } else if (c == '?') {
      out.write('[^/]');
    } else if (c == '[') {
      final int end = glob.indexOf(']', i + 1);
      if (end == -1) {
        out.write(r'\[');
      } else {
        String cls = glob.substring(i + 1, end);
        if (cls.startsWith('!')) cls = '^${cls.substring(1)}';
        out.write('[$cls]');
        i = end;
      }
    } else {
      out.write(RegExp.escape(c));
    }
  }
  return out.toString();
}

class _RuleNode {
  final String name;
  final String path;
  final bool isFolder;
  final Map<String, _RuleNode> children = <String, _RuleNode>{};
  int? fileCount;
  int? selectedCount;

  _RuleNode({required this.name, required this.path, required this.isFolder});
}

class GitignoreDialog extends StatefulWidget {
  final List<String> allFiles;
  final Set<String>? initialSelected;
  final String initialText;

  final String basePath;

  final String gitignorePath;

  final VoidCallback? onExternalEdit;

  const GitignoreDialog({
    super.key,
    required this.allFiles,
    required this.initialSelected,
    required this.initialText,
    required this.basePath,
    required this.gitignorePath,
    this.onExternalEdit,
  });

  @override
  State<GitignoreDialog> createState() => _GitignoreDialogState();
}

class _GitignoreDialogState extends State<GitignoreDialog> {
  String _t(String key) => LocalizationService.instance.t(key);
  static final RegExp _commentLinePattern = RegExp(r'^\s*#');
  static final RegExp _negatedLinePattern = RegExp(r'^\s*!');

  late _PickerNode _root;
  late Set<String> _selected;
  late final Set<String> _initialSelection;
  late List<String> _relativeFiles;
  late final ValueNotifier<String> _previewNotifier;

  final ValueNotifier<bool> _previewBusy = ValueNotifier<bool>(false);
  final ValueNotifier<int> _selectionRevision = ValueNotifier<int>(0);
  final Set<String> _expanded = <String>{};
  final ScrollController _scrollController = ScrollController();
  final ScrollController _previewScrollController = ScrollController();
  final ValueNotifier<double> _splitRatio = ValueNotifier<double>(0.58);
  final ValueNotifier<bool> _splitActive = ValueNotifier<bool>(false);
  bool _splitHovered = false;
  bool _splitDragging = false;
  _PreviewWorker? _previewWorker;

  String? _editedText;
  bool _externalEditorBusy = false;

  Timer? _busyWatchdog;
  bool _analyzing = true;

  @override
  void initState() {
    super.initState();
    _root = _PickerNode('', '', isFolder: true);
    _selected = <String>{};
    _initialSelection = <String>{};
    _relativeFiles = <String>[];
    _previewNotifier = ValueNotifier<String>(
      widget.initialText.replaceAll('\r\n', '\n').trimRight(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_preparePicker());
    });
  }

  Future<void> _preparePicker() async {
    final String prefix = widget.basePath.isEmpty ? '' : '${widget.basePath}/';
    const int chunkSize = 4000;
    final _PickerNode root = _PickerNode('', '', isFolder: true);
    _relativeFiles = <String>[];

    for (int i = 0; i < widget.allFiles.length; i += chunkSize) {
      final int end = i + chunkSize < widget.allFiles.length
          ? i + chunkSize
          : widget.allFiles.length;
      for (int j = i; j < end; j++) {
        final String file = widget.allFiles[j];
        if (prefix.isNotEmpty && !file.startsWith(prefix)) continue;
        _relativeFiles.add(
          prefix.isEmpty ? file : file.substring(prefix.length),
        );
        _insertPickerPath(root, file);
      }
      await SchedulerBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _buildFileCounts(root);
    _root = root;

    final Set<String> selected = <String>{};
    final Set<String>? initial = widget.initialSelected;
    if (initial != null) {
      _collectInitialSelection(root, initial, false, selected);
      _selected = selected;
      _initialSelection.addAll(selected);
    }
    if (_selected.isNotEmpty) _primePickerSelected(root, _selected);

    await _startWorker();
    if (!mounted) return;
    setState(() {
      _analyzing = false;
      _selectionRevision.value++;
    });
  }

  void _collectInitialSelection(
    _PickerNode node,
    Set<String> initial,
    bool inherited,
    Set<String> out,
  ) {
    final bool chosen = inherited || initial.contains(node.path);
    if (!node.isFolder) {
      if (chosen) out.add(node.path);
      return;
    }
    for (final _PickerNode child in node.children.values) {
      _collectInitialSelection(child, initial, chosen, out);
    }
  }

  Future<void> _startWorker() async {
    if (_previewWorker != null || !mounted) return;
    final _PreviewWorker worker = _PreviewWorker((String? text) {
      if (!mounted) return;
      _busyWatchdog?.cancel();
      if (_previewBusy.value) _previewBusy.value = false;
      if (text == null) return;
      if (text != _previewNotifier.value) _previewNotifier.value = text;
    });
    _previewWorker = worker;
    try {
      await worker.start(
        initialText: _previewNotifier.value,
        allFiles: _relativeFiles,
        initialSelected: _initialSelection.map(_relativePath).toSet(),
      );
    } catch (_) {
      _previewWorker = null;
      worker.dispose();
    }
  }

  String _relativePath(String path) {
    return widget.basePath.isEmpty
        ? path
        : path.substring(widget.basePath.length + 1);
  }

  void _setSplitHovered(bool value) {
    _splitHovered = value;
    _splitActive.value = _splitHovered || _splitDragging;
  }

  void _setSplitDragging(bool value) {
    _splitDragging = value;
    _splitActive.value = _splitHovered || _splitDragging;
  }

  @override
  void dispose() {
    _busyWatchdog?.cancel();
    _previewWorker?.dispose();
    _previewNotifier.dispose();
    _previewBusy.dispose();
    _selectionRevision.dispose();
    _scrollController.dispose();
    _previewScrollController.dispose();
    _splitRatio.dispose();
    _splitActive.dispose();
    super.dispose();
  }

  void _toggleNode(_PickerNode node) {
    if (node.fileCount == 0) return;
    final bool select = node.selectedCount != node.fileCount;
    final Set<String> changed = <String>{};
    final int before = node.selectedCount;
    final int after = _applySelection(node, select, changed);
    if (changed.isEmpty) return;
    int delta = after - before;
    _PickerNode? parent = node.parent;
    while (parent != null) {
      parent.selectedCount += delta;
      parent = parent.parent;
    }
    _selectionRevision.value++;
    _sendPreviewChange(node, select, changed);
  }

  int _applySelection(_PickerNode node, bool select, Set<String> changed) {
    if (!node.isFolder) {
      final bool didChange = select
          ? _selected.add(node.path)
          : _selected.remove(node.path);
      if (didChange) changed.add(node.path);
      node.selectedCount = select ? 1 : 0;
      return node.selectedCount;
    }
    int count = 0;
    for (final _PickerNode child in node.children.values) {
      count += _applySelection(child, select, changed);
    }
    node.selectedCount = count;
    return count;
  }

  void _sendPreviewChange(
    _PickerNode node,
    bool select,
    Set<String> changedFullPaths,
  ) {
    final _PreviewWorker? worker = _previewWorker;
    if (worker == null) return;
    _editedText = null;
    _previewBusy.value = true;
    _armWatchdog();
    if (node.isFolder) {
      worker.updateRange('${_relativePath(node.path)}/', select);
      return;
    }
    final Set<String> changed = changedFullPaths.map(_relativePath).toSet();
    if (select) {
      worker.update(changed, const <String>{});
    } else {
      worker.update(const <String>{}, changed);
    }
  }

  void _armWatchdog() {
    _busyWatchdog?.cancel();
    _busyWatchdog = Timer(const Duration(seconds: 8), () {
      if (mounted && _previewBusy.value) _previewBusy.value = false;
    });
  }

  void _toggleExpanded(_PickerNode node) {
    setState(() {
      if (!_expanded.remove(node.path)) _expanded.add(node.path);
    });
  }

  Future<void> _openExternalEditor() async {
    if (_externalEditorBusy) return;
    _externalEditorBusy = true;
    Directory? tempDir;
    try {
      tempDir = await AppPaths.createTempDir('commitree_gitignore');
      final File tempFile = File(
        '${tempDir.path}${Platform.pathSeparator}.gitignore',
      );
      final String before = _previewNotifier.value;
      await tempFile.writeAsString(before);
      if (!mounted) return;
      final BuildContext hostContext = context;
      if (!hostContext.mounted) return;
      await showMarkdownViewer(
        hostContext,
        path: tempFile.path,
        name: '.gitignore',
        markdown: false,
        startEditing: true,
      );
      if (!mounted) return;
      String updated;
      try {
        updated = await tempFile.readAsString();
      } catch (_) {
        updated = before;
      }
      final String normalized = updated.replaceAll('\r\n', '\n').trimRight();
      if (normalized == before) return;

      await File(widget.gitignorePath)
          .writeAsString('$normalized\n', flush: true);
      final Set<String> ignored = (await compute(
        _analyzeGitignoreInBackground,
        <Object?>[normalized, widget.allFiles, widget.basePath],
      )).cast<String>().toSet();
      final Set<String> selected = <String>{};
      _collectInitialSelection(_root, ignored, false, selected);
      _selected = selected;
      _initialSelection
        ..clear()
        ..addAll(selected);
      _primePickerSelected(_root, _selected);
      _previewWorker?.dispose();
      _previewWorker = null;
      _previewNotifier.value = normalized;
      _editedText = normalized;
      await _startWorker();
      widget.onExternalEdit?.call();
      if (!mounted) return;
      setState(() => _selectionRevision.value++);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to edit .gitignore: $error')),
      );
    } finally {
      _externalEditorBusy = false;
      if (tempDir != null) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 720,
        height: 600,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: ThemeService.instance.palette.value.surface,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Update .gitignore'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: ThemeService.instance.palette.value.text,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          _t('Checked files will be excluded by Git.'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tooltip(
                    message: _t('Edit .gitignore in a new window'),
                    child: HoverIconButton(
                      onPress: _openExternalEditor,
                      svgPath: 'res/icons/edit.svg',
                      width: 28,
                      height: 28,
                      svgWidth: 13,
                      svgHeight: 13,
                      svgColor: ThemeService.instance.palette.value.muted,
                      hoverSvgColor: ThemeService.instance.palette.value.accent,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      radius: 5,
                      cursor: SystemMouseCursors.basic,
                    ),
                  ),
                  SizedBox(width: 4),
                  HoverIconButton(
                    onPress: () => Navigator.of(context).pop(),
                    svgPath: 'res/icons/close.svg',
                    width: 28,
                    height: 28,
                    svgWidth: 12,
                    svgHeight: 12,
                    svgColor: ThemeService.instance.palette.value.muted,
                    hoverSvgColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    radius: 5,
                    cursor: SystemMouseCursors.basic,
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: ThemeService.instance.palette.value.border,
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _previewBusy,
              builder: (BuildContext context, bool busy, Widget? child) {
                return (_analyzing || busy)
                    ? LinearProgressIndicator(
                        minHeight: 2,
                        backgroundColor:
                            ThemeService.instance.palette.value.border,
                        color: ThemeService.instance.palette.value.accent,
                      )
                    : SizedBox(height: 0);
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Builder(
                  builder: (BuildContext context) {
                    final Widget filePane = IgnorePointer(
                      ignoring: _analyzing,
                      child: _buildLazyFileList(),
                    );
                    final Widget previewPane = _buildPreview();
                    return ValueListenableBuilder<double>(
                      valueListenable: _splitRatio,
                      builder:
                          (
                            BuildContext context,
                            double splitRatio,
                            Widget? child,
                          ) {
                            return LayoutBuilder(
                              builder:
                                  (
                                    BuildContext context,
                                    BoxConstraints constraints,
                                  ) {
                                    const double handleWidth = 10;
                                    const double preferredMinLeft = 250;
                                    const double preferredMinRight = 240;
                                    final double available =
                                        (constraints.maxWidth - handleWidth)
                                            .clamp(0.0, double.infinity)
                                            .toDouble();
                                    final bool tight =
                                        available <
                                        preferredMinLeft + preferredMinRight;
                                    final double minLeft = tight
                                        ? 120
                                        : preferredMinLeft;
                                    final double minRight = tight
                                        ? 120
                                        : preferredMinRight;
                                    final double maxLeft =
                                        (available - minRight)
                                            .clamp(minLeft, available)
                                            .toDouble();
                                    final double leftWidth =
                                        (available * splitRatio)
                                            .clamp(minLeft, maxLeft)
                                            .toDouble();

                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SizedBox(
                                          width: leftWidth,
                                          child: filePane,
                                        ),
                                        MouseRegion(
                                          cursor: SystemMouseCursors
                                              .resizeLeftRight,
                                          onEnter: (_) =>
                                              _setSplitHovered(true),
                                          onExit: (_) =>
                                              _setSplitHovered(false),
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onHorizontalDragStart: (_) =>
                                                _setSplitDragging(true),
                                            onHorizontalDragUpdate:
                                                (DragUpdateDetails details) {
                                                  final double next =
                                                      leftWidth +
                                                      details.delta.dx;
                                                  _splitRatio.value =
                                                      (next / available)
                                                          .clamp(
                                                            minLeft / available,
                                                            maxLeft / available,
                                                          )
                                                          .toDouble();
                                                },
                                            onHorizontalDragEnd: (_) =>
                                                _setSplitDragging(false),
                                            onHorizontalDragCancel: () =>
                                                _setSplitDragging(false),
                                            child: SizedBox(
                                              width: handleWidth,
                                              child: Center(
                                                child: ValueListenableBuilder<bool>(
                                                  valueListenable: _splitActive,
                                                  builder:
                                                      (
                                                        BuildContext context,
                                                        bool active,
                                                        Widget? child,
                                                      ) {
                                                        return AnimatedContainer(
                                                          duration:
                                                              const Duration(
                                                                milliseconds:
                                                                    100,
                                                              ),
                                                          width: active ? 2 : 1,
                                                          height:
                                                              double.infinity,
                                                          color: active
                                                              ? ThemeService
                                                                    .instance
                                                                    .palette
                                                                    .value
                                                                    .accent
                                                              : ThemeService
                                                                    .instance
                                                                    .palette
                                                                    .value
                                                                    .border,
                                                        );
                                                      },
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Expanded(child: previewPane),
                                      ],
                                    );
                                  },
                            );
                          },
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: _selectionRevision,
                    builder: (BuildContext context, int value, Widget? child) {
                      return Text(
                        '${_selected.length} ${_t('files ignored')}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: ThemeService.instance.palette.value.muted,
                        ),
                      );
                    },
                  ),
                  const Spacer(),
                  HoverButton(
                    onPress: () => Navigator.of(context).pop(),
                    text: _t('Cancel'),
                    width: 78,
                    height: 32,
                    radius: 6,
                    fontSize: 12.5,
                    fontColor: ThemeService.instance.palette.value.muted,
                    hoverFontColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    cursor: SystemMouseCursors.basic,
                  ),
                  SizedBox(width: 8),
                  ValueListenableBuilder<bool>(
                    valueListenable: _previewBusy,
                    builder:
                        (
                          BuildContext context,
                          bool previewBusy,
                          Widget? child,
                        ) {
                          final bool disabled = _analyzing || previewBusy;
                          return IgnorePointer(
                            ignoring: disabled,
                            child: Opacity(
                              opacity: disabled ? 0.5 : 1,
                              child: HoverButton(
                                onPress: () {
                                  if (_analyzing || _previewBusy.value) return;
                                  Navigator.of(context).pop(
                                    GitignoreDialogResult(
                                      selectedFiles: _selected,
                                      editedText: _editedText,
                                    ),
                                  );
                                },
                                text: _t('Apply'),
                                width: 78,
                                height: 32,
                                radius: 6,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                background:
                                    ThemeService.instance.palette.value.accent,
                                hoverBackground:
                                    ThemeService.instance.palette.value.accent,
                                fontColor: Colors.white,
                                hoverFontColor: Colors.white,
                                cursor: SystemMouseCursors.basic,
                              ),
                            ),
                          );
                        },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_PickerRow> _flattenPickerRows() {
    final List<_PickerRow> rows = <_PickerRow>[];
    void walk(_PickerNode parent, int depth) {
      for (final _PickerNode child in parent.sortedChildren) {
        final bool expanded = child.isFolder && _expanded.contains(child.path);
        rows.add(
          _PickerRow(
            key: ValueKey<String>('picker-${child.path}'),
            node: child,
            depth: depth,
            selected: _selected,
            selectionRevision: _selectionRevision,
            expanded: expanded,
            onToggle: () => _toggleNode(child),
            onToggleExpanded: child.isFolder
                ? () => _toggleExpanded(child)
                : null,
          ),
        );
        if (expanded) walk(child, depth + 1);
      }
    }

    walk(_root, 0);
    return rows;
  }

  Widget _buildLazyFileList() {
    final List<_PickerRow> rows = _flattenPickerRows();
    return Container(
      decoration: BoxDecoration(
        color: ThemeService.instance.palette.value.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ThemeService.instance.palette.value.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: _analyzing && rows.isEmpty
            ? Center(
                child: Text(
                  _t('Preparing files...'),
                  style: TextStyle(
                    fontSize: 12,
                    color: ThemeService.instance.palette.value.muted,
                  ),
                ),
              )
            : Scrollbar(
                controller: _scrollController,
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemExtent: 30,
                  itemCount: rows.length,
                  itemBuilder: (BuildContext context, int index) => rows[index],
                ),
              ),
      ),
    );
  }

  static TextStyle _previewBaseStyle = TextStyle(
    fontFamily: kDiffFontFamily,
    fontFamilyFallback: kDiffFontFallback,
    fontSize: 11.5,
    height: 1.55,
    color: ThemeService.instance.palette.value.text,
  );

  final Map<String, TextSpan> _previewSpanCache = <String, TextSpan>{};

  String _previewLinesText = '';
  List<String> _previewLines = const <String>[];

  List<String> _previewLinesOf(String preview) {
    if (preview == _previewLinesText) return _previewLines;
    _previewLinesText = preview;
    return _previewLines = preview.split('\n');
  }

  TextSpan _buildPreviewSpan(String line) {
    final TextSpan? cached = _previewSpanCache[line];
    if (cached != null) return cached;

    final Color commentColor = ThemeService.instance.palette.value.muted;
    const Color ruleColor = Color(0xFF2E7D32);
    final Color negatedColor = ThemeService.instance.palette.value.danger;

    final Color color;
    if (line.trim().isEmpty) {
      color = _previewBaseStyle.color!;
    } else if (_commentLinePattern.hasMatch(line)) {
      color = commentColor;
    } else if (_negatedLinePattern.hasMatch(line)) {
      color = negatedColor;
    } else {
      color = ruleColor;
    }

    final TextSpan span;
    if (line.trim().isEmpty || _commentLinePattern.hasMatch(line)) {
      span = TextSpan(
        text: line,
        style: TextStyle(color: color),
      );
    } else {
      int contentStart = line.length - line.trimLeft().length;
      if (contentStart < line.length && line[contentStart] == '!') {
        contentStart++;
      }
      if (contentStart < line.length && line[contentStart] == '/') {
        contentStart++;
      }
      final String body = line.substring(contentStart);
      int suffixStart;
      if (body.endsWith('/')) {
        final int previousSlash = body.lastIndexOf('/', body.length - 2);
        suffixStart =
            contentStart + (previousSlash < 0 ? 0 : previousSlash + 1);
      } else {
        final int lastSlash = body.lastIndexOf('/');
        suffixStart = contentStart + (lastSlash < 0 ? 0 : lastSlash + 1);
      }
      final String prefix = line.substring(0, suffixStart);
      final String suffix = line.substring(suffixStart);
      span = TextSpan(
        style: TextStyle(color: color),
        children: <TextSpan>[
          if (prefix.isNotEmpty) TextSpan(text: prefix),
          TextSpan(
            text: suffix,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      );
    }
    if (_previewSpanCache.length > 4000) _previewSpanCache.clear();
    _previewSpanCache[line] = span;
    return span;
  }

  Widget _buildPreview() {
    return Container(
      decoration: BoxDecoration(
        color: ThemeService.instance.palette.value.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ThemeService.instance.palette.value.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
            child: Text(
              _t('.gitignore preview'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
          ),
          Divider(height: 1, color: ThemeService.instance.palette.value.border),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: _previewNotifier,
              builder: (BuildContext context, String preview, Widget? child) {
                final List<String> lines = _previewLinesOf(preview);
                return Scrollbar(
                  controller: _previewScrollController,
                  child: ListView.builder(
                    controller: _previewScrollController,
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: lines.length,
                    itemBuilder: (BuildContext context, int index) {
                      final String line = lines[index];
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: 38,
                              padding: const EdgeInsets.fromLTRB(0, 2, 8, 2),
                              alignment: Alignment.topRight,
                              decoration: BoxDecoration(
                                color: ThemeService
                                    .instance
                                    .palette
                                    .value
                                    .surfaceAlt,
                                border: Border(
                                  right: BorderSide(
                                    color: ThemeService
                                        .instance
                                        .palette
                                        .value
                                        .border,
                                  ),
                                ),
                              ),
                              child: Text(
                                '${index + 1}',
                                style: TextStyle(
                                  fontFamily: kDiffFontFamily,
                                  fontFamilyFallback: kDiffFontFallback,
                                  fontSize: 9.5,
                                  height: 1.55,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      ThemeService.instance.palette.value.muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(8, 2, 10, 2),
                                child: SelectableText.rich(
                                  TextSpan(
                                    style: _previewBaseStyle,
                                    children: <TextSpan>[
                                      _buildPreviewSpan(
                                        line.isEmpty ? ' ' : line,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerRow extends StatefulWidget {
  final _PickerNode node;
  final int depth;
  final Set<String> selected;
  final ValueListenable<int> selectionRevision;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback? onToggleExpanded;

  const _PickerRow({
    super.key,
    required this.node,
    required this.depth,
    required this.selected,
    required this.selectionRevision,
    required this.expanded,
    required this.onToggle,
    required this.onToggleExpanded,
  });

  @override
  State<_PickerRow> createState() => _PickerRowState();
}

class _PickerRowState extends State<_PickerRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: widget.selectionRevision,
      builder: (BuildContext context, int value, Widget? child) {
        return _buildRow();
      },
    );
  }

  Widget _buildRow() {
    final _PickerNode node = widget.node;
    final bool isFolder = node.isFolder;
    final bool enabled = node.fileCount > 0;
    final CheckState state;
    if (isFolder) {
      if (node.selectedCount == 0) {
        state = CheckState.unchecked;
      } else if (node.selectedCount == node.fileCount) {
        state = CheckState.checked;
      } else {
        state = CheckState.indeterminate;
      }
    } else {
      state = widget.selected.contains(node.path)
          ? CheckState.checked
          : CheckState.unchecked;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: node.isFolder && enabled ? widget.onToggleExpanded : null,
        child: Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: EdgeInsets.only(left: 4 + widget.depth * 16, right: 8),
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.hover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: node.isFolder
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleExpanded,
                        child: AnimatedRotation(
                          turns: widget.expanded ? 0 : -0.25,
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          child: TreeIcons.chevron(
                            expanded: true,
                            size: 15,
                            color: enabled
                                ? TreeIcons.chevronColor(widget.expanded)
                                : ThemeService.instance.palette.value.border,
                          ),
                        ),
                      )
                    : null,
              ),
              HoverCheckButton(
                value: state,
                tristate: node.isFolder,
                enabled: enabled,
                size: 14,
                radius: 3.5,
                uncheckedBorderColor:
                    ThemeService.instance.palette.value.border,
                uncheckedHoverBorderColor:
                    ThemeService.instance.palette.value.accent,
                uncheckedHoverBorderWidth: 1,
                indeterminateBorderColor:
                    ThemeService.instance.palette.value.accent,
                indeterminateHoverBorderColor:
                    ThemeService.instance.palette.value.accent,
                indeterminateInnerColor:
                    ThemeService.instance.palette.value.accent,
                indeterminateHoverInnerColor: ThemeService.instance.palette.value.accent,
                checkedBorderColor: ThemeService.instance.palette.value.accent,
                checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
                checkedBackgroundColor:
                    ThemeService.instance.palette.value.accent,
                checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
                checkIconSize: 9,
                mouseCursor: SystemMouseCursors.basic,
                onChanged: enabled ? (_) => widget.onToggle() : null,
              ),
              SizedBox(width: 8),
              if (node.isFolder)
                TreeIcons.folder(
                  expanded: widget.expanded,
                  color: enabled
                      ? TreeIcons.folderColor(widget.expanded)
                      : ThemeService.instance.palette.value.border,
                )
              else
                TreeIcons.file(
                  node.name,
                  color: enabled
                      ? TreeIcons.fileColor(node.name)
                      : ThemeService.instance.palette.value.border,
                ),
              SizedBox(width: 6),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.basic,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? widget.onToggle : null,
                      child: Text(
                        node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: node.isFolder
                              ? FontWeight.w500
                              : FontWeight.w400,
                          color: enabled
                              ? ThemeService.instance.palette.value.text
                              : ThemeService.instance.palette.value.border,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerNode {
  final String name;
  final String path;
  final bool isFolder;
  final _PickerNode? parent;
  final Map<String, _PickerNode> children = <String, _PickerNode>{};
  List<_PickerNode>? _sortedChildren;

  int fileCount = 0;
  int selectedCount = 0;

  _PickerNode(this.name, this.path, {required this.isFolder, this.parent});

  List<_PickerNode> get sortedChildren {
    final List<_PickerNode>? cached = _sortedChildren;
    if (cached != null) return cached;
    final List<_PickerNode> result = children.values.toList()
      ..sort((a, b) {
        if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return _sortedChildren = result;
  }
}

void _insertPickerPath(_PickerNode root, String file) {
  final List<String> parts = file.split('/');
  _PickerNode node = root;
  String path = '';
  for (int i = 0; i < parts.length; i++) {
    final String part = parts[i];
    if (part.isEmpty) continue;
    path = path.isEmpty ? part : '$path/$part';
    final bool isFile = i == parts.length - 1;
    node = node.children.putIfAbsent(
      part,
      () => _PickerNode(part, path, isFolder: !isFile, parent: node),
    );
  }
}

int _buildFileCounts(_PickerNode node) {
  if (!node.isFolder) {
    node.fileCount = 1;
    return 1;
  }
  int total = 0;
  for (final _PickerNode child in node.children.values) {
    total += _buildFileCounts(child);
  }
  node.fileCount = total;
  return total;
}

int _primePickerSelected(_PickerNode node, Set<String> selected) {
  if (!node.isFolder) {
    node.selectedCount = selected.contains(node.path) ? 1 : 0;
    return node.selectedCount;
  }
  int count = 0;
  for (final _PickerNode child in node.children.values) {
    count += _primePickerSelected(child, selected);
  }
  node.selectedCount = count;
  return count;
}
