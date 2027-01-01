import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Thin FFI wrapper over the C++20 `libndm_engine.so` C ABI (`ndm_engine.h`).
/// Zero download loops, zero HTTP transport, and zero persistence logic in Dart.
class NdmFfi {
  NdmFfi._();

  static ffi.DynamicLibrary? _lib;
  static bool _attempted = false;

  static ffi.DynamicLibrary? get _library {
    if (!_attempted) {
      _attempted = true;
      try {
        _lib = Platform.isAndroid
            ? ffi.DynamicLibrary.open('libndm_engine.so')
            : ffi.DynamicLibrary.process();
      } catch (_) {
        _lib = null;
      }
    }
    return _lib;
  }

  static bool get isLoaded => _library != null;

  static String _readBuf(int cap, int Function(ffi.Pointer<Utf8>, int) fn,
      {bool zeroIsOk = true}) {
    final buf = calloc<ffi.Uint8>(cap);
    try {
      final rc = fn(buf.cast<Utf8>(), cap);
      if (zeroIsOk ? rc == 0 : rc > 0) {
        return buf.cast<Utf8>().toDartString();
      }
      return '';
    } finally {
      calloc.free(buf);
    }
  }

  // ---- Engine Version ----
  static String get version {
    final lib = _library;
    if (lib == null) return '';
    final fn = lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('ndm_engine_version');
    return fn().toDartString();
  }

