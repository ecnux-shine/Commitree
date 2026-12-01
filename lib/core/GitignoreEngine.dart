library;

class GitignoreRule {
  GitignoreRule({
    required this.line,
    required this.negated,
    required this.directoryOnly,
    required this.regex,
  });

  final String line;
  final bool negated;
  final bool directoryOnly;
  final RegExp regex;
}

class GitignoreRuleMap {
  GitignoreRuleMap({
    required this.originalText,
    required this.rules,
    required this.filesByRule,
    required this.ignored,
  });

  final String originalText;
  final List<GitignoreRule> rules;

  final Map<String, Set<String>> filesByRule;

  final Set<String> ignored;
}

class GitignoreEngine {
  GitignoreEngine._();

  static List<GitignoreRule> parseRules(String text) {
    final List<GitignoreRule> rules = <GitignoreRule>[];
    for (final String rawLine in text.split(RegExp(r'\r?\n'))) {
      String line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      bool negated = false;
      if (line.startsWith('!')) {
        negated = true;
        line = line.substring(1);
      }
      if (line.isEmpty) continue;

      final bool directoryOnly = line.endsWith('/');
      if (directoryOnly) line = line.substring(0, line.length - 1);

      bool anchored = line.startsWith('/');
      if (anchored) line = line.substring(1);
      if (line.isEmpty) continue;

      if (line.contains('/')) anchored = true;

      rules.add(
        GitignoreRule(
          line: rawLine.trim(),
          negated: negated,
          directoryOnly: directoryOnly,
          regex: RegExp(_regex(line, anchored: anchored)),
        ),
      );
    }
    return rules;
  }

  static GitignoreRuleMap analyze({
    required String originalText,
    required List<String> allFiles,
    String basePath = '',
  }) {
    final List<GitignoreRule> rules = parseRules(originalText);
    final String prefix = basePath.isEmpty ? '' : '$basePath/';
    final Map<String, Set<String>> filesByRule = <String, Set<String>>{
      for (final GitignoreRule rule in rules) rule.line: <String>{},
    };
    final Set<String> ignored = <String>{};

    for (final String file in allFiles) {
      if (prefix.isNotEmpty && !file.startsWith(prefix)) continue;
      final String relative = prefix.isEmpty
          ? file
          : file.substring(prefix.length);

      bool isIgnored = false;
      for (final GitignoreRule rule in rules) {
        if (!_matches(relative, rule)) continue;
        filesByRule[rule.line]!.add(file);
        isIgnored = !rule.negated;
      }
      if (isIgnored) ignored.add(file);
    }

    return GitignoreRuleMap(
      originalText: originalText,
      rules: rules,
      filesByRule: filesByRule,
      ignored: ignored,
    );
  }

