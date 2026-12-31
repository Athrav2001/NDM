import 'dart:io';

import 'package:flutter/material.dart';
import '../engine/ndm_android_bridge.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

Future<String?> showDirectoryPickerSheet(
  BuildContext context, {
  String title = 'Select Download Folder',
  String initialPath = '/storage/emulated/0/Download',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DirectoryPickerSheet(
      title: title,
      initialPath: initialPath,
    ),
  );
}

class _DirectoryPickerSheet extends StatefulWidget {
  final String title;
  final String initialPath;

  const _DirectoryPickerSheet({
    required this.title,
    required this.initialPath,
  });

  @override
  State<_DirectoryPickerSheet> createState() => _DirectoryPickerSheetState();
}

class _DirectoryPickerSheetState extends State<_DirectoryPickerSheet> {
  static const List<String> _roots = [
    '/storage/emulated/0',
    '/storage/emulated/0/Download',
    '/storage/emulated/0/Movies',
    '/storage/emulated/0/Music',
    '/storage/emulated/0/Documents',
  ];

  late String _currentPath;
  bool _storageGranted = true;
  bool _loading = false;
  String? _error;
  List<String> _children = [];

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath.isNotEmpty
        ? widget.initialPath
        : '/storage/emulated/0/Download';
    _checkPermissionAndLoad();
  }

  Future<void> _checkPermissionAndLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final granted = await NdmAndroidBridge.isStoragePermissionGranted();
    if (!mounted) return;
    _storageGranted = granted;
    _loadCurrentDir();
  }

  void _loadCurrentDir() {
    final found = <String>[];
    String? err;
    try {
      final dir = Directory(_currentPath);
      if (!dir.existsSync()) {
        // Walk up to nearest existing parent
        var p = _currentPath;
        while (!Directory(p).existsSync()) {
          final idx = p.lastIndexOf('/');
          if (idx <= 0) break;
          p = p.substring(0, idx);
        }
        if (Directory(p).existsSync()) {
          _currentPath = p;
        }
      }
      final entries = Directory(_currentPath).listSync(followLinks: false);
      for (final e in entries) {
        if (e is Directory) {
          final segs = e.path.split('/');
          final name = segs.isNotEmpty ? segs.last : e.path;
          if (name.isNotEmpty && !name.startsWith('.')) {
            found.add(name);
          }
        }
      }
      found.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (e) {
      err = 'Cannot read directory (grant All Files Access if denied).';
    }
    if (!mounted) return;
    setState(() {
      _children = found;
      _error = err;
      _loading = false;
    });
  }

  String? get _parentPath {
    final idx = _currentPath.lastIndexOf('/');
    if (idx <= 0) return null;
    final parent = _currentPath.substring(0, idx);
    if (parent.length < '/storage/emulated/0'.length &&
        _currentPath.startsWith('/storage/emulated/0')) {
      return null;
    }
    return parent.isEmpty ? '/' : parent;
  }

  void _showNewFolderDialog() {
    final ctrl = TextEditingController();
    String? error;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Folder'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Folder name',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = ctrl.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => error = 'Enter a folder name');
                  return;
                }
                if (name.contains('/') || name.contains('\\')) {
                  setDialogState(() => error = 'Invalid characters in name');
                  return;
                }
                try {
                  final newDir = Directory('$_currentPath/$name');
                  if (!await newDir.exists()) {
                    await newDir.create(recursive: true);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadCurrentDir();
                } catch (e) {
                  setDialogState(() => error = 'Permission denied or invalid path');
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final parent = _parentPath;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.80,
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NeoRadii.bottomSheetTop),
        ),
        border: Border.all(color: p.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: p.textSecondary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(NeoRadii.pill),
              ),
            ),
          ),
          Row(
            children: [
              Icon(Icons.folder_open_rounded, color: p.accentBright),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'New Folder',
                onPressed: _showNewFolderDialog,
                icon: Icon(Icons.create_new_folder_outlined, color: p.accentBright),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: p.textSecondary),
              ),
            ],
          ),
          if (!_storageGranted) ...[
            const SizedBox(height: 8),
            NeoCard(
              borderRadius: 16,
              borderColor: p.statusMerging,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.statusMerging, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All Files Access is required to browse and create folders in shared storage.',
                      style: TextStyle(color: p.textPrimary, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await NdmAndroidBridge.requestStoragePermission();
                      await _checkPermissionAndLoad();
                    },
                    child: const Text('Grant'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _roots.map((root) {
                final label = root == '/storage/emulated/0'
                    ? 'Internal'
                    : root.split('/').last;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _currentPath == root,
                    onSelected: (_) {
                      _currentPath = root;
                      _loadCurrentDir();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.cardBorder),
            ),
            child: Text(
              _currentPath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textSecondary, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: _loading
                ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                : ListView(
                    shrinkWrap: true,
                    children: [
                      if (parent != null)
                        ListTile(
                          leading: Icon(Icons.drive_folder_upload_rounded, color: p.accentBright),
                          title: const Text('.. (Parent Folder)'),
                          onTap: () {
                            _currentPath = parent;
                            _loadCurrentDir();
                          },
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _error!,
                            style: TextStyle(color: p.statusError, fontSize: 12.5),
                          ),
                        )
                      else if (_children.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'No subfolders here — tap + to create one.',
                              style: TextStyle(color: p.textSecondary, fontSize: 13),
                            ),
                          ),
                        )
                      else
                        ..._children.map((name) {
                          final full = _currentPath == '/' ? '/$name' : '$_currentPath/$name';
                          return ListTile(
                            leading: Icon(Icons.folder_rounded, color: p.accentBright),
                            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                            onTap: () {
                              _currentPath = full;
                              _loadCurrentDir();
                            },
                          );
                        }),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => Navigator.pop(context, _currentPath),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Use This Folder'),
            ),
          ),
        ],
      ),
    );
  }
}
