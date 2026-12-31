import 'package:flutter/material.dart';
import '../engine/ndm_ffi.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

const String kStarterAdBlockRules = '''
||doubleclick.net^
||googlesyndication.com^
||googleadservices.com^
||adservice.google.com^
||pagead2.googlesyndication.com^
||ads.youtube.com^
||adnxs.com^
||taboola.com^
||outbrain.com^
||popads.net^
||popcash.net^
||propellerads.com^
||exoclick.com^
||juicyads.com^
||analytics.google.com^
||mixpanel.com^
||hotjar.com^
||facebook.net^
||ads.twitter.com^
||ads.reddit.com^
0.0.0.0 ads.example.com
0.0.0.0 tracker.example.com
''';

class AdBlockScreen extends StatefulWidget {
  const AdBlockScreen({super.key});

  @override
  State<AdBlockScreen> createState() => _AdBlockScreenState();
}

class _AdBlockScreenState extends State<AdBlockScreen> {
  final List<DemoAdBlockList> _lists = buildInitialAdBlockLists();
  final _testCtrl = TextEditingController();
  bool _autoUpdate = true;
  String _lastUpdate = '1h ago';
  String? _statusBanner;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    if (NdmFfi.adBlockRuleCount == 0) {
      NdmFfi.loadAdBlockRules(kStarterAdBlockRules);
    }
  }

  @override
  void dispose() {
    _testCtrl.dispose();
    super.dispose();
  }

  int get _activeRules =>
      _lists.where((l) => l.enabled).fold(0, (sum, l) => sum + l.rulesCount);

  int get _enabledSources => _lists.where((l) => l.enabled).length;

  void _forceUpdateAll() {
    setState(() {
      _lastUpdate = 'Just now';
      for (final l in _lists) {
        if (l.enabled) l.lastUpdated = 'Just now';
      }
      _statusBanner = 'Updated $_enabledSources filter source(s) successfully (demo).';
    });
  }

  Future<void> _openSourceEditor({DemoAdBlockList? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final urlCtrl = TextEditingController(text: existing?.url ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Source' : 'Edit Source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Source Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Filter List URL',
                hintText: 'https://example.com/filters.txt',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final n = nameCtrl.text.trim();
      final u = urlCtrl.text.trim();
      if (n.isEmpty || u.isEmpty) return;
      setState(() {
        if (existing != null) {
          existing.name = n;
          existing.url = u;
          _statusBanner = 'Updated source "$n".';
        } else {
          _lists.add(DemoAdBlockList(
            name: n,
            description: 'Custom filter list',
            url: u,
            lastUpdated: 'Pending',
            rulesCount: 0,
            enabled: true,
          ));
          _statusBanner = 'Added source "$n".';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AdBlock Filters'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'auto') {
                setState(() {
                  _autoUpdate = !_autoUpdate;
                  _statusBanner = 'Auto Update turned ${_autoUpdate ? "ON" : "OFF"}.';
                });
              } else if (v == 'force') {
                _forceUpdateAll();
              } else if (v == 'add') {
                _openSourceEditor();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'auto',
                child: Text('Auto Update: ${_autoUpdate ? "ON" : "OFF"}'),
              ),
              const PopupMenuItem(value: 'force', child: Text('Force Update')),
              const PopupMenuItem(value: 'add', child: Text('Manage Sources (Add)')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_statusBanner != null) ...[
            NeoCard(
              borderRadius: 16,
              borderColor: p.accentBright.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: p.accentBright, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_statusBanner!,
                        style: TextStyle(color: p.textPrimary, fontSize: 12.5)),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.close_rounded, color: p.textSecondary, size: 18),
                    onPressed: () => setState(() => _statusBanner = null),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Summary Row: Hosts loaded, Last update, Sources enabled
          Row(
            children: [
              _summaryCard(p, 'Hosts loaded', '${(_activeRules / 1000).toStringAsFixed(1)}k',
                  Icons.shield_rounded, p.success),
              const SizedBox(width: 8),
              _summaryCard(p, 'Last update', _lastUpdate,
                  Icons.schedule_rounded, p.accentBright),
              const SizedBox(width: 8),
              _summaryCard(p, 'Sources enabled', '$_enabledSources/${_lists.length}',
                  Icons.layers_rounded, p.statusMerging),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Filter Sources',
                  style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              TextButton.icon(
                onPressed: () => _openSourceEditor(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Source'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._lists.map((list) => NeoCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(list.name,
                              style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            '${list.description} • ${list.rulesCount} rules • ${list.lastUpdated}',
                            style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                          ),
                          if (list.url.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              list.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.textSecondary.withValues(alpha: 0.7), fontSize: 10.5),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Switch(
                      value: list.enabled,
                      onChanged: (v) => setState(() => list.enabled = v),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_rounded, color: p.textSecondary, size: 20),
                      onSelected: (v) {
                        if (v == 'edit') {
                          _openSourceEditor(existing: list);
                        } else if (v == 'update') {
                          setState(() {
                            list.lastUpdated = 'Just now';
                            _lastUpdate = 'Just now';
                            _statusBanner = 'Updated "${list.name}".';
                          });
                        } else if (v == 'delete') {
                          setState(() {
                            _lists.remove(list);
                            _statusBanner = 'Removed "${list.name}".';
                          });
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'update', child: Text('Force Update')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ],
                ),
              )),
          const SizedBox(height: 14),
          Text('Quick URL Tester',
              style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
            controller: _testCtrl,
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              hintText: 'https://ads.doubleclick.net/pixel',
              filled: true,
              fillColor: p.surface,
              suffixIcon: TextButton(
                onPressed: () {
                  final u = _testCtrl.text.trim();
                  if (u.isEmpty) return;
                  final blocked = NdmFfi.shouldBlockUrl(u);
                  setState(() {
                    _testResult = blocked
                        ? 'BLOCKED by C++20 filter engine'
                        : 'ALLOWED (not in loaded rules)';
                  });
                },
                child: const Text('Test'),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: p.cardBorder),
              ),
            ),
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 8),
            Text(
              _testResult!,
              style: TextStyle(
                color: _testResult!.startsWith('BLOCKED') ? p.danger : p.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryCard(NeoPalette p, String label, String value, IconData icon, Color color) {
    return Expanded(
      child: NeoCard(
        padding: const EdgeInsets.all(12),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textSecondary, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}
