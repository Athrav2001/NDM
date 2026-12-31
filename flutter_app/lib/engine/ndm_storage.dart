import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/proxy_config_dialog.dart';
import 'ndm_ffi.dart';

class StoredCategoryRule {
  String name;
  int iconIndex;
  String fileTypes;
  String urlPatterns;
  String defaultFolder;

  StoredCategoryRule({
    required this.name,
    required this.iconIndex,
    required this.fileTypes,
    this.urlPatterns = '',
    required this.defaultFolder,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'iconIndex': iconIndex,
        'fileTypes': fileTypes,
        'urlPatterns': urlPatterns,
        'defaultFolder': defaultFolder,
      };

  factory StoredCategoryRule.fromJson(Map<String, dynamic> m) => StoredCategoryRule(
        name: m['name'] as String? ?? 'General',
        iconIndex: m['iconIndex'] as int? ?? 27,
        fileTypes: m['fileTypes'] as String? ?? '',
        urlPatterns: m['urlPatterns'] as String? ?? '',
        defaultFolder: m['defaultFolder'] as String? ?? '/storage/emulated/0/Download/NDM',
      );
}

List<StoredCategoryRule> buildDefaultStoredCategories() => [
      StoredCategoryRule(
        name: 'Compressed',
        iconIndex: 2,
        fileTypes: 'zip rar 7z tar gz bz2 xz',
        defaultFolder: '/storage/emulated/0/Download/NDM/Compressed',
      ),
      StoredCategoryRule(
        name: 'Programs',
        iconIndex: 3,
        fileTypes: 'apk xapk exe msi dmg deb rpm',
        defaultFolder: '/storage/emulated/0/Download/NDM/Programs',
      ),
      StoredCategoryRule(
        name: 'Videos',
        iconIndex: 0,
        fileTypes: 'mp4 mkv webm mov avi flv m4v m3u8 mpd',
        defaultFolder: '/storage/emulated/0/Download/NDM/Videos',
      ),
      StoredCategoryRule(
        name: 'Music',
        iconIndex: 1,
        fileTypes: 'mp3 m4a aac flac wav ogg opus',
        defaultFolder: '/storage/emulated/0/Download/NDM/Music',
      ),
      StoredCategoryRule(
        name: 'Pictures',
        iconIndex: 4,
        fileTypes: 'jpg jpeg png webp gif svg bmp',
        defaultFolder: '/storage/emulated/0/Download/NDM/Pictures',
      ),
      StoredCategoryRule(
        name: 'Documents',
        iconIndex: 5,
        fileTypes: 'pdf doc docx xls xlsx ppt pptx epub txt csv',
        defaultFolder: '/storage/emulated/0/Download/NDM/Documents',
      ),
    ];

class NdmStorage {
  NdmStorage._();

  static const _kOnboardingDone = 'ndm_onboarding_done';
  static const _kAutoTheme = 'ndm_auto_theme';
  static const _kManualPreset = 'ndm_manual_preset';
  static const _kPreferredDark = 'ndm_preferred_dark';
  static const _kDownloadsJson = 'ndm_downloads_json';
  static const _kDefaultFolder = 'ndm_default_folder';
  static const _kDefaultThreads = 'ndm_default_threads';
  static const _kRecentFolders = 'ndm_recent_folders';
  static const _kCategoriesJson = 'ndm_categories_json';
  static const _kAdBlockListsJson = 'ndm_adblock_lists_json';
  static const _kProxyJson = 'ndm_proxy_json';
  static const _kTabsJson = 'ndm_browser_tabs_json';

  static SharedPreferences? _prefs;
  static String? _appDocsPath;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
    try {
      final dir = await getApplicationDocumentsDirectory();
      _appDocsPath = dir.path;
    } catch (_) {}
    _installLocalCrashLogger();
  }

