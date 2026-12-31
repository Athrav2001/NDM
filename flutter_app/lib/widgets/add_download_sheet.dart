import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/ndm_ffi.dart';
import '../models/demo_models.dart';
import '../screens/categories_screen.dart';
import '../theme/neo_themes.dart';
import 'directory_picker_sheet.dart';
import 'extra_config_sheet.dart';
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
    final count = (end - start).abs().clamp(0, 999);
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
  final String initialName;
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
    this.initialName = '',
  });

  @override
  State<AddDownloadSheet> createState() => _AddDownloadSheetState();
}

class _AddDownloadSheetState extends State<AddDownloadSheet> {
  static const List<String> _categories = [
    'General',
    'Videos',
    'Music',
    'Compressed',
    'Programs',
    'Pictures',
    'Documents',
  ];
  static const List<String> _downloaders = ['Auto', 'HTTP', 'HLS'];
  static const List<String> _dupStrategies = [
    'Add numbered',
    'Override',
    'Update download link',
    'Show downloaded file',
    'Abort',
  ];

  late bool _isBatch;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _nameCtrl;
  final TextEditingController _fromCtrl = TextEditingController(text: '1');
  final TextEditingController _toCtrl = TextEditingController(text: '10');
  String _wildcardLengthMode = 'Auto'; // Auto / Unspecified / Custom
  int _customWildcardLen = 2;

  String _downloaderMode = 'Auto';
  bool _moreExpanded = false;
  bool _useCategory = true;
  String _selectedCategory = 'General';
  String _selectedFolder = '/storage/emulated/0/Download/NDM';
  final List<String> _recentFolders = [
    '/storage/emulated/0/Download/NDM',
    '/storage/emulated/0/Download',
    '/storage/emulated/0/Movies',
  ];
  String _dupStrategy = 'Add numbered';
  ExtraConfigData _extraConfig = ExtraConfigData(threads: 8);

  double _threads = 8;
  late String _selectedQueue;

