import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/ndm_android_bridge.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_storage.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/active_now_carousel.dart';
import '../widgets/download_detail_sheet.dart';
import '../widgets/edit_download_sheet.dart';
import '../widgets/neo_card.dart';
import '../widgets/neo_dialogs.dart';
import 'categories_screen.dart';
import 'file_checksum_screen.dart';

class DownloadsScreen extends StatefulWidget {
  final List<DemoDownload> downloads;
  final String totalSpeedLabel;
  final VoidCallback onOpenAddMenu;
  final VoidCallback onOpenBrowser;
  final VoidCallback onOpenSettings;
  final VoidCallback onStopAll;
  final void Function(String mode) onDeleteBulkMode;
  final void Function(DemoDownload item) onTogglePause;
  final void Function(DemoDownload item) onRedownload;
  final void Function(DemoDownload item, bool deleteFile) onRemove;
  final void Function(DemoDownload item, String newName) onRename;
  final VoidCallback onChanged;
  final List<({String label, String url})> Function() getBrowserImportLinks;

  const DownloadsScreen({
    super.key,
    required this.downloads,
    required this.totalSpeedLabel,
    required this.onOpenAddMenu,
    required this.onOpenBrowser,
    required this.onOpenSettings,
    required this.onStopAll,
    required this.onDeleteBulkMode,
    required this.onTogglePause,
    required this.onRedownload,
    required this.onRemove,
    required this.onRename,
    required this.onChanged,
    required this.getBrowserImportLinks,
  });

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  DownloadStatus? _statusFilter;
  bool _searchMode = false;
  String _searchQuery = '';
  final Set<int> _selectedIds = {};

  bool get _multiSelect => _selectedIds.isNotEmpty;

  List<DemoDownload> get _activeItems =>
      widget.downloads.where((d) => d.isActiveStage).toList();

