import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'engine/ndm_downloader.dart';
import 'engine/ndm_storage.dart';
import 'models/demo_models.dart';
import 'screens/adblock_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/neo_themes.dart';
import 'widgets/add_download_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NdmStorage.init();
  runApp(const NdmApp());
}

class NdmApp extends StatefulWidget {
  const NdmApp({super.key});

  @override
  State<NdmApp> createState() => _NdmAppState();
}

class _NdmAppState extends State<NdmApp> with WidgetsBindingObserver {
  late bool _showOnboarding;
  late bool _autoSystemTheme;
  late NeoThemePreset _manualPreset;
  late NeoThemePreset _preferredDarkPreset;
  Brightness _systemBrightness = Brightness.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _systemBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _showOnboarding = !NdmStorage.isOnboardingDone;
    _autoSystemTheme = NdmStorage.autoSystemTheme;
    _manualPreset = NdmStorage.manualPreset;
    _preferredDarkPreset = NdmStorage.preferredDarkPreset;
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
      home: _showOnboarding
          ? OnboardingScreen(
              selectedPreset: activePreset,
              onPresetChanged: (preset) {
                setState(() {
                  _manualPreset = preset;
                  NdmStorage.setManualPreset(preset);
                  if (preset != NeoThemePreset.daylightLight) {
                    _preferredDarkPreset = preset;
                    NdmStorage.setPreferredDarkPreset(preset);
                  } else {
                    _autoSystemTheme = false;
                    NdmStorage.setAutoSystemTheme(false);
                  }
                });
              },
              onFinished: () {
                NdmStorage.setOnboardingDone(true);
                setState(() => _showOnboarding = false);
              },
            )
          : NdmHomeShell(
              autoSystemTheme: _autoSystemTheme,
              manualPreset: _manualPreset,
              preferredDarkPreset: _preferredDarkPreset,
              onAutoChanged: (v) {
                NdmStorage.setAutoSystemTheme(v);
                setState(() => _autoSystemTheme = v);
              },
              onManualPresetChanged: (p) {
                NdmStorage.setManualPreset(p);
                setState(() => _manualPreset = p);
              },
              onPreferredDarkChanged: (p) {
                NdmStorage.setPreferredDarkPreset(p);
                setState(() => _preferredDarkPreset = p);
              },
              onOpenOnboarding: () => setState(() => _showOnboarding = true),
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
  final VoidCallback onOpenOnboarding;

  const NdmHomeShell({
    super.key,
    required this.autoSystemTheme,
    required this.manualPreset,
    required this.preferredDarkPreset,
    required this.onAutoChanged,
    required this.onManualPresetChanged,
    required this.onPreferredDarkChanged,
    required this.onOpenOnboarding,
  });

  @override
  State<NdmHomeShell> createState() => _NdmHomeShellState();
}

class _NdmHomeShellState extends State<NdmHomeShell> {
  // 0: Home, 1: Browser, 2: Menu/Settings
  int _tab = 0;
  int _nextId = 100;
  late final List<DemoDownload> _downloads;
  late final NdmDownloadManager _manager;

  @override
  void initState() {
    super.initState();
    _downloads = NdmStorage.loadDownloads();
    for (final d in _downloads) {
      if (d.id >= _nextId) _nextId = d.id + 1;
    }
    _manager = NdmDownloadManager(
      onUpdate: () {
        if (mounted) setState(() {});
        NdmStorage.saveDownloads(_downloads);
      },
    );
  }

  @override
  void dispose() {
    _manager.pauseAll();
    NdmStorage.saveDownloads(_downloads);
    super.dispose();
  }