  static bool _matches(String path, GitignoreRule rule) {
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

  static String _regex(String glob, {required bool anchored}) {
    final String body = _globBody(glob);
    return anchored ? '^$body\$' : '(?:^|.*/)$body\$';
  }

  static String _globBody(String glob) {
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

  static String buildRules(Set<String> selectedFiles, List<String> allFiles) {
    return buildGitignoreRules(selectedFiles, allFiles);
  }

  static String buildUnignore(Set<String> removedFiles, List<String> allFiles) {
    return buildUnignoreRules(removedFiles, allFiles);
  }

  static String buildUpdatedText({
    required String originalText,
    required Set<String> initialSelected,
    required Set<String> selectedFiles,
    required List<String> allFiles,
  }) {
    return buildUpdatedGitignore(
      originalText: originalText,
      initialSelected: initialSelected,
      selectedFiles: selectedFiles,
      allFiles: allFiles,
    );
  }
}

String buildGitignoreRules(Set<String> selectedFiles, List<String> allFiles) {
  final Set<String> selected = selectedFiles.where(allFiles.contains).toSet();
  if (selected.isEmpty) return '';

  final RuleNode root = cachedRuleTree(allFiles);
  primeSelectedCounts(root, selected);
  return buildGitignoreLines(root, selected, isRoot: true).join('\n');
}

List<String>? ruleTreeCacheFiles;
RuleNode? ruleTreeCacheRoot;

RuleNode cachedRuleTree(List<String> allFiles) {
  if (identical(ruleTreeCacheFiles, allFiles) && ruleTreeCacheRoot != null) {
    return ruleTreeCacheRoot!;
  }
  final RuleNode root = buildRuleTree(allFiles);
  ruleTreeCacheFiles = allFiles;
  ruleTreeCacheRoot = root;
  return root;
}

RuleNode buildRuleTree(List<String> allFiles) {
  final RuleNode root = RuleNode(name: '', path: '', isFolder: true);
  for (final String file in allFiles) {
    final List<String> parts = file.split('/');
    RuleNode node = root;
    for (int i = 0; i < parts.length; i++) {
      final String part = parts[i];
      final bool isFile = i == parts.length - 1;
      final String path = node.path.isEmpty ? part : '${node.path}/$part';
      node = node.children.putIfAbsent(
        part,
        () => RuleNode(name: part, path: path, isFolder: !isFile),
      );
    }
  }
  return root;
}

int primeSelectedCounts(RuleNode node, Set<String> selected) {
  if (!node.isFolder) {
    return selected.contains(node.path) ? 1 : 0;
  }
  int count = 0;
  for (final RuleNode child in node.children.values) {
    count += primeSelectedCounts(child, selected);
  }
  node.selectedCount = count;
  return count;
}

List<String> buildGitignoreLines(
  RuleNode node,
  Set<String> selected, {
  bool isRoot = false,
}) {
  if (!node.isFolder) {
    return selected.contains(node.path)
        ? <String>['/${node.path}']
        : <String>[];
  }

  final int total = countRuleFiles(node);
  final int selectedCount = countRuleSelected(node, selected);
  if (!isRoot && selectedCount > 0 && selectedCount == total) {
    return <String>['/${node.path}/'];
  }
  if (selectedCount == 0) return <String>[];

  final List<String> recursive = recursiveGitignoreLines(node, selected);
  if (!isRoot) {
    final List<String> unselected = collectUnselectedFiles(node, selected);
    if (unselected.isNotEmpty) {
      final List<String> candidate = <String>['/${node.path}/'];
      for (final String file in unselected) {
        candidate.add('!/$file');
      }
      if (candidate.length <= recursive.length) return candidate;
    }
  }
  return recursive;
}

List<String> recursiveGitignoreLines(RuleNode node, Set<String> selected) {
  final List<String> lines = <String>[];
  final List<RuleNode> children = node.children.values.toList()
    ..sort(
      (RuleNode a, RuleNode b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

  final Map<String, List<RuleNode>> groups = <String, List<RuleNode>>{};
  for (final RuleNode child in children) {
    if (child.isFolder) continue;
    final String extension = fileExtension(child.name);
    groups.putIfAbsent(extension, () => <RuleNode>[]).add(child);
  }

  final List<String> extensions = groups.keys.toList()..sort();
  for (final String extension in extensions) {
    final List<RuleNode> group = groups[extension]!
      ..sort(
        (RuleNode a, RuleNode b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    final List<RuleNode> selectedGroup = group
        .where((RuleNode file) => selected.contains(file.path))
        .toList();
    if (selectedGroup.isEmpty) continue;
    final List<RuleNode> unselectedGroup = group
        .where((RuleNode file) => !selected.contains(file.path))
        .toList();

    if (extension.isNotEmpty && selectedGroup.length > 1) {
      final int wildcardLineCount = 1 + unselectedGroup.length;
      if (wildcardLineCount <= selectedGroup.length) {
        lines.add(
          node.path.isEmpty ? '/*.$extension' : '/${node.path}/*.$extension',
        );
        for (final RuleNode file in unselectedGroup) {
          lines.add('!/${file.path}');
        }
        continue;
      }
    }

    for (final RuleNode file in selectedGroup) {
      lines.add('/${file.path}');
    }
  }

  for (final RuleNode child in children) {
    if (!child.isFolder) continue;
    if (countRuleSelected(child, selected) == 0) continue;
    lines.addAll(buildGitignoreLines(child, selected));
  }
  return lines;
}

List<String> collectUnselectedFiles(RuleNode node, Set<String> selected) {
  final List<String> files = <String>[];
  void walk(RuleNode current) {
    if (!current.isFolder) {
      if (!selected.contains(current.path)) files.add(current.path);
      return;
    }
    for (final RuleNode child in current.children.values) {
      walk(child);
    }
  }

  walk(node);
  files.sort();
  return files;
}

int countRuleFiles(RuleNode node) {
  if (!node.isFolder) return 1;
  final int? cached = node.fileCount;
  if (cached != null) return cached;
  int count = 0;
  for (final RuleNode child in node.children.values) {
    count += countRuleFiles(child);
  }
  node.fileCount = count;
  return count;
}

int countRuleSelected(RuleNode node, Set<String> selected) {
  if (!node.isFolder) return selected.contains(node.path) ? 1 : 0;
  final int? cached = node.selectedCount;
  if (cached != null) return cached;
  int count = 0;
  for (final RuleNode child in node.children.values) {
    count += countRuleSelected(child, selected);
  }
  node.selectedCount = count;
  return count;
}

String fileExtension(String name) {
  final int dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1);
}

String buildUnignoreRules(Set<String> removedFiles, List<String> allFiles) {
  final Set<String> removed = removedFiles.where(allFiles.contains).toSet();
  if (removed.isEmpty) return '';

  final RuleNode root = cachedRuleTree(allFiles);
  primeSelectedCounts(root, removed);
  final List<String> lines = <String>[];
  emitUnignoreRules(root, removed, lines, isRoot: true);
  return lines.join('\n');
}

void emitUnignoreRules(
  RuleNode node,
  Set<String> removed,
  List<String> lines, {
  bool isRoot = false,
}) {
  if (!node.isFolder) {
    if (removed.contains(node.path)) lines.add('!/${node.path}');
    return;
  }

  final int total = countRuleFiles(node);
  final int removedCount = countRuleSelected(node, removed);
  if (!isRoot && removedCount > 0 && removedCount == total) {
    lines.add('!/${node.path}/');
    return;
  }
  if (removedCount == 0) return;

  final List<RuleNode> children = node.children.values.toList()
    ..sort(
      (RuleNode a, RuleNode b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
  for (final RuleNode child in children) {
    if (!child.isFolder) {
      if (removed.contains(child.path)) lines.add('!/${child.path}');
      continue;
    }
    if (countRuleSelected(child, removed) == 0) continue;
    emitUnignoreRules(child, removed, lines);
  }
}

String buildUpdatedGitignore({
  required String originalText,
  required Set<String> initialSelected,
  required Set<String> selectedFiles,
  required List<String> allFiles,
}) {
  final String original = originalText.replaceAll('\r\n', '\n').trimRight();
  final Set<String> added = selectedFiles.difference(initialSelected);
  final Set<String> removed = initialSelected.difference(selectedFiles);

  final String filtered = removeCoveredRules(original, selectedFiles, allFiles);
  final String withoutSelectedNegations = removeSelectedNegations(
    filtered,
    selectedFiles,
    allFiles,
  );
  final String cleaned = removeObsoleteNegations(
    removeRedundantNegations(withoutSelectedNegations, selectedFiles, allFiles),
    selectedFiles,
    allFiles,
  );
  final bool noSelectionChange = added.isEmpty && removed.isEmpty;
  if (noSelectionChange && cleaned == original) return original;

  final List<GitignoreTextRule> remainingRules = parseGitignoreTextRules(
    cleaned,
  );
  final Set<String> actuallyAdded = added
      .where((String file) => !isIgnoredByTextRules(file, remainingRules))
      .toSet();
  final Set<String> stillIgnored = removed
      .where((String file) => isIgnoredByTextRules(file, remainingRules))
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
        if (pathOfRule(rule) case final String path) path,
  };
  final List<String> effectiveRules = <String>[
    for (final String rule in newRules)
      if (!(rule.trimLeft().startsWith('!') &&
          positivePaths.contains(pathOfRule(rule))))
        rule,
  ];
  final String cleanedOpposites = removeOppositeRules(cleaned, effectiveRules);
  return applyRulesInPlace(cleanedOpposites, effectiveRules);
}

String buildUpdatedGitignoreInBackground(List<Object?> args) {
  return buildUpdatedGitignore(
    originalText: args[0]! as String,
    initialSelected: (args[1]! as List).cast<String>().toSet(),
    selectedFiles: (args[2]! as List).cast<String>().toSet(),
    allFiles: (args[3]! as List).cast<String>(),
  );
}

String removeSelectedNegations(
  String text,
  Set<String> selectedFiles,
  List<String> allFiles,
) {
  final List<String> lines = text.split('\n');
  final List<String> kept = <String>[];
  for (final String line in lines) {
    final GitignoreTextRule? rule = parseGitignoreTextRule(line);
    if (rule == null || !rule.negated) {
      kept.add(line);
      continue;
    }
    final List<String> matched = allFiles
        .where((String file) => matchesGitignoreTextRule(file, rule))
        .toList();
    if (matched.isNotEmpty && matched.every(selectedFiles.contains)) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n');
}

String removeRedundantNegations(
  String text,
  Set<String> selectedFiles,
  List<String> allFiles,
) {
  final List<String> lines = text.split('\n');
  final List<String> kept = <String>[];
  for (int index = 0; index < lines.length; index++) {
    final String line = lines[index];
    final GitignoreTextRule? rule = parseGitignoreTextRule(line);
    if (rule == null || !rule.negated) {
      kept.add(line);
      continue;
    }

    final List<String> matched = allFiles
        .where((String file) => matchesGitignoreTextRule(file, rule))
        .toList();
    if (matched.isEmpty || matched.any(selectedFiles.contains)) {
      kept.add(line);
      continue;
    }

    final List<String> without = <String>[
      for (int i = 0; i < lines.length; i++)
        if (i != index) lines[i],
    ];
    final List<GitignoreTextRule> remaining = parseGitignoreTextRules(
      without.join('\n'),
    );
    final bool stillNeeded = matched.any(
      (String file) => isIgnoredByTextRules(file, remaining),
    );
    if (!stillNeeded) continue;
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

String removeOppositeRules(String text, List<String> newRules) {
  if (text.isEmpty || newRules.isEmpty) return text;

  final List<String> positives = <String>[];
  final List<String> negatives = <String>[];
  for (final String rule in newRules) {
    final String? path = pathOfRule(rule);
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
    final String? path = pathOfRule(line);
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

String applyRulesInPlace(String text, List<String> newRules) {
  final List<String> lines = text.isEmpty ? <String>[] : text.split('\n');
  final List<String> pending = <String>[];
  final List<String> directoryRules = newRules
      .where(isPositiveDirectoryRule)
      .toList();

  for (final String rule in directoryRules) {
    final String? dir = pathOfRule(rule);
    if (dir == null) {
      pending.add(rule);
      continue;
    }

    int? insertAt;
    final List<String> kept = <String>[];
    for (final String line in lines) {
      final String? path = pathOfRule(line);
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

    int? similar;
    final String root = dir.split('/').first;
    for (int i = 0; i < lines.length; i++) {
      final String? path = pathOfRule(lines[i]);
      if (path != null && path.split('/').first == root) similar = i + 1;
    }
    if (similar != null) {
      lines.insert(similar, rule);
    } else {
      pending.add(rule);
    }
  }

  for (final String rule in newRules.where(
    (String rule) => !isPositiveDirectoryRule(rule),
  )) {
    if (lines.any((String line) => line.trim() == rule)) continue;
    final String? key = pathOfRule(rule);
    if (key == null) {
      pending.add(rule);
      continue;
    }

    int insertAt = -1;
    if (rule.trimLeft().startsWith('!')) {
      for (int i = 0; i < lines.length; i++) {
        final GitignoreTextRule? existing = parseGitignoreTextRule(lines[i]);
        if (existing == null || existing.negated) continue;
        if (matchesGitignoreTextRule(key, existing)) insertAt = i + 1;
      }
    }
    final String root = key.split('/').first;
    if (insertAt < 0) {
      for (int i = 0; i < lines.length; i++) {
        final String? path = pathOfRule(lines[i]);
        if (path == null) continue;
        if (path == key ||
            path.startsWith('$key/') ||
            key.startsWith('$path/') ||
            path.split('/').first == root) {
          insertAt = i + 1;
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

bool isPositiveDirectoryRule(String rule) {
  final String line = rule.trim();
  return line.length > 1 &&
      !line.startsWith('!') &&
      !line.startsWith('#') &&
      line.endsWith('/');
}

String? pathOfRule(String rawLine) {
  String line = rawLine.trim();
  if (line.isEmpty || line.startsWith('#')) return null;
  if (line.startsWith('!')) line = line.substring(1);
  if (line.endsWith('/')) line = line.substring(0, line.length - 1);
  if (line.startsWith('/')) line = line.substring(1);
  return line.isEmpty ? null : line;
}

String removeObsoleteNegations(
  String text,
  Set<String> selectedFiles,
  List<String> allFiles,
) {
  final List<String> kept = <String>[];
  for (final String line in text.split('\n')) {
    if (!line.trimLeft().startsWith('!')) {
      kept.add(line);
      continue;
    }
    final String? path = pathOfRule(line);
    if (path == null || path.contains('*') || path.contains('?')) {
      kept.add(line);
      continue;
    }
    final String prefix = '$path/';
    final Iterable<String> under = allFiles.where(
      (String file) => file.startsWith(prefix),
    );
    if (under.isNotEmpty &&
        !under.any((String file) => selectedFiles.contains(file))) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

String removeCoveredRules(
  String text,
  Set<String> selectedFiles,
  List<String> allFiles,
) {
  final List<String> kept = <String>[];
  for (final String line in text.split('\n')) {
    final GitignoreTextRule? rule = parseGitignoreTextRule(line);
    if (rule == null) {
      kept.add(line);
      continue;
    }

    final String? rulePath = pathOfRule(line);
    if (rulePath != null &&
        !rulePath.contains('*') &&
        !rulePath.contains('?')) {
      final String prefix = '$rulePath/';
      final Iterable<String> under = allFiles.where(
        (String file) => file.startsWith(prefix),
      );
      if (under.isNotEmpty &&
          under.every((String file) => !selectedFiles.contains(file))) {
        continue;
      }
    }

    final Iterable<String> matched = allFiles.where(
      (String file) => matchesGitignoreTextRule(file, rule),
    );
    if (matched.isNotEmpty &&
        matched.every((String file) => !selectedFiles.contains(file))) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n').trimRight();
}

class GitignoreTextRule {
  final bool negated;
  final bool directoryOnly;
  final RegExp regex;

  GitignoreTextRule({
    required this.negated,
    required this.directoryOnly,
    required this.regex,
  });
}

List<GitignoreTextRule> parseGitignoreTextRules(String text) {
  final List<GitignoreTextRule> rules = <GitignoreTextRule>[];
  for (final String line in text.split('\n')) {
    final GitignoreTextRule? rule = parseGitignoreTextRule(line);
    if (rule != null) rules.add(rule);
  }
  return rules;
}

GitignoreTextRule? parseGitignoreTextRule(String rawLine) {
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

  return GitignoreTextRule(
    negated: negated,
    directoryOnly: directoryOnly,
    regex: RegExp(textGitignoreRegex(line, anchored: anchored)),
  );
}

bool matchesGitignoreTextRule(String path, GitignoreTextRule rule) {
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

bool isIgnoredByTextRules(String path, List<GitignoreTextRule> rules) {
  bool ignored = false;
  for (final GitignoreTextRule rule in rules) {
    if (matchesGitignoreTextRule(path, rule)) ignored = !rule.negated;
  }
  return ignored;
}

String textGitignoreRegex(String glob, {required bool anchored}) {
  final String body = textGitignoreGlobBody(glob);
  return anchored ? '^$body\$' : '(?:^|.*/)$body\$';
}

String textGitignoreGlobBody(String glob) {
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

class RuleNode {
  final String name;
  final String path;
  final bool isFolder;
  final Map<String, RuleNode> children = <String, RuleNode>{};
  int? fileCount;
  int? selectedCount;

  RuleNode({required this.name, required this.path, required this.isFolder});
}