  static void _installLocalCrashLogger() {
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      writeCrashLog('FlutterError: ${details.exceptionAsString()}\n${details.stack ?? ""}');
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      writeCrashLog('PlatformError: $error\n$stack');
      return false;
    };
  }

  static Future<void> writeCrashLog(String entry) async {
    try {
      final base = _appDocsPath ?? (await getApplicationDocumentsDirectory()).path;
      final file = File('$base/ndm_crash.log');
      final ts = DateTime.now().toIso8601String();
      await file.writeAsString(
        '[$ts]\n$entry\n---\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  // AdBlock cached rules file (per source name hash)
  static File? _adBlockCacheFile(String url) {
    if (_appDocsPath == null) return null;
    final key = url.hashCode.toUnsigned(32).toRadixString(16);
    return File('$_appDocsPath/adblock_$key.txt');
  }

  static Future<void> saveAdBlockRuleCache(String url, String rulesText) async {
    final f = _adBlockCacheFile(url);
    if (f == null) return;
    try {
      await f.writeAsString(rulesText, flush: true);
    } catch (_) {}
  }

  static Future<String?> loadAdBlockRuleCache(String url) async {
    final f = _adBlockCacheFile(url);
    if (f == null) return null;
    try {
      if (await f.exists()) return await f.readAsString();
    } catch (_) {}
    return null;
  }

  static Future<void> deleteAdBlockRuleCache(String url) async {
    final f = _adBlockCacheFile(url);
    if (f == null) return;
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static bool get isOnboardingDone => _prefs?.getBool(_kOnboardingDone) ?? false;
  static Future<void> setOnboardingDone(bool value) async =>
      await _prefs?.setBool(_kOnboardingDone, value);

  static bool get autoSystemTheme => _prefs?.getBool(_kAutoTheme) ?? true;
  static Future<void> setAutoSystemTheme(bool value) async =>
      await _prefs?.setBool(_kAutoTheme, value);

  static NeoThemePreset get manualPreset => _parsePreset(_prefs?.getString(_kManualPreset));
  static Future<void> setManualPreset(NeoThemePreset preset) async =>
      await _prefs?.setString(_kManualPreset, preset.name);

  static NeoThemePreset get preferredDarkPreset {
    final p = _parsePreset(_prefs?.getString(_kPreferredDark));
    return p == NeoThemePreset.daylightLight ? NeoThemePreset.violetGlass : p;
  }

  static Future<void> setPreferredDarkPreset(NeoThemePreset preset) async =>
      await _prefs?.setString(_kPreferredDark, preset.name);

  static String get defaultFolder =>
      _prefs?.getString(_kDefaultFolder) ?? '/storage/emulated/0/Download/NDM';
  static Future<void> setDefaultFolder(String folder) async =>
      await _prefs?.setString(_kDefaultFolder, folder);

  static int get defaultThreads => (_prefs?.getInt(_kDefaultThreads) ?? 8).clamp(1, 32);
  static Future<void> setDefaultThreads(int threads) async =>
      await _prefs?.setInt(_kDefaultThreads, threads.clamp(1, 32));

  static bool get useCategoryByDefault => getBoolSetting('ndm_use_cat', true);
  static bool get autoStartOnBoot => getBoolSetting('ndm_autostart', true);
  static bool get autoShowProgressSheet => getBoolSetting('ndm_auto_prog', true);
  static bool get showFinishWindow => getBoolSetting('ndm_show_finish', true);
  static int get globalSpeedLimitKb => getDoubleSetting('ndm_speed_limit', 0).round();
  static int get maxConcurrentDownloads => getDoubleSetting('ndm_max_conc', 3).round();
  static int get maxDownloadRetries => getDoubleSetting('ndm_max_retries', 5).round();
  static bool get dynamicPartSplitting => getBoolSetting('ndm_dyn_parts', true);
  static bool get adBlockAutoUpdate => getBoolSetting('ndm_adblock_auto', true);
  static bool get ignoreSslCertificates => getBoolSetting('ndm_ignore_ssl', false);
  static bool get useServerLastModified => getBoolSetting('ndm_last_mod', true);
  static bool get trackDeletedFiles => getBoolSetting('ndm_track_del', true);
  static bool get appendPartExtension => getBoolSetting('ndm_part_ext', true);
  static bool get deletePartialOnCancel => getBoolSetting('ndm_del_part', true);
  static bool get sparseFileAllocation => getBoolSetting('ndm_sparse', true);
  static bool get browserIconInLauncher => getBoolSetting('ndm_browser_icon', true);
  static bool get browserAdBlock => _prefs?.getBool('ndm_browser_adblock') ?? true;
  static Future<void> setBrowserAdBlock(bool v) async =>
      await _prefs?.setBool('ndm_browser_adblock', v);

  static String get userAgentPreset => _prefs?.getString('ndm_user_agent') ?? 'Android';
  static Future<void> setUserAgentPreset(String v) async =>
      await _prefs?.setString('ndm_user_agent', v);

  static bool getBoolSetting(String key, bool fallback) => _prefs?.getBool(key) ?? fallback;
  static Future<void> setBoolSetting(String key, bool value) async =>
      await _prefs?.setBool(key, value);

  static double getDoubleSetting(String key, double fallback) =>
      _prefs?.getDouble(key) ?? fallback;
  static Future<void> setDoubleSetting(String key, double value) async =>
      await _prefs?.setDouble(key, value);

  static String getStringSetting(String key, String fallback) =>
      _prefs?.getString(key) ?? fallback;
  static Future<void> setStringSetting(String key, String value) async =>
      await _prefs?.setString(key, value);

  static List<String> loadRecentFolders() {
    final saved = _prefs?.getStringList(_kRecentFolders);
    if (saved == null || saved.isEmpty) {
      return [defaultFolder, '/storage/emulated/0/Download'];
    }
    return saved;
  }

  static Future<void> saveRecentFolders(List<String> folders) async =>
      await _prefs?.setStringList(_kRecentFolders, folders.take(10).toList());

  static ProxyConfigResult loadProxyConfig() {
    final raw = _prefs?.getString(_kProxyJson);
    if (raw == null || raw.isEmpty) return const ProxyConfigResult(mode: 'Direct');
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return ProxyConfigResult(
        mode: m['mode'] as String? ?? 'Direct',
        type: m['type'] as String? ?? 'HTTP',
        host: m['host'] as String? ?? '',
        port: m['port'] as String? ?? '',
        username: m['username'] as String? ?? '',
        password: m['password'] as String? ?? '',
        excludePatterns: m['excludePatterns'] as String? ?? '',
      );
    } catch (_) {
      return const ProxyConfigResult(mode: 'Direct');
    }
  }

  static Future<void> saveProxyConfig(ProxyConfigResult cfg) async {
    await _prefs?.setString(
      _kProxyJson,
      jsonEncode({
        'mode': cfg.mode,
        'type': cfg.type,
        'host': cfg.host,
        'port': cfg.port,
        'username': cfg.username,
        'password': cfg.password,
        'excludePatterns': cfg.excludePatterns,
      }),
    );
  }

  static List<StoredCategoryRule> loadCategories() {
    final raw = _prefs?.getString(_kCategoriesJson);
    if (raw == null || raw.isEmpty) return buildDefaultStoredCategories();
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => StoredCategoryRule.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return buildDefaultStoredCategories();
    }
  }

  static Future<void> saveCategories(List<StoredCategoryRule> items) async {
    await _prefs?.setString(
      _kCategoriesJson,
      jsonEncode(items.map((c) => c.toJson()).toList()),
    );
  }

  static String buildCategoryExtMapLines() {
    final cats = loadCategories();
    return cats.map((c) {
      final combined = '${c.fileTypes} ${c.urlPatterns}'.trim();
      return '${c.name}=$combined';
    }).join('\n');
  }

  static StoredCategoryRule? findCategoryByName(String name) {
    final lower = name.toLowerCase();
    for (final c in loadCategories()) {
      if (c.name.toLowerCase() == lower) return c;
    }
    return null;
  }

  static List<DemoAdBlockList> loadAdBlockLists() {
    final raw = _prefs?.getString(_kAdBlockListsJson);
    if (raw == null || raw.isEmpty) return buildDefaultAdBlockLists();
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => DemoAdBlockList.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return buildDefaultAdBlockLists();
    }
  }

  static Future<void> saveAdBlockLists(List<DemoAdBlockList> items) async {
    await _prefs?.setString(
      _kAdBlockListsJson,
      jsonEncode(items.map((l) => l.toJson()).toList()),
    );
  }

  static List<DemoBookmark> loadBookmarks() {
    final raw = _prefs?.getString('ndm_bookmarks_json');
    if (raw == null || raw.isEmpty) return buildDefaultBookmarks();
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        return DemoBookmark(
          title: m['title'] as String? ?? 'Bookmark',
          url: m['url'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      return buildDefaultBookmarks();
    }
  }

  static Future<void> saveBookmarks(List<DemoBookmark> items) async {
    await _prefs?.setString(
      'ndm_bookmarks_json',
      jsonEncode(items.map((b) => {'title': b.title, 'url': b.url}).toList()),
    );
  }

  static List<DemoHistoryEntry> loadHistory() {
    final raw = _prefs?.getString('ndm_history_json');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        return DemoHistoryEntry(
          title: m['title'] as String? ?? '',
          url: m['url'] as String? ?? '',
          timeLabel: m['timeLabel'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveHistory(List<DemoHistoryEntry> items) async {
    await _prefs?.setString(
      'ndm_history_json',
      jsonEncode(
        items
            .take(150)
            .map((h) => {'title': h.title, 'url': h.url, 'timeLabel': h.timeLabel})
            .toList(),
      ),
    );
  }

  static List<DemoBrowserTab> loadTabs() {
    final raw = _prefs?.getString(_kTabsJson);
    if (raw == null || raw.isEmpty) {
      return [DemoBrowserTab(id: 1, title: 'NDM Browser Home', url: '')];
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final tabs = list.map((e) {
        final m = e as Map<String, dynamic>;
        return DemoBrowserTab(
          id: m['id'] as int? ?? 1,
          title: m['title'] as String? ?? 'NDM Browser Home',
          url: m['url'] as String? ?? '',
        );
      }).toList();
      return tabs.isEmpty
          ? [DemoBrowserTab(id: 1, title: 'NDM Browser Home', url: '')]
          : tabs;
    } catch (_) {
      return [DemoBrowserTab(id: 1, title: 'NDM Browser Home', url: '')];
    }
  }

  static Future<void> saveTabs(List<DemoBrowserTab> tabs) async {
    await _prefs?.setString(
      _kTabsJson,
      jsonEncode(tabs.map((t) => {'id': t.id, 'title': t.title, 'url': t.url}).toList()),
    );
  }

  static NeoThemePreset _parsePreset(String? raw) {
    for (final p in NeoThemePreset.values) {
      if (p.name == raw) return p;
    }
    return NeoThemePreset.violetGlass;
  }

  static List<DemoDownload> loadDownloads() {
    final raw = _prefs?.getString(_kDownloadsJson);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        final statusName = m['status'] as String? ?? 'paused';
        final parsed = DownloadStatus.values.firstWhere(
          (s) => s.name == statusName,
          orElse: () => DownloadStatus.paused,
        );
        final status = (parsed == DownloadStatus.downloading ||
                parsed == DownloadStatus.audio ||
                parsed == DownloadStatus.merging ||
                parsed == DownloadStatus.retrying)
            ? DownloadStatus.paused
            : parsed;
        final catName = m['category'] as String? ?? 'general';
        final category = MediaCategory.values.firstWhere(
          (c) => c.name == catName,
          orElse: () => MediaCategory.general,
        );
        final rawParts = (m['parts'] as List<dynamic>?) ?? const [];
        return DemoDownload(
          id: m['id'] as int? ?? 0,
          name: m['name'] as String? ?? 'download',
          url: m['url'] as String? ?? '',
          kind: m['kind'] as String? ?? 'HTTP',
          status: status,
          category: category,
          categoryLabel: m['categoryLabel'] as String? ?? 'General',
          queueName: m['queueName'] as String? ?? 'Default',
          progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
          sizeBytes: m['sizeBytes'] as int? ?? 0,
          downloadedLabel: m['downloadedLabel'] as String? ?? '0 B',
          totalLabel: m['totalLabel'] as String? ?? '—',
          speedLabel: status == DownloadStatus.completed ? 'Done' : 'Paused',
          etaLabel: '—',
          resumeSupport: m['resumeSupport'] as String? ?? 'Yes',
          threads: (m['threads'] as int? ?? 8).clamp(1, 32),
          folder: m['folder'] as String? ?? defaultFolder,
          errorDetails: m['errorDetails'] as String?,
          speedLimitKb: m['speedLimitKb'] as int? ?? 0,
          headersRaw: m['headersRaw'] as String? ?? '',
          userAgent: m['userAgent'] as String? ?? '',
          referer: m['referer'] as String? ?? '',
          username: m['username'] as String? ?? '',
          password: m['password'] as String? ?? '',
          checksumAlgorithm: m['checksumAlgorithm'] as String? ?? 'SHA-256',
          expectedChecksum: m['expectedChecksum'] as String? ?? '',
          calculatedChecksum: m['calculatedChecksum'] as String? ?? '',
          onCompletion: m['onCompletion'] as String? ?? 'Do Nothing',
          duplicateStrategy: m['duplicateStrategy'] as int? ?? 0,
          useFfmpegMp4Conversion: m['useFfmpegMp4Conversion'] as bool? ?? true,
          isMissingOnDisk: () {
            final saved = m['isMissingOnDisk'] as bool? ?? false;
            final statusName = m['status'] as String? ?? 'paused';
            if (statusName == 'completed') {
              final folder = m['folder'] as String? ?? '/storage/emulated/0/Download/NDM';
              final name = m['name'] as String? ?? 'download';
              return !NdmFfi.fileExistsOnDisk('$folder/$name');
            }
            return saved;
          }(),
          etag: m['etag'] as String? ?? '',
          lastModified: m['lastModified'] as String? ?? '',
          pairedAudioUrl: m['pairedAudioUrl'] as String? ?? '',
          pairedAudioExt: m['pairedAudioExt'] as String? ?? 'm4a',
          pairedAudioHeaders: m['pairedAudioHeaders'] as String? ?? '',
          parts: rawParts
              .map((p) => DemoPart.fromJson(p as Map<String, dynamic>))
              .toList(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static int get searchEngineId => _prefs?.getInt('ndm_search_engine_id') ?? 0;
  static Future<void> setSearchEngineId(int v) async =>
      await _prefs?.setInt('ndm_search_engine_id', v.clamp(0, 4));

  static Future<void> saveDownloads(List<DemoDownload> items) async {
    final encoded = jsonEncode(
      items
          .map((d) => {
                'id': d.id,
                'name': d.name,
                'url': d.url,
                'kind': d.kind,
                'status': d.status.name,
                'category': d.category.name,
                'categoryLabel': d.categoryLabel,
                'queueName': d.queueName,
                'progress': d.progress,
                'sizeBytes': d.sizeBytes,
                'downloadedLabel': d.downloadedLabel,
                'totalLabel': d.totalLabel,
                'resumeSupport': d.resumeSupport,
                'threads': d.threads,
                'folder': d.folder,
                'errorDetails': d.errorDetails,
                'speedLimitKb': d.speedLimitKb,
                'headersRaw': d.headersRaw,
                'userAgent': d.userAgent,
                'referer': d.referer,
                'username': d.username,
                'password': d.password,
                'checksumAlgorithm': d.checksumAlgorithm,
                'expectedChecksum': d.expectedChecksum,
                'calculatedChecksum': d.calculatedChecksum,
                'onCompletion': d.onCompletion,
                'duplicateStrategy': d.duplicateStrategy,
                'useFfmpegMp4Conversion': d.useFfmpegMp4Conversion,
                'isMissingOnDisk': d.isMissingOnDisk,
                'etag': d.etag,
                'lastModified': d.lastModified,
                'pairedAudioUrl': d.pairedAudioUrl,
                'pairedAudioExt': d.pairedAudioExt,
                'pairedAudioHeaders': d.pairedAudioHeaders,
                'parts': d.parts.map((p) => p.toJson()).toList(),
              })
          .toList(),
    );
    await _prefs?.setString(_kDownloadsJson, encoded);
  }
}
