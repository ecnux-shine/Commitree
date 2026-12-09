import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/CloneService.dart';
import '../core/RemoteService.dart';
import '../dialogs/CloneCredentialsDialog.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';
import '../widgets/InputBox.dart';

class AddRemoteRequest {
  const AddRemoteRequest({
    required this.name,
    required this.url,
    required this.branches,
    required this.allTags,
    this.credentials,
  });

  final String name;
  final String url;

  final List<String> branches;

  final bool allTags;

  final CloneCredentials? credentials;
}

class AddRemoteDialog extends StatefulWidget {
  const AddRemoteDialog({super.key, required this.existingRemotes});

  final List<String> existingRemotes;

  static Future<AddRemoteRequest?> show(
    BuildContext context, {
    required List<String> existingRemotes,
  }) {
    return showDialog<AddRemoteRequest?>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          AddRemoteDialog(existingRemotes: existingRemotes),
    );
  }

  @override
  State<AddRemoteDialog> createState() => _AddRemoteDialogState();
}

class _AddRemoteDialogState extends State<AddRemoteDialog> {
  static const double _listMaxHeight = 220;

  final TextEditingController _nameController = TextEditingController(
    text: 'origin',
  );
  final TextEditingController _urlController = TextEditingController();

  int _step = 0;
  bool _probing = false;
  String? _error;
  List<String> _branches = const <String>[];
  final Set<String> _tracked = <String>{};
  bool _pickBranches = false;
  bool _allTags = false;
  CloneCredentials? _credentials;

