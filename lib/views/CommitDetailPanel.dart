import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/AppSettings.dart';
import '../core/CommitDetail.dart';
import '../core/Fonts.dart';
import '../core/GitGraph.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../dialogs/DiffDialog.dart';
import '../widgets/HoverButton.dart';

class CommitDetailPanel extends StatefulWidget {
  final GitGraphNode node;
  final String rootPath;
  final VoidCallback onClose;

  const CommitDetailPanel({
    super.key,
    required this.node,
    required this.rootPath,
    required this.onClose,
  });

  @override
  State<CommitDetailPanel> createState() => _CommitDetailPanelState();
}

class _CommitDetailPanelState extends State<CommitDetailPanel> {
  CommitDetail? _detail;
  String? _error;
  bool _loading = true;

  String _t(String key) => LocalizationService.instance.t(key);

  AppPalette get _p => ThemeService.instance.palette.value;
  Color get _text => _p.text;
  Color get _muted => _p.muted;
  Color get _border => _p.border;
  static Color _tagColor = ThemeService.instance.palette.value.onTint(const Color(0xFF8250DF));
  static Color _localColor = ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043));
  static Color _remoteColor = ThemeService.instance.palette.value.onTint(const Color(0xFF3E7BFA));

  @override
  void initState() {
    super.initState();
    AppSettings.instance.language.addListener(_onLanguageChanged);
    ThemeService.instance.palette.addListener(_onAppearanceChanged);
    _load();
  }

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  void _onAppearanceChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AppSettings.instance.language.removeListener(_onLanguageChanged);
    ThemeService.instance.palette.removeListener(_onAppearanceChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CommitDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.hash != widget.node.hash ||
        oldWidget.rootPath != widget.rootPath) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _detail = null;
    });
    try {
      final CommitDetail detail = await CommitDetail.load(
        widget.rootPath,
        widget.node.hash,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error'.replaceFirst('ProcessException: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _p.surface,
        border: Border(left: BorderSide(color: _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeader(),
          Divider(height: 1, thickness: 1, color: _border),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: <Widget>[
          Text(
            _t('Commit'),
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontFamilyFallback: kUiFontFallback,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _text,
            ),
          ),
          const Spacer(),
          _IconAction(
            asset: 'res/icons/close.svg',
            size: 12,
            onTap: widget.onClose,
            tooltip: _t('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          _error!,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 11,
            color: _p.danger,
          ),
        ),
      );
    }

    final CommitDetail detail = _detail!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      children: <Widget>[
        Text(
          detail.subject.isEmpty ? _t('(no message)') : detail.subject,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 12.5,
            height: 1.45,
            fontWeight: FontWeight.w600,
            color: _text,
          ),
        ),
        const SizedBox(height: 8),
        _keyValue(_t('Hash'), detail.hash, mono: true, selectable: true),
        _keyValue(_t('Author'), '${detail.author} <${detail.email}>'),
        if (detail.date != null)
          _keyValue(_t('Date'), _formatDate(detail.date!)),
        const SizedBox(height: 10),
        _section(
          _t('Tags'),
          iconAsset: 'res/icons/tags.svg',
          items: detail.tags,
          color: _tagColor,
          emptyHint: _t('none'),
        ),
        _branchSection(detail),
        const SizedBox(height: 10),
        _buildStats(detail),
        const SizedBox(height: 12),
        if (detail.body.isNotEmpty) ...<Widget>[
          _SectionTitle(_t('Message')),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _p.surfaceAlt,
              borderRadius: BorderRadius.circular(6),
            ),
            child: SelectableText(
              detail.body,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11.5,
                height: 1.6,
                color: _p.text.withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (detail.files.isNotEmpty) ...<Widget>[
          _SectionTitle(_t('Changed files')),
          const SizedBox(height: 6),
          for (final CommitFileChange file in detail.files) _fileRow(file),
        ],
      ],
    );
  }

  Widget _branchSection(CommitDetail detail) {
    final List<Widget> chips = <Widget>[
      for (final String branch in detail.localBranches)
        _chip(branch, _localColor),
      for (final String branch in detail.remoteBranches)
        _chip(branch, _remoteColor),
      if (detail.remoteHead) _chip('remote HEAD', _tagColor),
      for (final String branch in detail.containingLocalBranches)
        _containsChip(branch, _localColor),
      for (final String branch in detail.containingRemoteBranches)
        _containsChip(branch, _remoteColor),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SvgPicture.asset(
                'res/icons/git.svg',
                width: 12,
                height: 12,
                colorFilter: ColorFilter.mode(_localColor, BlendMode.srcIn),
              ),
              const SizedBox(width: 5),
              Text(
                _t('Branches'),
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontFamilyFallback: kUiFontFallback,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          if (chips.isEmpty)
            Text(
              _t('none'),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11,
                color: ThemeService.instance.palette.value.muted,
              ),
            )
          else
            Wrap(spacing: 4, runSpacing: 4, children: chips),
        ],
      ),
    );
  }

  Widget _containsChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontFamilyFallback: kUiFontFallback,
          fontSize: 10.5,
          height: 1.3,
          color: color.withValues(alpha: 0.75),
        ),
      ),
    );
  }

  Widget _buildStats(CommitDetail detail) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionTitle(_t('Changes')),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Text(
              '${detail.filesChanged} ${_t(detail.filesChanged == 1 ? 'file' : 'files')}',
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11.5,
                color: _muted,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '+${detail.insertions}',
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043)),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '−${detail.deletions}',
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ThemeService.instance.palette.value.danger,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _fileRow(CommitFileChange file) {
    final String name = file.path.split('/').last;
    return _HoverableFileRow(
      onTap: () => showDiffDialog(
        context,
        rootPath: widget.rootPath,
        path: file.path,
        status: widget.node.shortHash,
        commit: widget.node.hash,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.insert_drive_file_outlined, size: 12, color: _muted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11,
                color: _p.text.withValues(alpha: 0.85),
              ),
            ),
          ),
          if (file.isBinary)
            Text(
              'bin',
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 10.5,
                color: _muted,
              ),
            )
          else ...<Widget>[
            Text(
              '+${file.added}',
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 10.5,
                color: ThemeService.instance.palette.value.onTint(const Color(0xFF2EA043)),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '−${file.deleted}',
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 10.5,
                color: ThemeService.instance.palette.value.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _keyValue(
    String key,
    String value, {
    bool mono = false,
    bool selectable = false,
  }) {
    final TextStyle style = TextStyle(
      fontFamily: mono ? kMonoFontFamily : kUiFontFamily,
      fontFamilyFallback: mono ? kMonoFontFallback : kUiFontFallback,
      fontSize: 11,
      height: 1.5,
      color: _text.withValues(alpha: 0.9),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 52,
            child: Text(
              key,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11,
                height: 1.5,
                color: _muted,
              ),
            ),
          ),
          Expanded(
            child: selectable
                ? SelectableText(value, style: style)
                : Text(value, style: style),
          ),
        ],
      ),
    );
  }

  Widget _section(
    String title, {
    required String iconAsset,
    required List<String> items,
    required Color color,
    required String emptyHint,
    Map<String, Color> itemColors = const <String, Color>{},
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SvgPicture.asset(
                iconAsset,
                width: 12,
                height: 12,
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontFamilyFallback: kUiFontFallback,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          if (items.isEmpty)
            Text(
              emptyHint,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontFamilyFallback: kUiFontFallback,
                fontSize: 11,
                color: ThemeService.instance.palette.value.muted,
              ),
            )
          else
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: <Widget>[
                for (final String item in items)
                  _chip(item, itemColors[item] ?? color),
              ],
            ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontFamilyFallback: kUiFontFallback,
          fontSize: 10.5,
          height: 1.3,
          color: color,
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: kUiFontFamily,
        fontFamilyFallback: kUiFontFallback,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: ThemeService.instance.palette.value.text,
      ),
    );
  }
}

class _IconAction extends StatefulWidget {
  final String asset;
  final double size;
  final VoidCallback onTap;
  final String tooltip;

  const _IconAction({
    required this.asset,
    required this.size,
    required this.onTap,
    required this.tooltip,
  });

  @override
  State<_IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<_IconAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: _hovered
                  ? ThemeService.instance.palette.value.hover
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: SvgPicture.asset(
              widget.asset,
              width: widget.size,
              height: widget.size,
              colorFilter: ColorFilter.mode(
                ThemeService.instance.palette.value.muted,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoverableFileRow extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _HoverableFileRow({required this.child, required this.onTap});

  @override
  State<_HoverableFileRow> createState() => _HoverableFileRowState();
}

class _HoverableFileRowState extends State<_HoverableFileRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: HoverSurface(
            hovered: _hovered,
            background: Colors.transparent,
            hoverBackground: ThemeService.instance.palette.value.hover,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            borderRadius: BorderRadius.circular(4),
            builder: (BuildContext context, double t) => widget.child,
          ),
        ),
      ),
    );
  }
}
