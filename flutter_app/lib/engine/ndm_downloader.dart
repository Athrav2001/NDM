import 'dart:async';
import 'dart:io';

import '../models/demo_models.dart';
import 'ndm_android_bridge.dart';
import 'ndm_ffi.dart';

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

class _ActiveTask {
  bool cancelled = false;
  final List<HttpClient> clients = [];
}

class NdmDownloadManager {
  NdmDownloadManager({required this.onUpdate});

  final VoidCallback onUpdate;
  final Map<int, _ActiveTask> _tasks = {};

  bool isRunning(int id) => _tasks.containsKey(id);

  Future<void> startDownload(
    DemoDownload item, {
    int duplicateStrategy = 0, // 0=AddNumbered, 1=Override, 2=Abort
    Map<String, String>? headers,
  }) async {
    if (_tasks.containsKey(item.id)) return;
    final task = _ActiveTask();
    _tasks[item.id] = task;

    item.status = DownloadStatus.downloading;
    item.speedLabel = 'Connecting…';
    item.etaLabel = '—';
    onUpdate();

    try {
      final uri = Uri.tryParse(item.url);
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
        throw Exception('Unsupported URL: ${item.url}');
      }

      // Ensure directory exists
      final dir = Directory(item.folder);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      // Probe content-length & range support
      int totalBytes = 0;
      bool acceptRanges = false;
      final probeClient = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      task.clients.add(probeClient);
      try {
        final headReq = await probeClient.headUrl(uri);
        headers?.forEach(headReq.headers.set);
        final headRes = await headReq.close();
        totalBytes = headRes.contentLength > 0 ? headRes.contentLength : 0;
        acceptRanges = (headRes.headers.value('accept-ranges') ?? '').toLowerCase() == 'bytes';
        await headRes.drain<void>();
      } catch (_) {
        // HEAD failed — fall back to GET single stream
      } finally {
        probeClient.close(force: true);
      }

      if (task.cancelled) return;

      item.sizeBytes = totalBytes;
      item.totalLabel = totalBytes > 0 ? formatBytes(totalBytes) : 'Unknown';
      item.resumeSupport = acceptRanges ? 'Yes' : 'No';

      final resolvedPath = NdmFfi.resolveDuplicatePath(
        item.folder,
        item.name,
        strategy: duplicateStrategy,
      );
      if (resolvedPath == null) {
        item.status = DownloadStatus.paused;
        item.speedLabel = 'Aborted (dup)';
        onUpdate();
        return;
      }

      final finalFile = File(resolvedPath);
      final partFile = File('$resolvedPath.part');
      item.name = finalFile.uri.pathSegments.last;

      final threads = (acceptRanges && totalBytes > 256 * 1024)
          ? item.threads.clamp(1, 32)
          : 1;

      if (threads == 1) {
        await _downloadSingleStream(item, task, uri, partFile, totalBytes, headers);
      } else {
        await _downloadSegmented(item, task, uri, partFile, totalBytes, threads, headers);
      }

      if (task.cancelled) {
        item.status = DownloadStatus.paused;
        item.speedLabel = 'Paused';
        item.etaLabel = '—';
        onUpdate();
        return;
      }

      if (await partFile.exists()) {
        if (await finalFile.exists()) {
          await finalFile.delete();
        }
        await partFile.rename(finalFile.path);
      }

      item.progress = 1.0;
      item.downloadedLabel = totalBytes > 0 ? formatBytes(totalBytes) : item.downloadedLabel;
      item.status = DownloadStatus.completed;
      item.speedLabel = 'Done';
      item.etaLabel = '—';
      onUpdate();
    } catch (e) {
      if (task.cancelled) {
        item.status = DownloadStatus.paused;
        item.speedLabel = 'Paused';
      } else {
        item.status = DownloadStatus.failed;
        item.speedLabel = 'Error';
        item.errorDetails = e.toString();
      }
      item.etaLabel = '—';
      onUpdate();
    } finally {
      for (final c in task.clients) {
        try {
          c.close(force: true);
        } catch (_) {}
      }
      _tasks.remove(item.id);
      if (_tasks.isEmpty) {
        NdmAndroidBridge.stopForegroundNotification();
      }
    }
  }

  Future<void> _downloadSingleStream(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
    File partFile,
    int totalBytes,
    Map<String, String>? headers,
  ) async {
    final existingLen = await partFile.exists() ? await partFile.length() : 0;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    task.clients.add(client);

    final req = await client.getUrl(uri);
    headers?.forEach(req.headers.set);
    if (existingLen > 0 && item.resumeSupport == 'Yes') {
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingLen-');
    }

    final res = await req.close();
    final isPartial = res.statusCode == 206;
    final raf = await partFile.open(mode: isPartial ? FileMode.append : FileMode.write);
    int received = isPartial ? existingLen : 0;
    int lastBytes = received;
    final sw = Stopwatch()..start();
    int lastNotifyMs = 0;

    try {
      await for (final chunk in res) {
        if (task.cancelled) break;
        await raf.writeFrom(chunk);
        received += chunk.length;
        final elapsed = sw.elapsedMilliseconds;
        if (elapsed - lastNotifyMs >= 350) {
          final dt = (elapsed - lastNotifyMs) / 1000.0;
          final bps = dt > 0 ? ((received - lastBytes) / dt) : 0.0;
          lastBytes = received;
          lastNotifyMs = elapsed;
          _updateProgress(item, received, totalBytes, bps);
        }
      }
    } finally {
      await raf.close();
    }
  }

  Future<void> _downloadSegmented(
    DemoDownload item,
    _ActiveTask task,
    Uri uri,
    File partFile,
    int totalBytes,
    int threads,
    Map<String, String>? headers,
  ) async {
    final raf = await partFile.open(mode: FileMode.write);
    await raf.truncate(totalBytes);
    await raf.close();

    final segSize = (totalBytes / threads).ceil();
    final partBytes = List<int>.filled(threads, 0);
    final partTotals = List<int>.generate(threads, (i) {
      final start = i * segSize;
      final end = (start + segSize - 1).clamp(0, totalBytes - 1);
      return (end - start + 1).clamp(0, totalBytes);
    });

    item.parts = List.generate(
      threads,
      (i) => DemoPart(
        index: i + 1,
        progress: 0.0,
        active: true,
        status: PartDownloadStatus.downloading,
      ),
    );

    int lastTotalBytes = 0;
    final sw = Stopwatch()..start();
    final timer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (task.cancelled) return;
      final totalNow = partBytes.fold(0, (a, b) => a + b);
      final dt = sw.elapsedMilliseconds / 1000.0;
      sw.reset();
      sw.start();
      final bps = dt > 0 ? ((totalNow - lastTotalBytes) / dt) : 0.0;
      lastTotalBytes = totalNow;
      for (int i = 0; i < threads; i++) {
        final p = partTotals[i] > 0 ? (partBytes[i] / partTotals[i]).clamp(0.0, 1.0) : 1.0;
        item.parts[i] = DemoPart(
          index: i + 1,
          progress: p,
          active: p < 1.0,
          status: p >= 1.0 ? PartDownloadStatus.completed : PartDownloadStatus.downloading,
        );
      }
      _updateProgress(item, totalNow, totalBytes, bps);
    });

    try {
      await Future.wait(List.generate(threads, (i) async {
        final start = i * segSize;
        if (start >= totalBytes) return;
        final end = (start + segSize - 1).clamp(0, totalBytes - 1);
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
        task.clients.add(client);

        final req = await client.getUrl(uri);
        headers?.forEach(req.headers.set);
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        final res = await req.close();

        final segRaf = await partFile.open(mode: FileMode.writeOnlyAppend);
        int offset = start;
        try {
          await for (final chunk in res) {
            if (task.cancelled) break;
            await segRaf.setPosition(offset);
            await segRaf.writeFrom(chunk);
            offset += chunk.length;
            partBytes[i] += chunk.length;
          }
        } finally {
          await segRaf.close();
          client.close(force: true);
        }
      }));
    } finally {
      timer.cancel();
    }
  }

  void _updateProgress(DemoDownload item, int received, int totalBytes, double bps) {
    final prog = totalBytes > 0 ? (received / totalBytes).clamp(0.0, 1.0) : 0.0;
    item.progress = prog;
    item.downloadedLabel = formatBytes(received);
    item.speedLabel = bps > 0 ? '${formatBytes(bps.round())}/s' : '0 B/s';
    if (totalBytes > 0 && bps > 0) {
      final rem = ((totalBytes - received) / bps).round();
      item.etaLabel = rem >= 60 ? '${rem ~/ 60}m ${rem % 60}s' : '${rem}s';
    } else {
      item.etaLabel = '—';
    }
    onUpdate();
    NdmAndroidBridge.updateForegroundNotification(
      activeCount: _tasks.length,
      title: item.name,
      text: '${(prog * 100).round()}% · ${item.speedLabel}',
      progressPercent: (prog * 100).round(),
    );
  }

  void pauseDownload(int id) {
    final task = _tasks[id];
    if (task == null) return;
    task.cancelled = true;
    for (final c in task.clients) {
      try {
        c.close(force: true);
      } catch (_) {}
    }
  }

  void pauseAll() {
    for (final id in _tasks.keys.toList()) {
      pauseDownload(id);
    }
  }
}

typedef VoidCallback = void Function();
