import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../core/ThemeService.dart';
import '../widgets/HoverButton.dart';

class TitleRow extends StatefulWidget {
  final List<Widget> children;
  final void Function(double width, double height)? onWindowChanged;

  const TitleRow({super.key, required this.children, this.onWindowChanged});

  @override
  State<TitleRow> createState() => _TitleRowState();
}

class _TitleRowState extends State<TitleRow> {
  double _buttonSize = 35;
  double _iconSize = 14;
  String _isMaxBtn = "res/icons/maxsize.svg";

  Size _windowSize = Size.zero;

  late final Window? _window;

  @override
  void initState() {
    super.initState();
    _window = WindowManager.instance.getCurrent();
    if (_window == null) return;
    _updateMaxButtonIcon(_window.isMaximized);
    _window.addListener((event) {
      if (!mounted) return;

      switch (event) {
        case WindowMaximizedEvent():
          _updateMaxButtonIcon(true);

        case WindowRestoredEvent():
          _updateMaxButtonIcon(false);

        case WindowResizedEvent():
          setState(() {
            _windowSize = event.newSize.toSize();
          });
          widget.onWindowChanged?.call(_windowSize.width, _windowSize.height);

        default:
          break;
      }
    });
  }

  void _updateMaxButtonIcon(bool isMaximized) {
    setState(() {
      _isMaxBtn = isMaximized
          ? "res/icons/normalsize.svg"
          : "res/icons/maxsize.svg";
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: DragToMoveArea(child: SizedBox.expand())),
              Row(children: widget.children),
            ],
          ),
        ),

        HoverIconButton(
          height: _buttonSize,
          width: _buttonSize + 15,
          svgHeight: _iconSize,
          svgWidth: _iconSize,
          hoverBackground: ThemeService.instance.palette.value.hover,
          onPress: () {
            WindowManager.instance.getCurrent()?.minimize();
          },
          svgPath: "res/icons/minisize.svg",
        ),

        HoverIconButton(
          height: _buttonSize,
          width: _buttonSize + 15,
          svgHeight: _iconSize,
          svgWidth: _iconSize,
          hoverBackground: ThemeService.instance.palette.value.hover,
          onPress: () {
            final window = _window;
            if (window == null) return;

            window.isMaximized ? window.unmaximize() : window.maximize();
          },
          svgPath: _isMaxBtn,
        ),
        HoverIconButton(
          height: _buttonSize,
          width: _buttonSize + 15,
          svgHeight: _iconSize,
          svgWidth: _iconSize,
          hoverBackground: Colors.red,
          hoverSvgColor: Colors.white,
          onPress: () {
            WindowManager.instance.getCurrent()?.close();
          },
          svgPath: "res/icons/close.svg",
        ),
      ],
    );
  }
}
