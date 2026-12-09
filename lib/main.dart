import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'core/AboutInfo.dart';
import 'core/AppPaths.dart';
import 'core/AppSettings.dart';
import 'core/Localization.dart';
import 'core/RepoWatcher.dart';
import 'core/SessionState.dart';
import 'core/ThemeService.dart';
import 'core/WindowDefaults.dart';
import 'dialogs/UpdateDialog.dart';
import 'start/StartWindow.dart';
import 'workspace/Title.dart';
import 'workspace/Workspace.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandler();
  _trace('main: binding ready');
  await AppSettings.instance.load();
  _trace('main: settings loaded');
  await LocalizationService.instance.load();
  _trace('main: localization loaded');

  final String? lastProject = SessionState.instance.loadProject();
  final bool restoredProject =
      lastProject != null && Directory(lastProject).existsSync();
  if (restoredProject) {
    RepoWatcher.instance.openDirectory(Directory(lastProject));
  } else if (lastProject != null) {
    SessionState.instance.rememberWelcome();
  }
  _trace('main: session restored=$restoredProject path=$lastProject');

  RepoWatcher.instance.welcomeVisible = !restoredProject;

  final Window? window = WindowManager.instance.getCurrent();
  _trace('main: window captured=${window != null}');

  runApp(const MyApp());
  _trace('main: runApp called');

  WidgetsBinding.instance.addPostFrameCallback((_) {
    _trace('first frame rendered');
    const Duration settle = Duration(milliseconds: 600);
    Future<void>.delayed(settle, () => initWindow(window));
  });
}

void initWindow(Window? window) {
  window ??= WindowManager.instance.getCurrent();

  if (window == null) {
    _trace('initWindow: no window found');
    debugPrint('[ERROR] Can not catch the window!');
    return;
  }
  _trace('initWindow: window found');

  window.title = 'Commitree';
  window.titleBarStyle = TitleBarStyle.hidden;

  final ui.FlutterView view =
      WidgetsBinding.instance.platformDispatcher.views.first;
  final Size screen = WindowDefaults.screenSize(view);

  if (RepoWatcher.instance.welcomeVisible) {
    window.minimumSize = WindowDefaults.welcomeSize.toNative();
    window.isResizable = false;
    window.isMaximizable = false;
    window.setSize(WindowDefaults.welcomeSize.toNative(), false);
    window.center();
    _trace('initWindow: welcome size=${window.size} screen=$screen');
  } else {
    window.minimumSize = WindowDefaults.minimumWorkspaceSize.toNative();
    window.isResizable = true;
    window.isMaximizable = true;
    window.setSize(WindowDefaults.workspaceSize(screen).toNative(), false);
    window.center();
    _trace('initWindow: workspace size=${window.size} screen=$screen');
  }

  window.backgroundColor = ThemeService.instance.palette.value.background
      .toNative();
  _trace('initWindow: configured');

  if (!window.isVisible) window.show();
  WidgetsBinding.instance.scheduleForcedFrame();
  _trace('initWindow: shown');
}

void _trace(String message) {
  try {
    final File file = File(
      <String>[
        AppPaths.cacheDir().path,
        'startup.log',
      ].join(Platform.pathSeparator),
    );
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${DateTime.now().toIso8601String()} $message\n',
      mode: FileMode.append,
      flush: true,
    );
  } catch (_) {}
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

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
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.instance.language,
      builder: (BuildContext context, String language, Widget? _) {
        return ValueListenableBuilder<int>(
          valueListenable: LocalizationService.instance.revision,
          builder: (BuildContext context, int revision, Widget? _) {
            return ValueListenableBuilder<AppPalette>(
              valueListenable: ThemeService.instance.palette,
              builder: (BuildContext context, AppPalette palette, Widget? _) {
                return _buildApp(palette, '$language:$revision');
              },
            );
          },
        );
      },
    );
  }

  Widget _buildApp(AppPalette palette, String localeKey) {
    return MaterialApp(
      key: ValueKey<String>(localeKey),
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
            onNew: () => _titleKey.currentState?.createRepository(),
            onOpen: () => _titleKey.currentState?.openFolder(),
            onPull: () => _titleKey.currentState?.cloneRepository(),
          ),
        ],
      ),
    );
  }
}

void installErrorHandler() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    _appendErrorLog(details.exceptionAsString(), details.stack);
  };
  ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    _appendErrorLog('$error', stack);
    return true;
  };
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      AppErrorView(message: details.exceptionAsString());
}

void _appendErrorLog(String message, StackTrace? stack) {
  try {
    final File file = File(
      <String>[
        AppPaths.cacheDir().path,
        'error.log',
      ].join(Platform.pathSeparator),
    );
    file.parent.createSync(recursive: true);
    final StringBuffer buffer = StringBuffer(
      '${DateTime.now().toIso8601String()} $message\n',
    );
    if (stack != null) buffer.writeln(stack);
    if (file.existsSync()) {
      final String previous = file.readAsStringSync();
      buffer.write(
        previous.length > 32768
            ? previous.substring(previous.length - 32768)
            : previous,
      );
    }
    file.writeAsStringSync(buffer.toString(), flush: true);
  } catch (_) {}
}

class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFFF5F6F8),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  LocalizationService.instance.t('Something went wrong'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2329),
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 600,
                    maxHeight: 160,
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF5B616B),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () => WidgetsBinding.instance.reassembleApplication(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2F6FEB),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      LocalizationService.instance.t('Retry'),
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
