import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../engine/ndm_android_bridge.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_prefs.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';
import 'adblock_screen.dart';

typedef _SniffedMediaDetails = ({int durationSeconds, int sizeBytes});

class BrowserScreen extends StatefulWidget {
  final void Function(DemoGrabbedMedia media) onDownloadGrabbed;
  final void Function(List<DemoGrabbedMedia> mediaList) onDownloadBulk;
  final VoidCallback onOpenAdBlock;
  final VoidCallback onReturnHome;
  final void Function(List<({String label, String url})> links)? onLiveLinksChanged;
  final String? openUrlRequest;
  final VoidCallback? onOpenUrlHandled;

  const BrowserScreen({
    super.key,
    required this.onDownloadGrabbed,
    required this.onDownloadBulk,
    required this.onOpenAdBlock,
    required this.onReturnHome,
    this.onLiveLinksChanged,
    this.openUrlRequest,
    this.onOpenUrlHandled,
  });

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _urlCtrl = TextEditingController();
  late bool _adBlockEnabled;
  late String _userAgent;
  bool _isLoading = false;
  bool _handlingSystemBack = false;
  double _loadProgress = 0.0;
  MethodChannel? _nativeWebCh;
  String? _pendingNativeUrl;
  final List<DemoGrabbedMedia> _grabbedMedia = [];
  final Set<String> _expandedHlsUrls = {};
  final Set<String> _durationProbePages = {};
  final Set<String> _sizeProbeUrls = {};
  final ValueNotifier<Map<String, _SniffedMediaDetails>> _sniffedMediaDetails =
      ValueNotifier<Map<String, _SniffedMediaDetails>>(<String, _SniffedMediaDetails>{});

  late final List<DemoBrowserTab> _tabs;
  int _activeTabIndex = 0;

  late final List<DemoBookmark> _bookmarks;
  late final List<DemoHistoryEntry> _history;

  static const List<({String name, String url, IconData icon})> _quickAccess = [
    (name: 'YouTube', url: 'https://youtube.com', icon: Icons.play_circle_outline_rounded),
    (name: 'Instagram', url: 'https://instagram.com', icon: Icons.camera_alt_outlined),
    (name: 'X', url: 'https://x.com', icon: Icons.alternate_email_rounded),
    (name: 'Reddit', url: 'https://reddit.com', icon: Icons.forum_outlined),
    (name: 'GitHub', url: 'https://github.com', icon: Icons.code_rounded),
    (name: 'Wikipedia', url: 'https://wikipedia.org', icon: Icons.menu_book_outlined),
    (name: 'Archive', url: 'https://archive.org', icon: Icons.video_library_outlined),
    (name: 'Twitch', url: 'https://twitch.tv', icon: Icons.live_tv_outlined),
  ];

  static const Map<String, String> _userAgentValues = {
    'Android':
        'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
    'iPhone':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1',
    'Desktop':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
  };

  DemoBrowserTab get _activeTab => _tabs[_activeTabIndex.clamp(0, _tabs.length - 1)];

  void _nativeLoadUrl(String url) {
    final ch = _nativeWebCh;
    if (ch == null) {
      _pendingNativeUrl = url;
      return;
    }
    ch.invokeMethod('loadUrl', {'url': url}).catchError((Object e) {
      if (e is MissingPluginException) {
        if (_nativeWebCh == ch) _nativeWebCh = null;
        _pendingNativeUrl = url;
      }
      return null;
    });
  }

  void _nativeReload() {
    final ch = _nativeWebCh;
    if (ch == null) return;
    ch.invokeMethod('reload').catchError((Object e) {
      if (e is MissingPluginException && _nativeWebCh == ch) _nativeWebCh = null;
      return null;
    });
  }

  Future<void> _handleSystemBack() async {
    if (_handlingSystemBack) return;
    _handlingSystemBack = true;
    try {
      final ch = _nativeWebCh;
      if (_activeTab.url.isNotEmpty && ch != null) {
        final canGoBack = await ch.invokeMethod<bool>('canGoBack') ?? false;
        if (canGoBack) {
          await ch.invokeMethod<void>('goBack');
          return;
        }
      }
      if (_activeTab.url.isNotEmpty) {
        _nativeWebCh = null;
        setState(() {
          _activeTab.url = '';
          _activeTab.title = 'NDM Browser Home';
          _urlCtrl.clear();
        });
        NdmPrefs.saveTabs(_tabs);
      } else {
        widget.onReturnHome();
      }
    } catch (_) {
      if (_activeTab.url.isNotEmpty) {
        _nativeWebCh = null;
        setState(() {
          _activeTab.url = '';
          _activeTab.title = 'NDM Browser Home';
          _urlCtrl.clear();
        });
        NdmPrefs.saveTabs(_tabs);
      } else {
        widget.onReturnHome();
      }
    } finally {
      _handlingSystemBack = false;
    }
  }

  void _nativeSetUserAgent(String preset, {bool reload = false}) {
    final ch = _nativeWebCh;
    if (ch == null) return;
    ch.invokeMethod('setUserAgent', {
      'userAgent': _userAgentValues[preset] ?? _userAgentValues['Android'],
      'reload': reload,
    }).catchError((Object e) {
      if (e is MissingPluginException && _nativeWebCh == ch) _nativeWebCh = null;
      return null;
    });
  }

