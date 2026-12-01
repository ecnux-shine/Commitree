import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class CommitContextMenuRequest {
  const CommitContextMenuRequest(this.hash, this.position);

  final String hash;
  final Offset position;
}

class CommitContextMenu {
  CommitContextMenu._();

  static final ValueNotifier<CommitContextMenuRequest?> events =
      ValueNotifier<CommitContextMenuRequest?>(null);

  static void request(String hash, Offset position) {
    events.value = CommitContextMenuRequest(hash, position);
  }
}
