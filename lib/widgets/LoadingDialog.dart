import 'dart:async';

import 'package:flutter/material.dart';

import '../core/ThemeService.dart';

class LoadingDialogHandle {
  LoadingDialogHandle(this._navigator);

  final NavigatorState _navigator;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _navigator.pop();
  }
}

Future<LoadingDialogHandle> showLoadingDialog(
  BuildContext context, {
  String message = 'Loading...',
}) async {
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => _LoadingDialog(message: message),
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return LoadingDialogHandle(navigator);
}

class _LoadingDialog extends StatelessWidget {
  const _LoadingDialog({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SizedBox(
        width: 280,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.8,
                  color: ThemeService.instance.palette.value.accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ThemeService.instance.palette.value.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
