import 'dart:ui';

class WindowDefaults {
  WindowDefaults._();

  static const Size welcomeSize = Size(880, 550);

  static const Size minimumWorkspaceSize = Size(894, 504);

  static Size screenSize(FlutterView view) {
    final Size size = view.display.size / view.display.devicePixelRatio;
    if (size.width <= 0 || size.height <= 0) return const Size(1920, 1080);
    return size;
  }

  static Size workspaceSize(Size screen) {
    final double scale = (screen.width / 1920.0)
        .clamp(0.6, 1.0)
        .toDouble();
    return Size(
      (1430 * scale).roundToDouble(),
      (905 * scale).roundToDouble(),
    );
  }
}
