import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

class AddDownloadSheet extends StatefulWidget {
  final List<String> queueNames;
  final void Function({
    required String url,
    required String name,
    required String queueName,
    required int threads,
    required bool isBatch,
  }) onAdd;

  const AddDownloadSheet({
    super.key,
    required this.queueNames,
    required this.onAdd,
  });

  @override
  State<AddDownloadSheet> createState() => _AddDownloadSheetState();
}

class _AddDownloadSheetState extends State<AddDownloadSheet> {
  bool _isBatch = false;
  final _urlCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  double _threads = 8;
  late String _selectedQueue;

  @override
  void initState() {
    super.initState();
    _selectedQueue = widget.queueNames.isNotEmpty ? widget.queueNames.first : 'Default';
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Add Download',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: p.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Single URL'), icon: Icon(Icons.link, size: 17)),
                  ButtonSegment(value: true, label: Text('Batch'), icon: Icon(Icons.layers_outlined, size: 17)),
                ],
                selected: {_isBatch},
                onSelectionChanged: (v) => setState(() => _isBatch = v.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlCtrl,
                maxLines: _isBatch ? 3 : 1,
                style: TextStyle(color: p.textPrimary),
                decoration: InputDecoration(
                  labelText: _isBatch
                      ? 'Pattern or multiple URLs (one per line)'
                      : 'HTTP / HTTPS / HLS (.m3u8) URL',
                  hintText: _isBatch
                      ? 'https://example.com/ep_[01-05].mp4'
                      : 'https://cdn.example.com/video.mp4',
                  filled: true,
                  fillColor: p.surfaceAlt,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: p.cardBorder),
                  ),
                ),
              ),
              if (!_isBatch) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  style: TextStyle(color: p.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Filename (optional)',
                    filled: true,
                    fillColor: p.surfaceAlt,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: p.cardBorder),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Connections (C++ Threads)', style: TextStyle(color: p.textSecondary, fontSize: 13)),
                  NeoBadge(label: '${_threads.round()}x', color: p.accent),
                ],
              ),
              Slider(
                value: _threads,
                min: 1,
                max: 16,
                divisions: 15,
                onChanged: (v) => setState(() => _threads = v),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: widget.queueNames.map((q) {
                  final selected = q == _selectedQueue;
                  return ChoiceChip(
                    label: Text(q),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedQueue = q),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: () {
                    final rawUrl = _urlCtrl.text.trim();
                    if (rawUrl.isEmpty) return;
                    widget.onAdd(
                      url: rawUrl,
                      name: _nameCtrl.text.trim(),
                      queueName: _selectedQueue,
                      threads: _threads.round(),
                      isBatch: _isBatch,
                    );
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.download_rounded),
                  label: Text(_isBatch ? 'Queue Batch' : 'Start Download'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

MediaCategory guessCategory(String nameOrUrl) {
  final lower = nameOrUrl.toLowerCase();
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.webm') ||
      lower.contains('.m3u8')) {
    return MediaCategory.videos;
  }
  if (lower.endsWith('.mp3') || lower.endsWith('.m4a') || lower.endsWith('.flac')) {
    return MediaCategory.music;
  }
  if (lower.endsWith('.zip') || lower.endsWith('.rar') || lower.endsWith('.7z')) {
    return MediaCategory.archives;
  }
  if (lower.endsWith('.apk') || lower.endsWith('.exe')) {
    return MediaCategory.programs;
  }
  if (lower.endsWith('.pdf') || lower.endsWith('.docx')) {
    return MediaCategory.documents;
  }
  return MediaCategory.general;
}