  void _onNativeViewCreated(int viewId) {
    final ch = MethodChannel('ndm/native_webview_$viewId');
    _nativeWebCh = ch;
    ch.setMethodCallHandler((call) async {
      if (!mounted) return;
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? const {};
      switch (call.method) {
        case 'onProgress':
          final p = (args['progress'] as num?)?.toInt() ?? 0;
          setState(() {
            _loadProgress = p / 100.0;
            _isLoading = p < 100;
          });
          break;
        case 'onTitle':
          final t = args['title'] as String? ?? '';
          if (t.isNotEmpty) {
            setState(() => _activeTab.title = t);
            NdmPrefs.saveTabs(_tabs);
          }
          break;
        case 'onPageStarted':
          final u = args['url'] as String? ?? '';
          setState(() {
            _isLoading = true;
            _activeTab.url = u;
            _urlCtrl.text = u;
          });
          NdmPrefs.saveTabs(_tabs);
          _publishLiveLinks();
          break;
        case 'onPageFinished':
          final u = args['url'] as String? ?? '';
          setState(() {
            _isLoading = false;
            _activeTab.url = u;
            _urlCtrl.text = u;
            _recordHistoryVisit(u, _activeTab.title);
          });
          NdmPrefs.saveTabs(_tabs);
          _publishLiveLinks();
          break;
        case 'onUrlChanged':
          final u = args['url'] as String? ?? '';
          if (u.isEmpty) break;
          setState(() {
            _activeTab.url = u;
            _urlCtrl.text = u;
            _recordHistoryVisit(u, _activeTab.title);
          });
          NdmPrefs.saveTabs(_tabs);
          _nativeWebCh?.invokeMethod('setCurrentUrl', {'url': u});
          _publishLiveLinks();
          break;
        case 'onOpenWindow':
          final target = args['url'] as String? ?? '';
          if (!target.startsWith('http://') && !target.startsWith('https://')) break;
          setState(() {
            _tabs.add(DemoBrowserTab(
              id: DateTime.now().millisecondsSinceEpoch,
              title: Uri.tryParse(target)?.host ?? 'New Tab',
              url: target,
            ));
            _activeTabIndex = _tabs.length - 1;
            _urlCtrl.text = target;
            _isLoading = true;
          });
          NdmPrefs.saveTabs(_tabs);
          _nativeLoadUrl(target);
          _publishLiveLinks();
          break;
        case 'onMediaSniffed':
          final u = args['url'] as String? ?? '';
          final hdrs = args['headers'] as String? ?? '';
          _recordSniffedUrl(u, headersRaw: hdrs);
          break;
        case 'onDownloadStart':
          final u = args['url'] as String? ?? '';
          if (u.isEmpty) break;
          final fname = args['filename'] as String? ?? 'download.bin';
          final hdrs = args['headers'] as String? ?? '';
          final len = (args['contentLength'] as num?)?.toInt() ?? 0;
          final info = NdmFfi.classifyMediaUrl(u);
          widget.onDownloadGrabbed(DemoGrabbedMedia(
            title: fname,
            group: info?.group ?? 'Files',
            format: info?.format ?? 'FILE',
            quality: 'Direct',
            codec: args['mimeType'] as String? ?? 'HTTP',
            sizeBytes: len > 0 ? len : 0,
            sizeLabel: len > 0 ? '${(len / (1024 * 1024)).toStringAsFixed(1)} MB' : '—',
            source: 'DOWNLOAD',
            url: u,
            hasVideo: info?.hasVideo ?? false,
            hasAudio: info?.hasAudio ?? false,
            autoMerge: info?.autoMerge ?? false,
            headersRaw: hdrs,
          ));
          break;
      }
    });

    ch.invokeMethod('setAdBlock', {'enabled': _adBlockEnabled});
    _nativeSetUserAgent(_userAgent);
    final target = _pendingNativeUrl ?? _activeTab.url;
    _pendingNativeUrl = null;
    if (target.isNotEmpty) {
      ch.invokeMethod('loadUrl', {'url': target});
    }
  }

