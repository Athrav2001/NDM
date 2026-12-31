import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _VersionC = ffi.Pointer<Utf8> Function();
typedef _VersionDart = ffi.Pointer<Utf8> Function();

typedef _ChecksumC = ffi.Int32 Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<Utf8> algorithm,
  ffi.Pointer<Utf8> outHex,
  ffi.Size outLen,
);
typedef _ChecksumDart = int Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<Utf8> algorithm,
  ffi.Pointer<Utf8> outHex,
  int outLen,
);

typedef _BatchC = ffi.Int32 Function(
  ffi.Pointer<Utf8> templateUrl,
  ffi.Int32 fromVal,
  ffi.Int32 toVal,
  ffi.Int32 lenMode,
  ffi.Int32 customLen,
  ffi.Pointer<Utf8> outBuf,
  ffi.Size outLen,
);
typedef _BatchDart = int Function(
  ffi.Pointer<Utf8> templateUrl,
  int fromVal,
  int toVal,
  int lenMode,
  int customLen,
  ffi.Pointer<Utf8> outBuf,
  int outLen,
);

typedef _DupC = ffi.Int32 Function(
  ffi.Pointer<Utf8> targetDir,
  ffi.Pointer<Utf8> filename,
  ffi.Int32 strategy,
  ffi.Pointer<Utf8> outPath,
  ffi.Size outLen,
);
typedef _DupDart = int Function(
  ffi.Pointer<Utf8> targetDir,
  ffi.Pointer<Utf8> filename,
  int strategy,
  ffi.Pointer<Utf8> outPath,
  int outLen,
);

typedef _WildcardC = ffi.Int32 Function(
  ffi.Pointer<Utf8> text,
  ffi.Pointer<Utf8> pattern,
);
typedef _WildcardDart = int Function(
  ffi.Pointer<Utf8> text,
  ffi.Pointer<Utf8> pattern,
);

typedef _CatC = ffi.Int32 Function(
  ffi.Pointer<Utf8> filename,
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> extMapLines,
  ffi.Pointer<Utf8> outName,
  ffi.Size outLen,
);
typedef _CatDart = int Function(
  ffi.Pointer<Utf8> filename,
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> extMapLines,
  ffi.Pointer<Utf8> outName,
  int outLen,
);

typedef _ClassifyC = ffi.Int32 Function(
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> outBuf,
  ffi.Size outLen,
);
typedef _ClassifyDart = int Function(
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> outBuf,
  int outLen,
);

typedef _HlsC = ffi.Int32 Function(
  ffi.Pointer<Utf8> playlistText,
  ffi.Pointer<Utf8> baseUrl,
  ffi.Pointer<Utf8> outBuf,
  ffi.Size outLen,
);
typedef _HlsDart = int Function(
  ffi.Pointer<Utf8> playlistText,
  ffi.Pointer<Utf8> baseUrl,
  ffi.Pointer<Utf8> outBuf,
  int outLen,
);

typedef _AdClearC = ffi.Void Function();
typedef _AdClearDart = void Function();

typedef _AdLoadC = ffi.Int32 Function(ffi.Pointer<Utf8> rulesText);
typedef _AdLoadDart = int Function(ffi.Pointer<Utf8> rulesText);

typedef _AdCountC = ffi.Int32 Function();
typedef _AdCountDart = int Function();

typedef _AdBlockC = ffi.Int32 Function(ffi.Pointer<Utf8> url);
typedef _AdBlockDart = int Function(ffi.Pointer<Utf8> url);

typedef _SplitRangesC = ffi.Int32 Function(
  ffi.Int64 totalSize,
  ffi.Int64 minPartSize,
  ffi.Int64 maxPartCount,
  ffi.Pointer<ffi.Int64> outStarts,
  ffi.Pointer<ffi.Int64> outEnds,
  ffi.Int32 maxOut,
);
typedef _SplitRangesDart = int Function(
  int totalSize,
  int minPartSize,
  int maxPartCount,
  ffi.Pointer<ffi.Int64> outStarts,
  ffi.Pointer<ffi.Int64> outEnds,
  int maxOut,
);

