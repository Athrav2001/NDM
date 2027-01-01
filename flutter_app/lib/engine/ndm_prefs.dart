import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/demo_models.dart';
import '../theme/neo_themes.dart';

class StoredCategoryRule {
  String name;
  int iconIndex;
  String fileTypes;
  String urlPatterns;
  String defaultFolder;

  StoredCategoryRule({
    required this.name,
    this.iconIndex = 0,
    this.fileTypes = '',
    this.urlPatterns = '',
    this.defaultFolder = '/storage/emulated/0/Download/NDM',
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'iconIndex': iconIndex,
        'fileTypes': fileTypes,
        'urlPatterns': urlPatterns,
        'defaultFolder': defaultFolder,
      };

  factory StoredCategoryRule.fromJson(Map<String, dynamic> j) =>
      StoredCategoryRule(
        name: (j['name'] ?? 'General').toString(),
        iconIndex: (j['iconIndex'] as num?)?.toInt() ?? 0,
        fileTypes: (j['fileTypes'] ?? '').toString(),
        urlPatterns: (j['urlPatterns'] ?? '').toString(),
        defaultFolder: (j['defaultFolder'] ??
                '/storage/emulated/0/Download/NDM')
            .toString(),
      );
}

/// Thin UI-only preferences store backed by SharedPreferences.
/// Zero download loops, zero HTTP transport, and zero file I/O engine logic.
class NdmPrefs {
  NdmPrefs._();

  static SharedPreferences? _prefs;
  static const String _kDefaultDir = '/storage/emulated/0/Download/NDM';

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static bool getBoolSetting(String key, bool fallback) =>
      _prefs?.getBool(key) ?? fallback;
  static Future<void> setBoolSetting(String key, bool value) async =>
      _prefs?.setBool(key, value);

  static double getDoubleSetting(String key, double fallback) =>
      _prefs?.getDouble(key) ?? fallback;
  static Future<void> setDoubleSetting(String key, double value) async =>
      _prefs?.setDouble(key, value);

  static String getStringSetting(String key, String fallback) =>
      _prefs?.getString(key) ?? fallback;
  static Future<void> setStringSetting(String key, String value) async =>
      _prefs?.setString(key, value);

  // Onboarding & Theme
  static bool get isOnboardingDone => getBoolSetting('ndm_onboarding_done', false);
  static Future<void> setOnboardingDone(bool v) =>
      setBoolSetting('ndm_onboarding_done', v);

  static bool get autoSystemTheme => getBoolSetting('ndm_auto_theme', true);
  static Future<void> setAutoSystemTheme(bool v) =>
      setBoolSetting('ndm_auto_theme', v);

  static NeoThemePreset get manualPreset {
    final idx = _prefs?.getInt('ndm_manual_preset') ?? 0;
    return NeoThemePreset.values[idx.clamp(0, NeoThemePreset.values.length - 1)];
  }

  static Future<void> setManualPreset(NeoThemePreset p) async =>
      _prefs?.setInt('ndm_manual_preset', p.index);

  static NeoThemePreset get preferredDarkPreset {
    final idx = _prefs?.getInt('ndm_dark_preset') ?? 0;
    return NeoThemePreset.values[idx.clamp(0, NeoThemePreset.values.length - 1)];
  }

  static Future<void> setPreferredDarkPreset(NeoThemePreset p) async =>
      _prefs?.setInt('ndm_dark_preset', p.index);

  // Download UI settings
  static String get defaultFolder =>
      getStringSetting('ndm_default_folder', _kDefaultDir);
  static Future<void> setDefaultFolder(String v) =>
      setStringSetting('ndm_default_folder', v);

