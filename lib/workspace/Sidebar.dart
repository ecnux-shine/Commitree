import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../views/DirectoryTree.dart';
import '../core/Fonts.dart';
import '../views/HistoryView.dart';
import '../widgets/HoverButton.dart';
import '../core/AppSettings.dart';
import '../core/Localization.dart';
import '../core/RepoWatcher.dart';
import '../core/ThemeService.dart';
import '../views/StagingArea.dart';

class Sidebar extends StatefulWidget {
  static const double minWidth = 274;

  static const double maxWidth = 560;

  static const double defaultWidth = 300;

  const Sidebar({super.key});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  int _selectedTab = 0;
  bool _historyEnabled = false;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    ThemeService.instance.palette.addListener(_onPaletteChanged);
    AppSettings.instance.language.addListener(_onPaletteChanged);
    RepoWatcher.instance.ensureStarted();
    _historyEnabled = RepoWatcher.instance.hasGitRepository;
  }

  @override
  void dispose() {
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    ThemeService.instance.palette.removeListener(_onPaletteChanged);
    AppSettings.instance.language.removeListener(_onPaletteChanged);
    super.dispose();
  }

  void _onPaletteChanged() {
    if (mounted) setState(() {});
  }

  void _onRepositoryChanged() {
    if (!mounted) return;
    final bool enabled = RepoWatcher.instance.hasGitRepository;
    if (!enabled && _selectedTab == 2) {
      setState(() {
        _selectedTab = 0;
        _historyEnabled = false;
      });
    } else if (enabled != _historyEnabled) {
      setState(() => _historyEnabled = enabled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final bool historyEnabled = RepoWatcher.instance.hasGitRepository;
    if (historyEnabled != _historyEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final bool current = RepoWatcher.instance.hasGitRepository;
        if (current != _historyEnabled) {
          setState(() => _historyEnabled = current);
        }
      });
    }

    return Container(
      color: palette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SidebarTabBar(
            selectedIndex: _selectedTab,
            historyEnabled: historyEnabled,
            onChanged: (index) {
              if (index == 2 && !historyEnabled) return;
              if (index == _selectedTab) return;
              setState(() => _selectedTab = index);
            },
          ),
          Divider(height: 1, thickness: 1, color: palette.border),
          Expanded(child: _SidebarContent(selectedIndex: _selectedTab)),
        ],
      ),
    );
  }
}

class _SidebarContent extends StatelessWidget {
  final int selectedIndex;

  const _SidebarContent({required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _SlidingPage(
            selected: selectedIndex == 0,
            offset: selectedIndex == 0 ? Offset.zero : const Offset(-1, 0),
            child: const DirectoryTree(),
          ),
          _SlidingPage(
            selected: selectedIndex == 1,
            offset: selectedIndex == 1
                ? Offset.zero
                : Offset(selectedIndex < 1 ? 1 : -1, 0),
            child: const StagingArea(),
          ),
          _SlidingPage(
            selected: selectedIndex == 2,
            offset: selectedIndex == 2 ? Offset.zero : const Offset(1, 0),
            child: const HistoryView(),
          ),
        ],
      ),
    );
  }
}

class _SlidingPage extends StatelessWidget {
  final bool selected;
  final Offset offset;
  final Widget child;

  const _SlidingPage({
    required this.selected,
    required this.offset,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      offset: offset,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: IgnorePointer(
        ignoring: !selected,
        child: ExcludeSemantics(
          excluding: !selected,
          child: TickerMode(enabled: selected, child: child),
        ),
      ),
    );
  }
}

class _SidebarTabBar extends StatelessWidget {
  final int selectedIndex;
  final bool historyEnabled;
  final ValueChanged<int> onChanged;

  const _SidebarTabBar({
    required this.selectedIndex,
    required this.historyEnabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: palette.surfaceAlt,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: palette.border),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const double gap = 4;
            final double tabWidth = (constraints.maxWidth - gap * 2) / 3;
            final double alignment = selectedIndex == 0
                ? -1
                : selectedIndex == 1
                ? 0
                : 1;

            return Stack(
              fit: StackFit.expand,
              children: [
                AnimatedAlign(
                  alignment: Alignment(alignment, 0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: SizedBox(
                    width: tabWidth,
                    height: constraints.maxHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(5),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SidebarTab(
                        text: LocalizationService.instance.t('Directory'),
                        iconPath: 'res/icons/directory.svg',
                        selected: selectedIndex == 0,
                        onTap: () => onChanged(0),
                      ),
                    ),
                    const SizedBox(width: gap),
                    Expanded(
                      child: _SidebarTab(
                        text: LocalizationService.instance.t('Staging'),
                        iconPath: 'res/icons/staging.svg',
                        selected: selectedIndex == 1,
                        onTap: () => onChanged(1),
                      ),
                    ),
                    const SizedBox(width: gap),
                    Expanded(
                      child: _SidebarTab(
                        text: LocalizationService.instance.t('History'),
                        iconPath: 'res/icons/history.svg',
                        selected: selectedIndex == 2,
                        enabled: historyEnabled,
                        onTap: () => onChanged(2),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SidebarTab extends StatefulWidget {
  final String text;
  final String iconPath;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _SidebarTab({
    required this.text,
    required this.iconPath,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  @override
  State<_SidebarTab> createState() => _SidebarTabState();
}

class _SidebarTabState extends State<_SidebarTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final bool selected = widget.selected;
    final bool enabled = widget.enabled;
    final Color foreground = !enabled
        ? palette.muted.withValues(alpha: 0.45)
        : selected
        ? palette.text
        : (_hovered ? palette.text : palette.muted);

    final Color hoverForeground = !enabled
        ? palette.muted.withValues(alpha: 0.45)
        : palette.text;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: enabled
          ? (_) {
              if (!_hovered) setState(() => _hovered = true);
            }
          : null,
      onExit: enabled
          ? (_) {
              if (_hovered) setState(() => _hovered = false);
            }
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onTap : null,
        child: HoverSurface(
          hovered: enabled && _hovered,
          background: Colors.transparent,
          hoverBackground: enabled && !selected
              ? palette.hover
              : Colors.transparent,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          borderRadius: BorderRadius.circular(5),
          builder: (BuildContext context, double t) {
            final Color color = hoverLerp(foreground, hoverForeground, t);
            return Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    widget.iconPath,
                    width: 14,
                    height: 14,
                    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                  ),
                  const SizedBox(width: 4),
                  DefaultTextStyle(
                    style: DefaultTextStyle.of(context).style.copyWith(
                      fontFamily: kUiFontFamily,
                      fontFamilyFallback: kUiFontFallback,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: color,
                    ),
                    child: Text(
                      widget.text,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