typedef _SplitMidC = ffi.Int32 Function(
  ffi.Int64 safeZone,
  ffi.Int64 currentTo,
  ffi.Pointer<ffi.Int64> outReducedTo,
  ffi.Pointer<ffi.Int64> outNewFrom,
);
typedef _SplitMidDart = int Function(
  int safeZone,
  int currentTo,
  ffi.Pointer<ffi.Int64> outReducedTo,
  ffi.Pointer<ffi.Int64> outNewFrom,
);

typedef _IncompleteC = ffi.Int32 Function(
  ffi.Pointer<Utf8> filename,
  ffi.Int64 downloadId,
  ffi.Pointer<Utf8> outName,
  ffi.Size outLen,
);
typedef _IncompleteDart = int Function(
  ffi.Pointer<Utf8> filename,
  int downloadId,
  ffi.Pointer<Utf8> outName,
  int outLen,
);

typedef _ContentRangeC = ffi.Int32 Function(
  ffi.Pointer<Utf8> headerValue,
  ffi.Pointer<ffi.Int64> outStart,
  ffi.Pointer<ffi.Int64> outEnd,
  ffi.Pointer<ffi.Int64> outTotal,
);
typedef _ContentRangeDart = int Function(
  ffi.Pointer<Utf8> headerValue,
  ffi.Pointer<ffi.Int64> outStart,
  ffi.Pointer<ffi.Int64> outEnd,
  ffi.Pointer<ffi.Int64> outTotal,
);

typedef _StrToStrC = ffi.Int32 Function(
  ffi.Pointer<Utf8> input,
  ffi.Pointer<Utf8> outBuf,
  ffi.Size outLen,
);
typedef _StrToStrDart = int Function(
  ffi.Pointer<Utf8> input,
  ffi.Pointer<Utf8> outBuf,
  int outLen,
);

typedef _GenCurlC = ffi.Int32 Function(
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> headersLines,
  ffi.Pointer<Utf8> user,
  ffi.Pointer<Utf8> pass,
  ffi.Pointer<Utf8> outBuf,
  ffi.Size outLen,
);
typedef _GenCurlDart = int Function(
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> headersLines,
  ffi.Pointer<Utf8> user,
  ffi.Pointer<Utf8> pass,
  ffi.Pointer<Utf8> outBuf,
  int outLen,
);

typedef _MergeSegsC = ffi.Int64 Function(
  ffi.Pointer<Utf8> destPath,
  ffi.Pointer<Utf8> partPathsLines,
);
typedef _MergeSegsDart = int Function(
  ffi.Pointer<Utf8> destPath,
  ffi.Pointer<Utf8> partPathsLines,
);

typedef _EtaC = ffi.Int64 Function(
  ffi.Int64 remainingBytes,
  ffi.Int64 bytesPerSec,
);
typedef _EtaDart = int Function(
  int remainingBytes,
  int bytesPerSec,
);

class ClassifiedMedia {
  final String group; // Video / Audio / Streams / Files
  final String format; // MP4 / M4A / HLS / DASH / ZIP
  final String title;
  final bool hasVideo;
  final bool hasAudio;
  final bool autoMerge;

  const ClassifiedMedia({
    required this.group,
    required this.format,
    required this.title,
    required this.hasVideo,
    required this.hasAudio,
    required this.autoMerge,
  });
}

class HlsVariant {
  final String resolution;
  final int bandwidth;
  final String codecs;
  final String url;

  const HlsVariant({
    required this.resolution,
    required this.bandwidth,
    required this.codecs,
    required this.url,
  });
}

class HlsAudioTrack {
  final String name;
  final String language;
  final String url;

  const HlsAudioTrack({
    required this.name,
    required this.language,
    required this.url,
  });
}

class HlsPlaylist {
  final bool isMaster;
  final List<HlsVariant> variants;
  final List<HlsAudioTrack> audioTracks;
  final List<String> segments;
  final String? initUrl;
  final int durationSec;
  final bool encrypted;

  const HlsPlaylist({
    required this.isMaster,
    this.variants = const [],
    this.audioTracks = const [],
    this.segments = const [],
    this.initUrl,
    this.durationSec = 0,
    this.encrypted = false,
  });
}

