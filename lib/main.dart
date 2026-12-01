import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'core/AboutInfo.dart';
import 'core/AppSettings.dart';
import 'core/Localization.dart';
import 'core/RepoWatcher.dart';
import 'core/SessionState.dart';
import 'core/ThemeService.dart';
import 'dialogs/UpdateDialog.dart';
import 'start/StartWindow.dart';
import 'workspace/Title.dart';
import 'workspace/Workspace.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  await LocalizationService.instance.load();

  final String? lastProject = SessionState.instance.loadProject();
  final bool restoredProject =
      lastProject != null && Directory(lastProject).existsSync();
  if (restoredProject) {
    RepoWatcher.instance.openDirectory(Directory(lastProject));
  } else if (lastProject != null) {
    SessionState.instance.rememberWelcome();
  }

  initWindow();

  runApp(MyApp(restoredProject: restoredProject));
}

void initWindow() {
  final window = WindowManager.instance.getCurrent();

  if (window == null) {
    debugPrint('[ERROR] Can not catch the window!');
    return;
  }

  window.title = 'Commitree';
  window.titleBarStyle = TitleBarStyle.hidden;
  window.setSize(const Size(1430, 905).toNative(), false);
  window.minimumSize = const Size(894, 504).toNative();
  window.center();
  window.backgroundColor = ThemeService.instance.palette.value.background
      .toNative();

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!window.isVisible) window.show();
    WidgetsBinding.instance.scheduleForcedFrame();
  });
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.restoredProject = false});

  final bool restoredProject;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<AppTitleBarState> _titleKey = GlobalKey<AppTitleBarState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUpdatesOnStartup();
    });
  }

  Future<void> _checkUpdatesOnStartup() async {
    final AboutInfo info = await AboutInfo.load(refresh: true);
    final String? tag = info.tag;
    if (!mounted || !info.remote || tag == null) return;
    if (!AboutInfo.isNewer(tag)) return;
    if (AppSettings.instance.isVersionSkipped(tag)) return;
    if (!mounted) return;
    await showUpdateDialog(context, info);
  }

  static const bool _windowsSemanticsEnabled = bool.fromEnvironment(
    'COMMITREE_ENABLE_SEMANTICS',
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppPalette>(
      valueListenable: ThemeService.instance.palette,
      builder: (BuildContext context, AppPalette palette, Widget? _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService.instance.themeData(palette),
          builder: (context, child) {
            final Widget content = child ?? const SizedBox.shrink();
            if (!Platform.isWindows || _windowsSemanticsEnabled) {
              return content;
            }
            return ExcludeSemantics(child: content);
          },
          home: Stack(
            children: [
              Scaffold(
                backgroundColor: palette.background,
                body: Column(
                  children: [
                    AppTitleBar(key: _titleKey, icon: "res/img/logo.png"),
                    const Expanded(child: Workspace()),
                  ],
                ),
              ),
              StartWindow(
                restoredProject: widget.restoredProject,
                onNew: () => _titleKey.currentState?.createRepository(),
                onOpen: () => _titleKey.currentState?.openFolder(),
                onPull: () => _titleKey.currentState?.cloneRepository(),
              ),
            ],
          ),
        );
      },
    );
  }
}
