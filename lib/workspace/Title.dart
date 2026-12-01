import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:window_manager/window_manager.dart';

import '../core/AppSettings.dart';
import '../core/AssetStore.dart';
import '../core/Localization.dart';
import '../core/ThemeService.dart';
import '../core/Fonts.dart';
import '../core/GitMenuAction.dart';
import '../core/PathText.dart';
import '../core/RecentProjects.dart';
import '../core/RepoWatcher.dart';
import '../core/RemoteService.dart';
import '../dialogs/SettingsDialog.dart';
import '../menu/RadioButtonGroup.dart';
import '../menu/DivLine.dart';
import '../menu/MenuButton.dart';
import '../menu/SubMenuButton.dart';
import '../menu/ToolButton.dart';
import '../menu/ToolsMenu.dart';
import '../menu/ToolsRow.dart';
import 'TitleActions.dart';
import 'TitleRow.dart';
import '../core/GitExec.dart';

class AppTitleBar extends StatefulWidget {
  final String icon;

  const AppTitleBar({super.key, required this.icon});

  @override
  State<AppTitleBar> createState() => AppTitleBarState();
}

class AppTitleBarState extends State<AppTitleBar>
    with TitleActions<AppTitleBar> {
  double _winWidth = 1280;
  String? _remoteLabel;
  String? _remoteRoot;
  int? _remoteGeneration;
  int _remoteRequest = 0;

  @override
  void initState() {
    super.initState();
    RepoWatcher.instance.ensureStarted();
    RepoWatcher.instance.addListener(_onRepositoryChanged);
    AppSettings.instance.theme.addListener(_onThemeChanged);
    AppSettings.instance.language.addListener(_onThemeChanged);
    ThemeService.instance.palette.addListener(_onThemeChanged);
    AssetStore.instance.themes.addListener(_onThemeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AssetStore.instance.refresh();
    });
    _refreshRemoteLabel();
  }

  @override
  void dispose() {
    AppSettings.instance.theme.removeListener(_onThemeChanged);
    AppSettings.instance.language.removeListener(_onThemeChanged);
    ThemeService.instance.palette.removeListener(_onThemeChanged);
    AssetStore.instance.themes.removeListener(_onThemeChanged);
    RepoWatcher.instance.removeListener(_onRepositoryChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  String _t(String key) => LocalizationService.instance.t(key);

  void _onRepositoryChanged() {
    _refreshRemoteLabel();
  }

  Future<void> _refreshRemoteLabel() async {
    final String? root = RepoWatcher.instance.rootPath;
    final int generation = RepoWatcher.instance.generation;
    if (root == _remoteRoot && generation == _remoteGeneration) return;

    final int request = ++_remoteRequest;
    final bool changed = root != _remoteRoot || generation != _remoteGeneration;
    _remoteRoot = root;
    _remoteGeneration = generation;
    if (changed) _remoteLabel = null;

    if (root == null || !RepoWatcher.instance.hasGitRepository) {
      if (mounted && request == _remoteRequest) {
        setState(() => _remoteLabel = null);
      }
      return;
    }

    String? label;
    try {
      final ProcessResult names = await GitExec.run(
        <String>['-C', root, 'remote'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      final List<String> remotes = (names.stdout as String)
          .split('\n')
          .map((String line) => line.trim())
          .where((String line) => line.isNotEmpty)
          .toList();
      if (names.exitCode == 0 && remotes.isNotEmpty) {
        final String remote = remotes.contains('origin')
            ? 'origin'
            : remotes.first;
        final ProcessResult urlResult = await GitExec.run(
          <String>['-C', root, 'remote', 'get-url', remote],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (urlResult.exitCode == 0) {
          label = _formatRemote(remote, (urlResult.stdout as String).trim());
        }
      }
    } on ProcessException {
      label = null;
    }

    if (!mounted || request != _remoteRequest) return;
    setState(() => _remoteLabel = label);
  }

  static String? _formatRemote(String name, String raw) {
    if (raw.isEmpty) return null;

    String host = '';
    String path = raw;
    final Uri? uri = Uri.tryParse(raw);
    if (uri != null && uri.host.isNotEmpty) {
      host = uri.host;
      path = uri.path;
    } else {
      final int at = raw.indexOf('@');
      final int colon = at >= 0 ? raw.indexOf(':', at + 1) : -1;
      if (at >= 0 && colon > at + 1) {
        host = raw.substring(at + 1, colon);
        path = raw.substring(colon + 1);
      }
    }

    if (host.isEmpty) return null;
    path = path.replaceAll('\\', '/');
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.isEmpty) return null;
    if (!path.endsWith('.git')) path = '$path.git';
    return '$name@$host:$path';
  }

  static double _menuWidth(List<String> labels, {double min = 96}) {
    double widest = 0;
    for (final String label in labels) {
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontFamilyFallback: kUiFontFallback,
            fontSize: 13,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      widest = painter.width > widest ? painter.width : widest;
      painter.dispose();
    }
    return (widest + 20 + 8 + 12).clamp(min, 320).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> allThemes = <String>[
      'Light',
      'Dark',
      ...AssetStore.instance.themes.value,
    ];
    final List<String> shownThemes = allThemes.take(5).toList();
    final bool hasMoreThemes = allThemes.length > shownThemes.length;
    final int selectedTheme = shownThemes.indexOf(
      AppSettings.instance.theme.value,
    );
    return TitleRow(
      onWindowChanged: (width, height) {
        _winWidth = width;
        setState(() {});
      },
      children: [
        DragToMoveArea(
          child: Container(
            margin: const EdgeInsets.only(left: 10),
            child: Image.asset(widget.icon, width: 20, height: 20),
          ),
        ),
        SizedBox(width: 10),
        ToolsRow(
          spacing: 8,
          children: [
            MenuButton(
              height: 28,
              text: _t("File"),
              menu: ToolsMenu(
                width: _menuWidth(const <String>[
                  "New Repository",
                  "Open Folder",
                  "Clone Repository",
                  "Close Project",
                  "Exit",
                ]),
                children: [
                  ToolButton(
                    onPress: createRepository,
                    text: _t("New Repository"),
                  ),
                  ToolButton(onPress: openFolder, text: _t("Open Folder")),
                  ToolButton(
                    onPress: cloneRepository,
                    text: _t("Clone Repository"),
                  ),
                  DivLine(),
                  ToolButton(onPress: closeProject, text: _t("Close Project")),
                  ToolButton(onPress: exitApp, text: _t("Exit")),
                ],
              ),
            ),
            MenuButton(
              height: 28,
              text: _t("Edit"),
              menu: ToolsMenu(
                width: _menuWidth(const <String>[
                  "New branch",
                  "Commit amend",
                  "Cherry pick",
                  "Merge",
                  "Revert",
                  "Reset",
                  "Move branch",
                ]),
                children: [
                  ToolButton(
                    onPress: () =>
                        GitMenuActions.request(GitMenuAction.newBranch),
                    text: _t("New branch"),
                  ),
                  ToolButton(
                    onPress: () =>
                        GitMenuActions.request(GitMenuAction.commitAmend),
                    text: _t("Commit amend"),
                  ),
                  ToolButton(
                    onPress: () =>
                        GitMenuActions.request(GitMenuAction.restore),
                    text: _t("Restore"),
                  ),
                  DivLine(),
                  SubMenuButton(
                    text: _t("Rebase"),
                    menu: ToolsMenu(
                      width: _menuWidth(const <String>[
                        "Rebase",
                        "Interactive rebase",
                        "Cherry pick",
                      ], min: 160),
                      children: [
                        ToolButton(
                          onPress: () =>
                              GitMenuActions.request(GitMenuAction.rebase),
                          text: _t("Rebase"),
                        ),
                        ToolButton(
                          onPress: () => GitMenuActions.request(
                            GitMenuAction.interactiveRebase,
                          ),
                          text: _t("Interactive rebase"),
                        ),
                        ToolButton(
                          onPress: () =>
                              GitMenuActions.request(GitMenuAction.cherryPick),
                          text: _t("Cherry pick"),
                        ),
                      ],
                    ),
                  ),
                  ToolButton(
                    onPress: () => GitMenuActions.request(GitMenuAction.merge),
                    text: _t("Merge"),
                  ),
                  ToolButton(
                    onPress: () => GitMenuActions.request(GitMenuAction.revert),
                    text: _t("Revert"),
                  ),
                  ToolButton(
                    onPress: () => GitMenuActions.request(GitMenuAction.reset),
                    text: _t("Reset"),
                  ),
                  ToolButton(
                    onPress: () =>
                        GitMenuActions.request(GitMenuAction.moveBranch),
                    text: _t("Move branch"),
                  ),
                ],
              ),
            ),
            MenuButton(
              height: 28,
              text: _t("Remote"),
              menu: ToolsMenu(
                width: _menuWidth(const <String>[
                  "Add remote",
                  "Fetch",
                  "Pull",
                  "Push",
                  "Force push",
                  "Sync tags",
                ]),
                children: [
                  ToolButton(
                    onPress: () => RemoteService.addRemote(context),
                    text: _t("Add remote"),
                  ),
                  DivLine(),
                  ToolButton(
                    onPress: () => RemoteService.fetchDefault(context),
                    text: _t("Fetch"),
                  ),
                  ToolButton(
                    onPress: () => RemoteService.pull(context),
                    text: _t("Pull"),
                  ),
                  ToolButton(
                    onPress: () => RemoteService.push(context),
                    text: _t("Push"),
                  ),
                  DivLine(),
                  ToolButton(
                    onPress: () => RemoteService.forcePush(context),
                    text: _t("Force push"),
                  ),
                  ToolButton(
                    onPress: () => RemoteService.syncTags(context),
                    text: _t("Sync tags"),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Spacer(),
        ListenableBuilder(
          listenable: RepoWatcher.instance,
          builder: (context, _) {
            final String? root = RepoWatcher.instance.rootPath;
            final String path = _remoteLabel ?? (root ?? 'No repository');
            final double width = (_winWidth * 0.34).clamp(220.0, 520.0);
            final double menuWidth = width.clamp(320.0, 520.0);
            final List<RecentProject> recent = RecentProjects.instance.load();
            return Stack(
              alignment: Alignment.center,
              children: [
                MenuButton(
                  height: 22,
                  width: width,
                  text: shortenPathToWidth(path, width - 46),
                  alignment: MenuButtonAlignment.center,
                  padding: const EdgeInsets.only(left: 10, right: 28),
                  background: ThemeService.instance.palette.value.surfaceAlt,
                  border: Border.all(
                    color: ThemeService.instance.palette.value.border,
                    width: 1,
                  ),
                  radius: 8,
                  hoverBackground: ThemeService.instance.palette.value.hover,
                  menu: ToolsMenu(
                    width: menuWidth,
                    scaleAlignment: Alignment.topCenter,
                    children: recent.isEmpty
                        ? [
                            ToolButton(
                              onPress: () {},
                              text: _t('No recent projects'),
                              textAlign: TextAlign.center,
                            ),
                          ]
                        : recent
                              .map(
                                (RecentProject project) => ToolButton(
                                  text: shortenPathToWidth(
                                    project.displayPath,
                                    menuWidth - 34,
                                  ),
                                  textAlign: TextAlign.center,
                                  onPress: () => openFromRecent(project.path),
                                ),
                              )
                              .toList(),
                  ),
                ),
                Positioned(
                  right: 9,
                  child: IgnorePointer(
                    child: SvgPicture.asset(
                      'res/icons/chevron-down.svg',
                      width: 13,
                      height: 13,
                      colorFilter: ColorFilter.mode(
                        ThemeService.instance.palette.value.muted,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const Spacer(),
        MenuButton(
          alignment: MenuButtonAlignment.right,
          hoverBackground:
              AppSettings.instance.theme.value.toLowerCase() == 'dark'
              ? const Color(0xFF35383D)
              : const Color.fromARGB(102, 197, 197, 197),
          height: 25,
          width: 25,
          iconWidth: 18,
          iconHeight: 18,
          radius: 5,
          icon: "res/icons/setting.svg",
          menu: ToolsMenu(
            width: _menuWidth(<String>["Plugin", "Theme", "Setting", "About"]),
            children: [
              ToolButton(
                onPress: () => showSettingsDialog(
                  context,
                  initialSection: SettingsSection.options,
                ),
                text: _t("Plugin"),
              ),
              SubMenuButton(
                menuDirection: MenuDirection.left,
                text: _t("Theme"),
                menu: ToolsMenu(
                  width: _menuWidth(<String>[
                    ...shownThemes,
                    if (hasMoreThemes) "+ More",
                  ]),
                  children: <Widget>[
                    RadioButtonGroup(
                      onPress: (int index, List<bool> _) {
                        AppSettings.instance.setTheme(shownThemes[index]);
                      },
                      textList: shownThemes,
                      selected: selectedTheme < 0 ? null : selectedTheme,
                    ),
                    if (hasMoreThemes) ...<Widget>[
                      DivLine(),
                      ToolButton(
                        onPress: () => showSettingsDialog(
                          context,
                          initialSection: SettingsSection.options,
                        ),
                        text: _t("+ More"),
                        fontColor: ThemeService.instance.palette.value.accent,
                        hoverFontColor:
                            ThemeService.instance.palette.value.accent,
                      ),
                    ],
                  ],
                ),
              ),
              ToolButton(
                onPress: () => showSettingsDialog(
                  context,
                  initialSection: SettingsSection.options,
                ),
                text: _t("Setting"),
              ),
              DivLine(),
              ToolButton(
                onPress: () => showSettingsDialog(
                  context,
                  initialSection: SettingsSection.about,
                ),
                text: _t("About"),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