class NdmFfi {
  NdmFfi._();

  static ffi.DynamicLibrary? _lib;
  static bool _attempted = false;

  static _VersionDart? _fnVersion;
  static _ChecksumDart? _fnChecksum;
  static _BatchDart? _fnBatch;
  static _DupDart? _fnDup;
  static _WildcardDart? _fnWildcard;
  static _CatDart? _fnCat;
  static _ClassifyDart? _fnClassify;
  static _HlsDart? _fnHls;
  static _AdClearDart? _fnAdClear;
  static _AdLoadDart? _fnAdLoad;
  static _AdLoadDart? _fnAdAppend;
  static _AdCountDart? _fnAdCount;
  static _AdBlockDart? _fnAdBlock;
  static _SplitRangesDart? _fnSplitRanges;
  static _SplitMidDart? _fnSplitMid;
  static _IncompleteDart? _fnIncomplete;
  static _ContentRangeDart? _fnContentRange;
  static _StrToStrDart? _fnSanitizeName;
  static _StrToStrDart? _fnDisposition;
  static _AdBlockDart? _fnValidUrl;
  static _StrToStrDart? _fnExtractUrls;
  static _StrToStrDart? _fnParseCurl;
  static _GenCurlDart? _fnGenCurl;
  static _WildcardDart? _fnUseProxy;
  static _MergeSegsDart? _fnMergeSegs;
  static _EtaDart? _fnEta;
  static _StrToStrDart? _fnDefaultCats;

  static bool get isLoaded {
    _ensureLoaded();
    return _lib != null;
  }

