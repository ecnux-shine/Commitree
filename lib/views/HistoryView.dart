import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/AppSettings.dart';
import '../core/Fonts.dart';
import '../core/Localization.dart';
import '../core/RepoWatcher.dart';
import '../core/ThemeService.dart';
import '../core/TreeIcons.dart';
import '../core/CommitSelection.dart';
import '../core/CommitContextMenu.dart';
import '../core/AppPopup.dart';
import '../core/GitExec.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({super.key});

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  static const int _pageSize = 100;

  final ScrollController _scrollController = ScrollController();

  List<_CommitEntry> _commits = const <_CommitEntry>[];
  Timer? _reloadTimer;
  int _reloadVersion = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  String? _rootPath;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.historyRevision.addListener(_onHistoryChanged);
    RepoWatcher.instance.ensureStarted();
    _rootPath = RepoWatcher.instance.rootPath;
    _scrollController.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    RepoWatcher.instance.historyRevision.removeListener(_onHistoryChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final ScrollPosition position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    AppSettings.instance.language.removeListener(_onLanguageChanged);
    ThemeService.instance.palette.removeListener(_onLanguageChanged);
  }

  void _onHistoryChanged() {
    if (!mounted) return;
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 120), () => _reload());
  }

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  void _onRepositoryChanged() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    _onHistoryChanged();
  }

  Future<void> _reload() async {
    final int version = ++_reloadVersion;
    final String? root = RepoWatcher.instance.rootPath;
    final bool hasGit = RepoWatcher.instance.hasGitRepository;

    if (!mounted) return;
    if (root != _rootPath) {
      setState(() {
        _rootPath = root;
        _commits = const <_CommitEntry>[];
        _hasMore = true;
        _error = null;
      });
    }

    if (root == null || !hasGit) {
      setState(() {
        _loading = false;
        _loadingMore = false;
        _commits = const <_CommitEntry>[];
        _hasMore = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });

    try {
      final _LogPage page = await _queryLog(root, 0);
      if (!mounted || version != _reloadVersion) return;
      setState(() {
        _loading = false;
        _commits = page.commits;
        _hasMore = page.error == null && page.hasMore;
        _error = page.error;
      });
    } on ProcessException {
      if (!mounted || version != _reloadVersion) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _commits = const <_CommitEntry>[];
        _hasMore = false;
        _error = LocalizationService.instance.t('Git is not available');
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final String? root = RepoWatcher.instance.rootPath;
    if (root == null || !RepoWatcher.instance.hasGitRepository) return;

    final int version = _reloadVersion;
    setState(() => _loadingMore = true);

    try {
      final _LogPage page = await _queryLog(root, _commits.length);
      if (!mounted || version != _reloadVersion) return;
      if (page.error != null) {
        setState(() {
          _loadingMore = false;
          _hasMore = false;
        });
        _showLoadMoreError(page.error!);
        return;
      }
      setState(() {
        _loadingMore = false;
        _commits = <_CommitEntry>[..._commits, ...page.commits];
        _hasMore = page.hasMore;
      });
    } on ProcessException {
      if (!mounted || version != _reloadVersion) return;
      setState(() {
        _loadingMore = false;
        _hasMore = false;
      });
      _showLoadMoreError(
        LocalizationService.instance.t('Git is not available'),
      );
    }
  }

  Future<_LogPage> _queryLog(String root, int skip) async {
    final ProcessResult result = await GitExec.run(
      <String>[
        '-C',
        root,
        'log',
        '--skip=$skip',
        '-n',
        '${_pageSize + 1}',
        '-z',
        '--date=format:%Y-%m-%d',
        '--pretty=format:%H%x1f%h%x1f%an%x1f%ad%x1f%s',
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
      return _LogPage(
        commits: const <_CommitEntry>[],
        error: noCommits ? null : message,
      );
    }

    final List<_CommitEntry> commits = _parseLog(result.stdout as String);
    final bool hasMore = commits.length > _pageSize;
    return _LogPage(
      commits: hasMore ? commits.sublist(0, _pageSize) : commits,
      hasMore: hasMore,
    );
  }

  void _showLoadMoreError(String message) {
    if (!mounted) return;
    AppPopup.error(
      context,
      message,
      title: LocalizationService.instance.t('Unable to load history'),
    );
  }

  static String _firstLine(ProcessResult result) {
    final String stderr = (result.stderr as String).trim();
    final String text = stderr.isNotEmpty
        ? stderr
        : (result.stdout as String).trim();
    if (text.isEmpty) return 'Git command failed';
    return text.split('\n').first.trim();
  }

  static List<_CommitEntry> _parseLog(String output) {
    final List<_CommitEntry> commits = <_CommitEntry>[];
    for (final String record in output.split('\u0000')) {
      final String text = record.trim();
      if (text.isEmpty) continue;
      final List<String> parts = text.split('\u001f');
      if (parts.length < 5) continue;
      commits.add(
        _CommitEntry(
          hash: parts[0],
          shortHash: parts[1],
          author: parts[2],
          date: parts[3],
          subject: parts[4],
        ),
      );
    }
    return commits;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Row(
            children: [
              Text(
                LocalizationService.instance.t('Commits'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              const Spacer(),
              Text(
                '${_commits.length}${_hasMore ? '+' : ''}',
                style: TextStyle(
                  fontSize: 11,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading && _commits.isEmpty) {
      return Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 1.8,
            color: ThemeService.instance.palette.value.accent,
          ),
        ),
      );
    }

    if (_error != null) {
      return _HistoryEmpty(
        title: LocalizationService.instance.t('Unable to load history'),
        subtitle: _error,
      );
    }

    if (_commits.isEmpty) {
      return _HistoryEmpty(
        title: LocalizationService.instance.t('No commits yet'),
        subtitle: LocalizationService.instance.t('Commits will appear here.'),
      );
    }

    final int itemCount = _commits.length + (_hasMore ? 1 : 0);

    return Scrollbar(
      controller: _scrollController,
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.only(top: 2, bottom: 8),
        itemCount: itemCount,
        separatorBuilder: (BuildContext context, int index) => Divider(
          height: 1,
          thickness: 1,
          indent: 24,
          endIndent: 12,
          color: ThemeService.instance.palette.value.border,
        ),
        itemBuilder: (BuildContext context, int index) {
          if (index >= _commits.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: Color(0xFFB4B9C0),
                  ),
                ),
              ),
            );
          }
          return _CommitRow(commit: _commits[index]);
        },
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _HistoryEmpty({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TreeIcons.history(
              size: 26,
              color: ThemeService.instance.palette.value.muted,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: ThemeService.instance.palette.value.muted,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LogPage {
  final List<_CommitEntry> commits;
  final String? error;
  final bool hasMore;

  const _LogPage({
    this.commits = const <_CommitEntry>[],
    this.error,
    this.hasMore = false,
  });
}

class _CommitEntry {
  final String hash;
  final String shortHash;
  final String author;
  final String date;
  final String subject;

  const _CommitEntry({
    required this.hash,
    required this.shortHash,
    required this.author,
    required this.date,
    required this.subject,
  });
}

class _CommitRow extends StatefulWidget {
  final _CommitEntry commit;

  const _CommitRow({required this.commit});

  @override
  State<_CommitRow> createState() => _CommitRowState();
}

class _CommitRowState extends State<_CommitRow> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    CommitSelection.events.addListener(_onSelectionChanged);
  }

  @override
  void dispose() {
    CommitSelection.events.removeListener(_onSelectionChanged);
    super.dispose();
  }

  void _onSelectionChanged() {
    if (mounted) setState(() {});
  }

  bool get _selected =>
      CommitSelection.events.value?.hash == widget.commit.hash;

  @override
  Widget build(BuildContext context) {
    final _CommitEntry commit = widget.commit;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => CommitSelection.select(commit.hash),
        onSecondaryTapUp: (TapUpDetails details) =>
            CommitContextMenu.request(commit.hash, details.globalPosition),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: BoxDecoration(
            color: _selected
                ? ThemeService.instance.palette.value.selection
                : (_hovered
                      ? ThemeService.instance.palette.value.hover
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: ThemeService.instance.palette.value.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      commit.subject,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          commit.shortHash,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: ThemeService.instance.palette.value.accent,
                            fontFamily: kMonoFontFamily,
                            fontFamilyFallback: kMonoFontFallback,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            commit.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ThemeService.instance.palette.value.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          commit.date,
                          style: TextStyle(
                            fontSize: 10,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
