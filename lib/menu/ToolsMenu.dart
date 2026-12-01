import 'package:flutter/material.dart';

import 'MenuLevelController.dart';
import 'MenuTreeController.dart';
import '../core/ThemeService.dart';

class ToolsMenu extends StatefulWidget {
  final List<Widget> children;
  final double? width;

  final double? maxHeight;
  final Color background;
  final double radius;
  final Border? border;
  final List<BoxShadow>? shadow;
  final EdgeInsets padding;
  final double spacing;

  final Duration animationDuration;

  final Curve animationCurve;

  final bool animate;

  final Alignment scaleAlignment;

  final Widget Function(Widget child, Animation<double> animation)?
  animationBuilder;

  const ToolsMenu({
    super.key,
    required this.children,
    this.width = 200,
    this.maxHeight,
    this.background = Colors.white,
    this.radius = 6,
    this.border,
    this.shadow,
    this.padding = const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
    this.spacing = 5,
    this.animationDuration = const Duration(milliseconds: 180),
    this.animationCurve = Curves.easeOutCubic,
    this.animate = true,
    this.scaleAlignment = Alignment.topLeft,
    this.animationBuilder,
  });

  @override
  State<ToolsMenu> createState() => _ToolsMenuState();
}

class _ToolsMenuState extends State<ToolsMenu>
    with SingleTickerProviderStateMixin {
  final MenuLevelController _controller = MenuLevelController();

  MenuTreeController? _ownedTreeController;

  late final AnimationController _animationController;
  late final CurvedAnimation _curvedAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _curvedAnimation = CurvedAnimation(
      parent: _animationController,
      curve: widget.animationCurve,
    );

    if (widget.animate) {
      _animationController.forward();
    } else {
      _animationController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant ToolsMenu oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.animationDuration != widget.animationDuration) {
      _animationController.duration = widget.animationDuration;
    }

    if (oldWidget.animationCurve != widget.animationCurve) {
      _curvedAnimation.curve = widget.animationCurve;
    }

    if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        _animationController.forward(from: 0);
      } else {
        _animationController.value = 1.0;
      }
    }
  }

  Widget _buildAnimated(Widget child) {
    if (!widget.animate) return child;

    final builder = widget.animationBuilder;
    if (builder != null) {
      return builder(child, _curvedAnimation);
    }
    return _defaultPopupAnimation(child);
  }

  Widget _defaultPopupAnimation(Widget child) {
    return AnimatedBuilder(
      animation: _curvedAnimation,
      child: child,
      builder: (context, child) {
        final t = _curvedAnimation.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.92 + 0.08 * t,
            alignment: widget.scaleAlignment,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = ThemeService.instance.palette.value;
    final Color background = widget.background == Colors.white
        ? palette.surface
        : widget.background;
    final Border? border = widget.border ?? Border.all(color: palette.border);
    final inheritedTree = MenuTreeScope.maybeOf(context);

    final treeController =
        inheritedTree ?? (_ownedTreeController ??= MenuTreeController());

    return MenuTreeScope(
      controller: treeController,
      child: MenuLevelScope(
        controller: _controller,
        child: TapRegion(
          groupId: treeController.groupId,
          onTapOutside: (_) {
            treeController.closeAll();
          },
          child: _buildAnimated(
            Container(
              width: widget.width,
              padding: widget.padding,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(widget.radius),
                border: border,
                boxShadow:
                    widget.shadow ??
                    [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
              ),
              child: Builder(
                builder: (BuildContext context) {
                  final Widget list = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: widget.spacing,
                    children: widget.children.map((child) {
                      if (child is MenuSubmenuItem) {
                        return child;
                      }

                      return MouseRegion(
                        onEnter: (_) {
                          _controller.closeActive();
                        },
                        child: child,
                      );
                    }).toList(),
                  );
                  if (widget.maxHeight == null) return list;
                  return ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.maxHeight!),
                    child: SingleChildScrollView(child: list),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.closeActive();
    _ownedTreeController?.dispose();
    _curvedAnimation.dispose();
    _animationController.dispose();
    super.dispose();
  }
}