  void _openAddMenu() {
    showModalBottomSheet(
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
                child: Text('Add Download',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              ListTile(
                leading: Icon(Icons.content_paste_go_rounded, color: p.accentBright),
                title: const Text('Download from Clipboard'),
                subtitle: const Text('Paste copied HTTP/HLS link instantly'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  final clip = data?.text?.trim() ?? '';
                  if (!mounted) return;
                  _openAddSheet(initialBatch: false, initialUrl: clip);
                },
              ),
              ListTile(
                leading: Icon(Icons.link_rounded, color: p.textPrimary),
                title: const Text('Enter New URL'),
                subtitle: const Text('Single HTTP, HTTPS, or .m3u8 stream'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddSheet(initialBatch: false);
                },
              ),
              ListTile(
                leading: Icon(Icons.layers_outlined, color: p.statusAudio),
                title: const Text('Batch Download'),
                subtitle: const Text('Expand patterns like ep_[01-10].mp4'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddSheet(
                    initialBatch: true,
                    initialUrl: 'https://example.com/ep_[01-05].mp4',
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _openAddSheet({
    bool initialBatch = false,
    String initialUrl = '',
    String initialName = '',
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDownloadSheet(
        queueNames: const ['Default'],
        initialBatch: initialBatch,
        initialUrl: initialUrl,
        initialName: initialName,
        onAdd: ({
          required String url,
          required String name,
          required String queueName,
          required int threads,
          required bool isBatch,
          List<String>? batchUrls,
        }) {
          final urls = (isBatch && batchUrls != null && batchUrls.isNotEmpty)
              ? batchUrls
              : [url];
          setState(() {
            for (final u in urls) {
              final derived = (!isBatch && name.isNotEmpty)
                  ? name
                  : (u.split('/').last.split('?').first.isNotEmpty
                      ? u.split('/').last.split('?').first
                      : 'download_$_nextId.bin');
              final item = DemoDownload(
                id: _nextId++,
                name: derived,
                url: u,
                kind: u.toLowerCase().contains('.m3u8') ? 'HLS' : 'HTTP',
                status: DownloadStatus.downloading,
                category: guessCategory(derived),
                queueName: queueName,
                progress: 0.0,
                sizeBytes: 0,
                downloadedLabel: '0 B',
                totalLabel: '—',
                speedLabel: 'Connecting…',
                etaLabel: '—',
                threads: threads,
                folder: NdmStorage.defaultFolder,
                parts: const [],
              );
              _downloads.insert(0, item);
              _manager.startDownload(item);
            }
            _tab = 0;
          });
          NdmStorage.saveDownloads(_downloads);
        },
      ),
    );
  }

  void _addGrabbedMedia(DemoGrabbedMedia media) {
    _downloads.insert(
      0,
      DemoDownload(
        id: _nextId++,
        name: '${media.title}.${media.format.toLowerCase() == "mp3" ? "mp3" : (media.format.toLowerCase() == "zip" ? "zip" : "mp4")}',
        url: media.url,
        kind: media.format == 'HLS' ? 'HLS' : 'HTTP',
        status: media.group == 'Audio' ? DownloadStatus.audio : DownloadStatus.downloading,
        category: media.group == 'Audio'
            ? MediaCategory.music
            : (media.group == 'Files' ? MediaCategory.archives : MediaCategory.videos),
        queueName: 'Default',
        progress: 0.06,
        sizeBytes: media.sizeBytes,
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
  }

  void _handleBulkDelete(String mode) {
    setState(() {
      switch (mode) {
        case 'missing':
          _downloads.removeWhere((d) => d.status == DownloadStatus.failed);
          break;
        case 'finished':
          _downloads.removeWhere((d) => d.status == DownloadStatus.completed);
          break;
        case 'unfinished':
          _downloads.removeWhere((d) => d.status != DownloadStatus.completed);
          break;
        case 'all':
          _downloads.clear();
          break;
      }
    });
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
          onOpenAddMenu: _openAddMenu,
          onOpenBrowser: () => setState(() => _tab = 1),
          onOpenSettings: () => setState(() => _tab = 2),
          onStopAll: () {
            _manager.pauseAll();
            setState(() {
              for (final d in _downloads) {
                if (d.status == DownloadStatus.downloading ||
                    d.status == DownloadStatus.audio ||
                    d.status == DownloadStatus.merging) {
                  d.status = DownloadStatus.paused;
                  d.speedLabel = 'Paused';
                }
              }
            });
            NdmStorage.saveDownloads(_downloads);
          },
          onDeleteBulkMode: _handleBulkDelete,
          onTogglePause: (item) {
            if (item.status == DownloadStatus.paused || item.status == DownloadStatus.failed) {
              _manager.startDownload(item);
            } else if (item.status != DownloadStatus.completed) {
              _manager.pauseDownload(item.id);
              setState(() {
                item.status = DownloadStatus.paused;
                item.speedLabel = 'Paused';
              });
              NdmStorage.saveDownloads(_downloads);
            }
          },
          onRemove: (item) {
            _manager.pauseDownload(item.id);
            setState(() => _downloads.remove(item));
            NdmStorage.saveDownloads(_downloads);
          },
          onRename: (item, newName) {
            setState(() => item.name = newName);
            NdmStorage.saveDownloads(_downloads);
          },
        ),
      1 => BrowserScreen(
          onOpenAdBlock: _openAdBlock,
          onReturnHome: () => setState(() => _tab = 0),
          onDownloadGrabbed: (media) {
            final ext = media.format.toLowerCase() == 'mp3'
                ? 'mp3'
                : (media.format.toLowerCase() == 'zip' ? 'zip' : 'mp4');
            final fileName = '${media.title}.$ext';
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _openAddSheet(
                initialBatch: false,
                initialUrl: media.url,
                initialName: fileName,
              );
            });
          },
          onDownloadBulk: (list) {
            setState(() {
              for (final m in list) {
                _addGrabbedMedia(m);
              }
              _tab = 0;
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
          onOpenOnboarding: widget.onOpenOnboarding,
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
                      const Color(0xFF8B5CF6).withValues(alpha: 0.34),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 100,
              right: -80,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF6D28D9).withValues(alpha: 0.24),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
          body,
          if (_tab != 1)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: SafeArea(
                top: false,
                child: _FloatingPillNav(
                  selectedIndex: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                  onAdd: _openAddMenu,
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
  final VoidCallback onAdd;

  const _FloatingPillNav({
    required this.selectedIndex,
    required this.onSelect,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final radius = BorderRadius.circular(NeoRadii.pill);

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: p.isLight ? 0.94 : 0.90),
            borderRadius: radius,
            border: Border.all(color: p.cardBorder, width: 1),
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
              _slot(p, 0, Icons.download_rounded, 'Home'),
              _slot(p, 1, Icons.public_rounded, 'Browser'),
              InkWell(
                borderRadius: radius,
                onTap: onAdd,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_rounded, color: p.onPrimary, size: 24),
                ),
              ),
              _slot(p, 2, Icons.menu_rounded, 'Menu'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _slot(NeoPalette p, int index, IconData icon, String label) {
    final selected = selectedIndex == index;
    return InkWell(
      borderRadius: BorderRadius.circular(NeoRadii.pill),
      onTap: () => onSelect(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(NeoRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: selected ? p.accentBright : p.textSecondary, size: 22),
            if (selected) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
