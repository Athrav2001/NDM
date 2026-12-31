import 'package:flutter/material.dart';
import '../engine/ndm_android_bridge.dart';
import '../engine/ndm_ffi.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'active_now_carousel.dart';

class DownloadDetailSheet extends StatefulWidget {
  final DemoDownload item;
  final VoidCallback onTogglePause;
  final VoidCallback onRemove;
  final VoidCallback onRename;
  final VoidCallback? onChanged;

  const DownloadDetailSheet({
    super.key,
    required this.item,
    required this.onTogglePause,
    required this.onRemove,
    required this.onRename,
    this.onChanged,
  });

  @override
  State<DownloadDetailSheet> createState() => _DownloadDetailSheetState();
}

class _DownloadDetailSheetState extends State<DownloadDetailSheet> {
  int _tab = 0; // 0: Info, 1: Speed/Parts, 2: On Completion
  bool _expanded = false;
  late bool _speedLimitEnabled;
  late double _speedLimitKb;
  late String _onCompletion;
  late final TextEditingController _checksumCtrl;
  String? _checksumResult;

  @override
  void initState() {
    super.initState();
    _speedLimitEnabled = widget.item.speedLimitKb > 0;
    _speedLimitKb = (widget.item.speedLimitKb > 0 ? widget.item.speedLimitKb : 512).toDouble();
    _onCompletion = widget.item.onCompletion;
    _checksumCtrl = TextEditingController(text: widget.item.expectedChecksum);
  }

