import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

class DownloadDetailSheet extends StatefulWidget {
  final DemoDownload item;
  final VoidCallback onTogglePause;
  final VoidCallback onRemove;

  const DownloadDetailSheet({
    super.key,
    required this.item,
    required this.onTogglePause,
    required this.onRemove,
  });

  @override
  State<DownloadDetailSheet> createState() => _DownloadDetailSheetState();
}

class _DownloadDetailSheetState extends State<DownloadDetailSheet> {
  final _checksumCtrl = TextEditingController();
  String? _checksumResult;

  @override
  void dispose() {
    _checksumCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final item = widget.item;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: NeoCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: p.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                item.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  NeoBadge(label: item.kind, color: p.accent),
                  const SizedBox(width: 8),
                  NeoBadge(label: '${item.threads} Threads', color: p.textSecondary),
                  const SizedBox(width: 8),
                  NeoBadge(label: item.queueName, color: p.warning),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${item.downloadedLabel} / ${item.totalLabel}',
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${(item.progress * 100).round()}% • ${item.speedLabel}',
                    style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: item.progress,
                  minHeight: 8,
                  backgroundColor: p.surfaceAlt,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Thread Segments (${item.parts.length} Parts)',
                style: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Column(
                children: item.parts.map((part) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '#${part.index}',
                            style: TextStyle(color: p.textSecondary, fontSize: 11),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: part.progress,
                              minHeight: 6,
                              backgroundColor: p.surfaceAlt,
                              color: part.progress >= 1.0
                                  ? p.success
                                  : (part.active ? p.accent : p.textSecondary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 34,
                          child: Text(
                            '${(part.progress * 100).round()}%',
                            textAlign: TextAlign.end,
                            style: TextStyle(color: p.textSecondary, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _checksumCtrl,
                style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'SHA-256 Checksum Verifier (UI Preview)',
                  suffixIcon: TextButton(
                    onPressed: () {
                      setState(() {
                        final txt = _checksumCtrl.text.trim();
                        _checksumResult = txt.length == 64
                            ? 'Format valid — ready for C++20 Sha256::verify_file'
                            : 'Enter a 64-char hex SHA-256 digest';
                      });
                    },
                    child: const Text('Verify'),
                  ),
                  filled: true,
                  fillColor: p.surfaceAlt,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: p.cardBorder),
                  ),
                ),
              ),
              if (_checksumResult != null) ...[
                const SizedBox(height: 6),
                Text(_checksumResult!, style: TextStyle(color: p.success, fontSize: 12)),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        widget.onTogglePause();
                        Navigator.pop(context);
                      },
                      icon: Icon(item.status == DownloadStatus.downloading
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      label: Text(item.status == DownloadStatus.downloading ? 'Pause' : 'Resume'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      widget.onRemove();
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.delete_outline, color: p.danger),
                    label: Text('Remove', style: TextStyle(color: p.danger)),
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
