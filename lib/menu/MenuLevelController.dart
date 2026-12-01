import 'package:flutter/widgets.dart';

abstract interface class MenuSubmenuItem {}

class MenuLevelController {
  Object? _activeOwner;
  VoidCallback? _activeClose;

  void activate(Object owner, VoidCallback close) {
    if (identical(_activeOwner, owner)) return;

    final oldClose = _activeClose;

    _activeOwner = null;
    _activeClose = null;
    oldClose?.call();
    _activeOwner = owner;
    _activeClose = close;
  }

  void closeActive() {
    final close = _activeClose;

    _activeOwner = null;
    _activeClose = null;

    close?.call();
  }

  void closeOwner(Object owner) {
    if (!identical(_activeOwner, owner)) return;
    closeActive();
  }

  void release(Object owner) {
    if (!identical(_activeOwner, owner)) return;

    _activeOwner = null;
    _activeClose = null;
  }
}

class MenuLevelScope extends InheritedWidget {
  final MenuLevelController controller;

  const MenuLevelScope({
    super.key,
    required this.controller,
    required super.child,
  });

  static MenuLevelController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MenuLevelScope>();

    assert(scope != null, 'SubMenuButton 必须位于 ToolsMenu 内部');

    return scope!.controller;
  }

  static MenuLevelController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<MenuLevelScope>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(MenuLevelScope oldWidget) {
    return controller != oldWidget.controller;
  }
}