  // ---- Native DownloadManager Runtime ----
  static int managerInit(String storageDir) {
    final p = storageDir.toNativeUtf8();
    try {
      return _library!
          .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>)>('ndm_manager_init')(p);
    } finally {
      calloc.free(p);
    }
  }

  static int managerRecover() => _library!
      .lookupFunction<ffi.Int32 Function(), int Function()>(
          'ndm_manager_recover')();

  static bool managerHasRecoverableRecords(String storageDir) {
    final p = storageDir.toNativeUtf8();
    try {
      return _library!
              .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
                  int Function(ffi.Pointer<Utf8>)>(
                  'ndm_manager_has_recoverable_records')(p) !=
          0;
    } finally {
      calloc.free(p);
    }
  }

  static void managerShutdown() => _library!
      .lookupFunction<ffi.Void Function(), void Function()>(
          'ndm_manager_shutdown')();

  static int managerAddHttp({
    required String url,
    String page = '',
    required String folder,
    String name = '',
    String headersLines = '',
    String username = '',
    String password = '',
    String userAgent = '',
    int threadCount = 8,
    int speedLimitBps = 0,
    int retryCount = 5,
  }) {
    final u = url.toNativeUtf8();
    final pg = page.toNativeUtf8();
    final f = folder.toNativeUtf8();
    final n = name.toNativeUtf8();
    final h = headersLines.toNativeUtf8();
    final usr = username.toNativeUtf8();
    final pw = password.toNativeUtf8();
    final ua = userAgent.toNativeUtf8();
    try {
      return _library!.lookupFunction<
          ffi.Int64 Function(
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Int32,
              ffi.Int64,
              ffi.Int32),
          int Function(
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              int,
              int,
              int)>('ndm_manager_add_http')(
        u, pg, f, n, h, usr, pw, ua, threadCount, speedLimitBps, retryCount,
      );
    } finally {
      calloc.free(u);
      calloc.free(pg);
      calloc.free(f);
      calloc.free(n);
      calloc.free(h);
      calloc.free(usr);
      calloc.free(pw);
      calloc.free(ua);
    }
  }

  static int managerAddHls({
    required String url,
    String page = '',
    required String folder,
    String name = '',
    String headersLines = '',
    String userAgent = '',
    bool remuxToMp4 = true,
  }) {
    final u = url.toNativeUtf8();
    final pg = page.toNativeUtf8();
    final f = folder.toNativeUtf8();
    final n = name.toNativeUtf8();
    final h = headersLines.toNativeUtf8();
    final ua = userAgent.toNativeUtf8();
    try {
      return _library!.lookupFunction<
          ffi.Int64 Function(
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Int32),
          int Function(
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>,
              int)>('ndm_manager_add_hls')(
        u, pg, f, n, h, ua, remuxToMp4 ? 1 : 0,
      );
    } finally {
      calloc.free(u);
      calloc.free(pg);
      calloc.free(f);
      calloc.free(n);
      calloc.free(h);
      calloc.free(ua);
    }
  }

  static int managerSetPairedAudio(
    int id,
    String audioUrl,
    String audioExt,
    String audioHeadersLines,
  ) {
    final au = audioUrl.toNativeUtf8();
    final ae = audioExt.toNativeUtf8();
    final ah = audioHeadersLines.toNativeUtf8();
    try {
      return _library!.lookupFunction<
          ffi.Int32 Function(
              ffi.Int64, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>),
          int Function(int, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
              ffi.Pointer<Utf8>)>('ndm_manager_set_paired_audio')(
          id, au, ae, ah);
    } finally {
      calloc.free(au);
      calloc.free(ae);
      calloc.free(ah);
    }
  }

  static int _mgrIdOp(String sym, int id) => _library!
      .lookupFunction<ffi.Int32 Function(ffi.Int64), int Function(int)>(sym)(id);

  static int managerStart(int id) => _mgrIdOp('ndm_manager_start', id);
  static int managerPause(int id) => _mgrIdOp('ndm_manager_pause', id);
  static int managerResume(int id) => _mgrIdOp('ndm_manager_resume', id);
  static int managerCancel(int id) => _mgrIdOp('ndm_manager_cancel', id);

  static int managerRemove(int id, {bool removeOutput = false}) => _library!
          .lookupFunction<ffi.Int32 Function(ffi.Int64, ffi.Int32),
              int Function(int, int)>('ndm_manager_remove')(
      id, removeOutput ? 1 : 0);

  static void managerSetGlobalSpeedLimit(int bps) => _library!
      .lookupFunction<ffi.Void Function(ffi.Int64), void Function(int)>(
          'ndm_manager_set_global_speed_limit')(bps);

  static String managerGetItemsJson({int capacity = 262144}) {
    final buf = calloc<ffi.Uint8>(capacity);
    try {
      final n = _library!.lookupFunction<
          ffi.Int64 Function(ffi.Pointer<Utf8>, ffi.Size),
          int Function(ffi.Pointer<Utf8>, int)>(
          'ndm_manager_get_items_json')(buf.cast<Utf8>(), capacity);
      if (n <= 0) return '[]';
      return buf.cast<Utf8>().toDartString();
    } finally {
      calloc.free(buf);
    }
  }

  // ---- Storage / File Utils / Categories ----
  static String sanitizeFilename(String raw) {
    final p = raw.toNativeUtf8();
    try {
      return _readBuf(1024, (out, len) => _library!.lookupFunction<
          ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Size),
          int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
          'ndm_sanitize_filename')(p, out, len));
    } finally {
      calloc.free(p);
    }
  }

  static int getFreeDiskBytes(String dirPath) {
    final p = dirPath.toNativeUtf8();
    try {
      return _library!
          .lookupFunction<ffi.Int64 Function(ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>)>('ndm_get_free_disk_bytes')(p);
    } finally {
      calloc.free(p);
    }
  }

  static bool atomicWriteFile(String destPath, Uint8List bytes) {
    final p = destPath.toNativeUtf8();
    final data = calloc<ffi.Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      if (bytes.isNotEmpty) {
        data.asTypedList(bytes.length).setAll(0, bytes);
      }
      return _library!.lookupFunction<
              ffi.Int32 Function(
                  ffi.Pointer<Utf8>, ffi.Pointer<ffi.Uint8>, ffi.Size),
              int Function(ffi.Pointer<Utf8>, ffi.Pointer<ffi.Uint8>, int)>(
          'ndm_atomic_write_file')(p, data, bytes.length) ==
          0;
    } finally {
      calloc.free(p);
      calloc.free(data);
    }
  }

  static bool fileExistsOnDisk(String filePath) {
    final p = filePath.toNativeUtf8();
    try {
      return _library!
              .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
                  int Function(ffi.Pointer<Utf8>)>('ndm_file_exists_on_disk')(p) !=
          0;
    } finally {
      calloc.free(p);
    }
  }

  static int fileSizeBytes(String filePath) {
    final p = filePath.toNativeUtf8();
    try {
      return _library!
          .lookupFunction<ffi.Int64 Function(ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>)>('ndm_file_size_bytes')(p);
    } finally {
      calloc.free(p);
    }
  }

  static bool shouldKeepAliveService(
          int activeDownloads, int mergingCount, int ytdlpExtracting) =>
      _library!.lookupFunction<
              ffi.Int32 Function(ffi.Int32, ffi.Int32, ffi.Int32),
              int Function(int, int, int)>('ndm_should_keep_alive_service')(
          activeDownloads, mergingCount, ytdlpExtracting) !=
      0;

  static String matchCategoryExt(String filename, String url, String extMapLines) {
    final fn = filename.toNativeUtf8();
    final u = url.toNativeUtf8();
    final em = extMapLines.toNativeUtf8();
    try {
      return _readBuf(
        256,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
            'ndm_match_category_ext')(fn, u, em, out, len),
        zeroIsOk: false,
      );
    } finally {
      calloc.free(fn);
      calloc.free(u);
      calloc.free(em);
    }
  }

  static bool wildcardMatch(String text, String pattern) {
    final t = text.toNativeUtf8();
    final p = pattern.toNativeUtf8();
    try {
      return _library!.lookupFunction<
              ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>)>(
          'ndm_wildcard_match')(t, p) !=
          0;
    } finally {
      calloc.free(t);
      calloc.free(p);
    }
  }

  // ---- HLS ----
  static String parseHlsPlaylist(String playlistText, String baseUrl) {
    final pl = playlistText.toNativeUtf8();
    final bu = baseUrl.toNativeUtf8();
    try {
      return _readBuf(
        262144,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>, int)>('ndm_parse_hls_playlist')(
            pl, bu, out, len),
      );
    } finally {
      calloc.free(pl);
      calloc.free(bu);
    }
  }

  // ---- Extractors (URL / cURL / Wildcard) ----
  static List<String> extractUrls(String text) {
    final t = text.toNativeUtf8();
    try {
      final joined = _readBuf(
        65536,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
            'ndm_extract_urls')(t, out, len),
        zeroIsOk: false,
      );
      if (joined.isEmpty) return const [];
      return joined.split('\n').where((e) => e.isNotEmpty).toList();
    } finally {
      calloc.free(t);
    }
  }

  static String parseCurlTsv(String curlCmd) {
    final c = curlCmd.toNativeUtf8();
    try {
      return _readBuf(
        16384,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
            'ndm_parse_curl')(c, out, len),
        zeroIsOk: false,
      );
    } finally {
      calloc.free(c);
    }
  }

  static String generateCurl({
    required String url,
    String headersLines = '',
    Map<String, String>? headers,
    String? user,
    String? pass,
  }) {
    final resolvedHeaders = headers != null && headers.isNotEmpty
        ? headers.entries.map((e) => '${e.key}: ${e.value}').join('\n')
        : headersLines;
    final u = url.toNativeUtf8();
    final h = resolvedHeaders.toNativeUtf8();
    final usr = (user ?? '').toNativeUtf8();
    final pw = (pass ?? '').toNativeUtf8();
    try {
      return _readBuf(
        16384,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(
                ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>,
                ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
                ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
            'ndm_generate_curl')(u, h, usr, pw, out, len),
      );
    } finally {
      calloc.free(u);
      calloc.free(h);
      calloc.free(usr);
      calloc.free(pw);
    }
  }

  static List<String> expandBatchWildcard(
    String templateUrl, {
    required int fromVal,
    required int toVal,
    int lenMode = 0,
    int customLen = 0,
  }) {
    final t = templateUrl.toNativeUtf8();
    try {
      final joined = _readBuf(
        131072,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Int32, ffi.Int32,
                ffi.Int32, ffi.Int32, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, int, int, int, int,
                ffi.Pointer<Utf8>, int)>('ndm_expand_batch_wildcard')(
            t, fromVal, toVal, lenMode, customLen, out, len),
        zeroIsOk: false,
      );
      if (joined.isEmpty) return const [];
      return joined.split('\n').where((e) => e.isNotEmpty).toList();
    } finally {
      calloc.free(t);
    }
  }

  // ---- Browser Core (AdBlock Ex / Search / Media Classifier / yt-dlp Fallback) ----
  static void clearAdBlockRules() => _library!
      .lookupFunction<ffi.Void Function(), void Function()>(
          'ndm_adblock_clear_rules')();

  static int loadAdBlockRules(String rulesText) {
    final r = rulesText.toNativeUtf8();
    try {
      return _library!
          .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>)>('ndm_adblock_load_rules')(r);
    } finally {
      calloc.free(r);
    }
  }

  static int appendAdBlockRules(String rulesText) {
    final r = rulesText.toNativeUtf8();
    try {
      return _library!
          .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>)>('ndm_adblock_append_rules')(r);
    } finally {
      calloc.free(r);
    }
  }

  static bool shouldBlockUrl(String url) {
    final u = url.toNativeUtf8();
    try {
      return _library!
              .lookupFunction<ffi.Int32 Function(ffi.Pointer<Utf8>),
                  int Function(ffi.Pointer<Utf8>)>('ndm_adblock_should_block')(u) !=
          0;
    } finally {
      calloc.free(u);
    }
  }

  static bool shouldBlockUrlEx(
      String requestUrl, String pageUrl, bool isMainFrame) {
    final r = requestUrl.toNativeUtf8();
    final p = pageUrl.toNativeUtf8();
    try {
      return _library!.lookupFunction<
              ffi.Int32 Function(
                  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Int32),
              int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
          'ndm_adblock_should_block_ex')(r, p, isMainFrame ? 1 : 0) !=
          0;
    } finally {
      calloc.free(r);
      calloc.free(p);
    }
  }

  static String resolveBrowserInput(String input, {int engineId = 0}) {
    final inp = input.toNativeUtf8();
    try {
      return _readBuf(
        4096,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(
                ffi.Pointer<Utf8>, ffi.Int32, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, int, ffi.Pointer<Utf8>, int)>(
            'ndm_resolve_browser_input')(inp, engineId, out, len),
      );
    } finally {
      calloc.free(inp);
    }
  }

  static String classifyMediaUrlTsv(String url) {
    final u = url.toNativeUtf8();
    try {
      return _readBuf(
        4096,
        (out, len) => _library!.lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Size),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int)>(
            'ndm_classify_media_url')(u, out, len),
        zeroIsOk: false,
      );
    } finally {
      calloc.free(u);
    }
  }

  static bool shouldFallbackToYtDlp(
      String url, int httpStatus, String contentType) {
    final u = url.toNativeUtf8();
    final ct = contentType.toNativeUtf8();
    try {
      return _library!.lookupFunction<
              ffi.Int32 Function(
                  ffi.Pointer<Utf8>, ffi.Int32, ffi.Pointer<Utf8>),
              int Function(ffi.Pointer<Utf8>, int, ffi.Pointer<Utf8>)>(
          'ndm_should_fallback_to_ytdlp')(u, httpStatus, ct) !=
          0;
    } finally {
      calloc.free(u);
      calloc.free(ct);
    }
  }

  // ---- Thin Typed TSV Decoders (zero logic; decode C++20 TSV output only) ----
  static NdmParsedCurl? parseCurl(String curlCmd) {
    final tsv = parseCurlTsv(curlCmd);
    if (tsv.isEmpty) return null;
    String url = '';
    String? user;
    String? pass;
    final headers = <String, String>{};
    for (final line in tsv.split('\n')) {
      final parts = line.split('\t');
      if (parts.isEmpty) continue;
      if (parts[0] == 'URL' && parts.length >= 2) url = parts[1];
      else if (parts[0] == 'HEADER' && parts.length >= 3) headers[parts[1]] = parts[2];
      else if (parts[0] == 'USER' && parts.length >= 2) user = parts[1];
      else if (parts[0] == 'PASS' && parts.length >= 2) pass = parts[1];
    }
    return url.isEmpty ? null : NdmParsedCurl(url: url, headers: headers, user: user, pass: pass);
  }

  static NdmMediaInfo? classifyMediaUrl(String url) {
    final tsv = classifyMediaUrlTsv(url);
    if (tsv.isEmpty) return null;
    final parts = tsv.split('\t');
    if (parts.length < 6) return null;
    return NdmMediaInfo(
      group: parts[0],
      format: parts[1],
      title: parts[2],
      hasVideo: parts[3] == '1',
      hasAudio: parts[4] == '1',
      autoMerge: parts[5] == '1',
    );
  }

  static NdmHlsPlaylist? parseHlsPlaylistInfo(String playlistText, String baseUrl) {
    final tsv = parseHlsPlaylist(playlistText, baseUrl);
    if (tsv.isEmpty) return null;
    bool isMaster = false;
    int durationSec = 0;
    bool encrypted = false;
    final variants = <NdmHlsVariant>[];
    final audioTracks = <NdmHlsAudioTrack>[];
    final segments = <String>[];
    for (final line in tsv.split('\n')) {
      final p = line.split('\t');
      if (p.isEmpty) continue;
      if (p[0] == 'TYPE' && p.length >= 2) {
        if (p[1] == 'MASTER') {
          isMaster = true;
        } else if (p[1] == 'MEDIA') {
          durationSec = p.length >= 3 ? (int.tryParse(p[2]) ?? 0) : 0;
          encrypted = p.length >= 4 && p[3] == '1';
        }
      } else if (p[0] == 'VARIANT' && p.length >= 5) {
        variants.add(NdmHlsVariant(
          resolution: p[1],
          bandwidth: int.tryParse(p[2]) ?? 0,
          codecs: p[3],
          url: p[4],
        ));
      } else if (p[0] == 'AUDIO' && p.length >= 4) {
        audioTracks.add(NdmHlsAudioTrack(name: p[1], language: p[2], url: p[3]));
      } else if (p[0] == 'SEG' && p.length >= 2) {
        segments.add(p[1]);
      }
    }
    return NdmHlsPlaylist(
      isMaster: isMaster,
      durationSec: durationSec,
      encrypted: encrypted,
      variants: variants,
      audioTracks: audioTracks,
      segments: segments,
    );
  }
}