  static bool get useCategoryByDefault => getBoolSetting('ndm_use_cat', true);
  static bool get autoStartOnBoot => getBoolSetting('ndm_autostart', false);
  static bool get autoShowProgressSheet => getBoolSetting('ndm_auto_prog', true);
  static bool get showFinishWindow => getBoolSetting('ndm_show_finish', true);
  static int get globalSpeedLimitKb =>
      getDoubleSetting('ndm_speed_limit', 0).round();
  static int get defaultThreads => _prefs?.getInt('ndm_default_threads') ?? 8;
  static Future<void> setDefaultThreads(int v) async =>
      _prefs?.setInt('ndm_default_threads', v.clamp(1, 32));
  static int get maxConcurrentDownloads =>
      getDoubleSetting('ndm_max_conc', 3).round().clamp(1, 10);
  static int get maxDownloadRetries =>
      getDoubleSetting('ndm_max_retries', 5).round().clamp(0, 20);
  static bool get dynamicPartSplitting => getBoolSetting('ndm_dyn_parts', true);
  static bool get adBlockAutoUpdate => getBoolSetting('ndm_adblock_auto', true);
  static bool get browserAdBlock => getBoolSetting('ndm_browser_adblock', true);
  static Future<void> setBrowserAdBlock(bool v) =>
      setBoolSetting('ndm_browser_adblock', v);
  static String get userAgentPreset =>
      getStringSetting('ndm_ua_preset', 'Android');
  static Future<void> setUserAgentPreset(String v) =>
      setStringSetting('ndm_ua_preset', v);
  static int get searchEngineId => 1; // Google is the fixed browser search engine.
  static bool get ignoreSslCertificates =>
      getBoolSetting('ndm_ignore_ssl', false);
  static bool get useServerLastModified =>
      getBoolSetting('ndm_last_mod', false);
  static bool get trackDeletedFiles => getBoolSetting('ndm_track_del', true);
  static bool get appendPartExtension => getBoolSetting('ndm_part_ext', true);
  static bool get deletePartialOnCancel => getBoolSetting('ndm_del_part', true);
  static bool get sparseFileAllocation => getBoolSetting('ndm_sparse', false);
  static bool get browserIconInLauncher =>
      getBoolSetting('ndm_browser_icon', true);

  // Recent folders
  static List<String> loadRecentFolders() {
    return _prefs?.getStringList('ndm_recent_folders') ?? [defaultFolder];
  }

  static Future<void> saveRecentFolders(List<String> folders) async =>
      _prefs?.setStringList('ndm_recent_folders', folders.take(10).toList());

  // Categories
  static List<StoredCategoryRule> loadCategories() {
    final raw = _prefs?.getString('ndm_categories_json');
    if (raw == null || raw.isEmpty) return _defaultCategories();
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => StoredCategoryRule.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return list.isEmpty ? _defaultCategories() : list;
    } catch (_) {
      return _defaultCategories();
    }
  }

  static Future<void> saveCategories(List<StoredCategoryRule> rules) async {
    await _prefs?.setString(
      'ndm_categories_json',
      jsonEncode(rules.map((e) => e.toJson()).toList()),
    );
  }

  static StoredCategoryRule? findCategoryByName(String name) {
    final low = name.trim().toLowerCase();
    for (final c in loadCategories()) {
      if (c.name.trim().toLowerCase() == low) return c;
    }
    return null;
  }

  static String buildCategoryExtMapLines() {
    final sb = StringBuffer();
    for (final c in loadCategories()) {
      if (c.fileTypes.trim().isNotEmpty) {
        sb.writeln('${c.name}\t${c.fileTypes}');
      }
    }
    return sb.toString();
  }

  static List<StoredCategoryRule> _defaultCategories() => [
        StoredCategoryRule(
          name: 'Video',
          iconIndex: 0,
          fileTypes: 'mp4,mkv,webm,avi,mov,flv,m4v,ts,m3u8',
          defaultFolder: '$_kDefaultDir/Video',
        ),
        StoredCategoryRule(
          name: 'Music',
          iconIndex: 1,
          fileTypes: 'mp3,m4a,aac,flac,ogg,wav,opus',
          defaultFolder: '$_kDefaultDir/Music',
        ),
        StoredCategoryRule(
          name: 'Documents',
          iconIndex: 2,
          fileTypes: 'pdf,doc,docx,xls,xlsx,ppt,pptx,txt,epub',
          defaultFolder: '$_kDefaultDir/Documents',
        ),
        StoredCategoryRule(
          name: 'Compressed',
          iconIndex: 3,
          fileTypes: 'zip,rar,7z,tar,gz,bz2,xz',
          defaultFolder: '$_kDefaultDir/Compressed',
        ),
        StoredCategoryRule(
          name: 'Programs',
          iconIndex: 4,
          fileTypes: 'apk,apks,xapk,exe,msi,dmg,deb,rpm',
          defaultFolder: '$_kDefaultDir/Programs',
        ),
        StoredCategoryRule(
          name: 'General',
          iconIndex: 5,
          fileTypes: '',
          defaultFolder: _kDefaultDir,
        ),
      ];