  static void _ensureLoaded() {
    if (_attempted) return;
    _attempted = true;
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        _lib = ffi.DynamicLibrary.open('libndm_engine.so');
        _fnVersion = _lib!
            .lookup<ffi.NativeFunction<_VersionC>>('ndm_engine_version')
            .asFunction();
        _fnChecksum = _lib!
            .lookup<ffi.NativeFunction<_ChecksumC>>('ndm_verify_file_checksum')
            .asFunction();
        _fnBatch = _lib!
            .lookup<ffi.NativeFunction<_BatchC>>('ndm_expand_batch_wildcard')
            .asFunction();
        _fnDup = _lib!
            .lookup<ffi.NativeFunction<_DupC>>('ndm_resolve_duplicate_path')
            .asFunction();
        _fnWildcard = _lib!
            .lookup<ffi.NativeFunction<_WildcardC>>('ndm_wildcard_match')
            .asFunction();
        _fnCat = _lib!
            .lookup<ffi.NativeFunction<_CatC>>('ndm_match_category_ext')
            .asFunction();
        _fnClassify = _lib!
            .lookup<ffi.NativeFunction<_ClassifyC>>('ndm_classify_media_url')
            .asFunction();
        _fnHls = _lib!
            .lookup<ffi.NativeFunction<_HlsC>>('ndm_parse_hls_playlist')
            .asFunction();
        _fnAdClear = _lib!
            .lookup<ffi.NativeFunction<_AdClearC>>('ndm_adblock_clear_rules')
            .asFunction();
        _fnAdLoad = _lib!
            .lookup<ffi.NativeFunction<_AdLoadC>>('ndm_adblock_load_rules')
            .asFunction();
        _fnAdAppend = _lib!
            .lookup<ffi.NativeFunction<_AdLoadC>>('ndm_adblock_append_rules')
            .asFunction();
        _fnAdCount = _lib!
            .lookup<ffi.NativeFunction<_AdCountC>>('ndm_adblock_rule_count')
            .asFunction();
        _fnAdBlock = _lib!
            .lookup<ffi.NativeFunction<_AdBlockC>>('ndm_adblock_should_block')
            .asFunction();
        _fnSplitRanges = _lib!
            .lookup<ffi.NativeFunction<_SplitRangesC>>('ndm_split_to_ranges')
            .asFunction();
        _fnSplitMid = _lib!
            .lookup<ffi.NativeFunction<_SplitMidC>>('ndm_split_part_midpoint')
            .asFunction();
        _fnIncomplete = _lib!
            .lookup<ffi.NativeFunction<_IncompleteC>>('ndm_incomplete_part_filename')
            .asFunction();
        _fnContentRange = _lib!
            .lookup<ffi.NativeFunction<_ContentRangeC>>('ndm_parse_content_range')
            .asFunction();
        _fnSanitizeName = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_sanitize_filename')
            .asFunction();
        _fnDisposition = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_extract_filename_from_disposition')
            .asFunction();
        _fnValidUrl = _lib!
            .lookup<ffi.NativeFunction<_AdBlockC>>('ndm_is_valid_url')
            .asFunction();
        _fnExtractUrls = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_extract_urls')
            .asFunction();
        _fnParseCurl = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_parse_curl')
            .asFunction();
        _fnGenCurl = _lib!
            .lookup<ffi.NativeFunction<_GenCurlC>>('ndm_generate_curl')
            .asFunction();
        _fnUseProxy = _lib!
            .lookup<ffi.NativeFunction<_WildcardC>>('ndm_should_use_proxy')
            .asFunction();
        _fnMergeSegs = _lib!
            .lookup<ffi.NativeFunction<_MergeSegsC>>('ndm_merge_segment_files')
            .asFunction();
        _fnEta = _lib!
            .lookup<ffi.NativeFunction<_EtaC>>('ndm_calc_eta_seconds')
            .asFunction();
        _fnDefaultCats = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_default_categories_tsv')
            .asFunction();
      }
    } catch (_) {
      _lib = null;
    }
  }

  static String get engineVersion {
    _ensureLoaded();
    final fn = _fnVersion;
    if (fn == null) return 'NDM-Fallback';
    return fn().toDartString();
  }

  static String? computeFileChecksum(String filePath, String algorithm) {
    _ensureLoaded();
    final fn = _fnChecksum;
    if (fn == null) return null;

    final pPath = filePath.toNativeUtf8();
    final pAlg = algorithm.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(256).cast<Utf8>();
    try {
      final rc = fn(pPath, pAlg, outBuf, 256);
      if (rc != 0) return null;
      return outBuf.toDartString();
    } finally {
      calloc.free(pPath);
      calloc.free(pAlg);
      calloc.free(outBuf);
    }
  }

  static List<String> expandBatchWildcard(
    String templateUrl, {
    required int fromVal,
    required int toVal,
    int lenMode = 0,
    int customLen = 2,
  }) {
    _ensureLoaded();
    final fn = _fnBatch;
    if (fn != null) {
      final pTmpl = templateUrl.toNativeUtf8();
      const bufSize = 131072;
      final outBuf = calloc<ffi.Uint8>(bufSize).cast<Utf8>();
      try {
        final count = fn(pTmpl, fromVal, toVal, lenMode, customLen, outBuf, bufSize);
        if (count > 0) {
          return outBuf
              .toDartString()
              .split('\n')
              .where((e) => e.isNotEmpty)
              .toList();
        }
      } finally {
        calloc.free(pTmpl);
        calloc.free(outBuf);
      }
    }

    final count = (toVal - fromVal).abs() + 1;
    if (count < 1 || count > 1000) return [];
    final step = toVal >= fromVal ? 1 : -1;
    final width = lenMode == 0
        ? (fromVal.abs() > toVal.abs() ? fromVal.abs() : toVal.abs()).toString().length
        : (lenMode == 2 ? customLen.clamp(1, 10) : 0);
    return List.generate(count, (i) {
      final val = fromVal + i * step;
      final numStr = width > 0 ? val.toString().padLeft(width, '0') : val.toString();
      return templateUrl.replaceAll('*', numStr);
    });
  }

  static String? resolveDuplicatePath(String dir, String filename, {int strategy = 0}) {
    _ensureLoaded();
    final fn = _fnDup;
    if (fn != null) {
      final pDir = dir.toNativeUtf8();
      final pName = filename.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(1024).cast<Utf8>();
      try {
        final rc = fn(pDir, pName, strategy, outBuf, 1024);
        if (rc == 1) return null;
        if (rc == 0) return outBuf.toDartString();
      } finally {
        calloc.free(pDir);
        calloc.free(pName);
        calloc.free(outBuf);
      }
    }
    return '$dir/$filename';
  }

  static bool wildcardMatch(String text, String pattern) {
    _ensureLoaded();
    final fn = _fnWildcard;
    if (fn != null) {
      final pText = text.toNativeUtf8();
      final pPat = pattern.toNativeUtf8();
      try {
        return fn(pText, pPat) == 1;
      } finally {
        calloc.free(pText);
        calloc.free(pPat);
      }
    }
    final escaped = RegExp.escape(pattern).replaceAll(r'\*', '.*').replaceAll(r'\?', '.');
    return RegExp('^$escaped\$', caseSensitive: false).hasMatch(text);
  }

  static String? matchCategory(String filename, String url, String extMapLines) {
    _ensureLoaded();
    final fn = _fnCat;
    if (fn == null) return null;
    final pName = filename.toNativeUtf8();
    final pUrl = url.toNativeUtf8();
    final pMap = extMapLines.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(256).cast<Utf8>();
    try {
      final rc = fn(pName, pUrl, pMap, outBuf, 256);
      if (rc == 1) return outBuf.toDartString();
      return null;
    } finally {
      calloc.free(pName);
      calloc.free(pUrl);
      calloc.free(pMap);
      calloc.free(outBuf);
    }
  }

  static ClassifiedMedia? classifyMediaUrl(String url) {
    _ensureLoaded();
    final fn = _fnClassify;
    if (fn != null) {
      final pUrl = url.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(2048).cast<Utf8>();
      try {
        final rc = fn(pUrl, outBuf, 2048);
        if (rc == 1) {
          final parts = outBuf.toDartString().split('\t');
          if (parts.length >= 6) {
            return ClassifiedMedia(
              group: parts[0],
              format: parts[1],
              title: parts[2],
              hasVideo: parts[3] == '1',
              hasAudio: parts[4] == '1',
              autoMerge: parts[5] == '1',
            );
          }
        }
        return null;
      } finally {
        calloc.free(pUrl);
        calloc.free(outBuf);
      }
    }
    return null;
  }

  static HlsPlaylist? parseHlsPlaylist(String playlistText, String baseUrl) {
    _ensureLoaded();
    final fn = _fnHls;
    if (fn == null) return null;
    final pText = playlistText.toNativeUtf8();
    final pBase = baseUrl.toNativeUtf8();
    const bufSize = 524288; // 512 KB for long playlists
    final outBuf = calloc<ffi.Uint8>(bufSize).cast<Utf8>();
    try {
      final rc = fn(pText, pBase, outBuf, bufSize);
      if (rc != 0) return null;
      final lines = outBuf
          .toDartString()
          .split('\n')
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isEmpty) return null;
      final header = lines.first.split('\t');
      if (header.length >= 2 && header[1] == 'MASTER') {
        final variants = <HlsVariant>[];
        final audios = <HlsAudioTrack>[];
        for (final line in lines.skip(1)) {
          final f = line.split('\t');
          if (f[0] == 'VARIANT' && f.length >= 5) {
            variants.add(HlsVariant(
              resolution: f[1],
              bandwidth: int.tryParse(f[2]) ?? 0,
              codecs: f[3],
              url: f[4],
            ));
          } else if (f[0] == 'AUDIO' && f.length >= 4) {
            audios.add(HlsAudioTrack(name: f[1], language: f[2], url: f[3]));
          }
        }
        return HlsPlaylist(isMaster: true, variants: variants, audioTracks: audios);
      } else if (header.length >= 4 && header[1] == 'MEDIA') {
        final dur = int.tryParse(header[2]) ?? 0;
        final enc = header[3] == '1';
        String? initUrl;
        final segs = <String>[];
        for (final line in lines.skip(1)) {
          final f = line.split('\t');
          if (f[0] == 'INIT' && f.length >= 2) {
            initUrl = f[1];
          } else if (f[0] == 'SEG' && f.length >= 2) {
            segs.add(f[1]);
          }
        }
        return HlsPlaylist(
          isMaster: false,
          segments: segs,
          initUrl: initUrl,
          durationSec: dur,
          encrypted: enc,
        );
      }
      return null;
    } finally {
      calloc.free(pText);
      calloc.free(pBase);
      calloc.free(outBuf);
    }
  }

  static void clearAdBlockRules() {
    _ensureLoaded();
    _fnAdClear?.call();
  }

  static int loadAdBlockRules(String rulesText) {
    _ensureLoaded();
    final fn = _fnAdLoad;
    if (fn == null) return 0;
    final pRules = rulesText.toNativeUtf8();
    try {
      return fn(pRules);
    } finally {
      calloc.free(pRules);
    }
  }

  static int appendAdBlockRules(String rulesText) {
    _ensureLoaded();
    final fn = _fnAdAppend;
    if (fn == null) return 0;
    final pRules = rulesText.toNativeUtf8();
    try {
      return fn(pRules);
    } finally {
      calloc.free(pRules);
    }
  }

  static int get adBlockRuleCount {
    _ensureLoaded();
    final fn = _fnAdCount;
    if (fn == null) return 0;
    return fn();
  }

  static bool shouldBlockUrl(String url) {
    _ensureLoaded();
    final fn = _fnAdBlock;
    if (fn == null) return false;
    final pUrl = url.toNativeUtf8();
    try {
      return fn(pUrl) == 1;
    } finally {
      calloc.free(pUrl);
    }
  }

  /// Exact port of OG SplitToRange.kt (contiguous inclusive byte ranges).
  static List<(int start, int end)> splitToRanges({
    required int totalSize,
    required int minPartSize,
    required int maxPartCount,
  }) {
    _ensureLoaded();
    final fn = _fnSplitRanges;
    if (fn != null && totalSize > 0 && minPartSize > 0 && maxPartCount > 0) {
      final cap = maxPartCount.clamp(1, 256);
      final outStarts = calloc<ffi.Int64>(cap);
      final outEnds = calloc<ffi.Int64>(cap);
      try {
        final count = fn(totalSize, minPartSize, cap, outStarts, outEnds, cap);
        if (count > 0) {
          return List.generate(count, (i) => (outStarts[i], outEnds[i]));
        }
      } finally {
        calloc.free(outStarts);
        calloc.free(outEnds);
      }
    }
    if (totalSize < 1 || minPartSize < 1 || maxPartCount < 1) return const [];
    final minParts = (totalSize + minPartSize - 1) ~/ minPartSize;
    final actual = minParts < maxPartCount ? minParts : maxPartCount;
    final ideal = totalSize ~/ actual;
    final rem = totalSize % actual;
    final ranges = <(int, int)>[];
    var start = 0;
    for (var i = 0; i < actual; i++) {
      var end = start + ideal - 1;
      if (i < rem) end++;
      ranges.add((start, end));
      start = end + 1;
    }
    return ranges;
  }

  /// Exact port of OG PartSplitSupport.kt. Returns (reducedTo, newFrom) or null.
  static (int reducedTo, int newFrom)? splitPartMidpoint({
    required int safeZone,
    required int currentTo,
  }) {
    _ensureLoaded();
    final fn = _fnSplitMid;
    if (fn == null) return null;
    final outReduced = calloc<ffi.Int64>(1);
    final outNewFrom = calloc<ffi.Int64>(1);
    try {
      final ok = fn(safeZone, currentTo, outReduced, outNewFrom);
      if (ok == 1) return (outReduced.value, outNewFrom.value);
      return null;
    } finally {
      calloc.free(outReduced);
      calloc.free(outNewFrom);
    }
  }

  /// Exact port of OG IncompleteFileUtil.kt (UTF-8 255-byte safe .dl-<id>.ndm.part).
  static String incompletePartFilename(String filename, int downloadId) {
    _ensureLoaded();
    final fn = _fnIncomplete;
    if (fn != null) {
      final pName = filename.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(512).cast<Utf8>();
      try {
        if (fn(pName, downloadId, outBuf, 512) == 0) {
          return outBuf.toDartString();
        }
      } finally {
        calloc.free(pName);
        calloc.free(outBuf);
      }
    }
    return '$filename.dl-$downloadId.ndm.part';
  }

  /// Exact port of OG RangeHeaderExtractor.kt.
  static ({int? start, int? end, int? total})? parseContentRange(String headerValue) {
    _ensureLoaded();
    final fn = _fnContentRange;
    if (fn == null) return null;
    final pHeader = headerValue.toNativeUtf8();
    final outS = calloc<ffi.Int64>(1);
    final outE = calloc<ffi.Int64>(1);
    final outT = calloc<ffi.Int64>(1);
    try {
      if (fn(pHeader, outS, outE, outT) == 0) {
        return (
          start: outS.value >= 0 ? outS.value : null,
          end: outE.value >= 0 ? outE.value : null,
          total: outT.value >= 0 ? outT.value : null,
        );
      }
      return null;
    } finally {
      calloc.free(pHeader);
      calloc.free(outS);
      calloc.free(outE);
      calloc.free(outT);
    }
  }

  /// Exact port of OG FilenameFixer.kt.
  static String sanitizeFilename(String rawName) {
    _ensureLoaded();
    final fn = _fnSanitizeName;
    if (fn != null) {
      final pIn = rawName.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(1024).cast<Utf8>();
      try {
        if (fn(pIn, outBuf, 1024) == 0) {
          return outBuf.toDartString();
        }
      } finally {
        calloc.free(pIn);
        calloc.free(outBuf);
      }
    }
    final cleaned = rawName.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'download.bin' : cleaned;
  }

  /// Parses Content-Disposition (RFC 5987 + quoted/bare filename) and sanitizes.
  static String? extractFilenameFromDisposition(String disposition) {
    _ensureLoaded();
    final fn = _fnDisposition;
    if (fn == null) return null;
    final pIn = disposition.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(1024).cast<Utf8>();
    try {
      if (fn(pIn, outBuf, 1024) == 1) {
        return outBuf.toDartString();
      }
      return null;
    } finally {
      calloc.free(pIn);
      calloc.free(outBuf);
    }
  }

  static bool isValidUrl(String url) {
    _ensureLoaded();
    final fn = _fnValidUrl;
    if (fn != null) {
      final pUrl = url.toNativeUtf8();
      try {
        return fn(pUrl) == 1;
      } finally {
        calloc.free(pUrl);
      }
    }
    final uri = Uri.tryParse(url.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'ftp' || uri.scheme == 'file') &&
        (uri.scheme == 'file' || uri.host.isNotEmpty);
  }

  /// Exact port of OG StringUrlExtractor.
  static List<String> extractUrls(String text) {
    _ensureLoaded();
    final fn = _fnExtractUrls;
    if (fn == null) return const [];
    final pIn = text.toNativeUtf8();
    const bufSize = 65536;
    final outBuf = calloc<ffi.Uint8>(bufSize).cast<Utf8>();
    try {
      final count = fn(pIn, outBuf, bufSize);
      if (count > 0) {
        return outBuf.toDartString().split('\n').where((e) => e.isNotEmpty).toList();
      }
      return const [];
    } finally {
      calloc.free(pIn);
      calloc.free(outBuf);
    }
  }

  /// Exact port of OG DownloadCredentialsFromCurl.extract.
  static ({String url, Map<String, String> headers, String? user, String? pass})? parseCurl(String curlCmd) {
    _ensureLoaded();
    final fn = _fnParseCurl;
    if (fn == null) return null;
    final pIn = curlCmd.toNativeUtf8();
    const bufSize = 16384;
    final outBuf = calloc<ffi.Uint8>(bufSize).cast<Utf8>();
    try {
      if (fn(pIn, outBuf, bufSize) != 1) return null;
      String? url;
      final headers = <String, String>{};
      String? user;
      String? pass;
      for (final line in outBuf.toDartString().split('\n')) {
        final f = line.split('\t');
        if (f[0] == 'URL' && f.length >= 2) url = f[1];
        if (f[0] == 'HEADER' && f.length >= 3) headers[f[1]] = f[2];
        if (f[0] == 'USER' && f.length >= 2) user = f[1];
        if (f[0] == 'PASS' && f.length >= 2) pass = f[1];
      }
      if (url == null || url.isEmpty) return null;
      return (url: url, headers: headers, user: user, pass: pass);
    } finally {
      calloc.free(pIn);
      calloc.free(outBuf);
    }
  }

  /// Exact port of OG DownloadCredentialsFromCurl.generateCurlCommands.
  static String generateCurl({
    required String url,
    Map<String, String> headers = const {},
    String? user,
    String? pass,
  }) {
    _ensureLoaded();
    final fn = _fnGenCurl;
    if (fn != null) {
      final pUrl = url.toNativeUtf8();
      final pHeaders = headers.entries.map((e) => '${e.key}: ${e.value}').join('\n').toNativeUtf8();
      final pUser = (user ?? '').toNativeUtf8();
      final pPass = (pass ?? '').toNativeUtf8();
      const bufSize = 16384;
      final outBuf = calloc<ffi.Uint8>(bufSize).cast<Utf8>();
      try {
        if (fn(pUrl, pHeaders, pUser, pPass, outBuf, bufSize) == 0) {
          return outBuf.toDartString();
        }
      } finally {
        calloc.free(pUrl);
        calloc.free(pHeaders);
        calloc.free(pUser);
        calloc.free(pPass);
        calloc.free(outBuf);
      }
    }
    String q(String v) => "'${v.replaceAll("'", "'\"'\"'")}'";
    final sb = StringBuffer('curl ${q(url)}');
    headers.forEach((k, v) => sb.write(' -H ${q('$k: $v')}'));
    if (user != null && user.isNotEmpty) {
      final spec = (pass != null && pass.isNotEmpty) ? '$user:$pass' : user;
      sb.write(' -u ${q(spec)}');
    }
    return sb.toString();
  }

  /// Exact port of OG ProxyManager.shouldUseProxyFor.
  static bool shouldUseProxy(String url, List<String> excludePatterns) {
    if (excludePatterns.isEmpty) return true;
    _ensureLoaded();
    final fn = _fnUseProxy;
    if (fn != null) {
      final pUrl = url.toNativeUtf8();
      final pPat = excludePatterns.join('\n').toNativeUtf8();
      try {
        return fn(pUrl, pPat) == 1;
      } finally {
        calloc.free(pUrl);
        calloc.free(pPat);
      }
    }
    return true;
  }

  /// Native C++20 buffered (256 KiB) sequential segment merge.
  /// Returns total bytes written >= 0, or negative error code if native failed/unavailable.
  static int mergeSegmentFiles(String destPath, List<String> partPaths) {
    _ensureLoaded();
    final fn = _fnMergeSegs;
    if (fn == null) return -100;
    final pDest = destPath.toNativeUtf8();
    final pParts = partPaths.join('\n').toNativeUtf8();
    try {
      return fn(pDest, pParts);
    } finally {
      calloc.free(pDest);
      calloc.free(pParts);
    }
  }

  /// Calculates ETA in seconds using C++20 engine. Returns -1 if unknown/stalled.
  static int calcEtaSeconds(int remainingBytes, int bytesPerSec) {
    _ensureLoaded();
    final fn = _fnEta;
    if (fn != null) {
      return fn(remainingBytes, bytesPerSec);
    }
    if (remainingBytes <= 0) return 0;
    if (bytesPerSec <= 0) return -1;
    return (remainingBytes + bytesPerSec - 1) ~/ bytesPerSec;
  }

  /// Exact OG DefaultCategories.kt table from C++20 engine.
  static List<({String name, String path, List<String> extensions})> defaultCategories(String baseDir) {
    _ensureLoaded();
    final fn = _fnDefaultCats;
    if (fn == null) return const [];
    final pBase = baseDir.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(4096).cast<Utf8>();
    try {
      if (fn(pBase, outBuf, 4096) <= 0) return const [];
      final list = <({String name, String path, List<String> extensions})>[];
      for (final line in outBuf.toDartString().split('\n')) {
        final f = line.split('\t');
        if (f.length >= 3) {
          list.add((
            name: f[0],
            path: f[1],
            extensions: f[2].split(' ').where((e) => e.isNotEmpty).toList(),
          ));
        }
      }
      return list;
    } finally {
      calloc.free(pBase);
      calloc.free(outBuf);
    }
  }
}
