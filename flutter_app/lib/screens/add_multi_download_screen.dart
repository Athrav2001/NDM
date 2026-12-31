import 'package:flutter/material.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_storage.dart';
import '../theme/neo_themes.dart';
import '../widgets/directory_picker_sheet.dart';
import '../widgets/extra_config_sheet.dart';
import '../widgets/neo_card.dart';

class MultiDownloadCandidate {
  final String name;
  final String url;
  final String sizeLabel;
  final bool isHls;
  bool selected;
  ExtraConfigData extraConfig;

  MultiDownloadCandidate({
    required this.name,
    required this.url,
    required this.sizeLabel,
    this.isHls = false,
    this.selected = true,
    ExtraConfigData? extraConfig,
  }) : extraConfig = extraConfig ?? ExtraConfigData(threads: NdmStorage.defaultThreads);
}

class AddMultiDownloadScreen extends StatefulWidget {
  final List<MultiDownloadCandidate> candidates;
  final void Function(List<MultiDownloadCandidate> selected, String category, String folder) onConfirm;

  const AddMultiDownloadScreen({
    super.key,
    required this.candidates,
    required this.onConfirm,
  });

  @override
  State<AddMultiDownloadScreen> createState() => _AddMultiDownloadScreenState();
}

class _AddMultiDownloadScreenState extends State<AddMultiDownloadScreen> {
  late final List<MultiDownloadCandidate> _items;
  late final List<StoredCategoryRule> _categories;
  String _searchQuery = '';
  bool _allInOneCategory = true;
  bool _allInOneLocation = true;
  late String _selectedCategory;
  late String _selectedFolder;

  @override
  void initState() {
    super.initState();
    _items = widget.candidates;
    _categories = NdmStorage.loadCategories();
    _selectedCategory = _categories.isNotEmpty ? _categories.first.name : 'General';
    _selectedFolder = NdmStorage.defaultFolder;
  }

  List<MultiDownloadCandidate> get _filtered {
    final q = _searchQuery.trim();
    if (q.isEmpty) return _items;
    final pat = '*$q*';
    return _items
        .where((e) => NdmFfi.wildcardMatch(e.name, pat) || NdmFfi.wildcardMatch(e.url, pat))
        .toList();
  }

  void _selectAll() {
    setState(() {
      for (final item in _filtered) {
        item.selected = true;
      }
    });
  }

  void _selectInside() {
    final indices = <int>[];
    for (int i = 0; i < _items.length; i++) {
      if (_items[i].selected) indices.add(i);
    }
    if (indices.length < 2) return;
    setState(() {
      for (int i = indices.first; i <= indices.last; i++) {
        _items[i].selected = true;
      }
    });
  }

  void _invertSelection() {
    setState(() {
      for (final item in _filtered) {
        item.selected = !item.selected;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final filtered = _filtered;
    final selectedCount = _items.where((e) => e.selected).length;
    final catNames = _categories.map((c) => c.name).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Add Multiple ($selectedCount)'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.select_all_rounded),
            onSelected: (v) {
              if (v == 'all') _selectAll();
              if (v == 'inside') _selectInside();
              if (v == 'invert') _invertSelection();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'all', child: Text('Select All')),
              PopupMenuItem(value: 'inside', child: Text('Select Inside')),
              PopupMenuItem(value: 'invert', child: Text('Invert Selection')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Wildcard filter (e.g. *.mp4, ep_0?)',
                prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
                filled: true,
                fillColor: p.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(NeoRadii.pill),
                  borderSide: BorderSide(color: p.cardBorder),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: NeoCard(
              borderRadius: NeoRadii.defaultRounded,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('All items in one category'),
                    value: _allInOneCategory,
                    onChanged: (v) => setState(() => _allInOneCategory = v),
                  ),
                  if (_allInOneCategory && catNames.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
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
                          final rule = NdmStorage.findCategoryByName(v);
                          setState(() {
                            _selectedCategory = v;
                            if (rule != null) _selectedFolder = rule.defaultFolder;
                          });
                        },
                      ),
                    ),
                  const Divider(height: 1),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('All items in one location'),
                    value: _allInOneLocation,
                    onChanged: (v) => setState(() => _allInOneLocation = v),
                  ),
                  if (_allInOneLocation)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(Icons.folder_outlined, color: p.accentBright),
                      title: Text(_selectedFolder, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final picked = await showDirectoryPickerSheet(
                          context,
                          initialPath: _selectedFolder,
                        );
                        if (picked != null && mounted) {
                          setState(() => _selectedFolder = picked);
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: Row(
              children: [
                Text(
                  'Long-press an item for Extra Config',
                  style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                ),
                const Spacer(),
                Text(
                  '${filtered.length} shown',
                  style: TextStyle(color: p.accentBright, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = filtered[index];
                return NeoCard(
                  borderRadius: NeoRadii.card,
                  borderColor: item.selected ? p.borderActive : null,
                  onTap: () => setState(() => item.selected = !item.selected),
                  onLongPress: () async {
                    final cfg = await showExtraConfigSheet(
                      context,
                      initial: item.extraConfig,
                      isHls: item.isHls,
                      title: item.name,
                    );
                    if (cfg != null && mounted) {
                      setState(() => item.extraConfig = cfg);
                    }
                  },
                  child: Row(
                    children: [
                      Checkbox(
                        value: item.selected,
                        onChanged: (v) => setState(() => item.selected = v ?? false),
                      ),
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
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.textSecondary, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          NeoBadge(label: item.sizeLabel, color: p.accentBright),
                          const SizedBox(height: 4),
                          Text(
                            '${item.extraConfig.threads}x',
                            style: TextStyle(color: p.textSecondary, fontSize: 10.5),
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
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: selectedCount == 0
                ? null
                : () {
                    final chosen = _items.where((e) => e.selected).toList();
                    widget.onConfirm(chosen, _selectedCategory, _selectedFolder);
                    Navigator.pop(context);
                  },
            icon: const Icon(Icons.download_rounded),
            label: Text('Add $selectedCount Download${selectedCount == 1 ? '' : 's'}'),
          ),
        ),
      ),
    );
  }
}
