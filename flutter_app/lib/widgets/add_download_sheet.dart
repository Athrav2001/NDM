import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

/// Expands simple numeric batch patterns like `ep_[01-05].mp4` into individual URLs.
List<String> expandBatchPattern(String input) {
  final lines = input
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final results = <String>[];
  final regex = RegExp(r'\[(\d+)-(\d+)\]');

  for (final line in lines) {
    final match = regex.firstMatch(line);
    if (match == null) {
      results.add(line);
      continue;
    }
    final startStr = match.group(1)!;
    final endStr = match.group(2)!;
    final start = int.tryParse(startStr) ?? 0;
    final end = int.tryParse(endStr) ?? start;
    final width = startStr.length;
    final count = (end - start).abs().clamp(0, 99);
    final step = end >= start ? 1 : -1;

    for (int i = 0; i <= count; i++) {
      final numVal = start + (i * step);
      final padded = numVal.toString().padLeft(width, '0');
      results.add(line.replaceRange(match.start, match.end, padded));
    }
  }
  return results;
}

class AddDownloadSheet extends StatefulWidget {
  final List<String> queueNames;
  final bool initialBatch;
  final String initialUrl;
  final void Function({
    required String url,
    required String name,
    required String queueName,
    required int threads,
    required bool isBatch,
    List<String>? batchUrls,
  }) onAdd;

  const AddDownloadSheet({
    super.key,
    required this.queueNames,
    required this.onAdd,
    this.initialBatch = false,
    this.initialUrl = '',
  });

  @override
  State<AddDownloadSheet> createState() => _AddDownloadSheetState();
}

class _AddDownloadSheetState extends State<AddDownloadSheet> {
  late bool _isBatch;
  late final TextEditingController _urlCtrl;
  final _nameCtrl = TextEditingController();
  double _threads = 8;
  late String _selectedQueue;
  List<String> _previewUrls = [];
  final Set<String> _selectedUrls = {};

  @override
  void initState() {
    super.initState();
    _isBatch = widget.initialBatch;
    _urlCtrl = TextEditingController(text: widget.initialUrl);
    _selectedQueue = widget.queueNames.isNotEmpty ? widget.queueNames.first : 'Default';
    if (_isBatch && _urlCtrl.text.isNotEmpty) {
      _refreshPreview(_urlCtrl.text);
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _refreshPreview(String raw) {
    final expanded = expandBatchPattern(raw);
    setState(() {
      _previewUrls = expanded;
      _selectedUrls
        ..clear()
        ..addAll(expanded);
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    setState(() => _urlCtrl.text = text);
    if (_isBatch) _refreshPreview(text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: NeoCard(
        borderRadius: NeoRadii.bottomSheetTop,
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
                    _isBatch ? 'Batch Download' : 'Add Download',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: Icon(Icons.close_rounded, color: p.textSecondary),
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
                onSelectionChanged: (v) {
                  setState(() => _isBatch = v.first);
                  if (_isBatch) _refreshPreview(_urlCtrl.text);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlCtrl,
                maxLines: _isBatch ? 3 : 1,
                onChanged: (v) {
                  if (_isBatch) _refreshPreview(v);
                },
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  labelText: _isBatch
                      ? 'Pattern or URLs (one per line)'
                      : 'HTTP / HTTPS / HLS (.m3u8) URL',
                  hintText: _isBatch
                      ? 'https://example.com/ep_[01-05].mp4'
                      : 'https://cdn.example.com/video.mp4',
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Paste',
                        icon: Icon(Icons.content_paste_rounded, color: p.accentBright, size: 19),
                        onPressed: _pasteFromClipboard,
                      ),
                      if (_urlCtrl.text.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear',
                          icon: Icon(Icons.clear_rounded, color: p.textSecondary, size: 19),
                          onPressed: () {
                            _urlCtrl.clear();
                            setState(() {
                              _previewUrls = [];
                              _selectedUrls.clear();
                            });
                          },
                        ),
                    ],
                  ),
                  filled: true,
                  fillColor: p.surfaceAlt,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(NeoRadii.defaultRounded),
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
                      borderRadius: BorderRadius.circular(NeoRadii.defaultRounded),
                      borderSide: BorderSide(color: p.cardBorder),
                    ),
                  ),
                ),
              ] else if (_previewUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Generated (${_selectedUrls.length}/${_previewUrls.length})',
                      style: TextStyle(
                        color: p.accentBright,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          if (_selectedUrls.length == _previewUrls.length) {
                            _selectedUrls.clear();
                          } else {
                            _selectedUrls.addAll(_previewUrls);
                          }
                        });
                      },
                      child: Text(
                        _selectedUrls.length == _previewUrls.length
                            ? 'Select None'
                            : 'Select All',
                      ),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.cardBorder),
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _previewUrls.length,
                      itemBuilder: (ctx, i) {
                        final u = _previewUrls[i];
                        final checked = _selectedUrls.contains(u);
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: checked,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selectedUrls.add(u);
                              } else {
                                _selectedUrls.remove(u);
                              }
                            });
                          },
                          title: Text(
                            u,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 12),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Connections (Threads)',
                      style: TextStyle(color: p.textSecondary, fontSize: 13)),
                  NeoBadge(label: '${_threads.round()}x', color: p.accentBright),
                ],
              ),
              Slider(
                value: _threads,
                min: 1,
                max: 16,
                divisions: 15,
                onChanged: (v) => setState(() => _threads = v),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: widget.queueNames.map((q) {
                  return ChoiceChip(
                    label: Text(q),
                    selected: q == _selectedQueue,
                    onSelected: (_) => setState(() => _selectedQueue = q),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    final rawUrl = _urlCtrl.text.trim();
                    if (rawUrl.isEmpty) return;
                    final batch = _isBatch
                        ? _previewUrls.where((u) => _selectedUrls.contains(u)).toList()
                        : null;
                    if (_isBatch && (batch == null || batch.isEmpty)) return;
                    widget.onAdd(
                      url: rawUrl,
                      name: _nameCtrl.text.trim(),
                      queueName: _selectedQueue,
                      threads: _threads.round(),
                      isBatch: _isBatch,
                      batchUrls: batch,
                    );
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.download_rounded),
                  label: Text(_isBatch
                      ? 'Download Selected (${_selectedUrls.length})'
                      : 'Start Download'),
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