  @override
  void initState() {
    super.initState();
    _adBlockEnabled = NdmPrefs.browserAdBlock;
    _userAgent = NdmPrefs.userAgentPreset;
    _tabs = NdmPrefs.loadTabs();
    _bookmarks = NdmPrefs.loadBookmarks();
    _history = NdmPrefs.loadHistory();
    _urlCtrl.text = _activeTab.url;
    reloadAdBlockEngineFromDisk();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.openUrlRequest != null && widget.openUrlRequest!.isNotEmpty) {
        _navigateTo(widget.openUrlRequest!);
        widget.onOpenUrlHandled?.call();
      } else if (_activeTab.url.isNotEmpty) {
        _nativeLoadUrl(_activeTab.url);
      }
      _publishLiveLinks();
    });
  }

  @override
  void didUpdateWidget(covariant BrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openUrlRequest != null &&
        widget.openUrlRequest!.isNotEmpty &&
        widget.openUrlRequest != oldWidget.openUrlRequest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _navigateTo(widget.openUrlRequest!);
        widget.onOpenUrlHandled?.call();
      });
    }
  }

  void _publishLiveLinks() {
    final links = <({String label, String url})>[];
    if (_activeTab.url.isNotEmpty) {
      links.add((label: 'Active Tab — ${_activeTab.title}', url: _activeTab.url));
    }
    for (final m in _grabbedMedia.take(15)) {
      links.add((label: '${m.format} · ${m.title}', url: m.url));
    }
    widget.onLiveLinksChanged?.call(links);
  }

  void _recordHistoryVisit(String url, String title) {
    if (!url.startsWith('http://') && !url.startsWith('https://')) return;
    final now = DateTime.now();
    final timeLabel =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    _history.removeWhere((entry) => entry.url == url);
    _history.insert(
      0,
      DemoHistoryEntry(
        title: title.trim().isNotEmpty ? title.trim() : (Uri.tryParse(url)?.host ?? url),
        url: url,
        timeLabel: timeLabel,
      ),
    );
    if (_history.length > 500) _history.removeRange(500, _history.length);
    NdmPrefs.saveHistory(_history);
  }

  Future<void> _recordSniffedUrl(String rawUrl, {String headersRaw = ''}) async {
    final url = rawUrl.trim();
    if (url.isEmpty || !url.startsWith('http')) return;
    if (_grabbedMedia.any((m) => m.url == url)) return;

    final info = NdmFfi.classifyMediaUrl(url);
    if (info == null) return;
    final pageUrl = _activeTab.url;

    if (!mounted) return;
    setState(() {
      _grabbedMedia.insert(
        0,
        DemoGrabbedMedia(
          title: info.title,
          group: info.group,
          format: info.format,
          quality: info.group == 'Streams'
              ? 'Master'
              : (info.group == 'Audio' ? 'Audio' : 'Direct'),
          codec: info.group == 'Streams' ? 'HLS/DASH' : info.format,
          sizeBytes: 0,
          sizeLabel: info.group == 'Video' || info.group == 'Audio'
              ? 'Size unknown'
              : 'Detected',
          source: 'SNIFFED',
          url: url,
          hasVideo: info.hasVideo,
          hasAudio: info.hasAudio,
          autoMerge: info.autoMerge,
          headersRaw: headersRaw,
          pageUrl: pageUrl,
        ),
      );
    });
    _publishLiveLinks();

    if (info.hasVideo) unawaited(_probeSniffedVideoDurations(pageUrl));
    if (info.group == 'Video' || info.group == 'Audio') {
      unawaited(_probeSniffedMediaSize(url, headersRaw));
    }

    if (info.format == 'HLS' && !_expandedHlsUrls.contains(url)) {
      _expandedHlsUrls.add(url);
      await _expandHlsVariants(url, info.title);
    }
  }

  Future<void> _probeSniffedVideoDurations(String pageUrl) async {
    final channel = _nativeWebCh;
    if (channel == null || pageUrl.isEmpty || !_durationProbePages.add(pageUrl)) return;
    try {
      for (var attempt = 0; attempt < 12; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!mounted || _activeTab.url != pageUrl) return;

        final response = await channel.invokeMethod<List<dynamic>>('getVideoMetadata');
        final metadata = <({String url, double duration, bool playing})>[];
        for (final raw in response ?? const <dynamic>[]) {
          if (raw is! Map) continue;
          final entry = raw.cast<String, dynamic>();
          final duration = (entry['duration'] as num?)?.toDouble() ?? 0;
          if (duration.isFinite && duration > 0) {
            metadata.add((
              url: entry['url'] as String? ?? '',
              duration: duration,
              playing: entry['playing'] as bool? ?? false,
            ));
          }
        }
        if (metadata.isEmpty) continue;

        final durations = <String, int>{};
        for (final media in _grabbedMedia) {
          if (media.source != 'SNIFFED' || !media.hasVideo || media.pageUrl != pageUrl) {
            continue;
          }
          final matching = metadata.where((entry) => _sameMediaUrl(entry.url, media.url));
          final playing = metadata.where((entry) => entry.playing).toList();
          final match = matching.isNotEmpty
              ? matching.first
              : (playing.length == 1
                  ? playing.single
                  : (metadata.length == 1 ? metadata.single : null));
          if (match != null) durations[media.url] = match.duration.round();
        }
        if (durations.isNotEmpty) {
          for (final entry in durations.entries) {
            _updateSniffedMediaDetails(entry.key, durationSeconds: entry.value);
          }
          return;
        }
      }
    } catch (_) {
      // Duration is optional metadata; retain the sniffed row if the page blocks inspection.
    } finally {
      _durationProbePages.remove(pageUrl);
    }
  }

  bool _sameMediaUrl(String first, String second) {
    if (first == second) return true;
    final a = Uri.tryParse(first);
    final b = Uri.tryParse(second);
    return a != null && b != null && a.host == b.host && a.path == b.path;
  }

  Future<void> _probeSniffedMediaSize(String url, String headersRaw) async {
    if (!_sizeProbeUrls.add(url)) return;
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      _sizeProbeUrls.remove(url);
      return;
    }

    final headClient = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    if (NdmPrefs.ignoreSslCertificates) {
      headClient.badCertificateCallback = (_, __, ___) => true;
    }
    try {
      final request = await headClient.openUrl('HEAD', uri);
      _applySniffedHeaders(request.headers, headersRaw);
      final response = await request.close();
      if (response.statusCode >= 200 && response.statusCode < 400 &&
          response.contentLength > 0) {
        _updateSniffedMediaDetails(url, sizeBytes: response.contentLength);
        _sizeProbeUrls.remove(url);
        return;
      }
    } catch (_) {
      // Some media hosts reject HEAD; try a one-byte range request below.
    } finally {
      headClient.close(force: true);
    }

    final rangeClient = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    if (NdmPrefs.ignoreSslCertificates) {
      rangeClient.badCertificateCallback = (_, __, ___) => true;
    }
    try {
      final request = await rangeClient.getUrl(uri);
      _applySniffedHeaders(request.headers, headersRaw);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
      final response = await request.close();
      final contentRange = response.headers.value('content-range') ?? '';
      final totalMatch = RegExp(r'/([0-9]+)$').firstMatch(contentRange);
      final totalBytes = int.tryParse(totalMatch?.group(1) ?? '') ??
          (response.statusCode == HttpStatus.ok ? response.contentLength : 0);
      if (totalBytes > 0) _updateSniffedMediaDetails(url, sizeBytes: totalBytes);
    } catch (_) {
      // Size is optional metadata; keep the detected media row if the host blocks probes.
    } finally {
      rangeClient.close(force: true);
      _sizeProbeUrls.remove(url);
    }
  }

  void _applySniffedHeaders(HttpHeaders target, String rawHeaders) {
    const blockedHeaders = {'host', 'content-length', 'connection', 'range'};
    for (final line in rawHeaders.split(RegExp(r'\r?\n'))) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final name = line.substring(0, colon).trim();
      final value = line.substring(colon + 1).trim();
      if (name.isEmpty || value.isEmpty || blockedHeaders.contains(name.toLowerCase())) continue;
      try {
        target.set(name, value);
      } catch (_) {
        // Ignore headers forbidden by HttpClient.
      }
    }
  }

  void _updateSniffedMediaDetails(
    String url, {
    int? durationSeconds,
    int? sizeBytes,
  }) {
    if (!mounted) return;
    final previous = _sniffedMediaDetails.value[url] ?? (durationSeconds: 0, sizeBytes: 0);
    _sniffedMediaDetails.value = {
      ..._sniffedMediaDetails.value,
      url: (
        durationSeconds: durationSeconds ?? previous.durationSeconds,
        sizeBytes: sizeBytes ?? previous.sizeBytes,
      ),
    };
  }

  Future<void> _expandHlsVariants(String playlistUrl, String baseTitle) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    if (NdmPrefs.ignoreSslCertificates) {
      client.badCertificateCallback = (_, __, ___) => true;
    }
    try {
      final req = await client.getUrl(Uri.parse(playlistUrl));
      final res = await req.close();
      if (res.statusCode >= 400) {
        await res.drain<void>();
        return;
      }
      final body = await utf8.decodeStream(res);
      final parsed = NdmFfi.parseHlsPlaylistInfo(body, playlistUrl);
      if (parsed == null || !mounted) return;

      if (parsed.isMaster) {
        final additions = <DemoGrabbedMedia>[];
        for (final v in parsed.variants) {
          if (_grabbedMedia.any((m) => m.url == v.url)) continue;
          final kbps = (v.bandwidth / 1000).round();
          final variantInfo = await _readHlsVariant(v.url, client);
          final duration = variantInfo?.durationSec ?? 0;
          final sizeBytes = duration > 0 && v.bandwidth > 0
              ? (v.bandwidth * duration / 8).round()
              : 0;
          additions.add(DemoGrabbedMedia(
            title: '${baseTitle.replaceAll('.m3u8', '')}_${v.resolution}',
            group: 'Streams',
            format: 'HLS',
            quality: v.resolution,
            codec: kbps > 0 ? '${v.codecs} · ${kbps} kbps' : v.codecs,
            sizeBytes: sizeBytes,
            sizeLabel: sizeBytes > 0 ? _formatGrabberBytes(sizeBytes) : 'Size unknown',
            source: 'HLS',
            url: v.url,
            hasVideo: true,
            hasAudio: true,
            autoMerge: true,
            partsCount: variantInfo?.segments.length ?? 0,
            durationSeconds: duration,
          ));
        }
        for (final a in parsed.audioTracks) {
          if (_grabbedMedia.any((m) => m.url == a.url)) continue;
          additions.add(DemoGrabbedMedia(
            title: '${baseTitle.replaceAll('.m3u8', '')}_${a.name}',
            group: 'Audio',
            format: 'HLS',
            quality: a.language,
            codec: 'Audio Track',
            sizeBytes: 0,
            sizeLabel: 'HLS',
            source: 'HLS',
            url: a.url,
            hasVideo: false,
            hasAudio: true,
            autoMerge: false,
          ));
        }
        if (additions.isNotEmpty && mounted) {
          setState(() => _grabbedMedia.insertAll(0, additions));
          _publishLiveLinks();
        }
      }
    } catch (_) {
      // Leave base sniffed HLS URL intact
    } finally {
      client.close(force: true);
    }
  }

  Future<HlsPlaylist?> _readHlsVariant(String url, HttpClient client) async {
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode >= 400) {
        await response.drain<void>();
        return null;
      }
      final body = await utf8.decodeStream(response);
      final parsed = NdmFfi.parseHlsPlaylistInfo(body, url);
      return parsed != null && !parsed.isMaster ? parsed : null;
    } catch (_) {
      return null;
    }
  }

  String _formatGrabberBytes(int bytes) {
    const mb = 1024 * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }

  Future<void> _sniffPageMedia() async {
    if (_activeTab.url.isEmpty) return;
    try {
      _nativeReload();
    } catch (_) {}
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _sniffedMediaDetails.dispose();
    super.dispose();
  }

  void _navigateTo(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final target = NdmFfi.resolveBrowserInput(
      trimmed,
      engineId: NdmPrefs.searchEngineId,
    );

    setState(() {
      _activeTab.url = target;
      _activeTab.title = Uri.tryParse(target)?.host ?? trimmed;
      _urlCtrl.text = target;
      _isLoading = true;
      _loadProgress = 0.15;
    });
    NdmPrefs.saveTabs(_tabs);
    _nativeLoadUrl(target);
    _publishLiveLinks();
  }

  Future<int> _runYtDlpExtraction() async {
    final pageUrl = _activeTab.url.trim();
    if (pageUrl.isEmpty || !pageUrl.startsWith('http')) {
      throw Exception('Open a valid webpage first.');
    }
    final ua = _userAgentValues[_userAgent] ?? _userAgentValues['Android'];
    final items = await NdmAndroidBridge.extractWithYtDlp(pageUrl, userAgent: ua);
    int added = 0;
    if (mounted) {
      setState(() {
        for (final m in items) {
          final url = m['url'] as String? ?? '';
          if (url.isEmpty || _grabbedMedia.any((e) => e.url == url)) continue;
          final sz = (m['sizeBytes'] as num?)?.toInt() ?? 0;
          final szLabel = sz > 0 ? _formatGrabberBytes(sz) : 'Size unknown';
          _grabbedMedia.insert(
            0,
            DemoGrabbedMedia(
              title: m['title'] as String? ?? 'media',
              group: m['group'] as String? ?? 'Video',
              format: m['format'] as String? ?? 'MP4',
              quality: m['quality'] as String? ?? 'best',
              codec: m['codec'] as String? ?? '',
              sizeBytes: sz,
              sizeLabel: szLabel,
              source: 'yt-dlp',
              url: url,
              hasVideo: m['hasVideo'] as bool? ?? true,
              hasAudio: m['hasAudio'] as bool? ?? true,
              autoMerge: m['autoMerge'] as bool? ?? false,
              headersRaw: m['headers'] as String? ?? '',
              pairedAudioUrl: m['pairedAudioUrl'] as String? ?? '',
              pairedAudioExt: m['pairedAudioExt'] as String? ?? 'm4a',
              pairedAudioHeaders: m['pairedAudioHeaders'] as String? ?? '',
              pageUrl: m['pageUrl'] as String? ?? pageUrl,
              ytDlpFormatId: m['formatId'] as String? ?? '',
              ytDlpAudioFormatId: m['pairedAudioFormatId'] as String? ?? '',
              ytDlpUsedCookies: m['usedCookies'] as bool? ?? false,
              ytDlpInfoJsonPath: m['infoJsonPath'] as String? ?? '',
              partsCount: (m['partsCount'] as num?)?.toInt() ?? 0,
              durationSeconds: (m['duration'] as num?)?.toInt() ?? 0,
            ),
          );
          added++;
        }
      });
      _publishLiveLinks();
    }
    return added;
  }

  void _openGrabberSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GrabberSheet(
        mediaList: _grabbedMedia,
        mediaDetails: _sniffedMediaDetails,
        pageUrl: _activeTab.url,
        onRescan: _sniffPageMedia,
        onYtDlpExtract: _runYtDlpExtraction,
        onClear: () {
          setState(() {
            _grabbedMedia.clear();
            _expandedHlsUrls.clear();
          });
          _publishLiveLinks();
        },
        onDownloadOne: widget.onDownloadGrabbed,
        onDownloadBulk: widget.onDownloadBulk,
      ),
    );
  }

  void _openTabsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.78,
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(NeoRadii.bottomSheetTop),
              ),
              border: Border.all(color: p.cardBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: p.cardBorder,
                      borderRadius: BorderRadius.circular(NeoRadii.pill),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text('Tabs (${_tabs.length})',
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    if (_tabs.length > 1)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _tabs
                              ..clear()
                              ..add(DemoBrowserTab(
                                id: DateTime.now().millisecondsSinceEpoch,
                                title: 'NDM Browser Home',
                                url: '',
                              ));
                            _activeTabIndex = 0;
                            _urlCtrl.clear();
                          });
                          NdmPrefs.saveTabs(_tabs);
                          setSheetState(() {});
                        },
                        child: Text('Close All', style: TextStyle(color: p.textSecondary)),
                      ),
                    const SizedBox(width: 4),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        setState(() {
                          _tabs.add(DemoBrowserTab(
                            id: DateTime.now().millisecondsSinceEpoch,
                            title: 'NDM Browser Home',
                            url: '',
                          ));
                          _activeTabIndex = _tabs.length - 1;
                          _urlCtrl.clear();
                        });
                        NdmPrefs.saveTabs(_tabs);
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New Tab'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: _tabs.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    itemBuilder: (ctx, i) {
                      final t = _tabs[i];
                      final selected = i == _activeTabIndex;
                      final isHome = t.url.isEmpty;
                      final host = isHome ? 'New Tab' : (Uri.tryParse(t.url)?.host ?? t.url);
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          setState(() {
                            _activeTabIndex = i;
                            _urlCtrl.text = t.url;
                          });
                          if (t.url.isNotEmpty) {
                            _nativeLoadUrl(t.url);
                          }
                          _publishLiveLinks();
                          Navigator.pop(ctx);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected ? p.borderActive : p.cardBorder,
                              width: selected ? 2.0 : 1.0,
                            ),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 6, 4, 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      isHome ? Icons.home_rounded : Icons.public_rounded,
                                      size: 15,
                                      color: selected ? p.accentBright : p.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (_tabs.length > 1)
                                      InkWell(
                                        borderRadius: BorderRadius.circular(999),
                                        onTap: () {
                                          setState(() {
                                            _tabs.removeAt(i);
                                            if (_activeTabIndex >= _tabs.length) {
                                              _activeTabIndex = _tabs.length - 1;
                                            }
                                            _urlCtrl.text = _activeTab.url;
                                          });
                                          NdmPrefs.saveTabs(_tabs);
                                          setSheetState(() {});
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(Icons.close_rounded,
                                              size: 15, color: p.textSecondary),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                                  decoration: BoxDecoration(
                                    color: p.scaffoldBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.cardBorder, width: 0.6),
                                  ),
                                  child: isHome
                                      ? Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Color(0xFF6D28D9),
                                                    Color(0xFFF97316),
                                                  ],
                                                ),
                                              ),
                                              child: const Icon(Icons.public_rounded,
                                                  color: Colors.white, size: 20),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'NDM Home',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                height: 8,
                                                width: double.infinity,
                                                decoration: BoxDecoration(
                                                  color: p.surfaceAlt,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Container(
                                                height: 8,
                                                width: 72,
                                                decoration: BoxDecoration(
                                                  color: p.accentSoft,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                host,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openEditBookmarkSheet({DemoBookmark? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? _activeTab.title);
    final urlCtrl = TextEditingController(text: existing?.url ?? _activeTab.url);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottom),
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
              Text(existing == null ? 'Add Bookmark' : 'Edit Bookmark',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'URL'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (existing != null) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        setState(() => _bookmarks.remove(existing));
                        NdmPrefs.saveBookmarks(_bookmarks);
                        Navigator.pop(ctx);
                      },
                      child: Text('Delete', style: TextStyle(color: p.statusError)),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        final t = titleCtrl.text.trim();
                        final u = urlCtrl.text.trim();
                        if (t.isNotEmpty && u.isNotEmpty) {
                          setState(() {
                            if (existing != null) {
                              existing.title = t;
                              existing.url = u;
                            } else {
                              _bookmarks.insert(0, DemoBookmark(title: t, url: u));
                            }
                          });
                          NdmPrefs.saveBookmarks(_bookmarks);
                        }
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _openLinkContextMenu(String url, {String? title}) {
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
                child: Text(
                  title ?? url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.tab_rounded),
                title: const Text('Open in new tab'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(DemoBrowserTab(
                      id: DateTime.now().millisecondsSinceEpoch,
                      title: title ?? (Uri.tryParse(url)?.host ?? url),
                      url: url,
                    ));
                    _activeTabIndex = _tabs.length - 1;
                    _urlCtrl.text = url;
                  });
                  NdmPrefs.saveTabs(_tabs);
                  _nativeLoadUrl(url);
                },
              ),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded),
                title: const Text('Open in background tab'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(DemoBrowserTab(
                      id: DateTime.now().millisecondsSinceEpoch,
                      title: title ?? (Uri.tryParse(url)?.host ?? url),
                      url: url,
                    ));
                  });
                  NdmPrefs.saveTabs(_tabs);
                },
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Download link'),
                onTap: () {
                  Navigator.pop(ctx);
                  final info = NdmFfi.classifyMediaUrl(url);
                  widget.onDownloadGrabbed(DemoGrabbedMedia(
                    title: info?.title ?? (title ?? 'downloaded_file').replaceAll(' ', '_'),
                    group: info?.group ?? 'Files',
                    format: info?.format ?? 'FILE',
                    quality: 'Direct',
                    codec: 'HTTP',
                    sizeBytes: 0,
                    sizeLabel: '—',
                    source: 'SNIFFED',
                    url: url,
                    hasVideo: info?.hasVideo ?? false,
                    hasAudio: info?.hasAudio ?? false,
                    autoMerge: info?.autoMerge ?? false,
                  ));
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy link'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: url));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('Share link'),
                onTap: () {
                  Navigator.pop(ctx);
                  NdmAndroidBridge.shareText(url);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_add_outlined),
                title: const Text('Add to bookmarks'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _bookmarks.insert(
                      0,
                      DemoBookmark(title: title ?? (Uri.tryParse(url)?.host ?? url), url: url),
                    );
                  });
                  NdmPrefs.saveBookmarks(_bookmarks);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _openHistorySheet() {
    final Set<int> selectedIndices = {};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final multi = selectedIndices.isNotEmpty;
            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.72),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(NeoRadii.bottomSheetTop),
                ),
                border: Border.all(color: p.cardBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        multi ? '${selectedIndices.length} selected' : 'History',
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      if (_history.isNotEmpty) ...[
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              if (selectedIndices.length == _history.length) {
                                selectedIndices.clear();
                              } else {
                                selectedIndices.addAll(List.generate(_history.length, (i) => i));
                              }
                            });
                          },
                          child: Text(selectedIndices.length == _history.length ? 'None' : 'Select All'),
                        ),
                        if (multi)
                          IconButton(
                            onPressed: () {
                              final sorted = selectedIndices.toList()..sort((a, b) => b.compareTo(a));
                              setState(() {
                                for (final idx in sorted) {
                                  if (idx >= 0 && idx < _history.length) _history.removeAt(idx);
                                }
                              });
                              NdmPrefs.saveHistory(_history);
                              setSheetState(() => selectedIndices.clear());
                            },
                            icon: Icon(Icons.delete_outline_rounded, color: p.statusError),
                          )
                        else
                          TextButton(
                            onPressed: () {
                              setState(() => _history.clear());
                              NdmPrefs.saveHistory(_history);
                              setSheetState(() {});
                            },
                            child: const Text('Clear All'),
                          ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('No history yet', style: TextStyle(color: p.textSecondary)),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _history.length,
                        itemBuilder: (ctx, i) {
                          final h = _history[i];
                          final checked = selectedIndices.contains(i);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: multi
                                ? Checkbox(
                                    value: checked,
                                    onChanged: (v) {
                                      setSheetState(() {
                                        if (v == true) {
                                          selectedIndices.add(i);
                                        } else {
                                          selectedIndices.remove(i);
                                        }
                                      });
                                    },
                                  )
                                : Icon(Icons.history_rounded, color: p.textSecondary),
                            title: Text(h.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text('${h.url} • ${h.timeLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                            onLongPress: () {
                              setSheetState(() {
                                if (checked) {
                                  selectedIndices.remove(i);
                                } else {
                                  selectedIndices.add(i);
                                }
                              });
                            },
                            onTap: () {
                              if (multi) {
                                setSheetState(() {
                                  if (checked) {
                                    selectedIndices.remove(i);
                                  } else {
                                    selectedIndices.add(i);
                                  }
                                });
                              } else {
                                Navigator.pop(ctx);
                                _navigateTo(h.url);
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openUserAgentSheet() {
    const presets = [
      (name: 'Android', desc: 'Mobile Chrome (Android)'),
      (name: 'iPhone', desc: 'Mobile Safari (iOS)'),
      (name: 'Desktop', desc: 'Desktop Linux / Chrome'),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
              Text('User Agent',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ...presets.map((preset) {
                final active = _userAgent == preset.name;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    active ? Icons.check_circle_rounded : Icons.devices_outlined,
                    color: active ? p.accentBright : p.textSecondary,
                  ),
                  title: Text(active ? '${preset.name} (Active)' : preset.name,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      )),
                  subtitle: Text(preset.desc, style: TextStyle(color: p.textSecondary, fontSize: 12)),
                  onTap: () {
                    setState(() => _userAgent = preset.name);
                    NdmPrefs.setUserAgentPreset(preset.name);
                    _nativeSetUserAgent(preset.name, reload: true);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _openBrowserMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final maxH = MediaQuery.of(ctx).size.height * 0.85;
        return Container(
          constraints: BoxConstraints(maxHeight: maxH),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(NeoRadii.bottomSheetTop),
            ),
            border: Border.all(color: p.cardBorder),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              if (_activeTab.url.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.bookmark_add_outlined, color: p.accentBright),
                  title: const Text('Bookmark this page'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openEditBookmarkSheet();
                  },
                ),
              if (_activeTab.url.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.share_outlined, color: p.textPrimary),
                  title: const Text('Share current page'),
                  onTap: () {
                    Navigator.pop(ctx);
                    NdmAndroidBridge.shareText(_activeTab.url);
                  },
                ),
              ListTile(
                leading: Icon(Icons.history_rounded, color: p.textPrimary),
                title: const Text('History'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openHistorySheet();
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_sweep_outlined, color: p.statusError),
                title: const Text('Clear all browsing data'),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmClearBrowsingData();
                },
              ),
              ListTile(
                leading: Icon(Icons.devices_rounded, color: p.textPrimary),
                title: Text('User Agent ($_userAgent)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openUserAgentSheet();
                },
              ),
              SwitchListTile(
                secondary: Icon(Icons.shield_outlined,
                    color: _adBlockEnabled ? p.statusCompleted : p.textSecondary),
                title: const Text('AdBlock'),
                value: _adBlockEnabled,
                onChanged: (v) {
                  setState(() => _adBlockEnabled = v);
                  NdmPrefs.setBrowserAdBlock(v);
                  _nativeWebCh?.invokeMethod('setAdBlock', {'enabled': v});
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: Icon(Icons.tune_rounded, color: p.textSecondary),
                title: const Text('Manage AdBlock Lists'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onOpenAdBlock();
                },
              ),
            ],
            ),
          ),
        );
      },
    );
  }

  void _confirmClearBrowsingData() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all browsing data?'),
        content: const Text(
          'This clears browser history, cookies, cached files, and website data. '
          'Bookmarks and downloads stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await _nativeWebCh?.invokeMethod<void>('clearData');
              } catch (_) {}
              final cleared = await NdmAndroidBridge.clearBrowserData();
              if (!mounted) return;
              if (cleared) {
                setState(_history.clear);
                await NdmPrefs.saveHistory(_history);
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(cleared ? 'Browsing data cleared' : 'Could not clear browsing data'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
            child: const Text('Clear data'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final onHome = _activeTab.url.isEmpty;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleSystemBack();
      },
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: onHome ? _buildCustomBrowserHome(p) : _buildWebPreview(p),
            ),
            _buildBottomChrome(p),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomBrowserHome(NeoPalette p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
      children: [
        Center(
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF6D28D9), Color(0xFFF97316)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6D28D9).withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.public_rounded, color: Colors.white, size: 34),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'NDM Browser',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _urlCtrl,
          onSubmitted: _navigateTo,
          textInputAction: TextInputAction.search,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: 'Search Google or enter URL',
            prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
            suffixIcon: IconButton(
              icon: Icon(Icons.arrow_forward_rounded, color: p.accentBright),
              onPressed: () => _navigateTo(_urlCtrl.text),
            ),
            filled: true,
            fillColor: p.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(NeoRadii.pill),
              borderSide: BorderSide(color: p.cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(NeoRadii.pill),
              borderSide: BorderSide(color: p.cardBorder),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('QUICK ACCESS',
                style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7)),
            IconButton(
              tooltip: 'Add bookmark',
              onPressed: () => _openEditBookmarkSheet(),
              icon: Icon(Icons.add_circle_outline_rounded, color: p.accentBright),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          itemCount: _quickAccess.length + _bookmarks.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (ctx, i) {
            final isBuiltIn = i < _quickAccess.length;
            final bookmark = isBuiltIn ? null : _bookmarks[i - _quickAccess.length];
            final title = isBuiltIn ? _quickAccess[i].name : bookmark!.title;
            final icon = isBuiltIn ? _quickAccess[i].icon : Icons.bookmark_rounded;
            return NeoCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(8),
              onTap: () => _navigateTo(isBuiltIn ? _quickAccess[i].url : bookmark!.url),
              onLongPress: isBuiltIn
                  ? () => _openLinkContextMenu(_quickAccess[i].url, title: _quickAccess[i].name)
                  : () => _openEditBookmarkSheet(existing: bookmark),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: p.accentBright, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildWebPreview(NeoPalette p) {
    return Stack(
      children: [
        AndroidView(
          viewType: 'ndm/native_webview',
          creationParams: <String, dynamic>{
            'initialUrl': _activeTab.url,
            'adBlock': _adBlockEnabled,
            'userAgent': _userAgentValues[_userAgent] ?? _userAgentValues['Android'],
          },
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _onNativeViewCreated,
        ),
        if (_isLoading)
          Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(
              value: _loadProgress,
              minHeight: 3,
              backgroundColor: Colors.transparent,
              color: p.accent,
            ),
          ),
      ],
    );
  }

  // Bottom frosted pill chrome: Home | Tabs | Grabber | Menu (NO Back button!)
  Widget _buildBottomChrome(NeoPalette p) {
    final radius = BorderRadius.circular(NeoRadii.pill);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: radius,
                  border: Border.all(color: p.cardBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      _adBlockEnabled ? Icons.shield_rounded : Icons.public_rounded,
                      color: _adBlockEnabled ? p.statusCompleted : p.textSecondary,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        onSubmitted: _navigateTo,
                        style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: 'Search or enter URL',
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () {
                        if (_activeTab.url.isEmpty) {
                          _navigateTo(_urlCtrl.text);
                        } else {
                          _nativeReload();
                        }
                      },
                      icon: Icon(Icons.refresh_rounded, color: p.textSecondary, size: 19),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: radius,
                  border: Border.all(color: p.cardBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Home',
                      onPressed: () {
                        if (_activeTab.url.isEmpty) {
                          widget.onReturnHome();
                        } else {
                          _nativeWebCh = null;
                          setState(() {
                            _activeTab.url = '';
                            _activeTab.title = 'NDM Browser Home';
                            _urlCtrl.clear();
                          });
                          NdmPrefs.saveTabs(_tabs);
                        }
                      },
                      icon: Icon(Icons.home_outlined, color: p.textPrimary),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Tabs',
                      onPressed: _openTabsSheet,
                      icon: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: p.textPrimary, width: 1.5),
                        ),
                        child: Text(
                          '${_tabs.length}',
                          style: TextStyle(
                              color: p.textPrimary, fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Grabber',
                      onPressed: _openGrabberSheet,
                      icon: Badge(
                        label: Text(
                          '${_grabbedMedia.length}',
                          maxLines: 1,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                        ),
                        isLabelVisible: _grabbedMedia.isNotEmpty,
                        backgroundColor: p.accent,
                        textColor: p.onPrimary,
                        largeSize: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Icon(Icons.video_collection_outlined, color: p.accentBright),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Menu',
                      onPressed: _openBrowserMenu,
                      icon: Icon(Icons.more_horiz_rounded, color: p.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrabberSheet extends StatefulWidget {
  final List<DemoGrabbedMedia> mediaList;
  final ValueListenable<Map<String, _SniffedMediaDetails>> mediaDetails;
  final String pageUrl;
  final Future<void> Function() onRescan;
  final Future<int> Function() onYtDlpExtract;
  final VoidCallback onClear;
  final void Function(DemoGrabbedMedia media) onDownloadOne;
  final void Function(List<DemoGrabbedMedia> list) onDownloadBulk;

  const _GrabberSheet({
    required this.mediaList,
    required this.mediaDetails,
    required this.pageUrl,
    required this.onRescan,
    required this.onYtDlpExtract,
    required this.onClear,
    required this.onDownloadOne,
    required this.onDownloadBulk,
  });

  @override
  State<_GrabberSheet> createState() => _GrabberSheetState();
}

class _GrabberSheetState extends State<_GrabberSheet> {
  String _filter = 'All';
  bool _hideVideoOnly = false;
  bool _scanning = false;
  bool _ytRunning = false;
  String _ytStatus = '';
  bool _bulkMode = false;
  final Set<String> _selectedUrls = {};

  String _formatGrabberBytes(int bytes) {
    const mb = 1024 * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }

  List<DemoGrabbedMedia> get _items {
    final visible = widget.mediaList.where((m) {
      if (_hideVideoOnly && m.hasVideo && !m.hasAudio) return false;
      if (_filter == 'All') return true;
      return m.group == _filter;
    }).toList();
    int formatRank(DemoGrabbedMedia m) {
      final format = m.format.toLowerCase();
      if (format.contains('hls') || format.contains('m3u8')) return 0;
      if (format.contains('mp4') || format.contains('m4v')) return 1;
      if (format.contains('webm')) return 2;
      return 3;
    }
    int quality(DemoGrabbedMedia m) {
      final match = RegExp(r'(?:×|x)(\d{3,4})|(?:^|\D)(\d{3,4})p', caseSensitive: false)
          .firstMatch(m.quality);
      return int.tryParse(match?.group(1) ?? match?.group(2) ?? '') ?? 0;
    }
    visible.sort((a, b) {
      final byFormat = formatRank(a).compareTo(formatRank(b));
      if (byFormat != 0) return byFormat;
      final byFormatName = a.format.toLowerCase().compareTo(b.format.toLowerCase());
      if (byFormatName != 0) return byFormatName;
      final byQuality = quality(b).compareTo(quality(a));
      if (byQuality != 0) return byQuality;
      final bySize = b.sizeBytes.compareTo(a.sizeBytes);
      if (bySize != 0) return bySize;
      return a.codec.toLowerCase().compareTo(b.codec.toLowerCase());
    });
    return visible;
  }

  Future<void> _rescan() async {
    setState(() => _scanning = true);
    await widget.onRescan();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _extractYtDlp() async {
    if (_ytRunning) {
      await NdmAndroidBridge.cancelYtDlp();
      if (mounted) {
        setState(() {
          _ytRunning = false;
          _ytStatus = 'Cancelled';
        });
      }
      return;
    }
    setState(() {
      _ytRunning = true;
      _ytStatus = 'Extracting formats with yt-dlp…';
    });
    try {
      final count = await widget.onYtDlpExtract();
      if (mounted) {
        setState(() {
          _ytRunning = false;
          _ytStatus = 'yt-dlp found $count new format(s)';
        });
      }
    } catch (e) {
      if (mounted) {
        final message = e is PlatformException
            ? (e.message?.trim().isNotEmpty == true
                ? e.message!.trim()
                : 'yt-dlp extraction failed')
            : e.toString();
        setState(() {
          _ytRunning = false;
          _ytStatus = 'yt-dlp error: $message';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final items = _items;

    return Container(
      margin: const EdgeInsets.only(top: 90),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NeoRadii.bottomSheetTop),
        ),
        border: Border.all(color: p.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('Grabber',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              NeoBadge(label: '${items.length} FOUND', color: p.statusCompleted),
              const Spacer(),
              if (widget.mediaList.isNotEmpty)
                IconButton(
                  tooltip: 'Clear',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () {
                    widget.onClear();
                    setState(() => _selectedUrls.clear());
                  },
                  icon: Icon(Icons.delete_sweep_outlined, color: p.textSecondary),
                ),
              IconButton(
                tooltip: 'Rescan page',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: _scanning ? null : _rescan,
                icon: _scanning
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(Icons.refresh_rounded, color: p.textSecondary),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: p.textSecondary),
              ),
            ],
          ),
          // Filter chips (NO Sort)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...['All', 'Video', 'Audio', 'Streams', 'Files'].map((f) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  );
                }),
                FilterChip(
                  label: const Text('Hide video-only'),
                  selected: _hideVideoOnly,
                  onSelected: (v) => setState(() => _hideVideoOnly = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          NeoCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            borderRadius: 18,
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: p.statusAudio, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _ytStatus.isNotEmpty
                        ? _ytStatus
                        : (_scanning
                            ? 'Scanning DOM & HLS playlists…'
                            : 'Extract media formats with yt-dlp'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: widget.pageUrl.isEmpty ? null : _extractYtDlp,
                  child: Text(_ytRunning ? 'Cancel' : 'Extract'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Icon(Icons.video_library_outlined, size: 40, color: p.textSecondary),
                  const SizedBox(height: 10),
                  Text(
                    'No media detected on this page yet.',
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Play a video or open a direct file/HLS page, then tap Scan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final m = items[i];
                  final checked = _selectedUrls.contains(m.url);
                  final showFormatHeader = i == 0 ||
                      items[i - 1].format.toLowerCase() != m.format.toLowerCase();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showFormatHeader)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
                          child: Text(
                            m.format.toUpperCase(),
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      NeoCard(
                    borderRadius: 22,
                    padding: const EdgeInsets.all(12),
                    onTap: _bulkMode
                        ? () {
                            setState(() {
                              if (checked) {
                                _selectedUrls.remove(m.url);
                              } else {
                                _selectedUrls.add(m.url);
                              }
                            });
                          }
                        : null,
                    child: Row(
                      children: [
                        if (_bulkMode)
                          Checkbox(
                            value: checked,
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  _selectedUrls.add(m.url);
                                } else {
                                  _selectedUrls.remove(m.url);
                                }
                              });
                            },
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(m.format,
                              style: TextStyle(
                                  color: p.accentBright,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: p.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              const SizedBox(height: 3),
                              ValueListenableBuilder<Map<String, _SniffedMediaDetails>>(
                                valueListenable: widget.mediaDetails,
                                builder: (context, detailsByUrl, _) {
                                  final details = detailsByUrl[m.url];
                                  final size = details != null && details.sizeBytes > 0
                                      ? _formatGrabberBytes(details.sizeBytes)
                                      : m.sizeLabel;
                                  final duration = details?.durationSeconds ?? m.durationSeconds;
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${m.quality} • ${m.codec} • $size${m.partsCount > 0 ? ' • ${m.partsCount} segments' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: p.textSecondary, fontSize: 11),
                                      ),
                                      if (duration > 0)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Text(
                                            'Duration • ${(duration / 60).toStringAsFixed(2).padLeft(5, '0')} min',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: p.textSecondary, fontSize: 11),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  NeoBadge(
                                    label: m.streamBadge,
                                    color: m.autoMerge
                                        ? p.statusMerging
                                        : (!m.hasAudio && m.hasVideo
                                            ? p.statusError
                                            : p.accentBright),
                                  ),
                                  NeoBadge(
                                    label: m.source,
                                    color: m.source == 'HLS' ? p.statusAudio : p.statusCompleted,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (!_bulkMode)
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(shape: const StadiumBorder()),
                            onPressed: () {
                              widget.onDownloadOne(m);
                              Navigator.pop(context);
                            },
                            child: const Text('Get'),
                          ),
                      ],
                    ),
                      ),
                    ],
                  );
                },
              ),
            ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () {
                      setState(() {
                        _bulkMode = !_bulkMode;
                        if (_bulkMode && _selectedUrls.isEmpty) {
                          _selectedUrls.addAll(items.map((e) => e.url));
                        }
                      });
                    },
                    child: Text(_bulkMode ? 'Cancel Bulk' : 'Select Multiple'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () {
                      final chosen = _bulkMode
                          ? items.where((m) => _selectedUrls.contains(m.url)).toList()
                          : items;
                      if (chosen.isNotEmpty) {
                        widget.onDownloadBulk(chosen);
                      }
                      Navigator.pop(context);
                    },
                    child: Text(_bulkMode
                        ? 'Download (${_selectedUrls.length})'
                        : 'Download All'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