  @override
  void initState() {
    super.initState();
    _isBatch = widget.initialBatch;
    _urlCtrl = TextEditingController(text: widget.initialUrl);
    _nameCtrl = TextEditingController(text: widget.initialName);
    _selectedQueue = widget.queueNames.isNotEmpty ? widget.queueNames.first : 'Default';
    if (_isBatch && !_urlCtrl.text.contains('*') && _urlCtrl.text.isEmpty) {
      _urlCtrl.text = 'https://example.com/file_*.mp4';
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _nameCtrl.dispose();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  bool get _requiresAuth =>
      _extraConfig.username.isNotEmpty ||
      _extraConfig.password.isNotEmpty ||
      _urlCtrl.text.contains('@');

  bool get _looksLikeWebpage {
    final u = _urlCtrl.text.trim().toLowerCase();
    if (!u.startsWith('http')) return false;
    final hasMediaExt = ['.mp4', '.mkv', '.mp3', '.m4a', '.zip', '.apk', '.pdf', '.m3u8']
        .any((e) => u.split('?').first.endsWith(e));
    return !hasMediaExt;
  }

  int get _batchFrom => int.tryParse(_fromCtrl.text.trim()) ?? 1;
  int get _batchTo => int.tryParse(_toCtrl.text.trim()) ?? 10;
  int get _batchCount => (_batchTo - _batchFrom).abs() + 1;
  bool get _batchRangeValid => _batchCount >= 1 && _batchCount <= 1000;

  String _formatBatchNum(int value) {
    if (_wildcardLengthMode == 'Unspecified') return value.toString();
    if (_wildcardLengthMode == 'Custom') {
      return value.toString().padLeft(_customWildcardLen, '0');
    }
    final width = _batchTo.toString().length;
    return value.toString().padLeft(width, '0');
  }

  List<String> _buildWildcardBatchUrls() {
    final template = _urlCtrl.text.trim();
    if (template.isEmpty) return [];
    if (!template.contains('*')) {
      return expandBatchPattern(template);
    }
    if (!_batchRangeValid) return [];
    final mode = _wildcardLengthMode == 'Auto'
        ? 0
        : (_wildcardLengthMode == 'Unspecified' ? 1 : 2);
    return NdmFfi.expandBatchWildcard(
      template,
      fromVal: _batchFrom,
      toVal: _batchTo,
      lenMode: mode,
      customLen: _customWildcardLen,
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    setState(() => _urlCtrl.text = text);
  }

  Future<void> _pickFolder() async {
    final picked = await showDirectoryPickerSheet(
      context,
      initialPath: _selectedFolder,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedFolder = picked;
        if (!_recentFolders.contains(picked)) {
          _recentFolders.insert(0, picked);
        }
      });
    }
  }

  Future<void> _openDuplicateStrategySheet() async {
    final chosen = await showModalBottomSheet<String>(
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
                child: Text(
                  'On Duplicate File',
                  style: TextStyle(color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              ..._dupStrategies.map(
                (s) => ListTile(
                  leading: Icon(
                    _dupStrategy == s ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: _dupStrategy == s ? p.accentBright : p.textSecondary,
                  ),
                  title: Text(s),
                  onTap: () => Navigator.pop(ctx, s),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (chosen != null && mounted) {
      setState(() => _dupStrategy = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isWildcard = _isBatch && _urlCtrl.text.contains('*');
    final previewFirst = isWildcard && _batchRangeValid
        ? _urlCtrl.text.trim().replaceAll('*', _formatBatchNum(_batchFrom))
        : '';
    final previewLast = isWildcard && _batchRangeValid
        ? _urlCtrl.text.trim().replaceAll('*', _formatBatchNum(_batchTo))
        : '';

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
                children: [
                  Expanded(
                    child: Text(
                      _isBatch ? 'Batch Download' : 'Add Download',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (!_isBatch)
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _downloaderMode,
                        isDense: true,
                        items: _downloaders
                            .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _downloaderMode = v);
                        },
                      ),
                    ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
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
                  setState(() {
                    _isBatch = v.first;
                    if (_isBatch && _urlCtrl.text.trim().isEmpty) {
                      _urlCtrl.text = 'https://example.com/ep_*.mp4';
                    }
                  });
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlCtrl,
                maxLines: _isBatch ? 2 : 1,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  labelText: _isBatch
                      ? 'Wildcard URL (use * for number)'
                      : 'HTTP / HTTPS / HLS (.m3u8) URL',
                  hintText: _isBatch
                      ? 'https://example.com/ep_*.mp4'
                      : 'https://cdn.example.com/video.mp4',
                  prefixIcon: _requiresAuth
                      ? Icon(Icons.lock_rounded, color: p.statusMerging, size: 19)
                      : null,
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
                            setState(() {});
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
                const SizedBox(height: 10),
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
                if (_looksLikeWebpage)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Open in Browser (demo UI)')),
                        );
                      },
                      icon: const Icon(Icons.public_rounded, size: 16),
                      label: const Text('Open in Browser'),
                    ),
                  ),
              ] else ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _fromCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'From',
                          filled: true,
                          fillColor: p.surfaceAlt,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(NeoRadii.defaultRounded),
                            borderSide: BorderSide(color: p.cardBorder),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _toCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'To',
                          filled: true,
                          fillColor: p.surfaceAlt,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(NeoRadii.defaultRounded),
                            borderSide: BorderSide(color: p.cardBorder),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('Wildcard Length:', style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: ['Auto', 'Unspecified', 'Custom'].map((m) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(m, style: const TextStyle(fontSize: 11.5)),
                                selected: _wildcardLengthMode == m,
                                onSelected: (_) => setState(() => _wildcardLengthMode = m),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_wildcardLengthMode == 'Custom') ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Digits (1–10)', style: TextStyle(color: p.textSecondary, fontSize: 12)),
                      NeoBadge(label: '$_customWildcardLen', color: p.accentBright),
                    ],
                  ),
                  Slider(
                    value: _customWildcardLen.toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    onChanged: (v) => setState(() => _customWildcardLen = v.round()),
                  ),
                ],
                const SizedBox(height: 6),
                if (!_batchRangeValid)
                  Text(
                    'Batch range must be between 1 and 1000 items (currently $_batchCount).',
                    style: TextStyle(color: p.statusError, fontSize: 12, fontWeight: FontWeight.w600),
                  )
                else if (isWildcard)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('First Link: $previewFirst',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 11.5)),
                        const SizedBox(height: 3),
                        Text('Last Link:  $previewLast',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 11.5)),
                        const SizedBox(height: 3),
                        Text('Total: $_batchCount links (max 1000)',
                            style: TextStyle(color: p.accentBright, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              // Expandable "More inputs"
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _moreExpanded = !_moreExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _moreExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: p.accentBright,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'More inputs',
                        style: TextStyle(
                          color: p.accentBright,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          final updated = await showExtraConfigSheet(
                            context,
                            initial: _extraConfig,
                            isHls: _urlCtrl.text.toLowerCase().contains('.m3u8'),
                            title: _nameCtrl.text.trim(),
                          );
                          if (updated != null && mounted) {
                            setState(() {
                              _extraConfig = updated;
                              _threads = updated.threads.toDouble();
                            });
                          }
                        },
                        icon: const Icon(Icons.tune_rounded, size: 16),
                        label: const Text('Extra Config'),
                      ),
                    ],
                  ),
                ),
              ),
              if (_moreExpanded) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Use Category'),
                  value: _useCategory,
                  onChanged: (v) => setState(() => _useCategory = v),
                ),
                if (_useCategory)
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedCategory,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            isDense: true,
                          ),
                          items: _categories
                              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedCategory = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        tooltip: 'Manage Categories',
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                        ),
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.folder_outlined, color: p.accentBright),
                  title: const Text('Location'),
                  subtitle: Text(_selectedFolder, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickFolder,
                ),
                if (_recentFolders.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _recentFolders.map((f) {
                      final short = f.split('/').last;
                      return InputChip(
                        label: Text(short, style: const TextStyle(fontSize: 11)),
                        selected: _selectedFolder == f,
                        onSelected: (_) => setState(() => _selectedFolder = f),
                        onDeleted: () => setState(() => _recentFolders.remove(f)),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.content_copy_rounded, color: p.statusMerging),
                  title: const Text('On Duplicate'),
                  trailing: Text(_dupStrategy, style: TextStyle(color: p.accentBright, fontSize: 12)),
                  onTap: _openDuplicateStrategySheet,
                ),
              ],
              const SizedBox(height: 10),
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
                max: 32,
                divisions: 31,
                onChanged: (v) => setState(() => _threads = v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    final rawUrl = _urlCtrl.text.trim();
                    if (rawUrl.isEmpty) return;
                    final batch = _isBatch ? _buildWildcardBatchUrls() : null;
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
                      ? 'Start Batch (${_batchRangeValid ? _batchCount : 0})'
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
