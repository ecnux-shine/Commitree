import 'package:flutter/widgets.dart';

class MenuTreeController {
  final Object groupId = Object();

  final Set<VoidCallback> _closeCallbacks = {};

  bool _disposed = false;
  bool get isAnyMenuOpen => _closeCallbacks.isNotEmpty;

  void register(VoidCallback callback) {
    if (!_disposed) {
      _closeCallbacks.add(callback);
    }
  }

  void unregister(VoidCallback callback) {
    _closeCallbacks.remove(callback);
  }

  void closeAll() {
    final callbacks = List<VoidCallback>.from(_closeCallbacks);

    for (final callback in callbacks) {
      callback();
    }
  }

  void dispose() {
    if (_disposed) return;

    closeAll();
    _closeCallbacks.clear();
    _disposed = true;
  }
}

class MenuTreeScope extends InheritedWidget {
  final MenuTreeController controller;

  const MenuTreeScope({
    super.key,
    required this.controller,
    required super.child,
  });

  static MenuTreeController? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<MenuTreeScope>()?.controller;
  }

  static MenuTreeController of(BuildContext context) {
    final scope = maybeOf(context);

    assert(scope != null, 'SubMenu必须位于RootMenu内部');

    return scope!;
  }

  @override
  bool updateShouldNotify(MenuTreeScope oldWidget) {
    return controller != oldWidget.controller;
  }
}
