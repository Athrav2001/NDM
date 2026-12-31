import 'package:flutter/material.dart';
import 'models/demo_models.dart';
import 'screens/adblock_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/queues_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/neo_themes.dart';
import 'widgets/add_download_sheet.dart';

void main() {
  runApp(const NdmApp());
}

class NdmApp extends StatefulWidget {
  const NdmApp({super.key});

  @override
  State<NdmApp> createState() => _NdmAppState();
}

class _NdmAppState extends State<NdmApp> with WidgetsBindingObserver {
  bool _autoSystemTheme = true;
  NeoThemePreset _manualPreset = NeoThemePreset.violetGlass;
  NeoThemePreset _preferredDarkPreset = NeoThemePreset.violetGlass;
  Brightness _systemBrightness = Brightness.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _systemBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _systemBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  NeoThemePreset get _activePreset {
    if (_autoSystemTheme) {
      return _systemBrightness == Brightness.dark
          ? _preferredDarkPreset
          : NeoThemePreset.daylightLight;
    }
    return _manualPreset;
  }

  @override
  Widget build(BuildContext context) {
    final activePreset = _activePreset;
    return MaterialApp(
      title: 'NDM',
      debugShowCheckedModeBanner: false,
      theme: NeoThemes.buildTheme(activePreset),
      home: NdmHomeShell(
        autoSystemTheme: _autoSystemTheme,
        manualPreset: _manualPreset,
        preferredDarkPreset: _preferredDarkPreset,
        onAutoChanged: (v) => setState(() => _autoSystemTheme = v),
        onManualPresetChanged: (p) => setState(() => _manualPreset = p),
        onPreferredDarkChanged: (p) => setState(() => _preferredDarkPreset = p),
      ),
    );
  }
}

class NdmHomeShell extends StatefulWidget {
  final bool autoSystemTheme;
  final NeoThemePreset manualPreset;
  final NeoThemePreset preferredDarkPreset;
  final ValueChanged<bool> onAutoChanged;
  final ValueChanged<NeoThemePreset> onManualPresetChanged;
  final ValueChanged<NeoThemePreset> onPreferredDarkChanged;

  const NdmHomeShell({
    super.key,
    required this.autoSystemTheme,
    required this.manualPreset,
    required this.preferredDarkPreset,
    required this.onAutoChanged,
    required this.onManualPresetChanged,
    required this.onPreferredDarkChanged,
  });

  @override
  State<NdmHomeShell> createState() => _NdmHomeShellState();
}

class _NdmHomeShellState extends State<NdmHomeShell> {
  int _tab = 0;
  int _nextId = 100;
  final List<DemoDownload> _downloads = buildInitialDemoDownloads();
  final List<DemoQueue> _queues = buildInitialQueues();

  void _openAddSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDownloadSheet(
        queueNames: _queues.map((q) => q.name).toList(),
        onAdd: ({
          required String url,
          required String name,
          required String queueName,
          required int threads,
          required bool isBatch,
        }) {
          final derived = name.isNotEmpty
              ? name
              : (url.split('/').last.split('?').first.isNotEmpty
                  ? url.split('/').last.split('?').first
                  : 'download_${_nextId}.bin');
          setState(() {
            _downloads.insert(
              0,
              DemoDownload(
                id: _nextId++,
                name: isBatch ? 'Batch: $derived' : derived,
                url: url,
                kind: url.toLowerCase().contains('.m3u8') ? 'HLS' : 'HTTP',
                status: DownloadStatus.downloading,
                category: guessCategory(derived),
                queueName: queueName,
                progress: 0.08,
                downloadedLabel: '4.2 MB',
                totalLabel: '52.0 MB',
                speedLabel: '8.1 MB/s',
                etaLabel: '6s',
                threads: threads,
                parts: List.generate(
                  threads.clamp(1, 8),
                  (i) => DemoPart(index: i + 1, progress: 0.08, active: true),
                ),
              ),
            );
          });
        },
      ),
    );
  }

  void _openAdBlock() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdBlockScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;

    final body = switch (_tab) {
      0 => DownloadsScreen(
          downloads: _downloads,
          onOpenAdd: _openAddSheet,
          onTogglePause: (item) {
            setState(() {
              if (item.status == DownloadStatus.downloading) {
                item.status = DownloadStatus.paused;
              } else if (item.status != DownloadStatus.completed) {
                item.status = DownloadStatus.downloading;
              }
            });
          },
          onRemove: (item) => setState(() => _downloads.remove(item)),
        ),
      1 => BrowserScreen(
          onOpenAdBlock: _openAdBlock,
          onDownloadGrabbed: (media) {
            setState(() {
              _downloads.insert(
                0,
                DemoDownload(
                  id: _nextId++,
                  name: '${media.title}.${media.format.toLowerCase() == "mp3" ? "mp3" : "mp4"}',
                  url: media.url,
                  kind: media.format == 'HLS' ? 'HLS' : 'HTTP',
                  status: DownloadStatus.downloading,
                  category: media.format == 'MP3' ? MediaCategory.music : MediaCategory.videos,
                  queueName: 'Videos',
                  progress: 0.05,
                  downloadedLabel: '2.1 MB',
                  totalLabel: media.sizeLabel,
                  speedLabel: '9.4 MB/s',
                  etaLabel: '—',
                  threads: 6,
                  parts: const [
                    DemoPart(index: 1, progress: 0.12, active: true),
                    DemoPart(index: 2, progress: 0.06, active: true),
                    DemoPart(index: 3, progress: 0.04, active: true),
                    DemoPart(index: 4, progress: 0.0, active: false),
                  ],
                ),
              );
              _tab = 0;
            });
          },
        ),
      2 => QueuesScreen(
          queues: _queues,
          onAddQueue: (name) {
            setState(() {
              _queues.add(DemoQueue(name: name, maxConcurrent: 2, running: true, itemCount: 0));
            });
          },
        ),
      _ => SettingsScreen(
          autoSystemTheme: widget.autoSystemTheme,
          manualPreset: widget.manualPreset,
          preferredDarkPreset: widget.preferredDarkPreset,
          onAutoChanged: widget.onAutoChanged,
          onManualPresetChanged: widget.onManualPresetChanged,
          onPreferredDarkChanged: widget.onPreferredDarkChanged,
          onOpenAdBlock: _openAdBlock,
        ),
    };

    return Scaffold(
      body: Stack(
        children: [
          if (p.isGlass) ...[
            Positioned(
              top: -90,
              left: -60,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF7C3AED).withValues(alpha: 0.45),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 60,
              right: -80,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF4F46E5).withValues(alpha: 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
          body,
        ],
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              heroTag: 'add_dl_fab',
              onPressed: _openAddSheet,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.download_outlined),
            selectedIcon: Icon(Icons.download_rounded),
            label: 'Downloads',
          ),
          NavigationDestination(
            icon: Icon(Icons.public_outlined),
            selectedIcon: Icon(Icons.public_rounded),
            label: 'Browser',
          ),
          NavigationDestination(
            icon: Icon(Icons.queue_play_next_outlined),
            selectedIcon: Icon(Icons.queue_play_next_rounded),
            label: 'Queues',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
