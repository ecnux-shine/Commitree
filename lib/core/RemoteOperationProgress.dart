import 'package:flutter/foundation.dart';

class RemoteOperationProgress {
  RemoteOperationProgress._();

  static final ValueNotifier<int> active = ValueNotifier<int>(0);

  static final ValueNotifier<String?> label = ValueNotifier<String?>(null);

  static Future<T> run<T>(String label, Future<T> Function() body) async {
    active.value++;
    final String? previous = RemoteOperationProgress.label.value;
    RemoteOperationProgress.label.value = label;
    try {
      return await body();
    } finally {
      active.value--;
      if (active.value == 0) RemoteOperationProgress.label.value = previous;
    }
  }
}
