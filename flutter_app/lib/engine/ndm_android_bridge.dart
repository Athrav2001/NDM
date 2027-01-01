import 'package:flutter/services.dart';

/// Minimal Kotlin/Android OS glue via MethodChannel `com.neo.ndm/android`.
/// Handles only OS-level APIs that C++ cannot call directly.
class NdmAndroidBridge {
  NdmAndroidBridge._();

  static const MethodChannel _ch = MethodChannel('com.neo.ndm/android');
  static final Map<String, void Function(double, String)> _ytDlpProgressHandlers = {};

  static void setEventHandler({
    void Function(String url)? onSharedUrl,
    void Function()? onBrowserLaunch,
    void Function()? onHomeLaunch,
    void Function()? onNotificationPauseAll,
    void Function()? onNotificationStopAll,
    void Function()? onNotificationResumeAll,
  }) {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onBrowserLaunch':
          onBrowserLaunch?.call();
          break;
        case 'onHomeLaunch':
          onHomeLaunch?.call();
          break;
        case 'onSharedUrl':
          final url = call.arguments as String?;
          if (url != null && url.trim().isNotEmpty) {
            onSharedUrl?.call(url.trim());
          }
          break;
        case 'onNotificationPauseAll':
          onNotificationPauseAll?.call();
          break;
        case 'onNotificationStopAll':
          onNotificationStopAll?.call();
          break;
        case 'onNotificationResumeAll':
          onNotificationResumeAll?.call();
          break;
        case 'onYtDlpProgress':
          final data = Map<String, dynamic>.from(call.arguments as Map);
          final processId = data['processId'] as String?;
          final progress = (data['progress'] as num?)?.toDouble();
          if (processId != null && progress != null) {
            _ytDlpProgressHandlers[processId]?.call(
              progress,
              data['line'] as String? ?? '',
            );
          }
          break;
      }
    });
  }

  static Future<String?> getInitialSharedUrl() async {
    try {
      return await _ch.invokeMethod<String>('getInitialSharedUrl');
    } catch (_) {
      return null;
    }
  }

  static Future<String> getCookiesForUrl(String url) async {
    try {
      return await _ch.invokeMethod<String>('getCookiesForUrl', {'url': url}) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<bool> isBrowserLauncherIntent() async {
    try {
      return await _ch.invokeMethod<bool>('isBrowserLauncherIntent') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> clearBrowserData() async {
    try {
      return await _ch.invokeMethod<bool>('clearBrowserData') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isStoragePermissionGranted() async {
    try {
      return await _ch.invokeMethod<bool>('isStoragePermissionGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestStoragePermission() async {
    try {
      return await _ch.invokeMethod<bool>('requestStoragePermission') ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      return await _ch.invokeMethod<bool>('requestNotificationPermission') ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAppSettings() async {
    try {
      await _ch.invokeMethod<void>('openAppSettings');
    } catch (_) {}
  }

  static Future<bool> isBatteryOptimizationIgnored() async {
    try {
      return await _ch.invokeMethod<bool>('isBatteryOptimizationIgnored') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestIgnoreBatteryOptimization() async {
    try {
      await _ch.invokeMethod<void>('requestIgnoreBatteryOptimization');
    } catch (_) {}
  }

  static Future<void> updateForegroundNotification({
    required int activeCount,
    int pendingCount = 0,
    required String title,
    required String text,
    required int progressPercent,
  }) async {
    try {
      await _ch.invokeMethod<void>('updateNotification', {
        'activeCount': activeCount,
        'pendingCount': pendingCount,
        'title': title,
        'text': text,
        'progress': progressPercent,
      });
    } catch (_) {}
  }

  static Future<void> stopForegroundNotification() async {
    try {
      await _ch.invokeMethod<void>('stopNotification');
    } catch (_) {}
  }

  static Future<bool> openFile(String filePath) async {
    try {
      return await _ch.invokeMethod<bool>('openFile', {'path': filePath}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openFolder(String folderPath) async {
    try {
      return await _ch.invokeMethod<bool>('openFolder', {'path': folderPath}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> shareFiles(List<String> paths) async {
    try {
      await _ch.invokeMethod<void>('shareFiles', {'paths': paths});
    } catch (_) {}
  }

  static Future<void> shareText(String text) async {
    try {
      await _ch.invokeMethod<void>('shareText', {'text': text});
    } catch (_) {}
  }

  static Future<bool> setBrowserLauncherIconEnabled(bool enabled) async {
    try {
      return await _ch.invokeMethod<bool>(
            'setBrowserLauncherIconEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> extractWithYtDlp(
    String pageUrl, {
    String? userAgent,
  }) async {
    final res = await _ch.invokeMethod<List<dynamic>>(
      'ytdlpExtract',
      {'url': pageUrl, 'userAgent': userAgent},
    );
    if (res == null) return [];
    return res
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  static Future<void> cancelYtDlp() async {
    try {
      await _ch.invokeMethod<void>('ytdlpCancel');
    } catch (_) {}
  }

  static Future<bool> remuxToMp4(String inputPath, String outputPath) async {
    try {
      return await _ch.invokeMethod<bool>(
            'ffmpegRemuxToMp4',
            {'inputPath': inputPath, 'outputPath': outputPath},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> mergeVideoAndAudio(
    String videoPath,
    String audioPath,
    String outputPath, {
    bool isMp4 = true,
  }) async {
    try {
      return await _ch.invokeMethod<bool>(
            'ffmpegMergeVA',
            {
              'videoPath': videoPath,
              'audioPath': audioPath,
              'outputPath': outputPath,
              'isMp4': isMp4,
            },
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setAdBlockHosts(List<String> hosts) async {
    try {
      return await _ch.invokeMethod<bool>('setAdBlockHosts', {'hosts': hosts}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> downloadWithYtDlp({
    required String url,
    required String outputPath,
    String? userAgent,
    String headersRaw = '',
    String? formatId,
    String infoJsonPath = '',
    bool preferCookies = false,
    void Function(double progress, String line)? onProgress,
    String processId = 'ndm_ytdlp_dl',
  }) async {
    if (onProgress != null) _ytDlpProgressHandlers[processId] = onProgress;
    try {
      return await _ch.invokeMethod<String>(
        'ytdlpDownload',
        {
          'url': url,
          'outputPath': outputPath,
          'userAgent': userAgent,
          'headersRaw': headersRaw,
          'formatId': formatId,
          'infoJsonPath': infoJsonPath,
          'preferCookies': preferCookies,
          'processId': processId,
        },
      );
    } finally {
      _ytDlpProgressHandlers.remove(processId);
    }
  }

  static Future<void> cancelYtDlpDownload(String processId) async {
    try {
      await _ch.invokeMethod<void>('ytdlpCancelDownload', {'processId': processId});
    } catch (_) {}
  }
}
