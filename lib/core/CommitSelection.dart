import 'package:flutter/foundation.dart';

class CommitSelectionRequest {
  const CommitSelectionRequest(this.hash);

  final String hash;
}

class CommitSelection {
  CommitSelection._();

  static final ValueNotifier<CommitSelectionRequest?> events =
      ValueNotifier<CommitSelectionRequest?>(null);

  static void select(String hash) {
    events.value = CommitSelectionRequest(hash);
  }

  static void clear() {
    if (events.value == null) return;
    events.value = null;
  }
}
