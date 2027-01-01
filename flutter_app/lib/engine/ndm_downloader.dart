import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../models/demo_models.dart';
import 'ndm_android_bridge.dart';
import 'ndm_ffi.dart';
import 'ndm_storage.dart';

typedef NdmVoidCallback = void Function();
typedef NdmCompletedCallback = void Function(DemoDownload item);

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  double v = bytes.toDouble();
  int i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
}

String formatEtaSeconds(int seconds) {
  if (seconds <= 0) return '0s';
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final remainingSeconds = seconds % 60;
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m ${remainingSeconds}s';
  return '${remainingSeconds}s';
}

int _parseYtDlpSpeedBps(String line) {
  final match = RegExp(r'(\d+(?:\.\d+)?)\s*([KMGT]?i?B)/s', caseSensitive: false)
      .firstMatch(line);
  if (match == null) return 0;
  final amount = double.tryParse(match.group(1) ?? '') ?? 0;
  final unit = (match.group(2) ?? 'B').toUpperCase();
  final prefix = unit.startsWith('K')
      ? 1
      : unit.startsWith('M')
          ? 2
          : unit.startsWith('G')
              ? 3
              : unit.startsWith('T')
                  ? 4
                  : 0;
  final base = unit.contains('I') ? 1024.0 : 1000.0;
  var multiplier = 1.0;
  for (var i = 0; i < prefix; i++) {
    multiplier *= base;
  }
  return (amount * multiplier).round();
}

double _parseYtDlpProgressPercent(String line, double fallback) {
  final match = RegExp(r'\b(\d{1,3}(?:\.\d+)?)%').firstMatch(line);
  final parsed = match == null ? fallback : double.tryParse(match.group(1) ?? '');
  return (parsed ?? fallback).clamp(0.0, 100.0).toDouble();
}

int _parseYtDlpTotalBytes(String line) {
  final match = RegExp(
    r'\bof\s+~?([\d,]+(?:\.\d+)?)\s*([KMGT]?i?B)\b',
    caseSensitive: false,
  ).firstMatch(line);
  if (match == null) return 0;
  final amount = double.tryParse((match.group(1) ?? '').replaceAll(',', '')) ?? 0;
  final unit = (match.group(2) ?? 'B').toUpperCase();
  final prefix = unit.startsWith('K')
      ? 1
      : unit.startsWith('M')
          ? 2
          : unit.startsWith('G')
              ? 3
              : unit.startsWith('T')
                  ? 4
                  : 0;
  final base = unit.contains('I') ? 1024.0 : 1000.0;
  var multiplier = 1.0;
  for (var i = 0; i < prefix; i++) {
    multiplier *= base;
  }
  return (amount * multiplier).round();
}

class _ActiveTask {
  bool cancelled = false;
  bool deletePartOnCancel = false;
  bool resumeRequested = false;
  String? ytDlpProcessId;
  final List<HttpClient> clients = [];
}

class _DownloadCancelled implements Exception {
  const _DownloadCancelled();
}

class NdmDownloadManager {
  NdmDownloadManager({
    required this.onUpdate,
    this.onCompleted,
  }) {
    _nativeCompletionEventsEnabled = NdmFfi.registerCompletionCallback((eventKind, objectId) {
      if (eventKind != 1) return;
      final item = _itemsById[objectId];
      if (item != null) onCompleted?.call(item);
    });
  }

  final NdmVoidCallback onUpdate;
  final NdmCompletedCallback? onCompleted;

  final Map<int, _ActiveTask> _tasks = {};
  final List<DemoDownload> _pendingQueue = [];
  final Map<int, DemoDownload> _itemsById = {};
  final Map<int, List<int>> _speedSamples = {};
  final Map<int, int> _nativeIdByUiId = {};
  final Map<int, int> _uiIdByNativeId = {};
  final Set<int> _nativeActive = <int>{};
  final Map<int, ({int bytes, DateTime at})> _nativeProgressSamples = {};
  Timer? _nativePollTimer;
  late final bool _nativeCompletionEventsEnabled;

  bool isRunning(int id) => _tasks.containsKey(id) || _nativeActive.contains(id);
  int get activeCount => _tasks.length + _nativeActive.length;

