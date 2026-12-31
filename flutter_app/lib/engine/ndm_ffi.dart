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
}
