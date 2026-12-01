import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../core/AppPopup.dart';
import '../core/CloneService.dart';
import '../core/RepoWatcher.dart';
import '../dialogs/CloneCredentialsDialog.dart';
import '../dialogs/CloneProgressDialog.dart';
import '../dialogs/CloneRepositoryDialog.dart';
import '../dialogs/NewRepositoryDialog.dart';
import '../core/GitExec.dart';

mixin TitleActions<T extends StatefulWidget> on State<T> {
  Future<void> createRepository() async {
    final NewRepositoryRequest? request = await showNewRepositoryDialog(
      context,
    );
    if (request == null || !mounted) return;

    final Directory parent = Directory(request.parentDirectory);
    if (!parent.existsSync()) {
      _showMessage('Directory does not exist', true);
      return;
    }

    Directory target = parent;
    if (request.createFolder) {
      final String name = request.folderName.trim();
      if (name.isEmpty) {
        _showMessage('Project name cannot be empty', true);
        return;
      }
      final Directory created = Directory(
        '${parent.path}${Platform.pathSeparator}$name',
      );
      if (created.existsSync()) {
        _showMessage('Folder already exists: ${created.path}', true);
        return;
      }
      try {
        created.createSync(recursive: true);
      } on FileSystemException catch (error) {
        _showMessage(error.message, true);
        return;
      }
      target = created;
    }

    final String gitPath = '${target.path}${Platform.pathSeparator}.git';
    final bool existing =
        Directory(gitPath).existsSync() || File(gitPath).existsSync();

    if (!existing) {
      try {
        final ProcessResult result = await GitExec.run(
          <String>['-C', target.path, 'init'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
        if (!mounted) return;
        if (result.exitCode != 0) {
          _showMessage(CloneService.firstLine(result), true);
          return;
        }
      } on ProcessException {
        if (mounted) _showMessage('Git is not available', true);
        return;
      }
    }

    RepoWatcher.instance.openDirectory(target);
    _showMessage(
      existing ? 'Opened existing repository' : 'Initialized Git repository',
    );
  }

  Future<void> openFolder() async {
    String? path;
    try {
      path = await FilePicker.getDirectoryPath(dialogTitle: 'Open folder');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Unable to open the folder picker', true);
      return;
    }
    if (path == null || !mounted) return;

    final Directory directory = Directory(path);
    if (!directory.existsSync()) {
      _showMessage('Folder does not exist', true);
      return;
    }
    RepoWatcher.instance.openDirectory(directory);
    _showMessage('Opened folder');
  }

  Future<void> cloneRepository() async {
    final CloneRepositoryRequest? request = await showCloneRepositoryDialog(
      context,
    );
    if (request == null || !mounted) return;

    final Directory parent = Directory(request.parentDirectory);
    if (!parent.existsSync()) {
      _showMessage('Parent directory does not exist', true);
      return;
    }

    final String name = cloneDirectoryName(request.url);
    final String destination = '${parent.path}${Platform.pathSeparator}$name';
    if (Directory(destination).existsSync() || File(destination).existsSync()) {
      _showMessage('Destination already exists: $destination', true);
      return;
    }

    ValueNotifier<CloneProgress>? progress;
    bool progressOpen = false;

    Future<ValueNotifier<CloneProgress>> startProgress(String message) async {
      final ValueNotifier<CloneProgress> value = ValueNotifier<CloneProgress>(
        CloneProgress(message, null),
      );
      progress = value;
      progressOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: const Color(0x66000000),
        builder: (_) => CloneProgressDialog(progress: value),
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      return value;
    }

    Future<void> closeProgress() async {
      if (progressOpen) {
        progressOpen = false;
        if (mounted) Navigator.of(context, rootNavigator: true).pop();
      }
      final ValueNotifier<CloneProgress>? value = progress;
      progress = null;
      if (value != null) {
        Future<void>.delayed(const Duration(milliseconds: 260), value.dispose);
      }
    }

    final bool httpUrl = CloneService.isHttpUrl(request.url);
    final ValueNotifier<CloneProgress> firstProgress = await startProgress(
      'Preparing clone...',
    );
    final CloneProcessResult first = await CloneService.runGitClone(
      url: request.url,
      parent: parent.path,
      name: name,
      remoteName: request.remoteName,
      progress: firstProgress,
    );
    if (!mounted) return;

    if (first.exitCode == 0) {
      firstProgress.value = const CloneProgress('Finishing...', 1);
      await closeProgress();
      await _finishClone(destination, name, request);
      return;
    }

    final bool authFailure = CloneService.isAuthenticationFailure(first.output);
    await closeProgress();
    await CloneService.deleteCloneDirectory(destination);
    if (!mounted) return;

    if (!authFailure) {
      _showMessage(CloneService.cloneError(first.output), true);
      return;
    }
    if (!httpUrl) {
      _showMessage(
        'Private repositories over SSH are not supported here. Use an HTTPS URL.',
        true,
      );
      return;
    }

    final CloneCredentials? credentials = await showCloneCredentialsDialog(
      context,
      url: request.url,
    );
    if (credentials == null || !mounted) {
      _showMessage('Clone cancelled');
      return;
    }

    final String? authenticatedUrl = CloneService.authenticatedUrl(
      request.url,
      credentials,
    );
    if (authenticatedUrl == null) {
      _showMessage('This repository URL cannot be authenticated', true);
      return;
    }

    final ValueNotifier<CloneProgress> retryProgress = await startProgress(
      'Authenticating...',
    );
    final CloneProcessResult retry = await CloneService.runGitClone(
      url: authenticatedUrl,
      parent: parent.path,
      name: name,
      remoteName: request.remoteName,
      progress: retryProgress,
    );
    if (!mounted) return;

    if (retry.exitCode != 0) {
      await closeProgress();
      await CloneService.deleteCloneDirectory(destination);
      if (mounted) _showMessage(CloneService.cloneError(retry.output), true);
      return;
    }

    retryProgress.value = const CloneProgress('Finishing...', 1);
    await closeProgress();
    final bool cleared = await CloneService.clearRemoteCredentials(
      destination,
      request.remoteName,
      request.url,
    );
    if (!mounted) return;
    await _finishClone(
      destination,
      name,
      request,
      clearRemoteWarning: !cleared,
    );
  }

  Future<void> _finishClone(
    String destination,
    String name,
    CloneRepositoryRequest request, {
    bool clearRemoteWarning = false,
  }) async {
    final Directory cloned = Directory(destination);
    if (!cloned.existsSync()) {
      _showMessage('Clone finished but the folder was not found', true);
      return;
    }
    RepoWatcher.instance.openDirectory(cloned);
    _showMessage(
      clearRemoteWarning
          ? 'Cloned repository $name, but failed to clear credentials from its remote URL'
          : 'Cloned repository $name',
      clearRemoteWarning,
    );
  }

  void openFromRecent(String path) {
    final Directory directory = Directory(path);
    if (directory.existsSync()) {
      RepoWatcher.instance.openDirectory(directory);
    } else {
      _showMessage('Folder does not exist: $path', true);
    }
  }

  void closeProject() {
    RepoWatcher.instance.closeRepository();
  }

  void exitApp() {
    WindowManager.instance.getCurrent()?.close();
  }

  void _showMessage(String text, [bool error = false]) {
    if (!mounted) return;
    if (error) {
      AppPopup.error(context, text);
    } else {
      AppPopup.info(context, text);
    }
  }
}