  Future<void> attachItems(List<DemoDownload> downloads) async {
    _itemsById.addEntries(downloads.map((item) => MapEntry(item.id, item)));
    if (!NdmFfi.isLoaded) return;
    NdmFfi.managerQueueConfigure(maxConcurrent: NdmStorage.maxConcurrentDownloads,
      startEnabled: NdmStorage.queueScheduleStartEnabled,
      endEnabled: NdmStorage.queueScheduleEndEnabled,
      daysMask: NdmStorage.queueScheduleDaysMask,
      startHour: NdmStorage.queueScheduleStartHour,
      startMinute: NdmStorage.queueScheduleStartMinute,
      endHour: NdmStorage.queueScheduleEndHour,
      endMinute: NdmStorage.queueScheduleEndMinute);
    NdmFfi.managerQueueSetRunning(true);
    final nativeItems = _readNativeItems();
    for (final item in downloads) {
      if (item.useYtDlpFallback || item.ytDlpFormatId.isNotEmpty || item.pairedAudioUrl.isNotEmpty) continue;
      final native = nativeItems.where((record) =>
          record['url'] == item.url && record['folder'] == item.folder && record['name'] == item.name).firstOrNull;
      if (native == null && (item.status == DownloadStatus.completed || item.status == DownloadStatus.failed)) continue;
      final nativeId = native == null ? await _addNativeItem(item) : (native['id'] as int? ?? -1);
      if (nativeId >= 0) {
        _nativeIdByUiId[item.id] = nativeId;
        _uiIdByNativeId[nativeId] = item.id;
      }
    }
    var nextUiId = downloads.fold<int>(0, (maxId, item) => item.id >= maxId ? item.id + 1 : maxId);
    for (final native in nativeItems) {
      final nativeId = native['id'] as int?;
      if (nativeId == null || _uiIdByNativeId.containsKey(nativeId)) continue;
      final nativeStatus = native['status'] as int? ?? 1;
      final status = switch (nativeStatus) {
        0 => DownloadStatus.failed,
        2 => DownloadStatus.paused,
        3 => DownloadStatus.downloading,
        4 => DownloadStatus.completed,
        _ => DownloadStatus.paused,
      };
      final total = native['length'] as int? ?? 0;
      final item = DemoDownload(
        id: nextUiId++,
        name: native['name'] as String? ?? 'download',
        url: native['url'] as String? ?? '',
        kind: native['kind'] == 'hls' ? 'HLS' : 'HTTP',
        status: status,
        category: MediaCategory.general,
        progress: status == DownloadStatus.completed ? 1 : 0,
        sizeBytes: total,
        downloadedLabel: '0 B',
        totalLabel: total > 0 ? formatBytes(total) : '—',
        speedLabel: status == DownloadStatus.completed ? 'Done' : 'Paused',
        etaLabel: '—',
        threads: 1,
        folder: native['folder'] as String? ?? NdmStorage.defaultFolder,
        parts: const [],
      );
      downloads.add(item);
      _itemsById[item.id] = item;
      _nativeIdByUiId[item.id] = nativeId;
      _uiIdByNativeId[nativeId] = item.id;
    }
    _syncNativeStates();
    _nativePollTimer?.cancel();
    _nativePollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) => _syncNativeStates());
  }

  List<Map<String, dynamic>> _readNativeItems() {
    try {
      final raw = NdmFfi.managerItemsJson();
      if (raw == null) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) { return const []; }
  }

  Future<int> _addNativeItem(DemoDownload item) async {
    final headers = StringBuffer(item.headersRaw.trim());
    if (!RegExp(r'(?im)^Cookie\s*:',).hasMatch(item.headersRaw)) {
      final cookies = await NdmAndroidBridge.getCookiesForUrl(item.url);
      if (cookies.isNotEmpty) headers.writeln('\nCookie: $cookies');
    }
    if (item.referer.trim().isNotEmpty) headers.writeln('\nReferer: ${item.referer.trim()}');
    final hls = item.kind.toLowerCase() == 'hls' || item.url.toLowerCase().contains('.m3u8');
    if (hls) {
      return NdmFfi.managerAddHls(url: item.url, page: item.ytDlpPageUrl, folder: item.folder,
        name: item.name, headers: headers.toString(), username: item.username, password: item.password,
        userAgent: item.userAgent, remuxToMp4: item.useFfmpegMp4Conversion);
    }
    return NdmFfi.managerAddHttp(url: item.url, page: item.ytDlpPageUrl, folder: item.folder,
      name: item.name, headers: headers.toString(), username: item.username, password: item.password,
      userAgent: item.userAgent, threadCount: item.threads.clamp(1, 32).toInt(),
      speedLimitBps: NdmFfi.effectiveSpeedLimitBps(item.speedLimitKb, NdmStorage.globalSpeedLimitKb),
      retryCount: NdmStorage.maxDownloadRetries, perHostSettings: NdmStorage.perHostSettingsRaw);
  }

  void _syncNativeStates() {
    var changed = false;
    for (final record in _readNativeItems()) {
      final nativeId = record['id'] as int?;
      final uiId = nativeId == null ? null : _uiIdByNativeId[nativeId];
      final item = uiId == null ? null : _itemsById[uiId];
      if (item == null) continue;
      final status = record['status'] as int? ?? 1;
      if (status == 3) {
        item.status = DownloadStatus.downloading;
        _nativeActive.add(item.id);
        final downloaded = record['downloaded'] as int? ?? 0;
        final total = record['length'] as int? ?? 0;
        final previous = _nativeProgressSamples[item.id];
        final now = DateTime.now();
        final elapsedMs = previous == null ? 0 : now.difference(previous.at).inMilliseconds;
        final speed = previous == null || elapsedMs <= 0 ? 0 : ((downloaded - previous.bytes) * 1000 ~/ elapsedMs).clamp(0, 1 << 30).toInt();
        _nativeProgressSamples[item.id] = (bytes: downloaded, at: now);
        _updateProgress(item, downloaded, total, speed);
        changed = true;
      } else if (status == 4) {
        final justCompleted = item.status != DownloadStatus.completed;
        changed = changed || justCompleted;
        item.status = DownloadStatus.completed;
        item.progress = 1;
        item.speedLabel = 'Done';
        _nativeActive.remove(item.id);
        if (justCompleted) {
          unawaited(() async {
            final file = File(item.fullPath);
            final size = await file.exists() ? await file.length() : (record['length'] as int? ?? 0);
            if (await file.exists()) {
              await _finalizeCompleted(item, file, size);
            } else {
              onCompleted?.call(item);
            }
          }());
        }
      } else if (status == 0) {
        changed = changed || item.status != DownloadStatus.failed;
        item.status = DownloadStatus.failed;
        item.errorDetails = record['error'] as String?;
        item.speedLabel = 'Error';
        _nativeActive.remove(item.id);
      } else if (status == 2) {
        changed = changed || item.status != DownloadStatus.paused;
        item.status = DownloadStatus.paused;
        item.speedLabel = 'Paused';
        _nativeActive.remove(item.id);
      }
    }
    if (changed) onUpdate();
  }

  void dispose() {
    _nativePollTimer?.cancel();
    _nativePollTimer = null;
  }

  int totalSpeedBps(List<DemoDownload> items) {
    int sum = 0;
    for (final d in items) {
      if (d.isRunning && (_tasks.containsKey(d.id) || _nativeActive.contains(d.id))) {
        sum += d.speedBps;
      }
    }
    return sum;
  }

  String totalSpeedLabel(List<DemoDownload> items) {
    final bps = totalSpeedBps(items);
    if (bps <= 0) return '0 B/s';
    return '${formatBytes(bps)}/s';
  }

  void refreshMissingStatus(List<DemoDownload> items) {
    if (!NdmStorage.trackDeletedFiles) return;
    for (final d in items) {
      if (d.status == DownloadStatus.completed) {
        try {
          d.isMissingOnDisk = !File(d.fullPath).existsSync();
        } catch (_) {}
      } else {
        d.isMissingOnDisk = false;
      }
    }
  }

  HttpClient _createClient(Uri targetUri, DemoDownload item) {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    if (NdmStorage.ignoreSslCertificates) {
      client.badCertificateCallback = (_, __, ___) => true;
    }
    final proxy = NdmStorage.loadProxyConfig();
    if (proxy.mode == 'Manual' && proxy.host.isNotEmpty && proxy.port.isNotEmpty) {
      final patterns = proxy.excludePatterns
          .split(RegExp(r'[\s,;]+'))
          .where((p) => p.isNotEmpty)
          .toList();
      final excludedByHost = NdmFfi.perHostSettingsMatch(targetUri.host, patterns) >= 0;
      final useProxy = !excludedByHost && NdmFfi.shouldUseProxy(targetUri.toString(), patterns);
      if (useProxy) {
        if (proxy.type.toUpperCase() == 'SOCKS5') {
          throw Exception(
            'SOCKS5 proxy requires native socket transport (switch Proxy to HTTP or Direct).',
          );
        }
        client.findProxy = (_) => 'PROXY ${proxy.host}:${proxy.port}';
        if (proxy.username.isNotEmpty) {
          client.authenticateProxy = (h, p, scheme, realm) async {
            client.addProxyCredentials(
              h,
              p,
              realm ?? '',
              HttpClientBasicCredentials(proxy.username, proxy.password),
            );
            return true;
          };
        }
      }
    }
    return client;
  }

  void _applyHeaders(HttpClientRequest req, DemoDownload item) {
    if (item.userAgent.isNotEmpty) {
      req.headers.set(HttpHeaders.userAgentHeader, item.userAgent);
    } else {
      final preset = NdmStorage.userAgentPreset;
      if (preset == 'iPhone') {
        req.headers.set(
          HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1',
        );
      } else if (preset == 'Desktop') {
        req.headers.set(
          HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
        );
      }
    }
    if (item.referer.isNotEmpty) {
      req.headers.set(HttpHeaders.refererHeader, item.referer);
    }
    if (item.username.isNotEmpty || item.password.isNotEmpty) {
      final encoded = base64Encode(utf8.encode('${item.username}:${item.password}'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Basic $encoded');
    }
    if (item.headersRaw.trim().isNotEmpty) {
      for (final rawLine in item.headersRaw.split('\n')) {
        final idx = rawLine.indexOf(':');
        if (idx <= 0) continue;
        final k = rawLine.substring(0, idx).trim();
        final v = rawLine.substring(idx + 1).trim();
        if (k.isNotEmpty) req.headers.set(k, v);
      }
    }
  }

  String _headersForNativeTransport(DemoDownload item) {
    final headers = <String, String>{};
    if (item.userAgent.isNotEmpty) {
      headers[HttpHeaders.userAgentHeader] = item.userAgent;
    } else if (NdmStorage.userAgentPreset == 'iPhone') {
      headers[HttpHeaders.userAgentHeader] =
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1';
    } else if (NdmStorage.userAgentPreset == 'Desktop') {
      headers[HttpHeaders.userAgentHeader] =
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36';
    }
    if (item.referer.isNotEmpty) headers[HttpHeaders.refererHeader] = item.referer;
    if (item.username.isNotEmpty || item.password.isNotEmpty) {
      headers[HttpHeaders.authorizationHeader] =
          'Basic ${base64Encode(utf8.encode('${item.username}:${item.password}'))}';
    }
    for (final line in item.headersRaw.split('\n')) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        headers[line.substring(0, colon).trim()] = line.substring(colon + 1).trim();
      }
    }
    return headers.entries.map((e) => '${e.key}: ${e.value}').join('\n');
  }

  Future<({int status, int bytesWritten})> _nativeGetToFile({
    required DemoDownload item,
    required _ActiveTask task,
    required Uri uri,
    required String path,
    int rangeStart = -1,
    int rangeEnd = -1,
    bool append = false,
    String? headersOverride,
  }) async {
    final downloadId = item.id;
    final url = uri.toString();
    final headersLines = headersOverride ?? _headersForNativeTransport(item);
    final speedLimitBps = getEffectiveSpeedLimitBps(item);
    final result = await Isolate.run(() => NdmFfi.downloadHttpToFile(
          downloadId: downloadId,
          url: url,
          headersLines: headersLines,
          destPath: path,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          speedLimitBps: speedLimitBps,
          append: append,
        ));
    if (task.cancelled) throw const _DownloadCancelled();
    if (result.result != 0 || result.httpStatus >= 400) {
      throw HttpException(
        'HTTP transport failed (status ${result.httpStatus}, code ${result.result})',
        uri: uri,
      );
    }
    return (status: result.httpStatus, bytesWritten: result.bytesWritten);
  }

  Future<List<int>> _getResourceBytes(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
  ) async {
    if (NdmFfi.isLoaded && NdmStorage.loadProxyConfig().mode != 'Manual' && !NdmStorage.ignoreSslCertificates) {
      final path = '${Directory.systemTemp.path}/ndm_${item.id}_${DateTime.now().microsecondsSinceEpoch}.tmp';
      await _nativeGetToFile(item: item, task: task, uri: uri, path: path);
      try {
        return await File(path).readAsBytes();
      } finally {
        try { await File(path).delete(); } catch (_) {}
      }
    }
    final client = _createClient(uri, item);
    task.clients.add(client);
    try {
      final req = await client.getUrl(uri);
      _applyHeaders(req, item);
      final res = await req.close();
      if (res.statusCode >= 400) throw HttpException('HTTP ${res.statusCode}', uri: uri);
      return await res.expand((chunk) => chunk).toList();
    } finally {
      client.close(force: true);
    }
  }

  void _pumpPending() {
    final limit = NdmStorage.maxConcurrentDownloads;
    while (_pendingQueue.isNotEmpty && (limit == 0 || _tasks.length < limit)) {
      final next = _pendingQueue.removeAt(0);
      if (!_tasks.containsKey(next.id)) {
        _runDownload(next);
      }
    }
  }

  int _queueId(DemoDownload item) {
    var hash = 0x811c9dc5;
    for (final unit in item.queueName.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  void restoreQueueSnapshots(List<DemoDownload> downloads) {
    if (!NdmFfi.isLoaded) return;
    _itemsById.addEntries(downloads.map((item) => MapEntry(item.id, item)));
    final groups = <int, List<DemoDownload>>{};
    for (final item in downloads) {
      groups.putIfAbsent(_queueId(item), () => []).add(item);
    }
    for (final entry in groups.entries) {
      final path = NdmStorage.queueSnapshotPath(entry.key);
      final saved = path == null ? null : NdmFfi.queueLoadSnapshot(path, entry.value.length);
      final byId = {for (final item in entry.value) item.id: item};
      final order = <int>[];
      if (saved != null && saved.result >= 0) {
        for (final id in saved.ids) {
          if (byId.containsKey(id) && !order.contains(id)) order.add(id);
        }
      }
      for (final item in entry.value) {
        if (!order.contains(item.id) && item.status != DownloadStatus.completed && item.status != DownloadStatus.failed) {
          order.add(item.id);
        }
      }
      NdmFfi.queueSetRunning(entry.key, false);
      for (final id in order) {
        NdmFfi.queueAdd(entry.key, id);
        final item = byId[id]!;
        if (item.status == DownloadStatus.downloading || item.status == DownloadStatus.audio || item.status == DownloadStatus.merging || item.status == DownloadStatus.retrying) {
          item.status = DownloadStatus.paused;
          item.speedBps = 0;
          item.speedLabel = 'Paused';
        }
      }
    }
  }

  void _persistNativeQueue(DemoDownload item) {
    final queueId = _queueId(item);
    final path = NdmStorage.queueSnapshotPath(queueId);
    if (path == null) return;
    final ids = _itemsById.values
        .where((d) => _queueId(d) == queueId && d.status != DownloadStatus.completed && d.status != DownloadStatus.failed)
        .map((d) => d.id)
        .toList();
    NdmFfi.queueSaveSnapshot(path, queueId, NdmStorage.maxConcurrentDownloads, true, ids);
  }

  void _pumpNativeQueue(DemoDownload item) {
    final queueId = _queueId(item);
    while (true) {
      final id = NdmFfi.queueStartNext(queueId, NdmStorage.maxConcurrentDownloads);
      if (id < 0) break;
      final next = _itemsById[id];
      if (next == null) {
        NdmFfi.queueFinish(queueId, id);
        continue;
      }
      _runDownload(next);
    }
  }

  Future<void> startDownload(DemoDownload item) async {
    final activeTask = _tasks[item.id];
    if (activeTask != null) {
      // A paused task must finish closing its sockets and files before a new
      // worker starts. Remember the tap and restart it from the saved bytes.
      if (activeTask.cancelled) activeTask.resumeRequested = true;
      return;
    }
    final wasKnown = identical(_itemsById[item.id], item);
    if (!wasKnown) {
      final strategy = item.duplicateStrategy.clamp(0, 2).toInt();
      var candidate = item.name;
      var suffix = 1;
      while (true) {
        final inMemoryCollision = _itemsById.values.any((other) =>
            other.id != item.id &&
            other.folder == item.folder &&
            other.name.toLowerCase() == candidate.toLowerCase());
        if (inMemoryCollision && strategy == 2) {
          item.status = DownloadStatus.failed;
          item.errorDetails = 'A download with this name already exists.';
          item.speedLabel = 'Duplicate file';
          onUpdate();
          return;
        }
        if (inMemoryCollision && strategy == 1) {
          break;
        }
        if (inMemoryCollision) {
          final dot = candidate.lastIndexOf('.');
          final stem = dot > 0 ? candidate.substring(0, dot) : candidate;
          final extension = dot > 0 ? candidate.substring(dot) : '';
          candidate = '${stem.replaceFirst(RegExp(r' \([0-9]+\)$'), '')} ($suffix)$extension';
          suffix++;
          continue;
        }
        final fileCollision = File('${item.folder}/$candidate').existsSync();
        if (fileCollision && strategy == 2) {
          item.status = DownloadStatus.failed;
          item.errorDetails = 'A file with this name already exists.';
          item.speedLabel = 'Duplicate file';
          onUpdate();
          return;
        }
        if (fileCollision && strategy == 1) break;
        if (fileCollision) {
          final dot = candidate.lastIndexOf('.');
          final stem = dot > 0 ? candidate.substring(0, dot) : candidate;
          final extension = dot > 0 ? candidate.substring(dot) : '';
          candidate = '${stem.replaceFirst(RegExp(r' \([0-9]+\)$'), '')} ($suffix)$extension';
          suffix++;
          continue;
        }
        final resolved = NdmFfi.resolveDuplicatePath(item.folder, candidate, strategy: strategy);
        if (resolved == null) {
          item.status = DownloadStatus.failed;
          item.errorDetails = 'A file with this name already exists.';
          item.speedLabel = 'Duplicate file';
          onUpdate();
          return;
        }
        candidate = File(resolved).uri.pathSegments.last;
        final resolvedCollision = _itemsById.values.any((other) =>
            other.id != item.id &&
            other.folder == item.folder &&
            other.name.toLowerCase() == candidate.toLowerCase());
        if (!resolvedCollision) break;
        if (strategy == 1) break;
        final dot = candidate.lastIndexOf('.');
        final stem = dot > 0 ? candidate.substring(0, dot) : candidate;
        final extension = dot > 0 ? candidate.substring(dot) : '';
        candidate = '${stem.replaceFirst(RegExp(r' \([0-9]+\)$'), '')} ($suffix)$extension';
        suffix++;
      }
      item.name = candidate;
      // The chosen path now belongs to this download. Keep it stable across
      // pause/resume, even when the destination file has not been created yet.
      item.duplicateStrategy = 1;
    }
    _speedSamples.remove(item.id);
    _itemsById[item.id] = item;
    final nativeSupported = NdmFfi.isLoaded && !item.useYtDlpFallback &&
        item.ytDlpFormatId.isEmpty && item.pairedAudioUrl.isEmpty;
    if (nativeSupported) {
      var nativeId = _nativeIdByUiId[item.id];
      final isNew = nativeId == null;
      nativeId ??= await _addNativeItem(item);
      if (nativeId < 0) {
        item.status = DownloadStatus.failed;
        item.errorDetails = 'Native download manager could not add this item.';
        item.speedLabel = 'Error';
        onUpdate();
        return;
      }
      _nativeIdByUiId[item.id] = nativeId;
      _uiIdByNativeId[nativeId] = item.id;
      final started = isNew ? NdmFfi.managerStart(nativeId) : NdmFfi.managerResume(nativeId);
      if (!started) {
        item.status = DownloadStatus.failed;
        item.errorDetails = 'Native download manager could not start this item.';
        item.speedLabel = 'Error';
        onUpdate();
      } else {
        item.status = DownloadStatus.downloading;
        _nativeActive.add(item.id);
        onUpdate();
      }
      return;
    }
    _pendingQueue.removeWhere((e) => e.id == item.id);

    final limit = NdmStorage.maxConcurrentDownloads;
    if (limit > 0 && _tasks.length >= limit) {
      item.status = DownloadStatus.queued;
      item.speedLabel = 'Waiting slot…';
      item.speedBps = 0;
      item.etaLabel = '—';
      _pendingQueue.add(item);
      onUpdate();
      unawaited(NdmAndroidBridge.updateForegroundNotification(
        activeCount: _tasks.length,
        pendingCount: _pendingQueue.length,
        title: item.name,
        text: 'Queued',
        progressPercent: 0,
      ));
      return;
    }
    await _runDownload(item);
  }

  Future<void> _runDownload(DemoDownload item) async {
    final task = _ActiveTask();
    _tasks[item.id] = task;

    final maxRetries = NdmStorage.maxDownloadRetries.clamp(0, 15).toInt();
    int attempt = 0;

    try {
      while (!task.cancelled) {
        try {
          if (item.useYtDlpFallback) {
            final outFile = await _downloadWithYtDlpFallback(item, task);
            await _finalizeCompleted(item, outFile, await outFile.length());
            break;
          }
          if (item.kind == 'HLS' || item.url.toLowerCase().contains('.m3u8')) {
            await _downloadHls(item, task);
          } else {
            await _downloadHttp(item, task);
          }
          break;
        } catch (e) {
          if (task.cancelled) break;
          final httpStatus = _httpStatusFromError(e);
          final parsedHost = Uri.tryParse(item.ytDlpPageUrl.isNotEmpty ? item.ytDlpPageUrl : item.url)?.host.toLowerCase() ?? '';
          final isGoogleVideo = parsedHost == 'googlevideo.com' || parsedHost.endsWith('.googlevideo.com');
          if (!item.useYtDlpFallback && item.ytDlpFormatId.isNotEmpty &&
              ({401, 403, 404, 410}.contains(httpStatus) || isGoogleVideo)) {
            try {
              final outFile = await _downloadWithYtDlpFallback(item, task);
              await _finalizeCompleted(item, outFile, await outFile.length());
              break;
            } catch (_) {
              if (task.cancelled) break;
            }
          }
          final delayMs = NdmFfi.isLoaded
              ? NdmFfi.retryNextDelayMs(item.id, maxRetries)
              : NdmFfi.calcRetryDelayMs(attempt, maxRetries);
          if (delayMs >= 0) {
            attempt++;
            item.status = DownloadStatus.retrying;
            item.speedBps = 0;
            item.speedLabel = 'Retry $attempt/$maxRetries';
            item.etaLabel = '—';
            item.errorDetails = e.toString();
            onUpdate();
            await Future<void>.delayed(Duration(milliseconds: delayMs));
            continue;
          }
          rethrow;
        }
      }
    } catch (e) {
      if (task.cancelled) {
        item.status = DownloadStatus.paused;
        item.speedLabel = 'Paused';
      } else {
        item.status = DownloadStatus.failed;
        item.speedLabel = 'Error';
        item.errorDetails = e.toString();
      }
      item.speedBps = 0;
      item.etaLabel = '—';
      onUpdate();
    } finally {
      for (final c in task.clients) {
        try {
          c.close(force: true);
        } catch (_) {}
      }
      final resumeRequested = task.resumeRequested;
      _tasks.remove(item.id);
      NdmFfi.speedLimitReset(item.id);
      NdmFfi.retryReset(item.id);
      if (NdmFfi.isLoaded) {
        NdmFfi.queueFinish(_queueId(item), item.id);
        _persistNativeQueue(item);
        _pumpNativeQueue(item);
      } else {
        _pumpPending();
      }
      unawaited(NdmAndroidBridge.updateForegroundNotification(
        activeCount: _tasks.length,
        pendingCount: _pendingQueue.length,
        title: item.name,
        text: item.status == DownloadStatus.completed ? 'Completed' : item.status == DownloadStatus.paused ? 'Paused' : 'Finished',
        progressPercent: (item.progress * 100).round().clamp(0, 100),
      ));
      if (resumeRequested) {
        item.status = DownloadStatus.paused;
        item.speedBps = 0;
        item.speedLabel = 'Paused';
        onUpdate();
        unawaited(startDownload(item));
      }
    }
  }

  int _httpStatusFromError(Object error) {
    final match = RegExp(r'\b(401|403|404|410)\b').firstMatch(error.toString());
    return match == null ? 0 : int.tryParse(match.group(1)!) ?? 0;
  }

  Future<File> _downloadWithYtDlpFallback(DemoDownload item, _ActiveTask task) async {
    final pageUrl = item.ytDlpPageUrl.trim().isNotEmpty ? item.ytDlpPageUrl : item.url;
    final target = File(item.fullPath);
    final processId = 'ndm_ytdlp_${item.id}';
    final videoTemp = File('${target.path}.ndm-ytdlp-${item.id}.video');
    final audioTemp = File('${target.path}.ndm-ytdlp-${item.id}.audio');
    task.ytDlpProcessId = processId;
    item.useYtDlpFallback = true;
    item.status = DownloadStatus.downloading;
    item.progress = 0;
    item.downloadedLabel = '0 B';
    item.speedBps = 0;
    item.speedLabel = 'yt-dlp fallback…';
    item.etaLabel = '—';
    item.resumeSupport = 'Yes';
    var audioTotalBytes = 0;
    var audioDownloadedBytes = 0;
    var videoTotalBytes = 0;
    var videoDownloadedBytes = 0;
    onUpdate();
    try {
      Future<void> downloadFormat({required String path, required String id, required String currentProcessId, required String headersRaw}) async {
        final isAudioStage = currentProcessId.endsWith('_audio') ||
            item.categoryLabel.toLowerCase() == 'audio';
        item.status = isAudioStage
            ? DownloadStatus.audio
            : DownloadStatus.downloading;
        item.progress = 0;
        item.speedLabel = isAudioStage
            ? 'Starting audio…'
            : 'Starting video…';
        item.speedBps = 0;
        item.etaLabel = '—';
        onUpdate();
        var stageTotalBytes = 0;
        final outputFile = File(path);
        var sampledBytes = await outputFile.exists() ? await outputFile.length() : 0;
        var sampledAt = DateTime.now();
        var sampleBusy = false;
        final progressTimer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
          if (sampleBusy || task.cancelled) return;
          sampleBusy = true;
          try {
            final bytes = await outputFile.exists() ? await outputFile.length() : 0;
            final now = DateTime.now();
            final elapsedMs = now.difference(sampledAt).inMilliseconds;
            final deltaBytes = bytes - sampledBytes;
            sampledBytes = bytes;
            sampledAt = now;
            if (deltaBytes <= 0 || elapsedMs <= 0) return;
            final bps = (deltaBytes * 1000 / elapsedMs).round();
            if (bps <= 0) return;
            if (stageTotalBytes > 0) {
              final measuredProgress = (bytes / stageTotalBytes).clamp(0.0, 1.0).toDouble();
              if (measuredProgress > item.progress) item.progress = measuredProgress;
              final seconds = ((stageTotalBytes - bytes).clamp(0, stageTotalBytes) / bps).ceil();
              item.etaLabel = formatEtaSeconds(seconds);
            }
            final completedBeforeStage = isAudioStage ? 0 : audioDownloadedBytes;
            item.downloadedLabel = formatBytes(completedBeforeStage + bytes);
            item.speedBps = bps;
            item.speedLabel = '${formatBytes(bps)}/s';
            onUpdate();
          } catch (_) {
            // yt-dlp may create or replace its output file while starting a stage.
          } finally {
            sampleBusy = false;
          }
        });
        String? savedPath;
        try {
          savedPath = await NdmAndroidBridge.downloadWithYtDlp(
            url: pageUrl,
            outputPath: path,
            userAgent: item.userAgent.isNotEmpty ? item.userAgent : null,
            headersRaw: headersRaw,
            formatId: id.isEmpty ? null : id,
            infoJsonPath: item.ytDlpInfoJsonPath,
            preferCookies: item.ytDlpUsedCookies,
            processId: currentProcessId,
            onProgress: (percent, line) {
              if (task.cancelled) return;
              final transferPercent = _parseYtDlpProgressPercent(line, percent);
              item.status = isAudioStage
                  ? DownloadStatus.audio
                  : DownloadStatus.downloading;
              // Audio and video are sequential, so report the active stream's own progress.
              final reportedProgress = (transferPercent / 100)
                  .clamp(0.0, 1.0)
                  .toDouble();
              if (reportedProgress > item.progress) item.progress = reportedProgress;
              final reportedTotal = _parseYtDlpTotalBytes(line);
              if (reportedTotal > 0) {
                stageTotalBytes = reportedTotal;
                if (isAudioStage) {
                  audioTotalBytes = reportedTotal;
                } else {
                  videoTotalBytes = reportedTotal;
                }
              }
              if (isAudioStage && audioTotalBytes > 0) {
                audioDownloadedBytes = (audioTotalBytes * transferPercent / 100).round();
              } else if (!isAudioStage && videoTotalBytes > 0) {
                videoDownloadedBytes = (videoTotalBytes * transferPercent / 100).round();
              }
              final isPaired = item.ytDlpAudioFormatId.trim().isNotEmpty;
              final actualTotal = isPaired && audioTotalBytes > 0 && videoTotalBytes > 0
                  ? audioTotalBytes + videoTotalBytes
                  : (!isPaired
                      ? (isAudioStage ? audioTotalBytes : videoTotalBytes)
                      : 0);
              if (actualTotal > 0) {
                item.sizeBytes = actualTotal;
                item.totalLabel = formatBytes(actualTotal);
              }
              final actualDownloaded = isAudioStage
                  ? audioDownloadedBytes
                  : audioDownloadedBytes + videoDownloadedBytes;
              if (item.sizeBytes > 0) {
                item.downloadedLabel = formatBytes(
                  (actualDownloaded > 0
                          ? actualDownloaded
                          : (item.sizeBytes * item.progress).round())
                      .clamp(0, item.sizeBytes)
                      .toInt(),
                );
                item.totalLabel = formatBytes(item.sizeBytes);
              }
              item.speedBps = _parseYtDlpSpeedBps(line);
              item.speedLabel = item.speedBps > 0
                  ? '${formatBytes(item.speedBps)}/s'
                  : 'yt-dlp ${transferPercent.toStringAsFixed(0)}%';
              final activeTotal = stageTotalBytes > 0
                  ? stageTotalBytes
                  : (isAudioStage ? audioTotalBytes : videoTotalBytes);
              if (activeTotal > 0 && item.speedBps > 0) {
                final remaining = (activeTotal * (1 - transferPercent / 100)).round();
                final seconds = remaining ~/ item.speedBps;
                item.etaLabel = formatEtaSeconds(seconds);
              }
              onUpdate();
            },
          );
        } finally {
          progressTimer.cancel();
        }
        if (task.cancelled) throw const _DownloadCancelled();
        if (savedPath == null || savedPath.isEmpty) {
          throw Exception('yt-dlp fallback did not return an output file.');
        }
        final downloaded = File(savedPath);
        if (!await downloaded.exists() || await downloaded.length() <= 0) {
          throw Exception('yt-dlp finished without producing a file.');
        }
        if (isAudioStage && audioTotalBytes > 0) {
          audioDownloadedBytes = audioTotalBytes;
        } else if (!isAudioStage && videoTotalBytes > 0) {
          videoDownloadedBytes = videoTotalBytes;
        }
        item.progress = 1.0;
        item.speedBps = 0;
        item.speedLabel = isAudioStage ? 'Audio downloaded' : 'Video downloaded';
        onUpdate();
      }

      final audioFormatId = item.ytDlpAudioFormatId.trim();
      if (item.ytDlpFormatId.trim().isNotEmpty && audioFormatId.isNotEmpty) {
        await downloadFormat(
          path: audioTemp.path,
          id: audioFormatId,
          currentProcessId: '${processId}_audio',
          headersRaw: item.pairedAudioHeaders.isNotEmpty ? item.pairedAudioHeaders : item.headersRaw,
        );
        await downloadFormat(
          path: videoTemp.path,
          id: item.ytDlpFormatId.trim(),
          currentProcessId: processId,
          headersRaw: item.headersRaw,
        );
        item.status = DownloadStatus.merging;
        item.speedLabel = 'Muxing A/V (FFmpeg)…';
        item.progress = 0.99;
        onUpdate();
        final merged = await NdmAndroidBridge.mergeVideoAndAudio(
          videoTemp.path,
          audioTemp.path,
          target.path,
          isMp4: target.path.toLowerCase().endsWith('.mp4'),
        );
        if (!merged || !await target.exists() || await target.length() <= 0) {
          throw Exception('Could not mux yt-dlp video and audio with FFmpeg.');
        }
        try { await videoTemp.delete(); } catch (_) {}
        try { await audioTemp.delete(); } catch (_) {}
      } else {
        await downloadFormat(
          path: videoTemp.path,
          id: item.ytDlpFormatId.trim(),
          currentProcessId: processId,
          headersRaw: item.headersRaw,
        );
        if (await target.exists()) await target.delete();
        await videoTemp.rename(target.path);
      }
      item.name = target.uri.pathSegments.last;
      return target;
    } finally {
      task.ytDlpProcessId = null;
    }
  }

  int getEffectiveSpeedLimitBps(DemoDownload item) {
    return NdmFfi.effectiveSpeedLimitBps(item.speedLimitKb, NdmStorage.globalSpeedLimitKb);
  }

  Future<void> _downloadHttp(DemoDownload item, _ActiveTask task) async {
    item.status = DownloadStatus.downloading;
    item.speedLabel = 'Connecting…';
    item.speedBps = 0;
    item.etaLabel = '—';
    onUpdate();

    final uri = Uri.tryParse(item.url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw Exception('Unsupported URL: ${item.url}');
    }

    final dir = Directory(item.folder);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    int totalBytes = 0;
    bool acceptRanges = false;
    DateTime? serverLastModified;
    String newEtag = '';
    String newLastMod = '';
    String contentDisposition = '';
    String contentType = '';
    int headStatus = 0;

    final probeClient = _createClient(uri, item);
    task.clients.add(probeClient);
    try {
      final headReq = await probeClient.headUrl(uri);
      _applyHeaders(headReq, item);
      final headRes = await headReq.close();
      headStatus = headRes.statusCode;
      final responseHeaders = <String, String>{};
      headRes.headers.forEach((name, values) => responseHeaders[name] = values.join(', '));
      final responseInfo = NdmFfi.isLoaded
          ? NdmFfi.httpResponseInfo(headStatus, item.url, responseHeaders)
          : null;
      totalBytes = responseInfo != null && responseInfo.contentLength >= 0
          ? responseInfo.contentLength
          : (headRes.contentLength > 0 ? headRes.contentLength : 0);
      acceptRanges = (headRes.headers.value('accept-ranges') ?? '').toLowerCase() == 'bytes';
      newEtag = headRes.headers.value(HttpHeaders.etagHeader) ?? '';
      newLastMod = headRes.headers.value(HttpHeaders.lastModifiedHeader) ?? '';
      contentDisposition = headRes.headers.value('content-disposition') ?? '';
      contentType = headRes.headers.value(HttpHeaders.contentTypeHeader) ?? '';
      if (newLastMod.isNotEmpty) {
        try {
          final epochMs = NdmFfi.isLoaded ? NdmFfi.parseLastModifiedMs(newLastMod) : -1;
          serverLastModified = epochMs >= 0
              ? DateTime.fromMillisecondsSinceEpoch(epochMs)
              : HttpDate.parse(newLastMod);
        } catch (_) {}
      }
      await headRes.drain<void>();
    } catch (_) {
      // HEAD blocked — proceed with GET
    } finally {
      probeClient.close(force: true);
    }

    if (task.cancelled) return;

    // Auto-extract filename from Content-Disposition (RFC 5987 + quoted) via C++20
    if (item.progress == 0 && contentDisposition.isNotEmpty) {
      final extracted = NdmFfi.isLoaded
          ? NdmFfi.httpResponseInfo(headStatus, item.url, {'content-disposition': contentDisposition, 'content-type': contentType}).filename
          : NdmFfi.extractFilenameFromDisposition(contentDisposition);
      if (extracted != null && extracted.isNotEmpty) {
        var candidate = extracted;
        var suffix = 1;
        while (_itemsById.values.any((other) =>
                other.id != item.id &&
                other.folder == item.folder &&
                other.name.toLowerCase() == candidate.toLowerCase()) ||
            File('${item.folder}/$candidate').existsSync()) {
          final dot = extracted.lastIndexOf('.');
          final stem = dot > 0 ? extracted.substring(0, dot) : extracted;
          final extension = dot > 0 ? extracted.substring(dot) : '';
          candidate = '$stem ($suffix)$extension';
          suffix++;
        }
        item.name = candidate;
      }
    }

    // OG AndroidYtDlpFallbackHandler: auto-download via bundled yt-dlp when HTTP hits protected/video host
    if (item.progress == 0 &&
        headStatus > 0 &&
        NdmFfi.shouldFallbackToYtDlp(
          url: item.url,
          httpStatus: headStatus,
          contentType: contentType,
        )) {
      item.status = DownloadStatus.downloading;
      item.speedLabel = 'yt-dlp fallback…';
      item.speedBps = 0;
      onUpdate();
      final f = await _downloadWithYtDlpFallback(item, task);
      await _finalizeCompleted(item, f, await f.length());
      return;
    }

    // OG FileChangedException resume validation via C++20
    if (item.progress > 0 &&
        !NdmFfi.validateResumeMetadata(
          oldEtag: item.etag,
          newEtag: newEtag,
          oldLastMod: item.lastModified,
          newLastMod: newLastMod,
          oldSize: item.sizeBytes,
          newSize: totalBytes,
        )) {
      item.progress = 0;
      item.parts = [];
      final oldPart = File('${item.fullPath}.part');
      if (await oldPart.exists()) {
        try {
          await oldPart.delete();
        } catch (_) {}
      }
      final oldSegDir = Directory('${oldPart.path}_segs');
      if (await oldSegDir.exists()) {
        try {
          await oldSegDir.delete(recursive: true);
        } catch (_) {}
      }
    }

    if (newEtag.isNotEmpty) item.etag = newEtag;
    if (newLastMod.isNotEmpty) item.lastModified = newLastMod;

    // OG NoSpaceInStorageException check via native POSIX statvfs()
    if (totalBytes > 0) {
      final freeBytes = NdmFfi.getFreeDiskBytes(item.folder);
      final remaining = (totalBytes * (1.0 - item.progress)).round();
      if (!NdmFfi.checkStorageSpace(requiredBytes: remaining, freeBytes: freeBytes)) {
        throw Exception(
          'Insufficient storage space (need ${formatBytes(remaining)}, free ${formatBytes(freeBytes)})',
        );
      }
    }

    item.sizeBytes = totalBytes;
    item.totalLabel = totalBytes > 0 ? formatBytes(totalBytes) : 'Unknown';
    item.resumeSupport = acceptRanges ? 'Yes' : 'No';

    // Handle duplicate strategy (3=UpdateLink, 4=ShowFile handled before start)
    final strategy = item.duplicateStrategy == 1 ? 1 : (item.duplicateStrategy == 2 ? 2 : 0);
    final resolvedPath = item.progress > 0
        ? item.fullPath
        : NdmFfi.resolveDuplicatePath(item.folder, item.name, strategy: strategy);

    if (resolvedPath == null) {
      item.status = DownloadStatus.paused;
      item.speedLabel = 'Aborted (exists)';
      item.speedBps = 0;
      onUpdate();
      return;
    }

    final finalFile = File(resolvedPath);
    final usePart = NdmStorage.appendPartExtension;
    final workFile = File(usePart ? '$resolvedPath.part' : resolvedPath);
    item.name = finalFile.uri.pathSegments.last;

    final threads = (acceptRanges && totalBytes > 256 * 1024 && NdmStorage.dynamicPartSplitting)
        ? item.threads.clamp(1, 32).toInt()
        : 1;

    if (threads == 1) {
      await _downloadSingleStream(item, task, uri, workFile, totalBytes);
    } else {
      await _downloadSegmented(item, task, uri, workFile, totalBytes, threads);
    }

    if (task.cancelled) {
      if (task.deletePartOnCancel && usePart && await workFile.exists()) {
        try {
          await workFile.delete();
        } catch (_) {}
      }
      item.status = DownloadStatus.paused;
      item.speedLabel = 'Paused';
      item.speedBps = 0;
      item.etaLabel = '—';
      onUpdate();
      return;
    }

    if (usePart && await workFile.exists()) {
      if (await finalFile.exists()) await finalFile.delete();
      await workFile.rename(finalFile.path);
    }

    // OG yt-dlp paired audio auto-download & FFmpeg A/V mux
    File outputFile = finalFile;
    if (item.pairedAudioUrl.isNotEmpty && !task.cancelled) {
      item.status = DownloadStatus.audio;
      item.speedLabel = 'Downloading audio…';
      onUpdate();
      final audioPath = '${finalFile.path}.paired.${item.pairedAudioExt.isNotEmpty ? item.pairedAudioExt : "m4a"}';
      final audioFile = File(audioPath);
      final audioUri = Uri.parse(item.pairedAudioUrl);
      if (NdmFfi.isLoaded && NdmStorage.loadProxyConfig().mode != 'Manual' && !NdmStorage.ignoreSslCertificates) {
        await _nativeGetToFile(
          item: item,
          task: task,
          uri: audioUri,
          path: audioFile.path,
          headersOverride: item.pairedAudioHeaders,
        );
      } else {
        final ac = _createClient(audioUri, item);
        task.clients.add(ac);
        try {
          final aReq = await ac.getUrl(audioUri);
          for (final line in item.pairedAudioHeaders.split('\n')) {
            final idx = line.indexOf(':');
            if (idx > 0) {
              aReq.headers.set(line.substring(0, idx).trim(), line.substring(idx + 1).trim());
            }
          }
          final aRes = await aReq.close();
          if (aRes.statusCode >= 400) throw HttpException('Audio HTTP ${aRes.statusCode}', uri: audioUri);
          await aRes.pipe(audioFile.openWrite());
        } finally {
          ac.close(force: true);
        }
      }
      if (!task.cancelled && await audioFile.exists() && await audioFile.length() > 0) {
        item.status = DownloadStatus.merging;
        item.speedLabel = 'Muxing A/V (FFmpeg)…';
        onUpdate();
        final dot = finalFile.path.lastIndexOf('.');
        final base = dot > 0 ? finalFile.path.substring(0, dot) : finalFile.path;
        final ext = (item.pairedAudioExt.toLowerCase() == 'm4a' || item.pairedAudioExt.toLowerCase() == 'aac')
            ? 'mp4'
            : 'mkv';
        final muxedPath = '${base}_mux.$ext';
        final ok = await NdmAndroidBridge.mergeVideoAndAudio(finalFile.path, audioFile.path, muxedPath);
        try {
          await audioFile.delete();
        } catch (_) {}
        if (ok && await File(muxedPath).exists()) {
          try {
            await finalFile.delete();
          } catch (_) {}
          outputFile = File(muxedPath);
          item.name = outputFile.uri.pathSegments.last;
        }
      }
    }

    if (NdmStorage.useServerLastModified && serverLastModified != null) {
      try {
        await outputFile.setLastModified(serverLastModified);
      } catch (_) {}
    }

    await _finalizeCompleted(item, outputFile, totalBytes);
  }

  Future<void> _downloadSingleStream(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
    File workFile,
    int totalBytes,
  ) async {
    final proxy = NdmStorage.loadProxyConfig();
    if (NdmFfi.isLoaded && proxy.mode != 'Manual' && !NdmStorage.ignoreSslCertificates) {
      await _downloadSingleStreamNative(item, task, uri, workFile, totalBytes);
      return;
    }
    final diskLength = await workFile.exists() ? await workFile.length() : 0;
    final existingLen = item.progress > 0 ? diskLength : 0;
    final client = _createClient(uri, item);
    task.clients.add(client);

    final req = await client.getUrl(uri);
    _applyHeaders(req, item);
    if (existingLen > 0 && item.resumeSupport == 'Yes') {
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingLen-');
    }

    final res = await req.close();
    if (res.statusCode >= 400) {
      await res.drain<void>();
      throw HttpException('HTTP ${res.statusCode}', uri: uri);
    }
    if (totalBytes <= 0 && res.contentLength > 0) {
      totalBytes = res.contentLength;
      item.sizeBytes = totalBytes;
      item.totalLabel = formatBytes(totalBytes);
    }

    final isPartial = res.statusCode == 206;
    final raf = await workFile.open(mode: isPartial ? FileMode.append : FileMode.write);
    int received = isPartial ? existingLen : 0;
    int lastBytes = received;
    final sw = Stopwatch()..start();
    int lastNotifyMs = 0;

    try {
      await for (final chunk in res) {
        if (task.cancelled) break;
        await raf.writeFrom(chunk);
        received += chunk.length;

        final limitBps = getEffectiveSpeedLimitBps(item);
        if (limitBps > 0) {
          final delayMs = NdmFfi.speedLimitDelayMs(item.id, chunk.length, limitBps);
          if (delayMs > 0) {
            await Future<void>.delayed(Duration(milliseconds: delayMs.clamp(1, 500).toInt()));
          }
        }

        final elapsed = sw.elapsedMilliseconds;
        if (elapsed - lastNotifyMs >= 350) {
          final dt = (elapsed - lastNotifyMs) / 1000.0;
          final bps = dt > 0 ? ((received - lastBytes) / dt) : 0.0;
          lastBytes = received;
          lastNotifyMs = elapsed;
          _updateProgress(item, received, totalBytes, bps.round());
        }
      }
    } finally {
      await raf.close();
    }
  }

  Future<void> _downloadSingleStreamNative(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
    File workFile,
    int totalBytes,
  ) async {
    final diskLength = await workFile.exists() ? await workFile.length() : 0;
    final existingLen = item.progress > 0 ? diskLength : 0;
    final append = existingLen > 0 && item.resumeSupport == 'Yes';
    final rangeStart = append ? existingLen : -1;
    final downloadId = item.id;
    final url = uri.toString();
    final headersLines = _headersForNativeTransport(item);
    final destPath = workFile.path;
    final speedLimitBps = getEffectiveSpeedLimitBps(item);
    int lastBytes = existingLen;
    int lastAt = DateTime.now().millisecondsSinceEpoch;
    final timer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (task.cancelled) return;
      final current = NdmFfi.fileSizeBytes(workFile.path);
      if (current < 0) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final elapsed = now - lastAt;
      final speed = elapsed > 0 ? ((current - lastBytes) * 1000 / elapsed).round() : 0;
      if (elapsed >= 300) {
        lastBytes = current;
        lastAt = now;
      }
      _updateProgress(item, current, totalBytes, speed);
    });

    try {
      final result = await Isolate.run(() => NdmFfi.downloadHttpToFile(
            downloadId: downloadId,
            url: url,
            headersLines: headersLines,
            destPath: destPath,
            rangeStart: rangeStart,
            rangeEnd: -1,
            speedLimitBps: speedLimitBps,
            append: append,
          ));
      if (task.cancelled) return;
      if (result.result != 0 || result.httpStatus >= 400) {
        throw HttpException(
          'HTTP transport failed (status ${result.httpStatus}, code ${result.result})',
          uri: uri,
        );
      }
      final received = NdmFfi.fileSizeBytes(workFile.path);
      final finalSize = received >= 0 ? received : existingLen + result.bytesWritten;
      final resolvedTotal = totalBytes > 0 ? totalBytes : finalSize;
      item.sizeBytes = resolvedTotal;
      item.totalLabel = resolvedTotal > 0 ? formatBytes(resolvedTotal) : 'Unknown';
      item.resumeSupport = result.httpStatus == 206 || item.resumeSupport == 'Yes' ? 'Yes' : 'No';
      _updateProgress(item, finalSize, resolvedTotal, 0);
    } finally {
      timer.cancel();
    }
  }

  Future<void> _downloadSegmented(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
    File workFile,
    int totalBytes,
    int threads,
  ) async {
    final segDir = Directory('${workFile.path}_segs');
    if (!await segDir.exists()) await segDir.create(recursive: true);

    final ranges = NdmFfi.splitToRanges(
      totalSize: totalBytes,
      minPartSize: 1,
      maxPartCount: threads,
    );
    final actualThreads = ranges.length;
    threads = actualThreads;
    final segFiles = List<File>.generate(actualThreads, (i) => File('${segDir.path}/part_$i.bin'));

    if (item.parts.length != actualThreads) {
      item.parts = List.generate(actualThreads, (i) {
        final (start, end) = ranges[i];
        return DemoPart(
          index: i + 1,
          startByte: start,
          endByte: end,
          downloadedBytes: 0,
          progress: 0.0,
          active: true,
          status: PartDownloadStatus.downloading,
        );
      });
    }

    // Reconcile actual on-disk bytes for exact resume
    final partBytes = List<int>.filled(threads, 0);
    final partTotals = List<int>.generate(threads, (i) {
      final p = item.parts[i];
      return (p.endByte - p.startByte + 1).clamp(0, totalBytes).toInt();
    });
    for (int i = 0; i < threads; i++) {
      if (await segFiles[i].exists()) {
        partBytes[i] = (await segFiles[i].length()).clamp(0, partTotals[i]).toInt();
      }
    }

    int lastTotalBytes = partBytes.fold(0, (a, b) => a + b);
    final sw = Stopwatch()..start();
    bool pollingFiles = false;

    final timer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
      if (task.cancelled || pollingFiles) return;
      pollingFiles = true;
      try {
        // Native range workers write directly to disk, so their byte counters
        // only become available when a whole range finishes. Poll the files to
        // keep the UI live while those workers are still receiving data.
        for (int i = 0; i < threads; i++) {
          if (NdmFfi.isLoaded && await segFiles[i].exists()) {
            partBytes[i] = (await segFiles[i].length()).clamp(0, partTotals[i]).toInt();
          }
        }
        final totalNow = partBytes.fold(0, (a, b) => a + b);
        final dt = sw.elapsedMilliseconds / 1000.0;
        sw.reset();
        sw.start();
        final bps = dt > 0 ? ((totalNow - lastTotalBytes).clamp(0, totalBytes) / dt) : 0.0;
        lastTotalBytes = totalNow;
        for (int i = 0; i < threads; i++) {
          final p = partTotals[i] > 0 ? (partBytes[i] / partTotals[i]).clamp(0.0, 1.0).toDouble() : 1.0;
          item.parts[i] = DemoPart(
            index: i + 1,
            startByte: item.parts[i].startByte,
            endByte: item.parts[i].endByte,
            downloadedBytes: partBytes[i],
            progress: p,
            active: p < 1.0,
            status: p >= 1.0 ? PartDownloadStatus.completed : PartDownloadStatus.downloading,
          );
        }
        _updateProgress(item, totalNow, totalBytes, bps.round());
      } catch (_) {
        // A segment file may be renamed or removed while cancellation unwinds.
      } finally {
        pollingFiles = false;
      }
    });

    try {
      await Future.wait(List.generate(threads, (i) async {
        final part = item.parts[i];
        final start = part.startByte + partBytes[i];
        final end = part.endByte;
        if (start > end) return;

        if (NdmFfi.isLoaded &&
            NdmStorage.loadProxyConfig().mode != 'Manual' &&
            !NdmStorage.ignoreSslCertificates) {
          final result = await _nativeGetToFile(
            item: item,
            task: task,
            uri: uri,
            path: segFiles[i].path,
            rangeStart: start,
            rangeEnd: end,
            append: partBytes[i] > 0,
          );
          if (result.status != 206) partBytes[i] = 0;
          partBytes[i] = (await segFiles[i].length()).clamp(0, partTotals[i]).toInt();
        } else {
          final client = _createClient(uri, item);
          task.clients.add(client);
          final req = await client.getUrl(uri);
          _applyHeaders(req, item);
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
          final res = await req.close();
          if (res.statusCode >= 400) {
            await res.drain<void>();
            throw HttpException('Part #${i + 1} HTTP ${res.statusCode}', uri: uri);
          }
          final isPartial = res.statusCode == 206;
          final sink = segFiles[i].openWrite(
            mode: (isPartial && partBytes[i] > 0) ? FileMode.append : FileMode.write,
          );
          if (!isPartial) partBytes[i] = 0;
          try {
            await for (final chunk in res) {
              if (task.cancelled) break;
              sink.add(chunk);
              partBytes[i] += chunk.length;
              final limitBps = getEffectiveSpeedLimitBps(item);
              if (limitBps > 0) {
                final delayMs = NdmFfi.speedLimitDelayMs(item.id, chunk.length, limitBps);
                if (delayMs > 0) await Future<void>.delayed(Duration(milliseconds: delayMs.clamp(1, 500).toInt()));
              }
            }
          } finally {
            await sink.flush();
            await sink.close();
            client.close(force: true);
          }
        }
      }));
    } finally {
      timer.cancel();
    }

    if (task.cancelled) {
      if (task.deletePartOnCancel && await segDir.exists()) {
        try {
          await segDir.delete(recursive: true);
        } catch (_) {}
      }
      return;
    }

    item.status = DownloadStatus.merging;
    item.speedLabel = 'Joining download parts…';
    item.speedBps = 0;
    onUpdate();

    final partPaths = segFiles.where((f) => f.existsSync()).map((f) => f.path).toList();
    final nativeBytes = await Isolate.run(
      () => NdmFfi.mergeSegmentFiles(workFile.path, partPaths),
    );
    if (nativeBytes < 0) {
      final outSink = workFile.openWrite(mode: FileMode.write);
      for (final sf in segFiles) {
        if (await sf.exists()) {
          await outSink.addStream(sf.openRead());
        }
      }
      await outSink.flush();
      await outSink.close();
    }

    try {
      await segDir.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> _downloadHls(DemoDownload item, _ActiveTask task) async {
    item.status = DownloadStatus.downloading;
    item.speedLabel = 'Parsing HLS…';
    item.speedBps = 0;
    onUpdate();

    final uri = Uri.parse(item.url);
    String playlistText;
    String activeUrl = item.url;
    playlistText = utf8.decode(await _getResourceBytes(item, task, uri));

    var parsed = NdmFfi.parseHlsPlaylist(playlistText, activeUrl);
    if (parsed == null) throw Exception('Invalid HLS playlist');

    String? hlsAudioPlaylistUrl;
    var selectedBandwidth = 0;
    if (parsed.isMaster) {
      if (parsed.variants.isEmpty) throw Exception('No HLS variants in master playlist');
      if (parsed.audioTracks.isNotEmpty) {
        hlsAudioPlaylistUrl = parsed.audioTracks.first.url;
      }
      // Pick highest bandwidth variant automatically if user passed master URL directly
      parsed.variants.sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
      selectedBandwidth = parsed.variants.first.bandwidth;
      activeUrl = parsed.variants.first.url;
      playlistText = utf8.decode(await _getResourceBytes(item, task, Uri.parse(activeUrl)));
      parsed = NdmFfi.parseHlsPlaylist(playlistText, activeUrl);
      if (parsed == null || parsed.isMaster) {
        throw Exception('Could not resolve HLS media segments');
      }
    }

    List<int>? aesKey;
    List<int>? explicitIv;
    if (parsed.encrypted) {
      final method = (parsed.keyMethod ?? '').toUpperCase();
      if (method != 'AES-128' || parsed.keyUri == null || parsed.keyUri!.isEmpty) {
        throw Exception('Unsupported HLS encryption method: ${method.isEmpty ? "UNKNOWN" : method}');
      }
      final keyUri = Uri.parse(parsed.keyUri!);
      final bytes = await _getResourceBytes(item, task, keyUri);
      if (bytes.length != 16) throw Exception('Invalid AES-128 key length: ${bytes.length}');
      aesKey = bytes;
      if (parsed.keyIvHex != null && parsed.keyIvHex!.isNotEmpty) {
        var hex = parsed.keyIvHex!.toLowerCase();
        if (hex.startsWith('0x')) hex = hex.substring(2);
        hex = hex.padLeft(32, '0');
        explicitIv = List<int>.generate(16, (i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16));
      }
    }
    if (parsed.segments.isEmpty) throw Exception('HLS playlist has 0 segments');

    final dir = Directory(item.folder);
    if (!await dir.exists()) await dir.create(recursive: true);

    final outName = item.name.toLowerCase().endsWith('.m3u8')
        ? '${item.name.substring(0, item.name.length - 5)}.ts'
        : (item.name.contains('.') ? item.name : '${item.name}.ts');
    item.name = outName;
    final finalPath = NdmFfi.resolveDuplicatePath(item.folder, outName, strategy: 0) ??
        '${item.folder}/$outName';
    final tmpDir = Directory('$finalPath.hls_tmp');
    if (!await tmpDir.exists()) await tmpDir.create(recursive: true);

    final mediaSeq = parsed.mediaSequence;
    final hasInit = parsed.initUrl != null;
    final urls = <String>[
      if (hasInit) parsed.initUrl!,
      ...parsed.segments,
    ];
    final totalSegs = urls.length;
    int doneSegs = 0;
    int completedSegmentBytes = 0;
    int totalReceived = 0;
    var expectedTotalBytes = item.sizeBytes;
    var expectedSizeIsEstimated = true;
    if (expectedTotalBytes <= 0 && selectedBandwidth > 0 && parsed.durationSec > 0) {
      expectedTotalBytes = (selectedBandwidth * parsed.durationSec / 8).round();
    }
    final sw = Stopwatch()..start();
    var lastEtaSampleAt = DateTime.now();
    var lastEtaSampleDone = 0;
    final segmentRates = <double>[];

    final workers = item.threads.clamp(1, 16).toInt();
    int nextIdx = 0;
    final segFiles = List<File>.generate(totalSegs, (i) => File('${tmpDir.path}/seg_$i.bin'));
    bool pollingFiles = false;
    final progressTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (task.cancelled || pollingFiles) return;
      pollingFiles = true;
      try {
        var actualBytes = 0;
        for (int i = 0; i < totalSegs; i++) {
          final plain = segFiles[i];
          final encrypted = File('${tmpDir.path}/enc_$i.bin');
          final plainBytes = await plain.exists() ? await plain.length() : 0;
          final encryptedBytes = await encrypted.exists() ? await encrypted.length() : 0;
          actualBytes += plainBytes > encryptedBytes ? plainBytes : encryptedBytes;
        }
        final now = sw.elapsedMilliseconds;
        final elapsed = now >= 500 ? now : 0;
        if (elapsed == 0) return;
        final delta = actualBytes - totalReceived;
        final bps = delta > 0 ? (delta * 1000 / elapsed).round() : 0;
        totalReceived = actualBytes;
        sw.reset();
        sw.start();
        final displayBps = _smoothSpeed(item, bps);
        var progress = totalSegs > 0 ? doneSegs / totalSegs : 0.0;
        var displayTotalBytes = expectedTotalBytes;
        if (displayTotalBytes <= 0 && doneSegs > 0 && completedSegmentBytes > 0) {
          displayTotalBytes = (completedSegmentBytes / doneSegs * totalSegs).round();
          expectedSizeIsEstimated = true;
        }
        if (displayTotalBytes > 0) {
          progress = actualBytes / displayTotalBytes;
          item.totalLabel = '${expectedSizeIsEstimated ? '~' : ''}${formatBytes(displayTotalBytes)}';
          if (displayBps > 0 && actualBytes < displayTotalBytes) {
            item.etaLabel = formatEtaSeconds(((displayTotalBytes - actualBytes) / displayBps).ceil());
          } else {
            item.etaLabel = '—';
          }
        } else {
          item.totalLabel = '$totalSegs segs';
          item.etaLabel = '—';
        }
        item.progress = progress.clamp(0.0, 0.995).toDouble();
        item.downloadedLabel = '$doneSegs/$totalSegs segs (${formatBytes(actualBytes)})';
        item.speedBps = displayBps;
        item.speedLabel = displayBps > 0 ? '${formatBytes(displayBps)}/s' : '0 B/s';
        final etaNow = DateTime.now();
        final etaElapsedMs = etaNow.difference(lastEtaSampleAt).inMilliseconds;
        if (etaElapsedMs >= 500) {
          final completedSinceSample = doneSegs - lastEtaSampleDone;
          if (completedSinceSample > 0) {
            segmentRates.add(completedSinceSample * 1000 / etaElapsedMs);
            if (segmentRates.length > 5) segmentRates.removeAt(0);
          }
          lastEtaSampleDone = doneSegs;
          lastEtaSampleAt = etaNow;
        }
        if (displayTotalBytes <= 0) {
          if (segmentRates.isNotEmpty && doneSegs < totalSegs) {
            final averageSegmentsPerSecond =
                segmentRates.fold<double>(0, (sum, rate) => sum + rate) / segmentRates.length;
            final remainingSeconds = ((totalSegs - doneSegs) / averageSegmentsPerSecond).ceil();
            item.etaLabel = formatEtaSeconds(remainingSeconds);
          } else {
            item.etaLabel = '—';
          }
        }
        onUpdate();
      } catch (_) {
        // A file can disappear between exists() and length() while a task is
        // being canceled. The next sample will reconcile it again.
      } finally {
        pollingFiles = false;
      }
    });

    try {
      await Future.wait(List.generate(workers, (_) async {
      while (!task.cancelled) {
        final idx = nextIdx++;
        if (idx >= totalSegs) break;
        final segFile = segFiles[idx];
        if (await segFile.exists() && await segFile.length() > 0) {
          doneSegs++;
          completedSegmentBytes += await segFile.length();
          continue;
        }
        final segUri = Uri.parse(urls[idx]);
        final encMode = aesKey != null && (!hasInit || idx > 0);
        final writeTarget = encMode ? File('${tmpDir.path}/enc_$idx.bin') : segFile;
        if (NdmFfi.isLoaded &&
            NdmStorage.loadProxyConfig().mode != 'Manual' &&
            !NdmStorage.ignoreSslCertificates) {
          final result = await _nativeGetToFile(
            item: item,
            task: task,
            uri: segUri,
            path: writeTarget.path,
          );
          if (result.bytesWritten < 0) {
            throw HttpException('HLS segment $idx failed (code ${result.bytesWritten})', uri: segUri);
          }
        } else {
          final c = _createClient(segUri, item);
          task.clients.add(c);
          try {
            final req = await c.getUrl(segUri);
            _applyHeaders(req, item);
            final res = await req.close();
            if (res.statusCode >= 400) throw HttpException('Seg $idx HTTP ${res.statusCode}');
            final sink = writeTarget.openWrite();
            await for (final chunk in res) {
              if (task.cancelled) break;
              sink.add(chunk);
            }
            await sink.flush();
            await sink.close();
          } finally {
            c.close(force: true);
          }
        }
        if (task.cancelled) break;
        try {
          final keyBytes = aesKey;
          if (encMode && keyBytes != null && !task.cancelled) {
            final seqNum = mediaSeq + (hasInit ? idx - 1 : idx);
            final iv = explicitIv ??
                List<int>.generate(16, (i) {
                  final shift = (15 - i) * 8;
                  return shift < 64 ? ((seqNum >> shift) & 0xFF) : 0;
                });
            final decLen = NdmFfi.decryptAes128CbcFile(
              inPath: writeTarget.path,
              outPath: segFile.path,
              key: keyBytes,
              iv: iv,
            );
            try {
              await writeTarget.delete();
            } catch (_) {}
            if (decLen < 0) {
              throw Exception('AES-128 decrypt failed for segment $idx (code $decLen)');
            }
          }
          doneSegs++;
          completedSegmentBytes += await segFile.length();

        } finally {
          // The native transport owns its file handle; Dart fallback closes above.
        }
      }
      }));
    } finally {
      progressTimer.cancel();
    }

    if (task.cancelled) return;

    totalReceived = 0;
    for (final segmentFile in segFiles) {
      if (await segmentFile.exists()) totalReceived += await segmentFile.length();
    }
    doneSegs = totalSegs;
    item.progress = 1;
    item.downloadedLabel = '$doneSegs/$totalSegs segs (${formatBytes(totalReceived)})';
    item.totalLabel = '$totalSegs segs';
    item.speedBps = 0;
    item.speedLabel = '0 B/s';
    item.etaLabel = '—';
    onUpdate();

    item.status = DownloadStatus.merging;
    item.speedLabel = 'Merging segments…';
    item.speedBps = 0;
    onUpdate();

    final finalFile = File(finalPath);
    final partPaths = segFiles.where((f) => f.existsSync()).map((f) => f.path).toList();
    final nativeBytes = await Isolate.run(
      () => NdmFfi.mergeSegmentFiles(finalFile.path, partPaths),
    );
    if (nativeBytes < 0) {
      final outSink = finalFile.openWrite();
      for (final sf in segFiles) {
        if (await sf.exists()) {
          await outSink.addStream(sf.openRead());
        }
      }
      await outSink.flush();
      await outSink.close();
    }

    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}

    File outputFile = finalFile;
    if (hlsAudioPlaylistUrl != null && !task.cancelled) {
      item.status = DownloadStatus.audio;
      item.speedLabel = 'Downloading HLS audio…';
      onUpdate();
      String aText = '';
      final aPlaylistUri = Uri.parse(hlsAudioPlaylistUrl);
      aText = utf8.decode(await _getResourceBytes(item, task, aPlaylistUri));
      final aParsed = aText.isNotEmpty ? NdmFfi.parseHlsPlaylist(aText, hlsAudioPlaylistUrl) : null;
      if (aParsed != null && !aParsed.isMaster && aParsed.segments.isNotEmpty && !task.cancelled) {
        final aTmp = Directory('$finalPath.hls_aud_tmp');
        if (!await aTmp.exists()) await aTmp.create(recursive: true);
        final aUrls = <String>[
          if (aParsed.initUrl != null) aParsed.initUrl!,
          ...aParsed.segments,
        ];
        final aSegFiles = <File>[];
        for (int i = 0; i < aUrls.length && !task.cancelled; i++) {
          final sf = File('${aTmp.path}/aseg_$i.bin');
          final segmentUri = Uri.parse(aUrls[i]);
          if (NdmFfi.isLoaded && NdmStorage.loadProxyConfig().mode != 'Manual' && !NdmStorage.ignoreSslCertificates) {
            await _nativeGetToFile(item: item, task: task, uri: segmentUri, path: sf.path);
            if (await sf.exists() && await sf.length() > 0) aSegFiles.add(sf);
          } else {
            final sc = _createClient(segmentUri, item);
            task.clients.add(sc);
            try {
              final req = await sc.getUrl(segmentUri);
              _applyHeaders(req, item);
              final res = await req.close();
              if (res.statusCode < 400) {
                await res.pipe(sf.openWrite());
                aSegFiles.add(sf);
              }
            } finally {
              sc.close(force: true);
            }
          }
        }
        if (aSegFiles.isNotEmpty && !task.cancelled) {
          final aMerged = File('$finalPath.hls_audio.ts');
          final aPaths = aSegFiles.map((f) => f.path).toList();
          final mergedBytes = await Isolate.run(
            () => NdmFfi.mergeSegmentFiles(aMerged.path, aPaths),
          );
          try {
            await aTmp.delete(recursive: true);
          } catch (_) {}
          if (mergedBytes > 0) {
            item.status = DownloadStatus.merging;
            item.speedLabel = 'Muxing HLS A/V (FFmpeg)…';
            onUpdate();
            final dot = finalFile.path.lastIndexOf('.');
            final base = dot > 0 ? finalFile.path.substring(0, dot) : finalFile.path;
            final muxedPath = '$base.mp4';
            final ok = await NdmAndroidBridge.mergeVideoAndAudio(finalFile.path, aMerged.path, muxedPath);
            try {
              await aMerged.delete();
            } catch (_) {}
            if (ok && await File(muxedPath).exists()) {
              try {
                await finalFile.delete();
              } catch (_) {}
              outputFile = File(muxedPath);
              item.name = outputFile.uri.pathSegments.last;
            }
          }
        }
      }
    }

    if (item.useFfmpegMp4Conversion && outputFile.path.toLowerCase().endsWith('.ts')) {
      item.status = DownloadStatus.merging;
      item.speedLabel = 'Remuxing MP4 (FFmpeg)…';
      onUpdate();
      final mp4Path = NdmFfi.replaceExtension(outputFile.path, 'mp4');
      final ok = await NdmAndroidBridge.remuxToMp4(outputFile.path, mp4Path);
      if (ok && await File(mp4Path).exists()) {
        try {
          await outputFile.delete();
        } catch (_) {}
        outputFile = File(mp4Path);
        item.name = outputFile.uri.pathSegments.last;
      }
    }

    await _finalizeCompleted(item, outputFile, await outputFile.length());
  }

  Future<void> _finalizeCompleted(DemoDownload item, File finalFile, int totalBytes) async {
    item.progress = 1.0;
    item.sizeBytes = totalBytes > 0 ? totalBytes : (await finalFile.length());
    item.downloadedLabel = formatBytes(item.sizeBytes);
    item.totalLabel = formatBytes(item.sizeBytes);
    item.speedBps = 0;
    item.etaLabel = '—';
    item.isMissingOnDisk = false;

    if (item.expectedChecksum.trim().isNotEmpty) {
      final hash = await Isolate.run(
        () => NdmFfi.computeFileChecksum(finalFile.path, item.checksumAlgorithm),
      );
      if (hash != null) {
        item.calculatedChecksum = hash;
        final match = hash.toLowerCase() == item.expectedChecksum.trim().toLowerCase();
        item.speedLabel = match ? 'Done · Hash OK' : 'Done · Hash Mismatch';
      } else {
        item.speedLabel = 'Done';
      }
    } else {
      item.speedLabel = 'Done';
    }

    item.status = DownloadStatus.completed;
    onUpdate();

    if (item.onCompletion == 'Open File') {
      await NdmAndroidBridge.openFile(finalFile.path);
    } else if (item.onCompletion == 'Open Folder') {
      await NdmAndroidBridge.openFolder(item.folder);
    }
    if (_nativeCompletionEventsEnabled) {
      NdmFfi.dispatchCompletionEvent(1, item.id);
    } else {
      onCompleted?.call(item);
    }
  }

  void _updateProgress(DemoDownload item, int received, int totalBytes, int bps) {
    final progressPercent = totalBytes > 0
        ? (NdmFfi.isLoaded ? NdmFfi.calcPercent(received, totalBytes) : (received * 100 ~/ totalBytes)).clamp(0, 100).toInt()
        : 0;
    final prog = progressPercent / 100.0;
    item.progress = prog;
    item.downloadedLabel = formatBytes(received);
    final samples = _speedSamples.putIfAbsent(item.id, () => <int>[]);
    samples.add(bps < 0 ? 0 : bps);
    if (samples.length > 5) samples.removeAt(0);
    final displayBps = (samples.fold<int>(0, (sum, value) => sum + value) / samples.length).round();
    item.speedBps = displayBps;
    item.speedLabel = displayBps > 0 ? '${formatBytes(displayBps)}/s' : '0 B/s';
    if (totalBytes > 0 && displayBps > 0) {
      final rem = NdmFfi.calcEtaSeconds((totalBytes - received).clamp(0, totalBytes).toInt(), displayBps);
      if (rem >= 0) {
        item.etaLabel = formatEtaSeconds(rem);
      } else {
        item.etaLabel = '—';
      }
    } else {
      item.etaLabel = '—';
    }
    onUpdate();
    NdmAndroidBridge.updateForegroundNotification(
      activeCount: _tasks.length,
      pendingCount: _pendingQueue.length,
      title: item.name,
      text: '$progressPercent% · ${item.speedLabel}',
      progressPercent: progressPercent,
    );
  }

  int _smoothSpeed(DemoDownload item, int bps) {
    final samples = _speedSamples.putIfAbsent(item.id, () => <int>[]);
    samples.add(bps < 0 ? 0 : bps);
    if (samples.length > 5) samples.removeAt(0);
    return (samples.fold<int>(0, (sum, value) => sum + value) / samples.length).round();
  }

  void pauseDownload(int id) {
    final nativeId = _nativeIdByUiId[id];
    if (nativeId != null) {
      NdmFfi.managerPause(nativeId);
      _nativeActive.remove(id);
      _nativeProgressSamples.remove(id);
      final item = _itemsById[id];
      if (item != null) {
        item.status = DownloadStatus.paused;
        item.speedBps = 0;
        item.speedLabel = 'Paused';
        item.etaLabel = '—';
        onUpdate();
      }
      return;
    }
    if (NdmFfi.isLoaded) {
      final task = _tasks[id];
      if (task == null) {
        final item = _itemsById[id];
        if (item != null && NdmFfi.queueRemove(_queueId(item), id) == 1) {
          _persistNativeQueue(item);
          item.status = DownloadStatus.paused;
          item.speedBps = 0;
          item.speedLabel = 'Paused';
          item.etaLabel = '—';
          onUpdate();
          unawaited(NdmAndroidBridge.updateForegroundNotification(
            activeCount: _tasks.length,
            pendingCount: _pendingQueue.length,
            title: item.name,
            text: 'Paused',
            progressPercent: (item.progress * 100).round().clamp(0, 100),
          ));
        }
        if (item != null) _pumpNativeQueue(item);
        return;
      }
      task.cancelled = true;
      final item = _itemsById[id];
      if (item != null) {
        item.status = DownloadStatus.paused;
        item.speedBps = 0;
        item.speedLabel = 'Paused';
        item.etaLabel = '—';
        onUpdate();
      }
      NdmFfi.cancelHttpDownload(id);
      final ytDlpProcessId = task.ytDlpProcessId;
      if (ytDlpProcessId != null) {
        NdmAndroidBridge.cancelYtDlpDownload(ytDlpProcessId);
        NdmAndroidBridge.cancelYtDlpDownload('${ytDlpProcessId}_audio');
      }
      task.deletePartOnCancel = NdmStorage.deletePartialOnCancel;
      for (final c in task.clients) {
        try {
          c.close(force: true);
        } catch (_) {}
      }
      return;
    }
    final removedPending = _pendingQueue.any((e) => e.id == id);
    _pendingQueue.removeWhere((e) => e.id == id);
    final task = _tasks[id];
    if (task == null) {
      if (removedPending) {
        final item = _itemsById[id];
        if (item != null) {
          item.status = DownloadStatus.paused;
          item.speedBps = 0;
          item.speedLabel = 'Paused';
          item.etaLabel = '—';
          onUpdate();
        }
        unawaited(NdmAndroidBridge.updateForegroundNotification(
          activeCount: _tasks.length,
          pendingCount: _pendingQueue.length,
          title: _itemsById[id]?.name ?? 'NDM downloads',
          text: 'Queue updated',
          progressPercent: 0,
        ));
      }
      return;
    }
    task.cancelled = true;
    final item = _itemsById[id];
    if (item != null) {
      item.status = DownloadStatus.paused;
      item.speedBps = 0;
      item.speedLabel = 'Paused';
      item.etaLabel = '—';
      onUpdate();
    }
    final ytDlpProcessId = task.ytDlpProcessId;
    if (ytDlpProcessId != null) {
      NdmAndroidBridge.cancelYtDlpDownload(ytDlpProcessId);
      NdmAndroidBridge.cancelYtDlpDownload('${ytDlpProcessId}_audio');
    }
    task.deletePartOnCancel = NdmStorage.deletePartialOnCancel;
    for (final c in task.clients) {
      try {
        c.close(force: true);
      } catch (_) {}
    }
  }

  void pauseAll() {
    _pendingQueue.clear();
    for (final id in _nativeIdByUiId.values.toList()) {
      NdmFfi.managerPause(id);
    }
    if (NdmFfi.isLoaded) {
      NdmFfi.schedulerClearPending();
      for (final item in _itemsById.values.where((d) => d.status == DownloadStatus.queued)) {
        item.status = DownloadStatus.paused;
        item.speedBps = 0;
        item.speedLabel = 'Paused';
        item.etaLabel = '—';
      }
      onUpdate();
    }
    for (final id in _tasks.keys.toList()) {
      pauseDownload(id);
    }
  }

  void resumeAll() {
    for (final item in _itemsById.values.toList()) {
      if (item.status == DownloadStatus.paused || item.status == DownloadStatus.queued) {
        unawaited(startDownload(item));
      }
    }
  }

  void cancelAll() {
    _pendingQueue.clear();
    for (final item in _itemsById.values.toList()) {
      if (item.status == DownloadStatus.completed || item.status == DownloadStatus.failed) continue;
      final nativeId = _nativeIdByUiId[item.id];
      if (nativeId != null) {
        NdmFfi.managerCancel(nativeId);
        _nativeIdByUiId.remove(item.id);
        _uiIdByNativeId.remove(nativeId);
        _nativeActive.remove(item.id);
      } else {
        pauseDownload(item.id);
      }
      item.status = DownloadStatus.failed;
      item.errorDetails = 'Canceled';
      item.speedBps = 0;
      item.speedLabel = 'Canceled';
      item.etaLabel = '—';
    }
    onUpdate();
  }

  bool removeDownload(int id, {bool removeOutput = true}) {
    final nativeId = _nativeIdByUiId[id];
    if (nativeId == null) return false;
    final removed = NdmFfi.managerRemove(nativeId, removeOutput: removeOutput);
    if (removed) {
      _nativeActive.remove(id);
      _nativeProgressSamples.remove(id);
      _nativeIdByUiId.remove(id);
      _uiIdByNativeId.remove(nativeId);
      _itemsById.remove(id);
      onUpdate();
    }
    return removed;
  }
}