  // Browser Tabs / Bookmarks / History (UI session state)
  static List<DemoBrowserTab> loadTabs() {
    final raw = _prefs?.getString('ndm_browser_tabs');
    if (raw == null || raw.isEmpty) {
      return [DemoBrowserTab(id: 1, title: 'New Tab', url: 'about:blank')];
    }
    try {
      final list = (jsonDecode(raw) as List).map((e) {
        final m = Map<String, dynamic>.from(e);
        return DemoBrowserTab(
          id: (m['id'] as num?)?.toInt() ?? 1,
          title: (m['title'] ?? 'New Tab').toString(),
          url: (m['url'] ?? 'about:blank').toString(),
        );
      }).toList();
      return list.isEmpty
          ? [DemoBrowserTab(id: 1, title: 'New Tab', url: 'about:blank')]
          : list;
    } catch (_) {
      return [DemoBrowserTab(id: 1, title: 'New Tab', url: 'about:blank')];
    }
  }

  static Future<void> saveTabs(List<DemoBrowserTab> tabs) async {
    await _prefs?.setString(
      'ndm_browser_tabs',
      jsonEncode(
          tabs.map((t) => {'id': t.id, 'title': t.title, 'url': t.url}).toList()),
    );
  }

  static List<DemoBookmark> loadBookmarks() {
    final raw = _prefs?.getString('ndm_bookmarks');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).map((e) {
        final m = Map<String, dynamic>.from(e);
        return DemoBookmark(
          title: (m['title'] ?? '').toString(),
          url: (m['url'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveBookmarks(List<DemoBookmark> list) async {
    await _prefs?.setString(
      'ndm_bookmarks',
      jsonEncode(list.map((b) => {'title': b.title, 'url': b.url}).toList()),
    );
  }

  static List<DemoHistoryEntry> loadHistory() {
    final raw = _prefs?.getString('ndm_history');
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List).map((e) {
        final m = Map<String, dynamic>.from(e);
        return DemoHistoryEntry(
          title: (m['title'] ?? '').toString(),
          url: (m['url'] ?? '').toString(),
          timeLabel: (m['timeLabel'] ?? '').toString(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveHistory(List<DemoHistoryEntry> list) async {
    await _prefs?.setString(
      'ndm_history',
      jsonEncode(list
          .take(200)
          .map((h) => {'title': h.title, 'url': h.url, 'timeLabel': h.timeLabel})
          .toList()),
    );
  }

  // AdBlock list metadata & rule cache (string prefs)
  static List<DemoAdBlockList> loadAdBlockLists() {
    final raw = _prefs?.getString('ndm_adblock_lists');
    if (raw == null || raw.isEmpty) return buildDefaultAdBlockLists();
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => DemoAdBlockList.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return list.isEmpty ? buildDefaultAdBlockLists() : list;
    } catch (_) {
      return buildDefaultAdBlockLists();
    }
  }

  static Future<void> saveAdBlockLists(List<DemoAdBlockList> list) async {
    await _prefs?.setString(
      'ndm_adblock_lists',
      jsonEncode(list.map((l) => l.toJson()).toList()),
    );
  }

  static String _cacheKey(String url) => 'ndm_ab_cache_${url.hashCode}';

  static Future<String?> loadAdBlockRuleCache(String url) async =>
      _prefs?.getString(_cacheKey(url));

  static Future<void> saveAdBlockRuleCache(String url, String text) async =>
      _prefs?.setString(_cacheKey(url), text);

  static Future<void> deleteAdBlockRuleCache(String url) async =>
      _prefs?.remove(_cacheKey(url));
}

List<StoredCategoryRule> buildDefaultStoredCategories() =>
    NdmPrefs._defaultCategories();
