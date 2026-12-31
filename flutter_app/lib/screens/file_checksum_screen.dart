import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/ndm_ffi.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class FileChecksumScreen extends StatefulWidget {
  final List<DemoDownload> items;

  const FileChecksumScreen({super.key, required this.items});

  @override
  State<FileChecksumScreen> createState() => _FileChecksumScreenState();
}

class _ChecksumEntry {
  final DemoDownload item;
  String? saved;
  String? calculated;
  String status; // Waiting / Checking / Matches / NotMatches / FileNotFound / DownloadNotFinished
  double progress;

  _ChecksumEntry({
    required this.item,
    this.saved,
    this.status = 'Waiting',
  })  : calculated = null,
        progress = 0;
}

class _FileChecksumScreenState extends State<FileChecksumScreen> {
  static const List<String> _algorithms = ['MD5', 'SHA-1', 'SHA-256', 'SHA-512'];
  String _algorithm = 'SHA-256';
  bool _checking = false;
  late final List<_ChecksumEntry> _entries;

  @override
  void initState() {
    super.initState();
    _entries = widget.items.map((item) {
      return _ChecksumEntry(
        item: item,
        saved: item.status == DownloadStatus.completed
            ? 'b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9'
            : null,
        status: item.status == DownloadStatus.completed
            ? 'Waiting'
            : 'DownloadNotFinished',
      );
    }).toList();
  }

  void _startVerification() {
    setState(() {
      _checking = true;
      for (final e in _entries) {
        if (e.item.status != DownloadStatus.completed) {
          e.status = 'DownloadNotFinished';
        } else {
          final fullPath = '${e.item.folder}/${e.item.name}';
          final hash = NdmFfi.computeFileChecksum(fullPath, _algorithm);
          if (hash == null) {
            e.calculated = null;
            e.status = 'FileNotFound';
            e.progress = 0.0;
          } else {
            e.calculated = hash;
            e.progress = 1.0;
            if (e.saved == null || e.saved!.isEmpty) {
              e.status = 'Done';
            } else {
              e.status = e.saved!.toLowerCase() == e.calculated!.toLowerCase()
                  ? 'Matches'
                  : 'NotMatches';
            }
          }
        }
      }
      _checking = false;
    });
  }

  void _editSavedChecksum(_ChecksumEntry entry) {
    final ctrl = TextEditingController(text: entry.saved ?? '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottom),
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
              Text('Edit Expected Checksum',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: '$_algorithm Checksum',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: () async {
                      final data = await Clipboard.getData(Clipboard.kTextPlain);
                      if (data?.text != null) ctrl.text = data!.text!.trim();
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        setState(() => entry.saved = ctrl.text.trim());
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Color _statusColor(NeoPalette p, String status) {
    switch (status) {
      case 'Matches':
        return p.statusCompleted;
      case 'NotMatches':
        return p.statusMerging;
      case 'DownloadNotFinished':
      case 'FileNotFound':
        return p.statusError;
      default:
        return p.accentBright;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(title: const Text('File Checksum')),
      body: Column(
        children: [
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final e = _entries[i];
                final sColor = _statusColor(p, e.status);
                return NeoCard(
                  borderRadius: NeoRadii.defaultRounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(e.item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: p.textPrimary, fontWeight: FontWeight.w700)),
                          ),
                          NeoBadge(label: e.status.toUpperCase(), color: sColor),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _hashRow(
                        p,
                        'Saved',
                        e.saved ?? 'Not set',
                        onEdit: () => _editSavedChecksum(e),
                        onCopy: e.saved == null
                            ? null
                            : () => Clipboard.setData(ClipboardData(text: e.saved!)),
                      ),
                      const SizedBox(height: 4),
                      _hashRow(
                        p,
                        'Calculated',
                        e.calculated ?? '—',
                        onCopy: e.calculated == null
                            ? null
                            : () => Clipboard.setData(ClipboardData(text: e.calculated!)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(top: BorderSide(color: p.cardBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _algorithms.map((alg) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(alg),
                            selected: _algorithm == alg,
                            onSelected: _checking
                                ? null
                                : (_) => setState(() => _algorithm = alg),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(shape: const StadiumBorder()),
                          onPressed: _checking ? null : _startVerification,
                          child: const Text('Start'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hashRow(
    NeoPalette p,
    String label,
    String value, {
    VoidCallback? onEdit,
    VoidCallback? onCopy,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(label, style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textPrimary, fontSize: 11.5, fontFamily: 'monospace'),
          ),
        ),
        if (onEdit != null)
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            onPressed: onEdit,
            icon: Icon(Icons.edit_outlined, size: 17, color: p.accentBright),
          ),
        if (onCopy != null)
          IconButton(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
            onPressed: onCopy,
            icon: Icon(Icons.copy_rounded, size: 17, color: p.textSecondary),
          ),
      ],
    );
  }
}
