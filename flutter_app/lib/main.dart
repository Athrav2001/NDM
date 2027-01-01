import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'engine/ndm_android_bridge.dart';
import 'engine/ndm_ffi.dart';
import 'engine/ndm_prefs.dart';
import 'models/demo_models.dart';
import 'screens/adblock_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/neo_themes.dart';
import 'widgets/add_download_sheet.dart';
import 'widgets/download_detail_sheet.dart';

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return idx == 0 ? '${bytes} B' : '${value.toStringAsFixed(idx >= 2 ? 1 : 0)} ${units[idx]}';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NdmPrefs.init();
  try {
    final appDir = await getApplicationSupportDirectory();
    if (NdmFfi.isLoaded) {
      NdmFfi.managerInit(appDir.path);
      NdmFfi.managerRecover();
      final kbps = NdmPrefs.globalSpeedLimitKb;
      if (kbps > 0) NdmFfi.managerSetGlobalSpeedLimit(kbps * 1024);
    }
  } catch (_) {}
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
    _showOnboarding = !NdmPrefs.isOnboardingDone;
    _autoSystemTheme = NdmPrefs.autoSystemTheme;
    _manualPreset = NdmPrefs.manualPreset;
    _preferredDarkPreset = NdmPrefs.preferredDarkPreset;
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
                  NdmPrefs.setManualPreset(preset);
                  if (preset != NeoThemePreset.daylightLight) {
                    _preferredDarkPreset = preset;
                    NdmPrefs.setPreferredDarkPreset(preset);
                  } else {
                    _autoSystemTheme = false;
                    NdmPrefs.setAutoSystemTheme(false);
                  }
                });
              },
              onFinished: () {
                NdmPrefs.setOnboardingDone(true);
                setState(() => _showOnboarding = false);
              },
            )
          : NdmHomeShell(
              autoSystemTheme: _autoSystemTheme,
              manualPreset: _manualPreset,
              preferredDarkPreset: _preferredDarkPreset,
              onAutoChanged: (v) {
                NdmPrefs.setAutoSystemTheme(v);
                setState(() => _autoSystemTheme = v);
              },
              onManualPresetChanged: (p) {
                NdmPrefs.setManualPreset(p);
                setState(() => _manualPreset = p);
              },
              onPreferredDarkChanged: (p) {
                NdmPrefs.setPreferredDarkPreset(p);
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
  final List<DemoDownload> _downloads = [];
  final ValueNotifier<int> _downloadUpdates = ValueNotifier<int>(0);
  Timer? _syncTimer;
  List<({String label, String url})> _liveBrowserLinks = [];
  String? _pendingBrowserUrl;

  @override
  void initState() {
    super.initState();
    _syncFromNative();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 600), (_) {
      if (_downloads.any((d) => d.isRunning)) _syncFromNative();
    });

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
      onNotificationStopAll: _pauseAll,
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
    _syncTimer?.cancel();
    _downloadUpdates.dispose();
    super.dispose();
  }

  DownloadStatus _mapNativeStatus(int s) => switch (s) {
        0 => DownloadStatus.paused, // Added
        1 => DownloadStatus.downloading, // Downloading
        2 => DownloadStatus.paused, // Paused
        3 => DownloadStatus.completed, // Completed
        4 => DownloadStatus.failed, // Failed
        _ => DownloadStatus.paused,
      };

  PartDownloadStatus _mapNativePartStatus(int s) => switch (s) {
        1 => PartDownloadStatus.downloading,
        2 => PartDownloadStatus.completed,
        3 => PartDownloadStatus.paused,
        4 => PartDownloadStatus.failed,
        _ => PartDownloadStatus.idle,
      };

  void _syncFromNative() {
    if (!NdmFfi.isLoaded) return;
    try {
      final raw = NdmFfi.managerGetItemsJson();
      final decoded = jsonDecode(raw) as List;
      final rebuilt = <DemoDownload>[];
      for (final entry in decoded) {
        final m = Map<String, dynamic>.from(entry as Map);
        final id = (m['id'] as num?)?.toInt() ?? 0;
        if (id >= _nextId) _nextId = id + 1;
        final name = (m['name'] ?? 'download_$id').toString();
        final downloaded = (m['downloaded'] as num?)?.toInt() ?? 0;
        final total = (m['total'] as num?)?.toInt() ?? 0;
        final speedBps = (m['speedBps'] as num?)?.toInt() ?? 0;
        final etaSec = (m['etaSec'] as num?)?.toInt() ?? 0;
        final status = _mapNativeStatus((m['status'] as num?)?.toInt() ?? 0);
        final prev = _downloads.where((d) => d.id == id).firstOrNull;
        final rawParts = m['parts'] as List?;
        final parsedParts = <DemoPart>[];
        if (rawParts != null) {
          for (final rp in rawParts) {
            final pm = Map<String, dynamic>.from(rp as Map);
            final pStart = (pm['start'] as num?)?.toInt() ?? 0;
            final pEnd = (pm['end'] as num?)?.toInt() ?? 0;
            final pDone = (pm['downloaded'] as num?)?.toInt() ?? 0;
            final pLen = (pEnd >= pStart) ? (pEnd - pStart + 1) : 0;
            final pStatus = _mapNativePartStatus((pm['status'] as num?)?.toInt() ?? 0);
            parsedParts.add(DemoPart(
              index: (pm['index'] as num?)?.toInt() ?? 1,
              startByte: pStart,
              endByte: pEnd,
              downloadedBytes: pDone,
              progress: pLen > 0 ? (pDone / pLen).clamp(0.0, 1.0) : 0.0,
              active: pStatus == PartDownloadStatus.downloading,
              status: pStatus,
            ));
          }
        }
        rebuilt.add(DemoDownload(
          id: id,
          name: name,
          url: (m['url'] ?? '').toString(),
          kind: (m['kind'] ?? 'HTTP').toString().toUpperCase(),
          status: status,
          category: prev?.category ?? guessCategory(name),
          categoryLabel: prev?.categoryLabel ?? 'General',
          progress: total > 0 ? (downloaded / total).clamp(0.0, 1.0) : 0.0,
          sizeBytes: total,
          downloadedLabel: formatBytes(downloaded),
          totalLabel: total > 0 ? formatBytes(total) : 'Unknown',
          speedLabel: speedBps > 0 ? '${formatBytes(speedBps)}/s' : (m['statusText'] ?? '').toString(),
          speedBps: speedBps,
          etaLabel: etaSec > 0 ? '${etaSec}s' : '—',
          threads: (m['threads'] as num?)?.toInt() ?? NdmPrefs.defaultThreads,
          folder: (m['folder'] ?? NdmPrefs.defaultFolder).toString(),
          errorDetails: (m['error'] ?? '').toString().isEmpty ? null : m['error'].toString(),
          parts: parsedParts.isNotEmpty ? parsedParts : (prev?.parts ?? const []),
          headersRaw: (m['headers'] ?? '').toString(),
          userAgent: (m['ua'] ?? '').toString(),
          referer: (m['page'] ?? '').toString(),
          username: (m['user'] ?? '').toString(),
          password: (m['pass'] ?? '').toString(),
          etag: (m['etag'] ?? '').toString(),
          lastModified: (m['lastMod'] ?? '').toString(),
          pairedAudioUrl: (m['pairedAudioUrl'] ?? '').toString(),
          pairedAudioExt: (m['pairedAudioExt'] ?? 'm4a').toString(),
          pairedAudioHeaders: (m['pairedAudioHeaders'] ?? '').toString(),
        ));
      }
      if (!mounted) return;
      final completedIds = _downloads
          .where((d) => d.status == DownloadStatus.completed)
          .map((d) => d.id)
          .toSet();
      setState(() {
        _downloads
          ..clear()
          ..addAll(rebuilt.reversed);
      });
      _downloadUpdates.value++;
      if (NdmPrefs.showFinishWindow) {
        for (final d in _downloads) {
          if (d.status == DownloadStatus.completed && !completedIds.contains(d.id)) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Finished: ${d.name}'), duration: const Duration(seconds: 2)),
            );
          }
        }
      }
    } catch (_) {}
  }

  String _totalSpeedLabel() {
    final total = _downloads.fold<int>(0, (sum, d) => sum + (d.isRunning ? d.speedBps : 0));
    return total > 0 ? '${formatBytes(total)}/s' : '0 B/s';
  }

  void _resumeOrStartItem(DemoDownload item) {
    if (!NdmFfi.isLoaded) return;
    final rc = NdmFfi.managerResume(item.id);
    if (rc == 0) {
      _syncFromNative();
      return;
    }
    _startItemInNative(item);
  }

  void _startItemInNative(DemoDownload item) {
    if (!NdmFfi.isLoaded) return;
    final nativeId = item.kind.toUpperCase() == 'HLS'
        ? NdmFfi.managerAddHls(
            url: item.url,
            page: item.referer,
            folder: item.folder,
            name: item.name,
            headersLines: item.headersRaw,
            userAgent: item.userAgent,
            remuxToMp4: item.useFfmpegMp4Conversion,
          )
        : NdmFfi.managerAddHttp(
            url: item.url,
            page: item.referer,
            folder: item.folder,
            name: item.name,
            headersLines: item.headersRaw,
            username: item.username,
            password: item.password,
            userAgent: item.userAgent,
            threadCount: item.threads,
            speedLimitBps: item.speedLimitKb * 1024,
            retryCount: NdmPrefs.maxDownloadRetries,
          );
    if (nativeId > 0) {
      item.id = nativeId;
      if (item.pairedAudioUrl.isNotEmpty) {
        NdmFfi.managerSetPairedAudio(
          nativeId,
          item.pairedAudioUrl,
          item.pairedAudioExt,
          item.pairedAudioHeaders,
        );
      }
      NdmFfi.managerStart(nativeId);
      _syncFromNative();
    }
  }

  void _pauseAll() {
    if (NdmFfi.isLoaded) {
      for (final d in _downloads) {
        if (d.isRunning) NdmFfi.managerPause(d.id);
      }
    }
    _syncFromNative();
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
              _resumeOrStartItem(item);
            } else if (item.status != DownloadStatus.completed) {
              if (NdmFfi.isLoaded) NdmFfi.managerPause(item.id);
            }
          },
          onRemove: () => _removeItem(item, false),
          onRename: () {},
          onChanged: () {
            if (mounted) setState(() {});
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
        _startItemInNative(existing);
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
        _startItemInNative(item);
      }
      if (fromBrowser) _downloadReturnTab = 1;
      _tab = 0;
    });
    
    final itemToShow = firstAdded;
    if (!fromBrowser && !payload.isBatch && itemToShow != null && NdmPrefs.autoShowProgressSheet) {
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
      threads: media.source == 'yt-dlp' ? 1 : NdmPrefs.defaultThreads,
      folder: NdmPrefs.defaultFolder,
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
    _startItemInNative(item);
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
    if (NdmFfi.isLoaded) if (NdmFfi.isLoaded) NdmFfi.managerRemove(item.id, removeOutput: deleteFile);
    if (deleteFile) {
      try {
        final f = File(item.fullPath);
        if (f.existsSync()) f.deleteSync();
        final part = File('${item.fullPath}.part');
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
    }
    setState(() => _downloads.remove(item));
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
        setState(() {
      switch (mode) {
        case 'missing':
          _downloads.removeWhere(
            (d) => d.isMissingOnDisk || (d.status == DownloadStatus.failed && !File(d.fullPath).existsSync()),
          );
          break;
        case 'finished':
          _downloads.removeWhere((d) => d.status == DownloadStatus.completed);
          break;
        case 'unfinished':
          for (final d in _downloads) {
            if (d.status != DownloadStatus.completed) if (NdmFfi.isLoaded) NdmFfi.managerPause(d.id);
          }
          _downloads.removeWhere((d) => d.status != DownloadStatus.completed);
          break;
        case 'all':
          _pauseAll();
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
          totalSpeedLabel: _totalSpeedLabel(),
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
              _resumeOrStartItem(item);
            } else {
              if (NdmFfi.isLoaded) NdmFfi.managerPause(item.id);
              setState(() {
                item.status = DownloadStatus.paused;
                item.speedBps = 0;
                item.speedLabel = 'Paused';
              });
                          }
          },
          onRedownload: (item) {
            if (NdmFfi.isLoaded) NdmFfi.managerPause(item.id);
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
            _startItemInNative(item);
                      },
          onRemove: _removeItem,
          onRename: (item, newName) {
            setState(() => item.name = newName);
                      },
          onChanged: () {
            if (mounted) setState(() {});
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
