import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../core/Fonts.dart';
import '../widgets/HoverButton.dart';
import '../widgets/HoverCheckButton.dart';

class RestoreEntry {
  const RestoreEntry({required this.path, required this.code});

  final String path;

  final String code;

  bool get untracked => code == '??';

  String get status {
    if (code.contains('U') || code == 'AA' || code == 'DD') return 'U';
    if (code.contains('D')) return 'D';
    if (code.contains('R') || code.contains('C')) return 'R';
    if (code == '??' || code.contains('A')) return 'A';
    return 'M';
  }
}

class RestoreDialog extends StatefulWidget {
  const RestoreDialog({super.key, required this.entries});

  final List<RestoreEntry> entries;

  static Future<List<String>?> show(
    BuildContext context, {
    required List<RestoreEntry> entries,
  }) {
    return showDialog<List<String>?>(
      context: context,
      builder: (BuildContext context) => RestoreDialog(entries: entries),
    );
  }

  @override
  State<RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<RestoreDialog> {
  static const double _listMaxHeight = 320;

  late final _RestoreNode _root = _buildTree(widget.entries);
  final Set<String> _checked = <String>{};

  @override
  void initState() {
    super.initState();
    for (final RestoreEntry entry in widget.entries) {
      if (!entry.untracked) _checked.add(entry.path);
    }
  }

  static _RestoreNode _buildTree(List<RestoreEntry> entries) {
    final _RestoreNode root = _RestoreNode(name: '', path: '', isFile: false);
    for (final RestoreEntry entry in entries) {
      final List<String> parts = entry.path.split('/');
      _RestoreNode node = root;
      String acc = '';
      for (int i = 0; i < parts.length; i++) {
        final String part = parts[i];
        if (part.isEmpty) continue;
        acc = acc.isEmpty ? part : '$acc/$part';
        final bool isFile = i == parts.length - 1;
        _RestoreNode? child;
        for (final _RestoreNode candidate in node.children) {
          if (candidate.name == part && candidate.isFile == isFile) {
            child = candidate;
            break;
          }
        }
        if (child == null) {
          child = _RestoreNode(
            name: part,
            path: acc,
            isFile: isFile,
            status: isFile ? entry.status : '',
            untracked: isFile && entry.untracked,
          );
          node.children.add(child);
        }
        node = child;
      }
    }
    _sortTree(root);
    return root;
  }

  static void _sortTree(_RestoreNode node) {
    node.children.sort((_RestoreNode a, _RestoreNode b) {
      if (a.isFile != b.isFile) return a.isFile ? 1 : -1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    for (final _RestoreNode child in node.children) {
      _sortTree(child);
    }
  }

  void _collect(_RestoreNode node, List<_RestoreNode> out, {int depth = 0}) {
    for (final _RestoreNode child in node.children) {
      out.add(child..depth = depth);
      if (!child.isFile && child.expanded) {
        _collect(child, out, depth: depth + 1);
      }
    }
  }

  List<RestoreEntry> _selectableFiles(_RestoreNode node) {
    final List<RestoreEntry> files = <RestoreEntry>[];
    void walk(_RestoreNode current) {
      if (current.isFile) {
        if (!current.untracked) {
          files.add(RestoreEntry(path: current.path, code: current.status));
        }
        return;
      }
      for (final _RestoreNode child in current.children) {
        walk(child);
      }
    }

    walk(node);
    return files;
  }

  bool _isChecked(_RestoreNode node) {
    if (node.isFile) return _checked.contains(node.path);
    final List<RestoreEntry> files = _selectableFiles(node);
    return files.isNotEmpty &&
        files.every((RestoreEntry f) => _checked.contains(f.path));
  }

  bool _isIndeterminate(_RestoreNode node) {
    if (node.isFile) return false;
    final List<RestoreEntry> files = _selectableFiles(node);
    if (files.isEmpty) return false;
    final int selected = files
        .where((RestoreEntry f) => _checked.contains(f.path))
        .length;
    return selected > 0 && selected < files.length;
  }

  void _toggle(_RestoreNode node) {
    final bool checked = _isChecked(node);
    setState(() {
      if (node.isFile) {
        if (node.untracked) return;
        if (checked) {
          _checked.remove(node.path);
        } else {
          _checked.add(node.path);
        }
        return;
      }
      for (final RestoreEntry file in _selectableFiles(node)) {
        if (checked) {
          _checked.remove(file.path);
        } else {
          _checked.add(file.path);
        }
      }
    });
  }

  void _submit() {
    if (_checked.isEmpty) return;
    Navigator.of(context).pop(_checked.toList()..sort());
  }

  @override
  Widget build(BuildContext context) {
    final List<_RestoreNode> rows = <_RestoreNode>[];
    _collect(_root, rows);
    final int total = widget.entries
        .where((RestoreEntry e) => !e.untracked)
        .length;

    return Dialog(
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(LocalizationService.instance.t('Restore'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 4),
              Text(LocalizationService.instance.t('Pick the files to restore.'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 10),
              Text(LocalizationService.instance.t('git restore -- <paths>  ·  working tree changes are lost'),
                style: TextStyle(
                  fontSize: 10.5,
                  color: ThemeService.instance.palette.value.muted,
                  fontFamily: kMonoFontFamily,
                  fontFamilyFallback: kMonoFontFallback,
                ),
              ),
              SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Text(LocalizationService.instance.t('Files'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ThemeService.instance.palette.value.text,
                    ),
                  ),
                  SizedBox(width: 6),
                  Text(
                    '${_checked.length}/$total',
                    style: TextStyle(
                      fontSize: 11,
                      color: ThemeService.instance.palette.value.muted,
                    ),
                  ),
                  const Spacer(),
                  _LinkText(
                    label: _checked.length == total
                        ? 'Clear all'
                        : 'Select all',
                    onTap: () {
                      setState(() {
                        if (_checked.length == total) {
                          _checked.clear();
                        } else {
                          for (final RestoreEntry entry in widget.entries) {
                            if (!entry.untracked) _checked.add(entry.path);
                          }
                        }
                      });
                    },
                  ),
                ],
              ),
              SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: _listMaxHeight),
                child: rows.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(LocalizationService.instance.t('No changes to restore'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: ThemeService.instance.palette.value.muted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        itemCount: rows.length,
                        itemBuilder: (BuildContext context, int index) {
                          final _RestoreNode node = rows[index];
                          return _RestoreRow(
                            node: node,
                            checked: _isChecked(node),
                            indeterminate: _isIndeterminate(node),
                            onToggle: () => _toggle(node),
                            onExpand: node.isFile
                                ? null
                                : () => setState(
                                    () => node.expanded = !node.expanded,
                                  ),
                          );
                        },
                      ),
              ),
              SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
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
                    opacity: _checked.isEmpty ? 0.45 : 1,
                    child: IgnorePointer(
                      ignoring: _checked.isEmpty,
                      child: HoverButton(
                        onPress: _submit,
                        text: LocalizationService.instance.t('Restore'),
                        width: 86,
                        height: 30,
                        radius: 6,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        background: ThemeService.instance.palette.value.accent,
                        hoverBackground:
                            ThemeService.instance.palette.value.accent,
                        fontColor: Colors.white,
                        hoverFontColor: Colors.white,
                        cursor: SystemMouseCursors.basic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestoreNode {
  _RestoreNode({
    required this.name,
    required this.path,
    required this.isFile,
    this.status = '',
    this.untracked = false,
  });

  final String name;
  final String path;
  final bool isFile;
  final String status;
  final bool untracked;
  final List<_RestoreNode> children = <_RestoreNode>[];
  bool expanded = true;
  int depth = 0;
}

class _RestoreRow extends StatefulWidget {
  const _RestoreRow({
    required this.node,
    required this.checked,
    required this.indeterminate,
    required this.onToggle,
    required this.onExpand,
  });

  final _RestoreNode node;
  final bool checked;
  final bool indeterminate;
  final VoidCallback onToggle;
  final VoidCallback? onExpand;

  @override
  State<_RestoreRow> createState() => _RestoreRowState();
}

class _RestoreRowState extends State<_RestoreRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final _RestoreNode node = widget.node;
    final bool disabled = node.isFile && node.untracked;

    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : widget.onToggle,
        child: Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: EdgeInsets.only(left: 4.0 + node.depth * 14, right: 6),
          decoration: BoxDecoration(
            color: _hovered
                ? ThemeService.instance.palette.value.hover
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: <Widget>[
              if (!node.isFile)
                GestureDetector(
                  onTap: widget.onExpand,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Icon(
                      node.expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_right_rounded,
                      size: 15,
                      color: ThemeService.instance.palette.value.muted,
                    ),
                  ),
                )
              else
                SizedBox(width: 15),
              SizedBox(width: 2),
              Opacity(
                opacity: disabled ? 0.45 : 1,
                child: IgnorePointer(
                  ignoring: disabled,
                  child: HoverCheckButton(
                    value: widget.indeterminate
                        ? CheckState.indeterminate
                        : (widget.checked
                              ? CheckState.checked
                              : CheckState.unchecked),
                    tristate: true,
                    size: 13,
                    radius: 3,
                    uncheckedBorderColor: ThemeService.instance.palette.value.border,
                    uncheckedHoverBorderColor:
                        ThemeService.instance.palette.value.accent,
                    uncheckedHoverBorderWidth: 1,
                    indeterminateBorderColor:
                        ThemeService.instance.palette.value.accent,
                    indeterminateHoverBorderColor:
                        ThemeService.instance.palette.value.accent,
                    indeterminateInnerColor:
                        ThemeService.instance.palette.value.accent,
                    indeterminateHoverInnerColor: ThemeService.instance.palette.value.accent,
                    checkedBorderColor:
                        ThemeService.instance.palette.value.accent,
                    checkedHoverBorderColor: ThemeService.instance.palette.value.accent,
                    checkedBackgroundColor:
                        ThemeService.instance.palette.value.accent,
                    checkedHoverBackgroundColor: ThemeService.instance.palette.value.accent,
                    checkIconSize: 9,
                    mouseCursor: SystemMouseCursors.basic,
                    onChanged: (_) => widget.onToggle(),
                  ),
                ),
              ),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: node.isFile ? FontWeight.w400 : FontWeight.w500,
                    color: disabled
                        ? ThemeService.instance.palette.value.muted
                        : ThemeService.instance.palette.value.text,
                  ),
                ),
              ),
              if (node.isFile)
                Text(
                  node.untracked ? 'untracked' : node.status,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: node.untracked
                        ? ThemeService.instance.palette.value.onTint(ThemeService.instance.palette.value.onTint(const Color(0xFFB7791F)))
                        : ThemeService.instance.palette.value.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkText extends StatefulWidget {
  const _LinkText({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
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
        child: Text(
          widget.label,
          style: TextStyle(
            fontSize: 11,
            color: _hovered
                ? ThemeService.instance.palette.value.accent
                : ThemeService.instance.palette.value.muted,
          ),
        ),
      ),
    );
  }
}
