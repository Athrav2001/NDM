import 'dart:ui';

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
                  : 'download_$_nextId.bin');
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
      extendBody: true,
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
                      const Color(0xFF7C3AED).withValues(alpha: 0.42),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 90,
              right: -80,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      p.accentSecondary.withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
          body,
          // Story Studio Floating Pill Bottom Navigation Bar
          Positioned(
            left: 18,
            right: 18,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: _FloatingPillNav(
                selectedIndex: _tab,
                onSelect: (i) => setState(() => _tab = i),
                onQuickAdd: _openAddSheet,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingPillNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onQuickAdd;

  const _FloatingPillNav({
    required this.selectedIndex,
    required this.onSelect,
    required this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final radius = BorderRadius.circular(NeoRadii.navBar);

    Widget bar = Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: p.isLight ? 0.94 : 0.90),
        borderRadius: radius,
        border: Border.all(
          color: p.isGlass ? p.accent.withValues(alpha: 0.35) : p.cardBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isLight ? 0.08 : 0.45),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _navItem(p, 0, Icons.download_rounded, Icons.download_outlined, 'Home'),
          _navItem(p, 1, Icons.public_rounded, Icons.public_outlined, 'Browser'),
          GestureDetector(
            onTap: onQuickAdd,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.accent,
              ),
              child: Icon(
                Icons.add_rounded,
                color: p.isLight
                    ? Colors.white
                    : (p.preset == NeoThemePreset.minimalMono ? Colors.black : Colors.black),
                size: 24,
              ),
            ),
          ),
          _navItem(p, 2, Icons.queue_play_next_rounded, Icons.queue_play_next_outlined, 'Queues'),
          _navItem(p, 3, Icons.settings_rounded, Icons.settings_outlined, 'Settings'),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: bar,
      ),
    );
  }

  Widget _navItem(
    NeoPalette p,
    int index,
    IconData activeIcon,
    IconData icon,
    String label,
  ) {
    final selected = selectedIndex == index;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => onSelect(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Icon(
          selected ? activeIcon : icon,
          color: selected ? p.accent : p.textSecondary,
          size: 22,
        ),
      ),
    );
  }
}
