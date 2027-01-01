import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'engine/ndm_android_bridge.dart';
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
import 'widgets/download_detail_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NdmStorage.init();
  await reloadAdBlockEngineFromDisk();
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
  int? _downloadReturnTab;
  int _nextId = 100;
  late final List<DemoDownload> _downloads;
  late final NdmDownloadManager _manager;
  final ValueNotifier<int> _downloadUpdates = ValueNotifier<int>(0);
  Timer? _downloadSaveTimer;
  List<({String label, String url})> _liveBrowserLinks = [];
  String? _pendingBrowserUrl;

  @override
  void initState() {
    super.initState();
    _downloads = NdmStorage.loadDownloads();
    for (final d in _downloads) {
      if (d.id >= _nextId) _nextId = d.id + 1;
    }
    _manager = NdmDownloadManager(
      onUpdate: () {
        if (mounted) {
          _downloadUpdates.value++;
          setState(() {});
        }
        _scheduleDownloadSave();
      },
      onCompleted: (item) {
        if (!mounted || !NdmStorage.showFinishWindow) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Finished: ${item.name}'),
            duration: const Duration(seconds: 2),
          ),
        );
      },
    );
    unawaited(_manager.attachItems(_downloads));
    for (final d in _downloads) {
      if (d.id >= _nextId) _nextId = d.id + 1;
    }
    _manager.refreshMissingStatus(_downloads);

    NdmAndroidBridge.setEventHandler(
      onBrowserLaunch: () {
        if (!mounted) return;
        setState(() {
          _tab = 1;
          _downloadReturnTab = null;
        });
      },
      onHomeLaunch: () {
        if (!mounted) return;
        setState(() {
          _tab = 0;
          _downloadReturnTab = null;
        });
      },
      onSharedUrl: (url) {
        if (!mounted) return;
        _openAddSheet(initialUrl: url);
      },
      onNotificationPauseAll: _pauseAll,
      onNotificationStopAll: _cancelAll,
      onNotificationResumeAll: _resumeAll,
    );
    NdmAndroidBridge.isBrowserLauncherIntent().then((openBrowser) {
      if (openBrowser && mounted) setState(() => _tab = 1);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final shared = await NdmAndroidBridge.getInitialSharedUrl();
      if (shared != null && shared.isNotEmpty && mounted) {
        _openAddSheet(initialUrl: shared);
      }
    });
  }

  @override
  void dispose() {
    _downloadSaveTimer?.cancel();
    _manager.dispose();
    _downloadUpdates.dispose();
    NdmStorage.saveDownloads(_downloads);
    super.dispose();
  }

  void _scheduleDownloadSave() {
    if (_downloadSaveTimer?.isActive ?? false) return;
    _downloadSaveTimer = Timer(const Duration(seconds: 2), () {
      _downloadSaveTimer = null;
      NdmStorage.saveDownloads(_downloads);
    });
  }

  void _pauseAll() {
    _manager.pauseAll();
    if (!mounted) return;
    setState(() {
      for (final d in _downloads) {
        if (d.isRunning) {
          d.status = DownloadStatus.paused;
          d.speedBps = 0;
          d.speedLabel = 'Paused';
        }
      }
    });
    NdmStorage.saveDownloads(_downloads);
  }

  void _cancelAll() {
    _manager.cancelAll();
    if (mounted) setState(() {});
    NdmStorage.saveDownloads(_downloads);
  }

  void _resumeAll() {
    _manager.resumeAll();
    if (mounted) setState(() {});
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
                subtitle: const Text('Expand wildcard * ranges (1–1000)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddSheet(initialBatch: true);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _openDetailModal(DemoDownload item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ValueListenableBuilder<int>(
        valueListenable: _downloadUpdates,
        builder: (context, _, __) => DownloadDetailSheet(
          item: item,
          onTogglePause: () {
            if (item.status == DownloadStatus.paused || item.status == DownloadStatus.failed) {
              _manager.startDownload(item);
            } else if (item.status != DownloadStatus.completed) {
              _manager.pauseDownload(item.id);
            }
          },
          onRemove: () => _removeItem(item, false),
          onRename: () {},
          onChanged: () {
            if (mounted) setState(() {});
            NdmStorage.saveDownloads(_downloads);
          },
        ),
      ),
    );
  }

  void _openAddSheet({
    bool initialBatch = false,
    String initialUrl = '',
    String initialName = '',
    DemoGrabbedMedia? grabbedMedia,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDownloadSheet(
        initialBatch: initialBatch,
        initialUrl: initialUrl,
        initialName: initialName,
        initialThreads: grabbedMedia?.source == 'yt-dlp' ? 1 : null,
        grabbedMedia: grabbedMedia,
        onOpenInBrowser: (url) {
          setState(() {
            _pendingBrowserUrl = url;
            _tab = 1;
          });
        },
        onAdd: _handleAddPayload,
      ),
    );
  }

  void _handleAddPayload(AddDownloadPayload payload) {
    final fromBrowser = _tab == 1;
    final urls = (payload.isBatch && payload.batchUrls != null && payload.batchUrls!.isNotEmpty)
        ? payload.batchUrls!
        : [payload.url];
    final grabbed = payload.grabbedMedia;
    final useYtDlp = !payload.isBatch && grabbed?.source == 'yt-dlp';

    // Duplicate strategy 3: Update link of matching filename; 4: Show downloaded file
    if (!payload.isBatch && payload.duplicateStrategy == 3) {
      final existing = _downloads.cast<DemoDownload?>().firstWhere(
            (d) => d != null && d.name == payload.name && payload.name.isNotEmpty,
            orElse: () => null,
          );
      if (existing != null) {
        existing.url = payload.url;
        existing.status = DownloadStatus.paused;
        setState(() {
          if (fromBrowser) _downloadReturnTab = 1;
          _tab = 0;
        });
        _manager.startDownload(existing);
        NdmStorage.saveDownloads(_downloads);
        return;
      }
    }
    if (!payload.isBatch && payload.duplicateStrategy == 4) {
      final existing = _downloads.cast<DemoDownload?>().firstWhere(
            (d) => d != null && d.url == payload.url,
            orElse: () => null,
          );
      if (existing != null) {
        NdmAndroidBridge.openFile(existing.fullPath);
        return;
      }
    }

    DemoDownload? firstAdded;
    setState(() {
      for (final u in urls) {
        final derived = (!payload.isBatch && payload.name.isNotEmpty)
            ? payload.name
            : (u.split('/').last.split('?').first.isNotEmpty
                ? u.split('/').last.split('?').first
                : 'download_$_nextId.bin');
        final isHls = payload.downloaderMode == 'HLS' ||
            (payload.downloaderMode == 'Auto' && u.toLowerCase().contains('.m3u8'));
        final item = DemoDownload(
          id: _nextId++,
          name: derived,
          url: useYtDlp && grabbed!.pageUrl.isNotEmpty ? grabbed.pageUrl : u,
          kind: isHls ? 'HLS' : 'HTTP',
          status: DownloadStatus.downloading,
          category: guessCategory(derived),
          categoryLabel: payload.categoryName,
          progress: 0.0,
          sizeBytes: useYtDlp ? grabbed!.sizeBytes : 0,
          downloadedLabel: '0 B',
          totalLabel: '—',
          speedLabel: 'Connecting…',
          etaLabel: '—',
          threads: useYtDlp ? 1 : payload.threads,
          folder: payload.folder,
          speedLimitKb: payload.extraConfig.speedLimitKb,
          userAgent: payload.extraConfig.userAgent,
          referer: payload.extraConfig.downloadPage,
          username: payload.extraConfig.username,
          password: payload.extraConfig.password,
          checksumAlgorithm: payload.extraConfig.checksumAlgorithm,
          expectedChecksum: payload.extraConfig.checksumValue,
          duplicateStrategy: payload.duplicateStrategy,
          useFfmpegMp4Conversion: payload.extraConfig.useFfmpegMp4Conversion,
          headersRaw: useYtDlp ? grabbed!.headersRaw : '',
          pairedAudioUrl: useYtDlp ? grabbed!.pairedAudioUrl : '',
          pairedAudioExt: useYtDlp ? grabbed!.pairedAudioExt : 'm4a',
          pairedAudioHeaders: useYtDlp ? grabbed!.pairedAudioHeaders : '',
          ytDlpPageUrl: useYtDlp ? grabbed!.pageUrl : '',
          ytDlpFormatId: useYtDlp ? grabbed!.ytDlpFormatId : '',
          ytDlpAudioFormatId: useYtDlp ? grabbed!.ytDlpAudioFormatId : '',
          ytDlpUsedCookies: useYtDlp && grabbed!.ytDlpUsedCookies,
          ytDlpInfoJsonPath: useYtDlp ? grabbed!.ytDlpInfoJsonPath : '',
          useYtDlpFallback: useYtDlp,
          parts: const [],
        );
        firstAdded ??= item;
        _downloads.insert(0, item);
        _manager.startDownload(item);
      }
      if (fromBrowser) _downloadReturnTab = 1;
      _tab = 0;
    });
    NdmStorage.saveDownloads(_downloads);

    final itemToShow = firstAdded;
    if (!fromBrowser && !payload.isBatch && itemToShow != null && NdmStorage.autoShowProgressSheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openDetailModal(itemToShow);
      });
    }
  }

  void _addGrabbedMediaReal(DemoGrabbedMedia media) {
    final fileName = _grabbedMediaFileName(media);
    final isHls = media.format == 'HLS' || media.url.toLowerCase().contains('.m3u8');

    final item = DemoDownload(
      id: _nextId++,
      name: fileName,
      url: media.url,
      kind: isHls ? 'HLS' : 'HTTP',
      status: media.group == 'Audio' ? DownloadStatus.audio : DownloadStatus.downloading,
      category: media.group == 'Audio'
          ? MediaCategory.music
          : (media.group == 'Files' ? MediaCategory.archives : MediaCategory.videos),
      categoryLabel: media.group,
      progress: 0.0,
      sizeBytes: media.sizeBytes,
      downloadedLabel: '0 B',
      totalLabel: media.sizeBytes > 0 ? formatBytes(media.sizeBytes) : 'Unknown',
      speedLabel: 'Connecting…',
      etaLabel: '—',
      threads: media.source == 'yt-dlp' ? 1 : NdmStorage.defaultThreads,
      folder: NdmStorage.defaultFolder,
      headersRaw: media.headersRaw,
      pairedAudioUrl: media.pairedAudioUrl,
      pairedAudioExt: media.pairedAudioExt,
      pairedAudioHeaders: media.pairedAudioHeaders,
      ytDlpPageUrl: media.pageUrl,
      ytDlpFormatId: media.ytDlpFormatId,
      ytDlpAudioFormatId: media.ytDlpAudioFormatId,
      ytDlpUsedCookies: media.ytDlpUsedCookies,
      ytDlpInfoJsonPath: media.ytDlpInfoJsonPath,
      useYtDlpFallback: media.source == 'yt-dlp',
      parts: const [],
    );
    _downloads.insert(0, item);
    _manager.startDownload(item);
  }

  String _grabbedMediaFileName(DemoGrabbedMedia media) {
    final title = media.title.trim();
    final format = media.format.trim().toLowerCase();
    final urlExt = Uri.tryParse(media.url)?.pathSegments.lastOrNull;
    final urlSuffix = (urlExt != null && urlExt.contains('.'))
        ? urlExt.split('.').last.toLowerCase()
        : '';
    final titleSuffix = RegExp(r'\.([a-zA-Z0-9]{1,8})$').firstMatch(title)?.group(1)?.toLowerCase() ?? '';
    var extension = switch (format) {
      'hls' => 'ts',
      'mp4' || 'm4v' || 'webm' || 'mkv' || 'mov' || 'mp3' || 'm4a' || 'aac' || 'flac' || 'ogg' || 'apk' || 'zip' || 'rar' || '7z' || 'pdf' => format,
      _ => urlSuffix.isNotEmpty ? urlSuffix : titleSuffix,
    };
    if (extension.isEmpty) extension = media.group == 'Audio' ? 'm4a' : 'bin';

    var stem = title.replaceFirst(RegExp(r'\s*\[[^\]]+\]\s*$'), '').trim();
    stem = stem.replaceFirst(RegExp(r'[_ ]\d{3,4}[x×]\d{3,4}\s*$'), '').trim();
    if (stem.isEmpty) stem = 'download';
    if (stem.toLowerCase().endsWith('.$extension')) {
      stem = stem.substring(0, stem.length - extension.length - 1);
    } else {
      stem = stem.replaceFirst(RegExp(r'\.[a-zA-Z0-9]{1,8}$'), '');
    }

    final isVideo = media.group == 'Video' || media.group == 'Streams';
    final resolution = RegExp(r'\d{3,4}\s*[x×]\s*\d{3,4}')
        .firstMatch(media.quality)?.group(0)?.replaceAll(RegExp(r'\s+'), '').replaceAll('×', 'x');
    final prefix = isVideo && resolution != null ? '$resolution ' : '';
    return '$prefix$stem.$extension';
  }

  void _removeItem(DemoDownload item, bool deleteFile) {
    _manager.removeDownload(item.id, removeOutput: deleteFile);
    if (deleteFile) {
      try {
        final f = File(item.fullPath);
        if (f.existsSync()) f.deleteSync();
        final part = File('${item.fullPath}.part');
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
    }
    setState(() => _downloads.remove(item));
    NdmStorage.saveDownloads(_downloads);
  }

  void _handleSystemBack(bool didPop) {
    if (didPop || !mounted) return;
    if (_tab == 0 && _downloadReturnTab == 1) {
      setState(() {
        _tab = 1;
        _downloadReturnTab = null;
      });
      return;
    }
    if (_tab == 0 || _tab == 1) return;
    setState(() => _tab = 0);
  }

  void _handleBulkDelete(String mode) {
    _manager.refreshMissingStatus(_downloads);
    setState(() {
      switch (mode) {
        case 'missing':
          for (final d in _downloads.where((d) => d.isMissingOnDisk || (d.status == DownloadStatus.failed && !File(d.fullPath).existsSync())).toList()) {
            _manager.removeDownload(d.id, removeOutput: false);
          }
          _downloads.removeWhere(
            (d) => d.isMissingOnDisk || (d.status == DownloadStatus.failed && !File(d.fullPath).existsSync()),
          );
          break;
        case 'finished':
          for (final d in _downloads.where((d) => d.status == DownloadStatus.completed).toList()) {
            _manager.removeDownload(d.id, removeOutput: false);
          }
          _downloads.removeWhere((d) => d.status == DownloadStatus.completed);
          break;
        case 'unfinished':
          for (final d in _downloads.where((d) => d.status != DownloadStatus.completed).toList()) {
            _manager.removeDownload(d.id, removeOutput: true);
          }
          _downloads.removeWhere((d) => d.status != DownloadStatus.completed);
          break;
        case 'all':
          _manager.pauseAll();
          for (final d in _downloads.toList()) {
            _manager.removeDownload(d.id, removeOutput: true);
          }
          _downloads.clear();
          break;
      }
    });
    NdmStorage.saveDownloads(_downloads);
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
          totalSpeedLabel: _manager.totalSpeedLabel(_downloads),
          onOpenAddMenu: _openAddMenu,
          onOpenBrowser: () => setState(() {
            _tab = 1;
            _downloadReturnTab = null;
          }),
          onStopAll: _pauseAll,
          onDeleteBulkMode: _handleBulkDelete,
          onTogglePause: (item) {
            if (item.status == DownloadStatus.completed) {
              NdmAndroidBridge.openFile(item.fullPath);
            } else if (item.status == DownloadStatus.paused || item.status == DownloadStatus.failed) {
              _manager.startDownload(item);
            } else {
              _manager.pauseDownload(item.id);
              setState(() {
                item.status = DownloadStatus.paused;
                item.speedBps = 0;
                item.speedLabel = 'Paused';
              });
              NdmStorage.saveDownloads(_downloads);
            }
          },
          onRedownload: (item) {
            _manager.pauseDownload(item.id);
            try {
              final f = File(item.fullPath);
              if (f.existsSync()) f.deleteSync();
              final part = File('${item.fullPath}.part');
              if (part.existsSync()) part.deleteSync();
            } catch (_) {}
            item.progress = 0.0;
            item.downloadedLabel = '0 B';
            item.parts = const [];
            item.isMissingOnDisk = false;
            _manager.startDownload(item);
            NdmStorage.saveDownloads(_downloads);
          },
          onRemove: _removeItem,
          onRename: (item, newName) {
            setState(() => item.name = newName);
            NdmStorage.saveDownloads(_downloads);
          },
          onChanged: () {
            if (mounted) setState(() {});
            NdmStorage.saveDownloads(_downloads);
          },
          getBrowserImportLinks: () => _liveBrowserLinks,
        ),
      1 => BrowserScreen(
          onOpenAdBlock: _openAdBlock,
          onReturnHome: () => setState(() {
            _tab = 0;
            _downloadReturnTab = null;
          }),
          openUrlRequest: _pendingBrowserUrl,
          onOpenUrlHandled: () => setState(() => _pendingBrowserUrl = null),
          onLiveLinksChanged: (links) => _liveBrowserLinks = links,
          onDownloadGrabbed: (media) {
            final fileName = _grabbedMediaFileName(media);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _openAddSheet(
                initialBatch: false,
                initialUrl: media.url,
                initialName: fileName,
                grabbedMedia: media,
              );
            });
          },
          onDownloadBulk: (list) {
            setState(() {
              for (final m in list) {
                _addGrabbedMediaReal(m);
              }
              _downloadReturnTab = 1;
              _tab = 0;
            });
            NdmStorage.saveDownloads(_downloads);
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

    return PopScope(
      canPop: _tab == 0 && _downloadReturnTab != 1,
      onPopInvokedWithResult: (didPop, result) => _handleSystemBack(didPop),
      child: Scaffold(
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
              _slot(p, 2, Icons.settings_outlined, 'Settings'),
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
