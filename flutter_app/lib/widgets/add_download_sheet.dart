import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_prefs.dart';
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

class AddDownloadPayload {
  final String url;
  final String name;
  final String downloaderMode; // Auto / HTTP / HLS
  final String categoryName;
  final String folder;
  final int threads;
  final int duplicateStrategy; // 0=AddNumbered, 1=Override, 2=Abort, 3=UpdateLink, 4=ShowFile
  final ExtraConfigData extraConfig;
  final bool isBatch;
  final List<String>? batchUrls;
  final DemoGrabbedMedia? grabbedMedia;

  const AddDownloadPayload({
    required this.url,
    required this.name,
    required this.downloaderMode,
    required this.categoryName,
    required this.folder,
    required this.threads,
    required this.duplicateStrategy,
    required this.extraConfig,
    required this.isBatch,
    this.batchUrls,
    this.grabbedMedia,
  });
}

class AddDownloadSheet extends StatefulWidget {
  final bool initialBatch;
  final String initialUrl;
  final String initialName;
  final int? initialThreads;
  final DemoGrabbedMedia? grabbedMedia;
  final ValueChanged<AddDownloadPayload> onAdd;
  final ValueChanged<String>? onOpenInBrowser;

  const AddDownloadSheet({
    super.key,
    required this.onAdd,
    this.onOpenInBrowser,
    this.initialBatch = false,
    this.initialUrl = '',
    this.initialName = '',
    this.initialThreads,
    this.grabbedMedia,
  });

  @override
  State<AddDownloadSheet> createState() => _AddDownloadSheetState();
}

