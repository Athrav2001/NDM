import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/demo_models.dart';
import '../theme/neo_themes.dart';

class NdmStorage {
  NdmStorage._();

  static const _kOnboardingDone = 'ndm_onboarding_done';
  static const _kAutoTheme = 'ndm_auto_theme';
  static const _kManualPreset = 'ndm_manual_preset';
  static const _kPreferredDark = 'ndm_preferred_dark';
  static const _kDownloadsJson = 'ndm_downloads_json';
  static const _kDefaultFolder = 'ndm_default_folder';
  static const _kDefaultThreads = 'ndm_default_threads';

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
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

  /// Appends crash details to local-only `ndm_crash.log` (never uploaded).
  static Future<void> writeCrashLog(String entry) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/ndm_crash.log');
      final ts = DateTime.now().toIso8601String();
      await file.writeAsString(
        '[$ts]\n$entry\n---\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  static bool get isOnboardingDone => _prefs?.getBool(_kOnboardingDone) ?? false;
  static Future<void> setOnboardingDone(bool value) async {
    await _prefs?.setBool(_kOnboardingDone, value);
  }

  static bool get autoSystemTheme => _prefs?.getBool(_kAutoTheme) ?? true;
  static Future<void> setAutoSystemTheme(bool value) async {
    await _prefs?.setBool(_kAutoTheme, value);
  }

  static NeoThemePreset get manualPreset => _parsePreset(_prefs?.getString(_kManualPreset));
  static Future<void> setManualPreset(NeoThemePreset preset) async {
    await _prefs?.setString(_kManualPreset, preset.name);
  }

  static NeoThemePreset get preferredDarkPreset {
    final p = _parsePreset(_prefs?.getString(_kPreferredDark));
    return p == NeoThemePreset.daylightLight ? NeoThemePreset.violetGlass : p;
  }

  static Future<void> setPreferredDarkPreset(NeoThemePreset preset) async {
    await _prefs?.setString(_kPreferredDark, preset.name);
  }

  static String get defaultFolder =>
      _prefs?.getString(_kDefaultFolder) ?? '/storage/emulated/0/Download/NDM';
  static Future<void> setDefaultFolder(String folder) async {
    await _prefs?.setString(_kDefaultFolder, folder);
  }

  static int get defaultThreads => (_prefs?.getInt(_kDefaultThreads) ?? 8).clamp(1, 32);
  static Future<void> setDefaultThreads(int threads) async {
    await _prefs?.setInt(_kDefaultThreads, threads.clamp(1, 32));
  }

  static bool getBoolSetting(String key, bool fallback) => _prefs?.getBool(key) ?? fallback;
  static Future<void> setBoolSetting(String key, bool value) async {
    await _prefs?.setBool(key, value);
  }

  static double getDoubleSetting(String key, double fallback) =>
      _prefs?.getDouble(key) ?? fallback;
  static Future<void> setDoubleSetting(String key, double value) async {
    await _prefs?.setDouble(key, value);
  }

  static String getStringSetting(String key, String fallback) =>
      _prefs?.getString(key) ?? fallback;
  static Future<void> setStringSetting(String key, String value) async {
    await _prefs?.setString(key, value);
  }

  static bool get browserAdBlock => _prefs?.getBool('ndm_browser_adblock') ?? true;
  static Future<void> setBrowserAdBlock(bool v) async {
    await _prefs?.setBool('ndm_browser_adblock', v);
  }

  static String get userAgentPreset => _prefs?.getString('ndm_user_agent') ?? 'Android';
  static Future<void> setUserAgentPreset(String v) async {
    await _prefs?.setString('ndm_user_agent', v);
  }

  static List<DemoBookmark> loadBookmarks() {
    final raw = _prefs?.getString('ndm_bookmarks_json');
    if (raw == null || raw.isEmpty) return buildInitialBookmarks();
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
      return buildInitialBookmarks();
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
            .take(100)
            .map((h) => {'title': h.title, 'url': h.url, 'timeLabel': h.timeLabel})
            .toList(),
      ),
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
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        final statusName = m['status'] as String? ?? 'paused';
        final status = DownloadStatus.values.firstWhere(
          (s) => s.name == statusName,
          orElse: () => DownloadStatus.paused,
        );
        final catName = m['category'] as String? ?? 'general';
        final category = MediaCategory.values.firstWhere(
          (c) => c.name == catName,
          orElse: () => MediaCategory.general,
        );
        return DemoDownload(
          id: m['id'] as int? ?? 0,
          name: m['name'] as String? ?? 'download',
          url: m['url'] as String? ?? '',
          kind: m['kind'] as String? ?? 'HTTP',
          status: status == DownloadStatus.downloading ? DownloadStatus.paused : status,
          category: category,
          queueName: m['queueName'] as String? ?? 'Default',
          progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
          sizeBytes: m['sizeBytes'] as int? ?? 0,
          downloadedLabel: m['downloadedLabel'] as String? ?? '0 B',
          totalLabel: m['totalLabel'] as String? ?? '—',
          speedLabel: status == DownloadStatus.completed ? 'Done' : 'Paused',
          etaLabel: '—',
          resumeSupport: m['resumeSupport'] as String? ?? 'Yes',
          threads: (m['threads'] as int? ?? 8).clamp(1, 32),
          folder: m['folder'] as String? ?? '/storage/emulated/0/Download/NDM',
          errorDetails: m['errorDetails'] as String?,
          parts: const [],
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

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
                'queueName': d.queueName,
                'progress': d.progress,
                'sizeBytes': d.sizeBytes,
                'downloadedLabel': d.downloadedLabel,
                'totalLabel': d.totalLabel,
                'resumeSupport': d.resumeSupport,
                'threads': d.threads,
                'folder': d.folder,
                'errorDetails': d.errorDetails,
              })
          .toList(),
    );
    await _prefs?.setString(_kDownloadsJson, encoded);
  }
}
