import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import '../engine/ndm_android_bridge.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_storage.dart';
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
||ads.twitter.com^
||ads.reddit.com^
0.0.0.0 ads.pubmatic.com
0.0.0.0 pixel.advertising.com
''';

bool _autoUpdatingAdBlockLists = false;
const int _adBlockUpdateIntervalMs = 7 * 24 * 60 * 60 * 1000;

Future<int> reloadAdBlockEngineFromDisk() async {
  final lists = NdmStorage.loadAdBlockLists();
  NdmFfi.clearAdBlockRules();
  int loaded = NdmFfi.appendAdBlockRules(kStarterAdBlockRules);
  final hosts = <String>{..._extractBlockedHosts(kStarterAdBlockRules)};
  for (final l in lists) {
    if (!l.enabled || l.url.isEmpty) continue;
    final cached = await NdmStorage.loadAdBlockRuleCache(l.url);
    if (cached != null && cached.isNotEmpty) {
      loaded += NdmFfi.appendAdBlockRules(cached);
      hosts.addAll(_extractBlockedHosts(cached));
    }
  }
  await NdmAndroidBridge.setAdBlockHosts(hosts.toList(growable: false));
  unawaited(_autoUpdateAdBlockListsIfDue());
  return loaded;
}

Future<void> _autoUpdateAdBlockListsIfDue() async {
  if (!NdmStorage.adBlockAutoUpdate || _autoUpdatingAdBlockLists) return;
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final lastUpdateMs = NdmStorage.getDoubleSetting('ndm_adblock_last_sync_epoch', 0).round();
  if (lastUpdateMs > 0 && nowMs - lastUpdateMs < _adBlockUpdateIntervalMs) return;
  _autoUpdatingAdBlockLists = true;
  try {
    final lists = NdmStorage.loadAdBlockLists();
    var updated = false;
    for (final list in lists.where((entry) => entry.enabled && entry.url.isNotEmpty)) {
      final text = await _fetchAdBlockList(list.url);
      if (text == null || text.isEmpty) continue;
      await NdmStorage.saveAdBlockRuleCache(list.url, text);
      list.rulesCount = _countAdBlockRules(text);
      final now = DateTime.now();
      list.lastUpdated = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      updated = true;
    }
    if (updated) {
      await NdmStorage.saveAdBlockLists(lists);
      final now = DateTime.now();
      final label = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      await NdmStorage.setStringSetting('ndm_adblock_last_sync', label);
      await NdmStorage.setDoubleSetting('ndm_adblock_last_sync_epoch', now.millisecondsSinceEpoch.toDouble());
      await _applyCachedAdBlockRules(lists);
    }
  } catch (_) {
    // Leave the existing cache active when an automatic refresh fails.
  } finally {
    _autoUpdatingAdBlockLists = false;
  }
}

Future<String?> _fetchAdBlockList(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  if (NdmStorage.ignoreSslCertificates) {
    client.badCertificateCallback = (_, __, ___) => true;
  }
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode >= 400) {
      await response.drain<void>();
      return null;
    }
    return await utf8.decodeStream(response);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

int _countAdBlockRules(String text) => text
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty &&
        !line.startsWith('!') &&
        !line.startsWith('#') &&
        !line.startsWith('[') &&
        !line.contains('##') &&
        !line.contains('#@#'))
    .length;

Future<int> _applyCachedAdBlockRules(List<DemoAdBlockList> lists) async {
  NdmFfi.clearAdBlockRules();
  var loaded = NdmFfi.appendAdBlockRules(kStarterAdBlockRules);
  final hosts = <String>{..._extractBlockedHosts(kStarterAdBlockRules)};
  for (final list in lists) {
    if (!list.enabled || list.url.isEmpty) continue;
    final cached = await NdmStorage.loadAdBlockRuleCache(list.url);
    if (cached == null || cached.isEmpty) continue;
    loaded += NdmFfi.appendAdBlockRules(cached);
    hosts.addAll(_extractBlockedHosts(cached));
  }
  await NdmAndroidBridge.setAdBlockHosts(hosts.toList(growable: false));
  return loaded;
}

Set<String> _extractBlockedHosts(String rules) {
  final hosts = <String>{};
  for (final rawLine in rules.split(RegExp(r'\r?\n'))) {
    var line = rawLine.trim().toLowerCase();
    if (line.isEmpty || line.startsWith('!') || line.startsWith('#') ||
        line.startsWith('[') || line.startsWith('@@') ||
        line.contains('##') || line.contains('#@#')) {
      continue;
    }

    final fields = line.split(RegExp(r'\s+'));
    if (fields.length > 1 &&
        (fields.first == '0.0.0.0' || fields.first == '127.0.0.1' || fields.first == '::1')) {
      for (final host in fields.skip(1)) {
        _addBlockedHost(host, hosts);
      }
      continue;
    }

    if (line.startsWith('||')) {
      line = line.substring(2).split(RegExp(r'[\^/*?$|]')).first;
      _addBlockedHost(line, hosts);
    }
  }
  return hosts;
}

void _addBlockedHost(String rawHost, Set<String> hosts) {
  var host = rawHost.trim().toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  if (host.startsWith('*.')) host = host.substring(2);
  if (host.length > 253 ||
      !RegExp(r'^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$')
          .hasMatch(host)) {
    return;
  }
  hosts.add(host);
}

class AdBlockScreen extends StatefulWidget {
  const AdBlockScreen({super.key});

  @override
  State<AdBlockScreen> createState() => _AdBlockScreenState();
}

class _AdBlockScreenState extends State<AdBlockScreen> {
  late List<DemoAdBlockList> _lists;
  final _testCtrl = TextEditingController();
  late bool _autoUpdate;
  bool _updating = false;
  int _loadedCount = 0;
  String _lastUpdate = 'Never';
  String? _statusBanner;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    _lists = NdmStorage.loadAdBlockLists();
    _autoUpdate = NdmStorage.adBlockAutoUpdate;
    _lastUpdate = NdmStorage.getStringSetting('ndm_adblock_last_sync', 'Not synced');
    _syncEngineCount();
  }

  Future<void> _syncEngineCount() async {
    final c = await reloadAdBlockEngineFromDisk();
    if (mounted) setState(() => _loadedCount = c);
  }

  @override
  void dispose() {
    _testCtrl.dispose();
    super.dispose();
  }

  int get _enabledSources => _lists.where((l) => l.enabled).length;

  Future<String?> _fetchFilterList(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    if (NdmStorage.ignoreSslCertificates) {
      client.badCertificateCallback = (_, __, ___) => true;
    }
    try {
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode >= 400) {
        await res.drain<void>();
        return null;
      }
      return await utf8.decodeStream(res);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  int _countNetworkRules(String text) {
    int count = 0;
    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('!') || t.startsWith('#') || t.startsWith('[')) continue;
      if (t.contains('##') || t.contains('#@#')) continue;
      count++;
    }
    return count;
  }

  Future<void> _forceUpdateSources({DemoAdBlockList? only}) async {
    if (_updating) return;
    setState(() {
      _updating = true;
      _statusBanner = only == null ? 'Downloading enabled filter lists…' : 'Updating "${only.name}"…';
    });

    final targets = only != null ? [only] : _lists.where((l) => l.enabled).toList();
    int success = 0;
    int failed = 0;

    for (final src in targets) {
      final text = await _fetchFilterList(src.url);
      if (text != null && text.isNotEmpty) {
        await NdmStorage.saveAdBlockRuleCache(src.url, text);
        src.rulesCount = _countNetworkRules(text);
        final now = DateTime.now();
        src.lastUpdated = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
        success++;
      } else {
        failed++;
      }
    }

    await NdmStorage.saveAdBlockLists(_lists);
    final total = await reloadAdBlockEngineFromDisk();
    final nowLabel = success > 0
        ? '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}'
        : _lastUpdate;
    if (success > 0) {
      await NdmStorage.setStringSetting('ndm_adblock_last_sync', nowLabel);
      await NdmStorage.setDoubleSetting(
        'ndm_adblock_last_sync_epoch',
        DateTime.now().millisecondsSinceEpoch.toDouble(),
      );
    }

    if (!mounted) return;
    setState(() {
      _updating = false;
      _loadedCount = total;
      _lastUpdate = nowLabel;
      _statusBanner = failed == 0
          ? 'Synced $success source(s) · $total active rules loaded in C++20 engine.'
          : 'Synced $success source(s), $failed failed · $total rules active.';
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
                hintText: 'https://.../filters.txt',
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
          _statusBanner = 'Added source "$n" — tap Force Update to download.';
        }
      });
      await NdmStorage.saveAdBlockLists(_lists);
      await _syncEngineCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final formattedCount = _loadedCount >= 1000
        ? '${(_loadedCount / 1000).toStringAsFixed(1)}k'
        : '$_loadedCount';

    return Scaffold(
      appBar: AppBar(
        title: const Text('AdBlock Filters'),
        actions: [
          if (_updating)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'auto') {
                  setState(() {
                    _autoUpdate = !_autoUpdate;
                    _statusBanner = 'Auto Update turned ${_autoUpdate ? "ON" : "OFF"}.';
                  });
                  await NdmStorage.setBoolSetting('ndm_adblock_auto', _autoUpdate);
                } else if (v == 'force') {
                  await _forceUpdateSources();
                } else if (v == 'add') {
                  await _openSourceEditor();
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
          Row(
            children: [
              _summaryCard(p, 'Rules loaded', formattedCount, Icons.shield_rounded, p.success),
              const SizedBox(width: 8),
              _summaryCard(p, 'Last update', _lastUpdate, Icons.schedule_rounded, p.accentBright),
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
                onPressed: _updating ? null : () => _forceUpdateSources(),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Update All'),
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
                              style: TextStyle(
                                  color: p.textSecondary.withValues(alpha: 0.7), fontSize: 10.5),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Switch(
                      value: list.enabled,
                      onChanged: (v) async {
                        setState(() => list.enabled = v);
                        await NdmStorage.saveAdBlockLists(_lists);
                        await _syncEngineCount();
                      },
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_rounded, color: p.textSecondary, size: 20),
                      onSelected: (v) async {
                        if (v == 'edit') {
                          await _openSourceEditor(existing: list);
                        } else if (v == 'update') {
                          await _forceUpdateSources(only: list);
                        } else if (v == 'delete') {
                          setState(() {
                            _lists.remove(list);
                            _statusBanner = 'Removed "${list.name}".';
                          });
                          await NdmStorage.deleteAdBlockRuleCache(list.url);
                          await NdmStorage.saveAdBlockLists(_lists);
                          await _syncEngineCount();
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
                        : 'ALLOWED (not matched in loaded rules)';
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