class _AddDownloadSheetState extends State<AddDownloadSheet> {
  static const List<String> _downloaders = ['Auto', 'HTTP', 'HLS'];
  static const List<String> _dupStrategies = [
    'Add numbered',
    'Override',
    'Abort',
    'Update download link',
    'Show downloaded file',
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
  late bool _useCategory;
  late List<StoredCategoryRule> _categories;
  late String _selectedCategory;
  late String _selectedFolder;
  late List<String> _recentFolders;
  int _dupStrategyIndex = 0;
  late ExtraConfigData _extraConfig;
  late double _threads;

  @override
  void initState() {
    super.initState();
    _isBatch = widget.initialBatch;
    _urlCtrl = TextEditingController(text: widget.initialUrl);
    _nameCtrl = TextEditingController(text: widget.initialName);
    _useCategory = NdmPrefs.useCategoryByDefault;
    _categories = NdmPrefs.loadCategories();
    _recentFolders = NdmPrefs.loadRecentFolders();
    _selectedFolder = NdmPrefs.defaultFolder;
    _selectedCategory = _categories.isNotEmpty ? _categories.first.name : 'General';
    final defThreads = widget.initialThreads ?? NdmPrefs.defaultThreads;
    _threads = defThreads.toDouble();
    _extraConfig = ExtraConfigData(threads: defThreads);

    _autoSelectCategory(_urlCtrl.text, _nameCtrl.text);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _nameCtrl.dispose();
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  void _autoSelectCategory(String url, String name) {
    if (!_useCategory) return;
    final probeName = name.trim().isNotEmpty
        ? name.trim()
        : url.trim().split('/').last.split('?').first;
    StoredCategoryRule? rule;
    if (NdmFfi.isLoaded) {
      final matched = NdmFfi.matchCategoryExt(
        probeName,
        url.trim(),
        NdmPrefs.buildCategoryExtMapLines(),
      );
      if (matched.isNotEmpty) {
        rule = NdmPrefs.findCategoryByName(matched);
      } else {
        final trimmedUrl = url.trim();
        for (final candidate in _categories) {
          final patterns = candidate.urlPatterns
              .split(RegExp(r'[\n\r,;]+'))
              .map((v) => v.trim())
              .where((v) => v.isNotEmpty);
          if (patterns.any((pat) => NdmFfi.wildcardMatch(trimmedUrl, pat))) {
            rule = candidate;
            break;
          }
        }
      }
    }
    if (rule != null) {
      _selectedCategory = rule.name;
      _selectedFolder = rule.defaultFolder;
    }
  }

  bool get _requiresAuth =>
      _extraConfig.username.isNotEmpty ||
      _extraConfig.password.isNotEmpty ||
      _urlCtrl.text.contains('@');

  bool get _looksLikeWebpage {
    final u = _urlCtrl.text.trim().toLowerCase();
    if (!u.startsWith('http')) return false;
    final hasMediaExt = [
      '.mp4', '.mkv', '.webm', '.mp3', '.m4a', '.zip', '.rar', '.7z',
      '.apk', '.pdf', '.m3u8', '.mpd', '.iso', '.exe',
    ].any((e) => u.split('?').first.endsWith(e));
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
    final maxAbs = _batchTo.abs() > _batchFrom.abs() ? _batchTo.abs() : _batchFrom.abs();
    return value.toString().padLeft(maxAbs.toString().length, '0');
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

    if (text.toLowerCase().startsWith('curl ')) {
      final parsed = NdmFfi.parseCurl(text);
      if (parsed != null) {
        setState(() {
          _urlCtrl.text = parsed.url;
          if (parsed.headers.isNotEmpty) {
            _extraConfig.headersRaw = parsed.headers.entries
                .where((e) =>
                    e.key.toLowerCase() != 'user-agent' &&
                    e.key.toLowerCase() != 'referer')
                .map((e) => '${e.key}: ${e.value}')
                .join('\n');
            final ua = parsed.headers.entries
                .where((e) => e.key.toLowerCase() == 'user-agent')
                .map((e) => e.value)
                .firstOrNull;
            final ref = parsed.headers.entries
                .where((e) => e.key.toLowerCase() == 'referer')
                .map((e) => e.value)
                .firstOrNull;
            if (ua != null) _extraConfig.userAgent = ua;
            if (ref != null) _extraConfig.downloadPage = ref;
          }
          if (parsed.user != null) _extraConfig.username = parsed.user!;
          if (parsed.pass != null) _extraConfig.password = parsed.pass!;
          _autoSelectCategory(parsed.url, _nameCtrl.text);
        });
        return;
      }
    }

    final urls = NdmFfi.extractUrls(text);
    final chosen = urls.isNotEmpty ? urls.first : text;
    setState(() {
      _urlCtrl.text = chosen;
      _autoSelectCategory(chosen, _nameCtrl.text);
    });
  }

  Future<void> _pickFolder() async {
    final picked = await showDirectoryPickerSheet(
      context,
      initialPath: _selectedFolder,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedFolder = picked;
        _recentFolders.remove(picked);
        _recentFolders.insert(0, picked);
      });
      NdmPrefs.saveRecentFolders(_recentFolders);
    }
  }

