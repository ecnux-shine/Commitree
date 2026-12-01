import 'package:flutter/foundation.dart';

enum GitMenuAction {
  newBranch,
  commitAmend,
  restore,
  rebase,
  interactiveRebase,
  cherryPick,
  merge,
  revert,
  reset,
  moveBranch,
}

class GitMenuActionRequest {
  const GitMenuActionRequest(this.action);

  final GitMenuAction action;
}

class GitMenuActions {
  GitMenuActions._();

  static final ValueNotifier<GitMenuActionRequest?> events =
      ValueNotifier<GitMenuActionRequest?>(null);

  static void request(GitMenuAction action) {
    events.value = GitMenuActionRequest(action);
  }
}