  @override
  void initState() {
    super.initState();
    if (widget.existingRemotes.contains('origin')) {
      int index = 2;
      while (widget.existingRemotes.contains('origin$index')) {
        index++;
      }
      _nameController.text = 'origin$index';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  String get _name => _nameController.text.trim();
  String get _url => _urlController.text.trim();

  bool get _canNext => !_probing && _name.isNotEmpty && _url.isNotEmpty;

  Future<void> _next() async {
    if (!_canNext) return;
    setState(() {
      _probing = true;
      _error = null;
    });

    RemoteProbe probe = await RemoteService.probeBranches(_url);
    if (!mounted) return;
    if (probe.authFailed) {
      setState(() => _probing = false);
      final CloneCredentials? credentials = await showCloneCredentialsDialog(
        context,
        url: _url,
      );
      if (!mounted) return;
      if (credentials == null) {
        setState(() => _error = 'Credentials are required for this remote');
        return;
      }
      final String? authUrl = CloneService.authenticatedUrl(_url, credentials);
      if (authUrl == null) {
        setState(() => _error = 'Unsupported remote URL');
        return;
      }
      setState(() => _probing = true);
      probe = await RemoteService.probeBranches(authUrl);
      if (!mounted) return;
      if (probe.error == null) _credentials = credentials;
    }

    setState(() {
      _probing = false;
      if (probe.error != null) {
        _error = probe.error;
        return;
      }
      _branches = probe.branches;
      _step = 1;
    });
  }

  void _submit() {
    Navigator.of(context).pop(
      AddRemoteRequest(
        name: _name,
        url: _url,
        branches: _pickBranches
            ? (_tracked.toList()..sort())
            : const <String>[],
        allTags: _allTags,
        credentials: _credentials,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _step == 0 ? 'New remote' : 'Fetch options',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                _step == 0
                    ? 'Add a remote repository to this project.'
                    : 'Choose what to bring down the first time.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              if (_step == 0) _buildUrlStep() else _buildFetchStep(),
              if (_error != null) ...[
                SizedBox(height: 10),
                _buildError(_error!),
              ],
              SizedBox(height: 16),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUrlStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(LocalizationService.instance.t('Name'),
          style: TextStyle(
            fontSize: 11,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
        SizedBox(height: 5),
        InputBox(
          controller: _nameController,
          height: 38,
          hintText: 'origin',
          hintStyle: TextStyle(
            fontSize: 12.5,
            color: ThemeService.instance.palette.value.muted,
          ),
          onChanged: (_) => setState(() {}),
          textStyle: TextStyle(
            fontSize: 12.5,
            color: ThemeService.instance.palette.value.text,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          fillColor: ThemeService.instance.palette.value.surface,
          enabledBorderColor: ThemeService.instance.palette.value.border,
          focusColor: ThemeService.instance.palette.value.accent,
          borderRadius: 6,
        ),
        SizedBox(height: 12),
        Text(LocalizationService.instance.t('URL'),
          style: TextStyle(
            fontSize: 11,
            color: ThemeService.instance.palette.value.muted,
          ),
        ),
        SizedBox(height: 5),
        InputBox(
          controller: _urlController,
          autofocus: true,
          height: 38,
          hintText: 'https://github.com/user/repo.git',
          hintStyle: TextStyle(
            fontSize: 12.5,
            color: ThemeService.instance.palette.value.muted,
          ),
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _next(),
          textStyle: TextStyle(
            fontSize: 12.5,
            color: ThemeService.instance.palette.value.text,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          fillColor: ThemeService.instance.palette.value.surface,
          enabledBorderColor: ThemeService.instance.palette.value.border,
          focusColor: ThemeService.instance.palette.value.accent,
          borderRadius: 6,
        ),
        if (_probing) ...[
          SizedBox(height: 12),
          Row(
            children: <Widget>[
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: ThemeService.instance.palette.value.accent,
                ),
              ),
              SizedBox(width: 8),
              Text(
                'Contacting $_url ...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildFetchStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            HoverCheckButton(
              value: _pickBranches ? CheckState.checked : CheckState.unchecked,
              size: 14,
              radius: 3.5,
              uncheckedBorderColor: ThemeService.instance.palette.value.border,
              uncheckedHoverBorderColor:
                  ThemeService.instance.palette.value.accent,
              uncheckedHoverBorderWidth: 1,
              checkedBorderColor: ThemeService.instance.palette.value.accent,
              checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
              checkedBackgroundColor:
                  ThemeService.instance.palette.value.accent,
              checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
              checkIconSize: 9,
              mouseCursor: SystemMouseCursors.basic,
              onChanged: (CheckState value) =>
                  setState(() => _pickBranches = value == CheckState.checked),
            ),
            SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _pickBranches = !_pickBranches),
              child: Text(LocalizationService.instance.t('Choose branches to track'),
                style: TextStyle(
                  fontSize: 12,
                  color: _pickBranches
                      ? ThemeService.instance.palette.value.text
                      : ThemeService.instance.palette.value.muted,
                ),
              ),
            ),
            const Spacer(),
            if (!_pickBranches)
              Text(
                'all ${_branches.length} branches',
                style: TextStyle(
                  fontSize: 10.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
          ],
        ),
        if (_pickBranches) ...[
          SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listMaxHeight),
            child: _branches.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(LocalizationService.instance.t('Remote branch list is unavailable'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    itemCount: _branches.length,
                    itemBuilder: (BuildContext context, int index) {
                      final String branch = _branches[index];
                      final bool checked = _tracked.contains(branch);
                      return _BranchRow(
                        label: branch,
                        checked: checked,
                        onTap: () => setState(
                          () => checked
                              ? _tracked.remove(branch)
                              : _tracked.add(branch),
                        ),
                      );
                    },
                  ),
          ),
          SizedBox(height: 4),
          Text(
            _tracked.isEmpty
                ? 'Nothing selected — all branches will be fetched'
                : '${_tracked.length} of ${_branches.length} branch(es) selected',
            style: TextStyle(
              fontSize: 10.5,
              color: ThemeService.instance.palette.value.muted,
            ),
          ),
        ],
        SizedBox(height: 12),
        Divider(height: 1, color: ThemeService.instance.palette.value.border),
        SizedBox(height: 10),
        Row(
          children: <Widget>[
            HoverCheckButton(
              value: _allTags ? CheckState.checked : CheckState.unchecked,
              size: 14,
              radius: 3.5,
              uncheckedBorderColor: ThemeService.instance.palette.value.border,
              uncheckedHoverBorderColor:
                  ThemeService.instance.palette.value.accent,
              uncheckedHoverBorderWidth: 1,
              checkedBorderColor: ThemeService.instance.palette.value.accent,
              checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
              checkedBackgroundColor:
                  ThemeService.instance.palette.value.accent,
              checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
              checkIconSize: 9,
              mouseCursor: SystemMouseCursors.basic,
              onChanged: (CheckState value) =>
                  setState(() => _allTags = value == CheckState.checked),
            ),
            SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _allTags = !_allTags),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(LocalizationService.instance.t('Import all tags from the remote'),
                      style: TextStyle(
                        fontSize: 12,
                        color: _allTags
                            ? ThemeService.instance.palette.value.text
                            : ThemeService.instance.palette.value.muted,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      _allTags
                          ? 'git fetch --tags'
                          : 'Only tags on the fetched branches',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: ThemeService.instance.palette.value.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildError(String message) {
    return Row(
      children: <Widget>[
        Icon(
          Icons.error_outline_rounded,
          size: 14,
          color: ThemeService.instance.palette.value.danger,
        ),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: ThemeService.instance.palette.value.danger,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final bool primaryEnabled = _step == 0 ? _canNext : true;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: <Widget>[
        if (_step == 1) ...[
          HoverButton(
            onPress: () => setState(() {
              _step = 0;
              _error = null;
            }),
            text: LocalizationService.instance.t('Back'),
            width: 76,
            height: 30,
            radius: 6,
            fontSize: 12,
            fontColor: ThemeService.instance.palette.value.muted,
            hoverFontColor: ThemeService.instance.palette.value.text,
            hoverBackground: ThemeService.instance.palette.value.hover,
            cursor: SystemMouseCursors.basic,
          ),
          SizedBox(width: 8),
        ],
        HoverButton(
          onPress: () => Navigator.of(context).pop(),
          text: LocalizationService.instance.t('Cancel'),
          width: 76,
          height: 30,
          radius: 6,
          fontSize: 12,
          fontColor: ThemeService.instance.palette.value.muted,
          hoverFontColor: ThemeService.instance.palette.value.text,
          hoverBackground: ThemeService.instance.palette.value.hover,
          cursor: SystemMouseCursors.basic,
        ),
        SizedBox(width: 8),
        Opacity(
          opacity: primaryEnabled ? 1 : 0.45,
          child: IgnorePointer(
            ignoring: !primaryEnabled,
            child: HoverButton(
              onPress: _step == 0 ? _next : _submit,
              text: _step == 0 ? 'Next' : 'Add remote',
              width: _step == 0 ? 76 : 100,
              height: 30,
              radius: 6,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              background: ThemeService.instance.palette.value.accent,
              hoverBackground: ThemeService.instance.palette.value.accent,
              fontColor: Colors.white,
              hoverFontColor: Colors.white,
              cursor: SystemMouseCursors.basic,
            ),
          ),
        ),
      ],
    );
  }
}

class _BranchRow extends StatefulWidget {
  const _BranchRow({
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  State<_BranchRow> createState() => _BranchRowState();
}

class _BranchRowState extends State<_BranchRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 28,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.hover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: <Widget>[
              HoverCheckButton(
                value: widget.checked
                    ? CheckState.checked
                    : CheckState.unchecked,
                size: 13,
                radius: 3,
                uncheckedBorderColor: ThemeService.instance.palette.value.border,
                uncheckedHoverBorderColor:
                    ThemeService.instance.palette.value.accent,
                uncheckedHoverBorderWidth: 1,
                checkedBorderColor: ThemeService.instance.palette.value.accent,
                checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
                checkedBackgroundColor:
                    ThemeService.instance.palette.value.accent,
                checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
                checkIconSize: 9,
                mouseCursor: SystemMouseCursors.basic,
                onChanged: (_) => widget.onTap(),
              ),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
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
