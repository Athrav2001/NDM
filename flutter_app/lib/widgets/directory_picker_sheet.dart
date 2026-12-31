import 'package:flutter/material.dart';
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
  ];

  late String _currentPath;
  bool _storageGranted = true;
  final Map<String, List<String>> _folders = {
    '/storage/emulated/0': ['Download', 'Movies', 'Music', 'Documents', 'Pictures'],
    '/storage/emulated/0/Download': ['NDM', 'Videos', 'Audio', 'Archives', 'Telegram'],
    '/storage/emulated/0/Download/NDM': ['Videos', 'Music', 'Programs', 'Compressed'],
    '/storage/emulated/0/Movies': ['Clips', 'Trailers'],
    '/storage/emulated/0/Music': ['Mixes', 'Podcasts'],
  };

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath;
  }

  List<String> get _children => _folders[_currentPath] ?? [];

  String? get _parentPath {
    final idx = _currentPath.lastIndexOf('/');
    if (idx <= 0) return null;
    final parent = _currentPath.substring(0, idx);
    return parent.startsWith('/storage/emulated/0') ? parent : null;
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
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final name = ctrl.text.trim();
                if (name.isEmpty || name.contains('/') || name.contains('\\')) {
                  setDialogState(() => error = 'Invalid folder name');
                  return;
                }
                if (_children.contains(name)) {
                  setDialogState(() => error = 'Folder already exists');
                  return;
                }
                setState(() {
                  _folders.putIfAbsent(_currentPath, () => []);
                  _folders[_currentPath]!.add(name);
                  _folders['$_currentPath/$name'] = [];
                });
                Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showStorageRoots() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text('Storage Roots',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              ..._roots.map((r) => ListTile(
                    leading: Icon(Icons.sd_storage_outlined, color: p.accentBright),
                    title: Text(r, style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
                    onTap: () {
                      setState(() => _currentPath = r);
                      Navigator.pop(ctx);
                    },
                  )),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final parent = _parentPath;
    final isDownloads = _currentPath.startsWith('/storage/emulated/0/Download');
    final canWrite = _storageGranted || isDownloads;

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NeoRadii.bottomSheetTop),
        ),
        border: Border.all(color: p.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(
                      _currentPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: p.textSecondary),
              ),
            ],
          ),
          if (!canWrite) ...[
            const SizedBox(height: 8),
            NeoCard(
              borderRadius: 16,
              borderColor: p.statusMerging,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.statusMerging, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Storage permission required for this folder',
                        style: TextStyle(color: p.textPrimary, fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _storageGranted = true),
                    child: const Text('Grant'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              children: [
                if (parent != null)
                  ListTile(
                    leading: Icon(Icons.drive_folder_upload_outlined, color: p.textSecondary),
                    title: const Text('..'),
                    subtitle: const Text('Parent folder'),
                    onTap: () => setState(() => _currentPath = parent),
                  ),
                if (_children.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text('Folder is empty', style: TextStyle(color: p.textSecondary)),
                    ),
                  )
                else
                  ..._children.map((name) => ListTile(
                        leading: Icon(Icons.folder_rounded, color: p.accentBright),
                        title: Text(name, style: TextStyle(color: p.textPrimary)),
                        trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                        onTap: () => setState(() => _currentPath = '$_currentPath/$name'),
                      )),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton.outlined(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Storage roots',
                onPressed: _showStorageRoots,
                icon: Icon(Icons.sd_storage_outlined, color: p.textPrimary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: canWrite ? () => Navigator.pop(context, _currentPath) : null,
                    child: const Text('Select Folder'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.outlined(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'New folder',
                onPressed: _showNewFolderDialog,
                icon: Icon(Icons.create_new_folder_outlined, color: p.accentBright),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
