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

typedef _AdLoadC = ffi.Int32 Function(ffi.Pointer<Utf8> rulesText);
typedef _AdLoadDart = int Function(ffi.Pointer<Utf8> rulesText);

typedef _AdCountC = ffi.Int32 Function();
typedef _AdCountDart = int Function();

typedef _AdBlockC = ffi.Int32 Function(ffi.Pointer<Utf8> url);
typedef _AdBlockDart = int Function(ffi.Pointer<Utf8> url);

class NdmFfi {
  NdmFfi._();

  static ffi.DynamicLibrary? _lib;
  static bool _attempted = false;

  static _VersionDart? _fnVersion;
  static _ChecksumDart? _fnChecksum;
  static _BatchDart? _fnBatch;
  static _DupDart? _fnDup;
  static _CatDart? _fnCat;
  static _AdLoadDart? _fnAdLoad;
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
        _fnCat = _lib!
            .lookup<ffi.NativeFunction<_CatC>>('ndm_match_category_ext')
            .asFunction();
        _fnAdLoad = _lib!
            .lookup<ffi.NativeFunction<_AdLoadC>>('ndm_adblock_load_rules')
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

  /// Computes MD5 / SHA-1 / SHA-256 / SHA-512 of a file via C++20 native engine.
  /// Returns null on failure/missing file.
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

  /// Expands wildcard '*' batch template across [fromVal, toVal] (max 1000).
  /// lenMode: 0=Auto, 1=Unspecified, 2=Custom (uses customLen 1..10).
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
      const bufSize = 131072; // 128 KB for up to 1000 URLs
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

    // Safe Dart fallback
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

  /// Resolves duplicate path via C++20 engine.
  /// strategy: 0=AddNumbered, 1=Override, 2=Abort. Returns null on Abort.
  static String? resolveDuplicatePath(String dir, String filename, {int strategy = 0}) {
    _ensureLoaded();
    final fn = _fnDup;
    if (fn != null) {
      final pDir = dir.toNativeUtf8();
      final pName = filename.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(1024).cast<Utf8>();
      try {
        final rc = fn(pDir, pName, strategy, outBuf, 1024);
        if (rc == 1) return null; // Abort
        if (rc == 0) return outBuf.toDartString();
      } finally {
        calloc.free(pDir);
        calloc.free(pName);
        calloc.free(outBuf);
      }
    }
    return '$dir/$filename';
  }

  /// Matches filename/URL against `Category=ext1 ext2` lines via C++20 engine.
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