class NdmParsedCurl {
  final String url;
  final Map<String, String> headers;
  final String? user;
  final String? pass;
  const NdmParsedCurl({
    required this.url,
    required this.headers,
    this.user,
    this.pass,
  });
}

typedef HlsPlaylist = NdmHlsPlaylist;

class NdmMediaInfo {
  final String group;
  final String format;
  final String title;
  final bool hasVideo;
  final bool hasAudio;
  final bool autoMerge;
  const NdmMediaInfo({
    required this.group,
    required this.format,
    required this.title,
    required this.hasVideo,
    required this.hasAudio,
    required this.autoMerge,
  });
}

class NdmHlsVariant {
  final String resolution;
  final int bandwidth;
  final String codecs;
  final String url;
  const NdmHlsVariant({
    required this.resolution,
    required this.bandwidth,
    required this.codecs,
    required this.url,
  });
}

class NdmHlsAudioTrack {
  final String name;
  final String language;
  final String url;
  const NdmHlsAudioTrack({
    required this.name,
    required this.language,
    required this.url,
  });
}

class NdmHlsPlaylist {
  final bool isMaster;
  final int durationSec;
  final bool encrypted;
  final List<NdmHlsVariant> variants;
  final List<NdmHlsAudioTrack> audioTracks;
  final List<String> segments;
  const NdmHlsPlaylist({
    required this.isMaster,
    required this.durationSec,
    required this.encrypted,
    required this.variants,
    required this.audioTracks,
    required this.segments,
  });
}
