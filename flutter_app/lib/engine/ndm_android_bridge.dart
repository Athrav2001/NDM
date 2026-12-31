import 'package:flutter/services.dart';

/// Minimal Kotlin/Android OS glue via MethodChannel `com.neo.ndm/android`.
/// Handles only OS-level APIs that C++ cannot call directly.
class NdmAndroidBridge {
  NdmAndroidBridge._();

  static const MethodChannel _ch = MethodChannel('com.neo.ndm/android');

  static Future<bool> requestStoragePermission() async {
    try {
      return await _ch.invokeMethod<bool>('requestStoragePermission') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      return await _ch.invokeMethod<bool>('requestNotificationPermission') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openAppSettings() async {
    try {
      await _ch.invokeMethod<void>('openAppSettings');
    } catch (_) {}
  }

  static Future<void> requestIgnoreBatteryOptimization() async {
    try {
      await _ch.invokeMethod<void>('requestIgnoreBatteryOptimization');
    } catch (_) {}
  }

  static Future<void> updateForegroundNotification({
    required int activeCount,
    required String title,
    required String text,
    required int progressPercent,
  }) async {
    try {
      await _ch.invokeMethod<void>('updateNotification', {
        'activeCount': activeCount,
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

  static Future<void> openFile(String filePath) async {
    try {
      await _ch.invokeMethod<void>('openFile', {'path': filePath});
    } catch (_) {}
  }
}
