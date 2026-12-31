import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/download_detail_sheet.dart';
import '../widgets/neo_card.dart';

class DownloadsScreen extends StatefulWidget {
  final List<DemoDownload> downloads;
  final VoidCallback onOpenAdd;
  final void Function(DemoDownload item) onTogglePause;
  final void Function(DemoDownload item) onRemove;

  const DownloadsScreen({
    super.key,
    required this.downloads,
    required this.onOpenAdd,
    required this.onTogglePause,
    required this.onRemove,
  });

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  DownloadStatus? _statusFilter;
  MediaCategory _category = MediaCategory.all;
  String _searchQuery = '';

  List<DemoDownload> get _filtered {
    return widget.downloads.where((d) {
      if (_statusFilter != null && d.status != _statusFilter) return false;
      if (_category != MediaCategory.all && d.category != _category) return false;
      if (_searchQuery.isNotEmpty &&
          !d.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  Color _statusColor(NeoPalette p, DownloadStatus s) {
    switch (s) {
      case DownloadStatus.downloading:
        return p.accent;
      case DownloadStatus.completed:
        return p.success;
      case DownloadStatus.paused:
      case DownloadStatus.queued:
        return p.warning;
      case DownloadStatus.failed:
        return p.danger;
    }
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
    final activeCount =
        widget.downloads.where((d) => d.status == DownloadStatus.downloading).length;
    final items = _filtered;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          title: Row(
            children: [
              Text('NDM'),
              const SizedBox(width: 8),
              NeoBadge(label: 'UI v2', color: p.accent),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded),
              tooltip: 'Add download',
              onPressed: widget.onOpenAdd,
            ),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: NeoCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$activeCount Active • ${widget.downloads.length} Total',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          activeCount > 0 ? '21.2 MB/s' : 'Idle',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.speed_rounded, color: p.accent, size: 26),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: TextStyle(color: p.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search downloads...',
                prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
                filled: true,
                fillColor: p.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.cardBorder),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _statusChip('All', null),
                _statusChip('Active', DownloadStatus.downloading),
                _statusChip('Done', DownloadStatus.completed),
                _statusChip('Paused', DownloadStatus.paused),
                _statusChip('Failed', DownloadStatus.failed),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: [
                _catChip('All', MediaCategory.all),
                _catChip('Videos', MediaCategory.videos),
                _catChip('Music', MediaCategory.music),
                _catChip('Archives', MediaCategory.archives),
                _catChip('APK', MediaCategory.programs),
                _catChip('Docs', MediaCategory.documents),
              ],
            ),
          ),
        ),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                'No downloads match your filter',
                style: TextStyle(color: p.textSecondary),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final sColor = _statusColor(p, item.status);
                return NeoCard(
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => DownloadDetailSheet(
                        item: item,
                        onTogglePause: () => widget.onTogglePause(item),
                        onRemove: () => widget.onRemove(item),
                      ),
                    );
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: sColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(_categoryIcon(item.category), color: sColor, size: 21),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.downloadedLabel} / ${item.totalLabel} • ${item.threads}T',
                                  style: TextStyle(color: p.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => widget.onTogglePause(item),
                            icon: Icon(
                              item.status == DownloadStatus.downloading
                                  ? Icons.pause_rounded
                                  : (item.status == DownloadStatus.completed
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.play_arrow_rounded),
                              color: sColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: item.progress,
                          minHeight: 5.5,
                          backgroundColor: p.surfaceAlt,
                          color: sColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          NeoBadge(label: item.kind, color: sColor),
                          const SizedBox(width: 6),
                          NeoBadge(label: item.status.name.toUpperCase(), color: sColor),
                          const Spacer(),
                          Text(
                            '${item.speedLabel} • ${item.etaLabel}',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _statusChip(String label, DownloadStatus? value) {
    final selected = _statusFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _statusFilter = value),
      ),
    );
  }

  Widget _catChip(String label, MediaCategory value) {
    final selected = _category == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _category = value),
      ),
    );
  }
}
