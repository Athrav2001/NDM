import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/active_now_carousel.dart';
import '../widgets/download_detail_sheet.dart';
import '../widgets/neo_card.dart';
import '../widgets/neo_dialogs.dart';

class DownloadsScreen extends StatefulWidget {
  final List<DemoDownload> downloads;
  final VoidCallback onOpenAdd;
  final VoidCallback onOpenBrowser;
  final void Function(DemoDownload item) onTogglePause;
  final void Function(DemoDownload item) onRemove;
  final void Function(DemoDownload item, String newName) onRename;

  const DownloadsScreen({
    super.key,
    required this.downloads,
    required this.onOpenAdd,
    required this.onOpenBrowser,
    required this.onTogglePause,
    required this.onRemove,
    required this.onRename,
  });

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  DownloadStatus? _statusFilter;
  SortOrder _sortOrder = SortOrder.dateAdded;
  bool _ascending = false;
  bool _searchMode = false;
  String _searchQuery = '';
  final Set<int> _selectedIds = {};

  bool get _multiSelect => _selectedIds.isNotEmpty;

  List<DemoDownload> get _activeItems =>
      widget.downloads.where((d) => d.isActiveStage).toList();

  List<DemoDownload> get _filtered {
    final list = widget.downloads.where((d) {
      if (_statusFilter != null && d.status != _statusFilter) return false;
      if (_searchQuery.isNotEmpty &&
          !d.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      int cmp;
      switch (_sortOrder) {
        case SortOrder.dateAdded:
          cmp = a.addedAt.compareTo(b.addedAt);
          break;
        case SortOrder.name:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
        case SortOrder.size:
          cmp = a.sizeBytes.compareTo(b.sizeBytes);
          break;
        case SortOrder.status:
          cmp = a.status.index.compareTo(b.status.index);
          break;
      }
      return _ascending ? cmp : -cmp;
    });
    return list;
  }

  void _openDetail(DemoDownload item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DownloadDetailSheet(
        item: item,
        onTogglePause: () => widget.onTogglePause(item),
        onRemove: () => _confirmDelete(item),
        onRename: () async {
          final renamed = await showNeoRenameDialog(context, currentName: item.name);
          if (renamed != null && renamed.isNotEmpty) {
            widget.onRename(item, renamed);
          }
        },
      ),
    );
  }

  Future<void> _confirmDelete(DemoDownload item) async {
    final result = await showNeoDeleteDialog(context, title: item.name);
    if (result != null) {
      widget.onRemove(item);
      setState(() => _selectedIds.remove(item.id));
    }
  }

  void _openSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
                Text('Sort Downloads',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _sortChip('Date Added', SortOrder.dateAdded, setSheetState),
                    _sortChip('Name', SortOrder.name, setSheetState),
                    _sortChip('Size', SortOrder.size, setSheetState),
                    _sortChip('Status', SortOrder.status, setSheetState),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Ascending'),
                      selected: _ascending,
                      onSelected: (_) {
                        setState(() => _ascending = true);
                        setSheetState(() {});
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Descending'),
                      selected: !_ascending,
                      onSelected: (_) {
                        setState(() => _ascending = false);
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sortChip(String label, SortOrder order, StateSetter setSheetState) {
    return ChoiceChip(
      label: Text(label),
      selected: _sortOrder == order,
      onSelected: (_) {
        setState(() => _sortOrder = order);
        setSheetState(() {});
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
                  : (_searchMode ? _buildSearchHeader(p) : _buildNormalHeader(p, activeCount, totalCount)),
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
                              onPressed: widget.onOpenAdd,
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
        _circleIconBtn(p, Icons.sort_rounded, _openSortSheet),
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
    return Row(
      children: [
        _circleIconBtn(p, Icons.close_rounded, () => setState(() => _selectedIds.clear())),
        const SizedBox(width: 10),
        Text(
          '${_selectedIds.length} selected',
          style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        TextButton(
          onPressed: () {
            setState(() {
              if (_selectedIds.length == items.length) {
                _selectedIds.clear();
              } else {
                _selectedIds.addAll(items.map((e) => e.id));
              }
            });
          },
          child: const Text('All'),
        ),
        IconButton(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () {
            final toDelete = widget.downloads.where((d) => _selectedIds.contains(d.id)).toList();
            for (final d in toDelete) {
              widget.onRemove(d);
            }
            setState(() => _selectedIds.clear());
          },
          icon: Icon(Icons.delete_outline_rounded, color: p.statusError),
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