  List<DemoDownload> get _filtered {
    return widget.downloads.where((d) {
      if (_statusFilter != null && d.status != _statusFilter) return false;
      if (_searchQuery.isNotEmpty &&
          !d.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  List<DemoDownload> get _selectedDownloads =>
      widget.downloads.where((d) => _selectedIds.contains(d.id)).toList();

  void _openDetail(DemoDownload item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DownloadDetailSheet(
        item: item,
        onTogglePause: () => widget.onTogglePause(item),
        onRemove: () => _confirmDelete(item),
        onRename: () => _openEdit(item),
        onChanged: widget.onChanged,
      ),
    );
  }

  void _openEdit(DemoDownload item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditDownloadSheet(
        item: item,
        browserLinks: widget.getBrowserImportLinks(),
        onSave: ({
          required String name,
          required String url,
          required String folder,
          required int threads,
          required int speedLimitKb,
          required String headers,
          required String userAgent,
          required String referer,
          required String username,
          required String password,
          required String checksumAlgorithm,
          required String checksumValue,
          required bool useFfmpegMp4Conversion,
        }) {
          item.url = url;
          item.folder = folder;
          item.threads = threads;
          item.speedLimitKb = speedLimitKb;
          item.headersRaw = headers;
          item.userAgent = userAgent;
          item.referer = referer;
          item.username = username;
          item.password = password;
          item.checksumAlgorithm = checksumAlgorithm;
          item.expectedChecksum = checksumValue;
          item.useFfmpegMp4Conversion = useFfmpegMp4Conversion;
          widget.onRename(item, name);
        },
      ),
    );
  }

  Future<void> _confirmDelete(DemoDownload item) async {
    final result = await showNeoDeleteDialog(context, title: item.name);
    if (result != null) {
      widget.onRemove(item, result);
      setState(() => _selectedIds.remove(item.id));
    }
  }

  Future<void> _moveSelectedToCategory(List<DemoDownload> selected) async {
    final cats = NdmStorage.loadCategories();
    final chosen = await showModalBottomSheet<StoredCategoryRule>(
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
                padding: const EdgeInsets.all(8),
                child: Text('Move to Category',
                    style: TextStyle(color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              ...cats.map((c) => ListTile(
                    leading: Icon(categoryIconAt(c.iconIndex), color: p.accentBright),
                    title: Text(c.name),
                    subtitle: Text(c.defaultFolder, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(ctx, c),
                  )),
            ],
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    setState(() {
      for (final d in selected) {
        d.categoryLabel = chosen.name;
        d.folder = chosen.defaultFolder;
      }
    });
    widget.onChanged();
    _showSnack('Moved ${selected.length} item(s) to ${chosen.name}');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  void _openMainMenuSheet() {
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Menu',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.stop_circle_outlined, color: p.statusMerging),
                  title: const Text('Stop All'),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onStopAll();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.delete_sweep_outlined, color: p.statusError),
                  title: const Text('Delete'),
                  subtitle: const Text('Missing, finished, unfinished, or entire list'),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openDeleteSubmenu();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.category_outlined, color: p.accentBright),
                  title: const Text('Categories'),
                  subtitle: const Text('Auto-sort rules, icons & folders'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                    );
                  },
                ),
                ListTile(
                  leading: Icon(Icons.verified_user_outlined, color: p.statusCompleted),
                  title: const Text('File Checksum'),
                  subtitle: const Text('Verify MD5, SHA-1, SHA-256 or SHA-512'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => FileChecksumScreen(items: widget.downloads),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: Icon(Icons.settings_outlined, color: p.textPrimary),
                  title: const Text('Settings'),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onOpenSettings();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openDeleteSubmenu() {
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
                child: Text('Delete Downloads',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              _deleteOption(ctx, p, 'All Missing Files', 'missing'),
              _deleteOption(ctx, p, 'All Finished', 'finished'),
              _deleteOption(ctx, p, 'All Unfinished', 'unfinished'),
              _deleteOption(ctx, p, 'Entire List', 'all'),
            ],
          ),
        );
      },
    );
  }

  Widget _deleteOption(BuildContext ctx, NeoPalette p, String label, String mode) {
    return ListTile(
      leading: Icon(Icons.delete_outline_rounded, color: p.statusError),
      title: Text(label),
      onTap: () {
        Navigator.pop(ctx);
        widget.onDeleteBulkMode(mode);
      },
    );
  }

  IconData _categoryIcon(MediaCategory c) {
    switch (c) {
      case MediaCategory.videos:
        return Icons.movie_outlined;
      case MediaCategory.music:
        return Icons.music_note_outlined;
      case MediaCategory.archives:
        return Icons.folder_zip_outlined;
      case MediaCategory.programs:
        return Icons.android_outlined;
      case MediaCategory.documents:
        return Icons.description_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final activeCount = _activeItems.length;
    final totalCount = widget.downloads.length;
    final items = _filtered;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: _multiSelect
                  ? _buildMultiSelectHeader(p, items)
                  : (_searchMode
                      ? _buildSearchHeader(p)
                      : _buildNormalHeader(p, activeCount, totalCount)),
            ),
          ),
        ),
        if (widget.downloads.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: NeoCard(
                  borderRadius: NeoRadii.card,
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(Icons.download_rounded, color: p.accentBright, size: 30),
                      ),
                      const SizedBox(height: 16),
                      Text('No downloads yet',
                          style: TextStyle(
                              color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                        'Paste a direct or HLS link, or open the built-in browser to grab media.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.textSecondary, fontSize: 13),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(shape: const StadiumBorder()),
                              onPressed: widget.onOpenAddMenu,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add Link'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                              onPressed: widget.onOpenBrowser,
                              icon: const Icon(Icons.public_rounded, size: 18),
                              label: const Text('Browser'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                  _statusChip('All', null),
                  _statusChip('Active', DownloadStatus.downloading),
                  _statusChip('Audio', DownloadStatus.audio),
                  _statusChip('Merging', DownloadStatus.merging),
                  _statusChip('Retrying', DownloadStatus.retrying),
                  _statusChip('Paused', DownloadStatus.paused),
                  _statusChip('Done', DownloadStatus.completed),
                  _statusChip('Failed', DownloadStatus.failed),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: ActiveNowCarousel(
              activeItems: _activeItems,
              totalSpeedLabel: widget.totalSpeedLabel,
              onItemTap: _openDetail,
              onTogglePause: widget.onTogglePause,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final sColor = stageColorFor(p, item.status);
                final selected = _selectedIds.contains(item.id);
                return NeoCard(
                  borderRadius: NeoRadii.card,
                  borderColor: selected ? p.borderActive : null,
                  onLongPress: () {
                    setState(() {
                      if (selected) {
                        _selectedIds.remove(item.id);
                      } else {
                        _selectedIds.add(item.id);
                      }
                    });
                  },
                  onTap: () {
                    if (_multiSelect) {
                      setState(() {
                        if (selected) {
                          _selectedIds.remove(item.id);
                        } else {
                          _selectedIds.add(item.id);
                        }
                      });
                    } else if (item.status == DownloadStatus.failed && item.errorDetails != null) {
                      showNeoErrorDialog(
                        context,
                        title: item.name,
                        errorText: item.errorDetails!,
                      );
                    } else {
                      _openDetail(item);
                    }
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: sColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(NeoRadii.iconTile),
                            ),
                            child: Icon(
                              selected ? Icons.check_rounded : _categoryIcon(item.category),
                              color: sColor,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.5,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    NeoBadge(label: item.statusLabel.toUpperCase(), color: sColor),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${item.totalLabel} • ${item.speedLabel}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            onPressed: () => widget.onTogglePause(item),
                            icon: Icon(
                              item.status == DownloadStatus.completed
                                  ? Icons.open_in_new_rounded
                                  : (item.status == DownloadStatus.paused ||
                                          item.status == DownloadStatus.failed
                                      ? Icons.play_arrow_rounded
                                      : Icons.pause_rounded),
                              color: sColor,
                            ),
                          ),
                        ],
                      ),
                      if (item.isActiveStage) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(NeoRadii.pill),
                          child: LinearProgressIndicator(
                            value: item.progress,
                            minHeight: 5,
                            backgroundColor: p.surfaceAlt,
                            color: sColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNormalHeader(NeoPalette p, int activeCount, int totalCount) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NDM',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ),
              Text(
                activeCount > 0
                    ? '$activeCount active · $totalCount total'
                    : '$totalCount in library',
                style: TextStyle(
                  color: activeCount > 0 ? p.accentBright : p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        _circleIconBtn(p, Icons.search_rounded, () => setState(() => _searchMode = true)),
        const SizedBox(width: 8),
        _circleIconBtn(p, Icons.more_vert_rounded, _openMainMenuSheet),
      ],
    );
  }

  Widget _buildSearchHeader(NeoPalette p) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _searchQuery = v),
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              hintText: 'Search library…',
              prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
              filled: true,
              fillColor: p.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(NeoRadii.pill),
                borderSide: BorderSide(color: p.cardBorder),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _circleIconBtn(p, Icons.close_rounded, () {
          setState(() {
            _searchMode = false;
            _searchQuery = '';
          });
        }),
      ],
    );
  }