  @override
  void dispose() {
    _checksumCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final item = widget.item;
    final sColor = stageColorFor(p, item.status);
    final pct = (item.progress * 100).round().clamp(0, 100);
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    if (item.status == DownloadStatus.completed) {
      return Container(
        margin: const EdgeInsets.only(top: 180),
        padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottom),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(NeoRadii.bottomSheetTop),
          ),
          border: Border.all(color: p.cardBorder, width: 1),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: p.cardBorder,
                    borderRadius: BorderRadius.circular(NeoRadii.pill),
                  ),
                ),
              ),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: (item.isMissingOnDisk ? p.statusError : p.statusCompleted)
                      .withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.isMissingOnDisk ? Icons.error_outline_rounded : Icons.check_rounded,
                  color: item.isMissingOnDisk ? p.statusError : p.statusCompleted,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                item.isMissingOnDisk ? 'File Missing on Disk' : 'Download Complete',
                style: TextStyle(
                  color: item.isMissingOnDisk ? p.statusError : p.statusCompleted,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  item.name,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.totalLabel} • ${item.folder}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () async {
                    final ok = await NdmAndroidBridge.openFile(item.fullPath);
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('File not found or no app to open it.')),
                      );
                    } else {
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Open'),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onRename();
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onRemove();
                      },
                      icon: Icon(Icons.delete_outline_rounded, color: p.statusError, size: 18),
                      label: Text('Delete', style: TextStyle(color: p.statusError)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: EdgeInsets.only(top: _expanded ? 32 : 120),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 18 + bottom),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NeoRadii.bottomSheetTop),
        ),
        border: Border.all(color: p.cardBorder, width: 1),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: p.cardBorder,
                  borderRadius: BorderRadius.circular(NeoRadii.pill),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$pct% ${item.statusLabel}',
                        style: TextStyle(
                          color: sColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: 'Rename',
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onRename();
                  },
                  icon: Icon(Icons.edit_outlined, color: p.textSecondary),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: p.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${item.downloadedLabel} / ${item.totalLabel} • ${item.speedLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _buildSegmentedPartsBar(p, item, sColor),
            const SizedBox(height: 16),
            // Segmented tab pills inside sheet
            Row(
              children: [
                _segPill(p, 0, 'Info'),
                const SizedBox(width: 8),
                _segPill(p, 1, 'Speed / Parts'),
                const SizedBox(width: 8),
                _segPill(p, 2, 'On Done'),
              ],
            ),
            const SizedBox(height: 16),
            if (_tab == 0) _buildInfoTab(p, item),
            if (_tab == 1) _buildPartsTab(p, item, sColor),
            if (_tab == 2) _buildCompletionTab(p),
            const SizedBox(height: 18),
            Row(
              children: [
                IconButton.outlined(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () async {
                        final isPaused = item.status == DownloadStatus.paused ||
                            item.status == DownloadStatus.failed;
                        if (!isPaused && item.resumeSupport.toLowerCase() == 'no') {
                          final stop = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Resume Not Supported'),
                              content: const Text(
                                'This server does not support resuming. Stopping this download may restart it from 0% later.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: p.statusError,
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Stop Anyway'),
                                ),
                              ],
                            ),
                          );
                          if (stop != true || !mounted) return;
                        }
                        widget.onTogglePause();
                        if (mounted) Navigator.pop(context);
                      },
                      icon: Icon(item.status == DownloadStatus.paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded),
                      label: Text(item.status == DownloadStatus.paused ? 'Resume' : 'Pause'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onRemove();
                    },
                    icon: Icon(Icons.delete_outline_rounded, color: p.statusError, size: 19),
                    label: Text('Delete', style: TextStyle(color: p.statusError)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedPartsBar(NeoPalette p, DemoDownload item, Color sColor) {
    final parts = item.parts;
    if (parts.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(NeoRadii.pill),
        child: LinearProgressIndicator(
          value: item.progress.clamp(0.0, 1.0),
          minHeight: 4,
          backgroundColor: p.surfaceAlt,
          color: sColor,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(NeoRadii.pill),
      child: Row(
        children: parts.map((part) {
          final Color segColor = switch (part.resolvedStatus) {
            PartDownloadStatus.completed => p.statusCompleted,
            PartDownloadStatus.downloading => sColor,
            PartDownloadStatus.paused => p.statusPaused,
            PartDownloadStatus.failed => p.statusError,
            PartDownloadStatus.idle => p.surfaceAlt,
          };
          return Expanded(
            child: Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              color: p.surfaceAlt,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: part.progress.clamp(0.0, 1.0),
                child: Container(color: segColor),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _segPill(NeoPalette p, int index, String label) {
    final selected = _tab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(NeoRadii.pill),
        onTap: () => setState(() => _tab = index),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : p.surfaceAlt,
            borderRadius: BorderRadius.circular(NeoRadii.pill),
            border: Border.all(
              color: selected ? p.borderActive : p.cardBorder,
              width: 1,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? p.accentBright : p.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoTab(NeoPalette p, DemoDownload item) {
    final pct = (item.progress * 100).round();
    return Column(
      children: [
        _infoRow(p, 'Name', item.name),
        _infoRow(p, 'Category', item.categoryLabel),
        _infoRow(p, 'Folder', item.folder),
        _infoRow(p, 'Status', item.isMissingOnDisk ? 'Missing on disk' : item.statusLabel),
        _infoRow(p, 'Size', item.totalLabel),
        _infoRow(p, 'Downloaded', '${item.downloadedLabel} ($pct%)'),
        _infoRow(p, 'Speed', item.speedLabel),
        _infoRow(p, 'Time Left', item.etaLabel),
        _infoRow(p, 'Resume Support', item.resumeSupport),
        const SizedBox(height: 12),
        TextField(
          controller: _checksumCtrl,
          style: TextStyle(color: p.textPrimary, fontSize: 12),
          onChanged: (v) {
            item.expectedChecksum = v.trim();
            widget.onChanged?.call();
          },
          decoration: InputDecoration(
            labelText: '${item.checksumAlgorithm} Checksum',
            hintText: 'Paste expected hash or tap Verify',
            suffixIcon: TextButton(
              onPressed: () {
                if (item.status != DownloadStatus.completed) {
                  setState(() => _checksumResult = 'Finish downloading before verifying.');
                  return;
                }
                final hash = NdmFfi.computeFileChecksum(item.fullPath, item.checksumAlgorithm);
                setState(() {
                  if (hash == null) {
                    _checksumResult = 'File not found on disk (${item.fullPath}).';
                  } else {
                    item.calculatedChecksum = hash;
                    final expected = _checksumCtrl.text.trim().toLowerCase();
                    if (expected.isEmpty) {
                      _checksumResult = '${item.checksumAlgorithm}: $hash';
                    } else if (expected == hash.toLowerCase()) {
                      _checksumResult = 'MATCH ✓ ($hash)';
                    } else {
                      _checksumResult = 'MISMATCH ✗\nGot: $hash';
                    }
                    widget.onChanged?.call();
                  }
                });
              },
              child: const Text('Verify'),
            ),
            filled: true,
            fillColor: p.surfaceAlt,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(NeoRadii.defaultRounded),
              borderSide: BorderSide(color: p.cardBorder),
            ),
          ),
        ),
        if (_checksumResult != null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              _checksumResult!,
              style: TextStyle(
                color: _checksumResult!.startsWith('MISMATCH') ||
                        _checksumResult!.startsWith('File not')
                    ? p.statusError
                    : p.statusCompleted,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPartsTab(NeoPalette p, DemoDownload item, Color sColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Speed Limit', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
            Switch(
              value: _speedLimitEnabled,
              onChanged: (v) {
                setState(() {
                  _speedLimitEnabled = v;
                  item.speedLimitKb = v ? _speedLimitKb.round() : 0;
                });
                widget.onChanged?.call();
              },
            ),
          ],
        ),
        if (_speedLimitEnabled) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Max Speed', style: TextStyle(color: p.textSecondary, fontSize: 12)),
              Text('${_speedLimitKb.round()} KB/s',
                  style: TextStyle(color: p.accentBright, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          Slider(
            value: _speedLimitKb.clamp(64, 10240),
            min: 64,
            max: 10240,
            divisions: 32,
            onChanged: (v) {
              setState(() {
                _speedLimitKb = v;
                item.speedLimitKb = v.round();
              });
              widget.onChanged?.call();
            },
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Connections (${item.parts.length} Parts)',
          style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (item.parts.isEmpty)
          Text(
            item.kind == 'HLS'
                ? 'Segmented HLS stream (${item.threads} workers max).'
                : 'Single-stream connection (server did not expose byte ranges).',
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          )
        else
          ...item.parts.map((part) => Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text('#${part.index}',
                          style: TextStyle(color: p.textSecondary, fontSize: 11)),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: part.progress,
                          minHeight: 6,
                          backgroundColor: p.surfaceAlt,
                          color: part.progress >= 1.0
                              ? p.statusCompleted
                              : (part.active ? sColor : p.statusPaused),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 34,
                      child: Text('${(part.progress * 100).round()}%',
                          textAlign: TextAlign.end,
                          style: TextStyle(color: p.textSecondary, fontSize: 11)),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _buildCompletionTab(NeoPalette p) {
    const options = ['Open File', 'Open Folder', 'Do Nothing'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        return ChoiceChip(
          label: Text(opt),
          selected: _onCompletion == opt,
          onSelected: (_) {
            setState(() {
              _onCompletion = opt;
              widget.item.onCompletion = opt;
            });
            widget.onChanged?.call();
          },
        );
      }).toList(),
    );
  }

  Widget _infoRow(NeoPalette p, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(label, style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