  Future<void> _openDuplicateStrategySheet() async {
    final chosen = await showModalBottomSheet<int>(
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
              ...List.generate(_dupStrategies.length, (i) {
                return ListTile(
                  leading: Icon(
                    _dupStrategyIndex == i
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: _dupStrategyIndex == i ? p.accentBright : p.textSecondary,
                  ),
                  title: Text(_dupStrategies[i]),
                  onTap: () => Navigator.pop(ctx, i),
                );
              }),
            ],
          ),
        );
      },
    );
    if (chosen != null && mounted) {
      setState(() => _dupStrategyIndex = chosen);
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
    final catNames = _categories.map((c) => c.name).toList();
    if (!catNames.contains(_selectedCategory)) {
      _selectedCategory = catNames.isNotEmpty ? catNames.first : 'General';
    }

    final maxSheetHeight =
        (MediaQuery.of(context).size.height - bottom - 32).clamp(180.0, double.infinity);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: NeoCard(
          borderRadius: NeoRadii.bottomSheetTop,
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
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
                onSelectionChanged: (v) => setState(() => _isBatch = v.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlCtrl,
                maxLines: _isBatch ? 2 : 1,
                onChanged: (v) {
                  setState(() {
                    _autoSelectCategory(v, _nameCtrl.text);
                  });
                },
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  labelText: _isBatch
                      ? 'Wildcard URL (use * for range)'
                      : 'HTTP / HTTPS / HLS (.m3u8) URL',
                  hintText: _isBatch
                      ? 'https://host/ep_*.mp4'
                      : 'https://host/file.mp4',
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
                  onChanged: (v) => setState(() => _autoSelectCategory(_urlCtrl.text, v)),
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
                if (_looksLikeWebpage && widget.onOpenInBrowser != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        final target = _urlCtrl.text.trim();
                        Navigator.pop(context);
                        widget.onOpenInBrowser!(target);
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
                            isHls: _urlCtrl.text.toLowerCase().contains('.m3u8') || _downloaderMode == 'HLS',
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
                if (_useCategory && catNames.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _selectedCategory,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            isDense: true,
                          ),
                          items: catNames
                              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            final rule = NdmPrefs.findCategoryByName(v);
                            setState(() {
                              _selectedCategory = v;
                              if (rule != null) _selectedFolder = rule.defaultFolder;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        tooltip: 'Manage Categories',
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                          );
                          if (mounted) {
                            setState(() => _categories = NdmPrefs.loadCategories());
                          }
                        },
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
                        label: Text(short.isEmpty ? f : short, style: const TextStyle(fontSize: 11)),
                        selected: _selectedFolder == f,
                        onSelected: (_) => setState(() => _selectedFolder = f),
                        onDeleted: () {
                          setState(() => _recentFolders.remove(f));
                          NdmPrefs.saveRecentFolders(_recentFolders);
                        },
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(Icons.content_copy_rounded, color: p.statusMerging),
                  title: const Text('On Duplicate'),
                  trailing: Text(
                    _dupStrategies[_dupStrategyIndex],
                    style: TextStyle(color: p.accentBright, fontSize: 12),
                  ),
                  onTap: _openDuplicateStrategySheet,
                ),
              ],
              const SizedBox(height: 10),
              if (widget.grabbedMedia?.source == 'yt-dlp')
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('yt-dlp connections',
                        style: TextStyle(color: p.textSecondary, fontSize: 13)),
                    NeoBadge(label: '1x', color: p.accentBright),
                  ],
                )
              else ...[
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
                  onChanged: (v) {
                    setState(() {
                      _threads = v;
                      _extraConfig.threads = v.round();
                    });
                  },
                ),
              ],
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
                      AddDownloadPayload(
                        url: rawUrl,
                        name: _nameCtrl.text.trim(),
                        downloaderMode: _downloaderMode,
                        categoryName: _useCategory ? _selectedCategory : 'General',
                        folder: _selectedFolder,
                        threads: _threads.round(),
                        duplicateStrategy: _dupStrategyIndex,
                        extraConfig: _extraConfig,
                        isBatch: _isBatch,
                        batchUrls: batch,
                        grabbedMedia: widget.grabbedMedia,
                      ),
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
      ),
    );
  }
}

MediaCategory guessCategory(String nameOrUrl) {
  final lower = nameOrUrl.toLowerCase();
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov') ||
      lower.contains('.m3u8')) {
    return MediaCategory.videos;
  }
  if (lower.endsWith('.mp3') || lower.endsWith('.m4a') || lower.endsWith('.flac') || lower.endsWith('.wav')) {
    return MediaCategory.music;
  }
  if (lower.endsWith('.zip') || lower.endsWith('.rar') || lower.endsWith('.7z') || lower.endsWith('.tar') || lower.endsWith('.gz')) {
    return MediaCategory.archives;
  }
  if (lower.endsWith('.apk') || lower.endsWith('.xapk') || lower.endsWith('.exe')) {
    return MediaCategory.programs;
  }
  if (lower.endsWith('.pdf') || lower.endsWith('.docx') || lower.endsWith('.epub')) {
    return MediaCategory.documents;
  }
  return MediaCategory.general;
}