  Widget _buildMultiSelectHeader(NeoPalette p, List<DemoDownload> items) {
    final selected = _selectedDownloads;
    return Row(
      children: [
        _circleIconBtn(p, Icons.close_rounded, () => setState(() => _selectedIds.clear())),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${_selectedIds.length} selected',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Resume',
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          onPressed: () {
            for (final d in selected) {
              if (d.status == DownloadStatus.paused || d.status == DownloadStatus.failed) {
                widget.onTogglePause(d);
              }
            }
            _showSnack('Resumed ${selected.length} item(s)');
          },
          icon: Icon(Icons.play_arrow_rounded, color: p.statusCompleted),
        ),
        IconButton(
          tooltip: 'Pause',
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          onPressed: () {
            for (final d in selected) {
              if (d.isActiveStage && d.status != DownloadStatus.paused) {
                widget.onTogglePause(d);
              }
            }
            _showSnack('Paused ${selected.length} item(s)');
          },
          icon: Icon(Icons.pause_rounded, color: p.statusMerging),
        ),
        IconButton(
          tooltip: 'Delete',
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          onPressed: () async {
            final toDelete = selected.toList();
            final res = await showNeoDeleteDialog(
              context,
              title: '${toDelete.length} selected download(s)',
            );
            if (res == null || !mounted) return;
            for (final d in toDelete) {
              widget.onRemove(d, res);
            }
            setState(() => _selectedIds.clear());
          },
          icon: Icon(Icons.delete_outline_rounded, color: p.statusError),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded, color: p.textPrimary),
          onSelected: (v) async {
            final first = selected.isNotEmpty ? selected.first : null;
            switch (v) {
              case 'all':
                setState(() => _selectedIds.addAll(items.map((e) => e.id)));
                break;
              case 'inside':
                final idxs = <int>[];
                for (int i = 0; i < items.length; i++) {
                  if (_selectedIds.contains(items[i].id)) idxs.add(i);
                }
                if (idxs.length >= 2) {
                  setState(() {
                    for (int i = idxs.first; i <= idxs.last; i++) {
                      _selectedIds.add(items[i].id);
                    }
                  });
                }
                break;
              case 'invert':
                setState(() {
                  for (final it in items) {
                    if (_selectedIds.contains(it.id)) {
                      _selectedIds.remove(it.id);
                    } else {
                      _selectedIds.add(it.id);
                    }
                  }
                });
                break;
              case 'props':
                if (first != null) _openDetail(first);
                break;
              case 'open':
                if (first != null) {
                  final ok = await NdmAndroidBridge.openFile(first.fullPath);
                  if (!ok && mounted) _showSnack('File not found or no app to open it.');
                }
                break;
              case 'share':
                final paths = selected.map((e) => e.fullPath).toList();
                await NdmAndroidBridge.shareFiles(paths);
                break;
              case 'redownload':
                for (final d in selected) {
                  widget.onRedownload(d);
                }
                setState(() => _selectedIds.clear());
                break;
              case 'category':
                await _moveSelectedToCategory(selected);
                break;
              case 'copy_link':
                if (first != null) {
                  Clipboard.setData(ClipboardData(text: selected.map((e) => e.url).join('\n')));
                  _showSnack('Copied ${selected.length} link(s)');
                }
                break;
              case 'copy_curl':
                if (first != null) {
                  final headers = <String, String>{};
                  if (first.userAgent.isNotEmpty) headers['User-Agent'] = first.userAgent;
                  if (first.referer.isNotEmpty) headers['Referer'] = first.referer;
                  for (final raw in first.headersRaw.split('\n')) {
                    final idx = raw.indexOf(':');
                    if (idx > 0) {
                      final k = raw.substring(0, idx).trim();
                      final v = raw.substring(idx + 1).trim();
                      if (k.isNotEmpty) headers[k] = v;
                    }
                  }
                  final curlCmd = NdmFfi.generateCurl(
                    url: first.url,
                    headers: headers,
                    user: first.username.isNotEmpty ? first.username : null,
                    pass: first.password.isNotEmpty ? first.password : null,
                  );
                  Clipboard.setData(ClipboardData(text: curlCmd));
                  _showSnack('Copied as cURL');
                }
                break;
              case 'edit':
                if (first != null) _openEdit(first);
                break;
              case 'checksum':
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FileChecksumScreen(items: selected),
                  ),
                );
                break;
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'all', child: Text('Select All')),
            PopupMenuItem(value: 'inside', child: Text('Select Inside')),
            PopupMenuItem(value: 'invert', child: Text('Invert Selection')),
            PopupMenuDivider(),
            PopupMenuItem(value: 'props', child: Text('Show Properties')),
            PopupMenuItem(value: 'open', child: Text('Open File')),
            PopupMenuItem(value: 'share', child: Text('Share')),
            PopupMenuItem(value: 'redownload', child: Text('Re-download')),
            PopupMenuItem(value: 'category', child: Text('Move to Category')),
            PopupMenuItem(value: 'copy_link', child: Text('Copy Link')),
            PopupMenuItem(value: 'copy_curl', child: Text('Copy as cURL')),
            PopupMenuItem(value: 'edit', child: Text('Edit Download')),
            PopupMenuItem(value: 'checksum', child: Text('File Checksum')),
          ],
        ),
      ],
    );
  }

  Widget _circleIconBtn(NeoPalette p, IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(NeoRadii.pill),
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: p.surface,
          shape: BoxShape.circle,
          border: Border.all(color: p.cardBorder),
        ),
        child: Icon(icon, color: p.textPrimary, size: 21),
      ),
    );
  }

  Widget _statusChip(String label, DownloadStatus? value) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _statusFilter == value,
        onSelected: (_) => setState(() => _statusFilter = value),
      ),
    );
  }
}
