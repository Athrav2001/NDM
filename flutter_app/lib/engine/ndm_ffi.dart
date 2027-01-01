import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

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

typedef _AesDecryptFileC = ffi.Int64 Function(
  ffi.Pointer<Utf8> inPath,
  ffi.Pointer<Utf8> outPath,
  ffi.Pointer<ffi.Uint8> key,
  ffi.Pointer<ffi.Uint8> iv,
);
typedef _AesDecryptFileDart = int Function(
  ffi.Pointer<Utf8> inPath,
  ffi.Pointer<Utf8> outPath,
  ffi.Pointer<ffi.Uint8> key,
  ffi.Pointer<ffi.Uint8> iv,
);
typedef _AesDecryptC = ffi.Int64 Function(
  ffi.Pointer<ffi.Uint8> data,
  ffi.Size dataLength,
  ffi.Pointer<ffi.Uint8> key,
  ffi.Pointer<ffi.Uint8> iv,
  ffi.Pointer<ffi.Uint8> outData,
  ffi.Int32 unpadPkcs7,
);
typedef _AesDecryptDart = int Function(
  ffi.Pointer<ffi.Uint8> data,
  int dataLength,
  ffi.Pointer<ffi.Uint8> key,
  ffi.Pointer<ffi.Uint8> iv,
  ffi.Pointer<ffi.Uint8> outData,
  int unpadPkcs7,
);

typedef _AdBlockExC = ffi.Int32 Function(
  ffi.Pointer<Utf8> requestUrl,
  ffi.Pointer<Utf8> pageUrl,
  ffi.Int32 isMainFrame,
);
typedef _AdBlockExDart = int Function(
  ffi.Pointer<Utf8> requestUrl,
  ffi.Pointer<Utf8> pageUrl,
  int isMainFrame,
);

typedef _ResolveUrlC = ffi.Int32 Function(
  ffi.Pointer<Utf8> input,
  ffi.Int32 engineId,
  ffi.Pointer<Utf8> outUrl,
  ffi.Size outLen,
);
typedef _ResolveUrlDart = int Function(
  ffi.Pointer<Utf8> input,
  int engineId,
  ffi.Pointer<Utf8> outUrl,
  int outLen,
);

typedef _ValidateResumeC = ffi.Int32 Function(
  ffi.Pointer<Utf8> oldEtag,
  ffi.Pointer<Utf8> newEtag,
  ffi.Pointer<Utf8> oldLastMod,
  ffi.Pointer<Utf8> newLastMod,
  ffi.Int64 oldSize,
  ffi.Int64 newSize,
);
typedef _ValidateResumeDart = int Function(
  ffi.Pointer<Utf8> oldEtag,
  ffi.Pointer<Utf8> newEtag,
  ffi.Pointer<Utf8> oldLastMod,
  ffi.Pointer<Utf8> newLastMod,
  int oldSize,
  int newSize,
);

typedef _FreeDiskC = ffi.Int64 Function(ffi.Pointer<Utf8> dirPath);
typedef _FreeDiskDart = int Function(ffi.Pointer<Utf8> dirPath);

typedef _CheckSpaceC = ffi.Int32 Function(
  ffi.Int64 requiredBytes,
  ffi.Int64 freeBytes,
  ffi.Int64 safetyMarginBytes,
);
typedef _CheckSpaceDart = int Function(
  int requiredBytes,
  int freeBytes,
  int safetyMarginBytes,
);

typedef _RetryDelayC = ffi.Int32 Function(
  ffi.Int32 attemptIndex,
  ffi.Int32 maxRetries,
);
typedef _RetryDelayDart = int Function(
  int attemptIndex,
  int maxRetries,
);

typedef _YtDlpFallbackC = ffi.Int32 Function(
  ffi.Pointer<Utf8> url,
  ffi.Int32 httpStatus,
  ffi.Pointer<Utf8> contentType,
);
typedef _YtDlpFallbackDart = int Function(
  ffi.Pointer<Utf8> url,
  int httpStatus,
  ffi.Pointer<Utf8> contentType,
);

typedef _PreallocC = ffi.Int32 Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Int64 sizeBytes,
);
typedef _PreallocDart = int Function(
  ffi.Pointer<Utf8> filePath,
  int sizeBytes,
);

typedef _AtomicWriteC = ffi.Int32 Function(
  ffi.Pointer<Utf8> destPath,
  ffi.Pointer<ffi.Uint8> content,
  ffi.Size contentLen,
);
typedef _AtomicWriteDart = int Function(
  ffi.Pointer<Utf8> destPath,
  ffi.Pointer<ffi.Uint8> content,
  int contentLen,
);

typedef _ReadFileC = ffi.Int64 Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<ffi.Uint8> outContent,
  ffi.Size outCapacity,
);
typedef _ReadFileDart = int Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<ffi.Uint8> outContent,
  int outCapacity,
);

typedef _AppendFileC = ffi.Int32 Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<ffi.Uint8> content,
  ffi.Size contentLen,
);
typedef _AppendFileDart = int Function(
  ffi.Pointer<Utf8> filePath,
  ffi.Pointer<ffi.Uint8> content,
  int contentLen,
);
typedef _DeleteFileC = ffi.Int32 Function(ffi.Pointer<Utf8> filePath);
typedef _DeleteFileDart = int Function(ffi.Pointer<Utf8> filePath);
typedef _SchedulerStartC = ffi.Int32 Function(ffi.Int64 id, ffi.Int32 maxActive);
typedef _SchedulerStartDart = int Function(int id, int maxActive);
typedef _SchedulerFinishC = ffi.Int64 Function(ffi.Int64 id);
typedef _SchedulerFinishDart = int Function(int id);
typedef _SchedulerCancelC = ffi.Int32 Function(
  ffi.Int64 id,
  ffi.Pointer<ffi.Int64> promotedId,
);
typedef _SchedulerCancelDart = int Function(int id, ffi.Pointer<ffi.Int64> promotedId);
typedef _SchedulerActiveC = ffi.Int32 Function(ffi.Int64 id);
typedef _SchedulerActiveDart = int Function(int id);
typedef _SchedulerCountC = ffi.Int32 Function();
typedef _SchedulerCountDart = int Function();
typedef _SpeedLimitC = ffi.Int32 Function(ffi.Int64 id, ffi.Int64 chunkBytes, ffi.Int64 limitBps);
typedef _SpeedLimitDart = int Function(int id, int chunkBytes, int limitBps);
typedef _SpeedLimitResetC = ffi.Void Function(ffi.Int64 id);
typedef _SpeedLimitResetDart = void Function(int id);
typedef _RetryNextC = ffi.Int32 Function(ffi.Int64 id, ffi.Int32 maxRetries);
typedef _RetryNextDart = int Function(int id, int maxRetries);
typedef _RetryResetC = ffi.Void Function(ffi.Int64 id);
typedef _RetryResetDart = void Function(int id);
typedef _EffectiveLimitC = ffi.Int64 Function(ffi.Int32 itemLimitKb, ffi.Int32 globalLimitKb);
typedef _EffectiveLimitDart = int Function(int itemLimitKb, int globalLimitKb);
typedef _HttpGetC = ffi.Int32 Function(
  ffi.Int64 downloadId,
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> headersLines,
  ffi.Pointer<Utf8> destPath,
  ffi.Int64 rangeStart,
  ffi.Int64 rangeEnd,
  ffi.Int64 speedLimitBps,
  ffi.Int32 append,
  ffi.Pointer<ffi.Int32> httpStatus,
  ffi.Pointer<ffi.Int64> bytesWritten,
);
typedef _HttpGetDart = int Function(
  int downloadId,
  ffi.Pointer<Utf8> url,
  ffi.Pointer<Utf8> headersLines,
  ffi.Pointer<Utf8> destPath,
  int rangeStart,
  int rangeEnd,
  int speedLimitBps,
  int append,
  ffi.Pointer<ffi.Int32> httpStatus,
  ffi.Pointer<ffi.Int64> bytesWritten,
);
typedef _HttpCancelC = ffi.Void Function(ffi.Int64 downloadId);
typedef _HttpCancelDart = void Function(int downloadId);
typedef _FileSizeC = ffi.Int64 Function(ffi.Pointer<Utf8> filePath);
typedef _FileSizeDart = int Function(ffi.Pointer<Utf8> filePath);
typedef _QueuePairC = ffi.Int32 Function(ffi.Int64 queueId, ffi.Int64 downloadId);
typedef _QueuePairDart = int Function(int queueId, int downloadId);
typedef _QueueMoveC = ffi.Int32 Function(ffi.Int64 queueId, ffi.Int64 downloadId, ffi.Int32 offset);
typedef _QueueMoveDart = int Function(int queueId, int downloadId, int offset);
typedef _QueueStartC = ffi.Int64 Function(ffi.Int64 queueId, ffi.Int32 maxActive);
typedef _QueueStartDart = int Function(int queueId, int maxActive);
typedef _QueueSetC = ffi.Int32 Function(ffi.Int64 queueId, ffi.Int32 running);
typedef _QueueSetDart = int Function(int queueId, int running);
typedef _QueueCountC = ffi.Int32 Function(ffi.Int64 queueId);
typedef _QueueCountDart = int Function(int queueId);
typedef _ScheduleNextC = ffi.Int64 Function(ffi.Int64 nowMs, ffi.Int32 daysMask, ffi.Int32 hour, ffi.Int32 minute);
typedef _ScheduleNextDart = int Function(int nowMs, int daysMask, int hour, int minute);
typedef _PartRemainingC = ffi.Int64 Function(ffi.Int64 current, ffi.Int64 safeZone);
typedef _PartRemainingDart = int Function(int current, int safeZone);
typedef _PartExtendC = ffi.Int32 Function(ffi.Int64 current, ffi.Int64 partTo, ffi.Int32 blind, ffi.Int64 safeZone, ffi.Pointer<ffi.Int64> outSafe);
typedef _PartExtendDart = int Function(int current, int partTo, int blind, int safeZone, ffi.Pointer<ffi.Int64> outSafe);
typedef _PercentC = ffi.Int32 Function(ffi.Int64 proceeded, ffi.Int64 contentLength);
typedef _PercentDart = int Function(int proceeded, int contentLength);
typedef _LastModifiedC = ffi.Int64 Function(ffi.Pointer<Utf8> value);
typedef _LastModifiedDart = int Function(ffi.Pointer<Utf8> value);
typedef _HttpInfoC = ffi.Int32 Function(ffi.Int32 status, ffi.Pointer<Utf8> url, ffi.Pointer<Utf8> headers, ffi.Pointer<ffi.Int32> success, ffi.Pointer<ffi.Int64> length, ffi.Pointer<ffi.Int64> total, ffi.Pointer<ffi.Int32> resume, ffi.Pointer<ffi.Int32> auth, ffi.Pointer<ffi.Int32> basic, ffi.Pointer<ffi.Int32> web, ffi.Pointer<Utf8> filename, ffi.Size filenameCapacity);
typedef _HttpInfoDart = int Function(int status, ffi.Pointer<Utf8> url, ffi.Pointer<Utf8> headers, ffi.Pointer<ffi.Int32> success, ffi.Pointer<ffi.Int64> length, ffi.Pointer<ffi.Int64> total, ffi.Pointer<ffi.Int32> resume, ffi.Pointer<ffi.Int32> auth, ffi.Pointer<ffi.Int32> basic, ffi.Pointer<ffi.Int32> web, ffi.Pointer<Utf8> filename, int filenameCapacity);
typedef _ReplaceExtC = ffi.Int32 Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> extension, ffi.Int32 append, ffi.Pointer<Utf8> out, ffi.Size capacity);
typedef _ReplaceExtDart = int Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> extension, int append, ffi.Pointer<Utf8> out, int capacity);
typedef _PartRetryC = ffi.Int32 Function(ffi.Int32 kind, ffi.Int32 code, ffi.Int32 tries, ffi.Int32 maxTries);
typedef _PartRetryDart = int Function(int kind, int code, int tries, int maxTries);
typedef _PartValidateC = ffi.Int32 Function(ffi.Int32 strict, ffi.Int64 expected, ffi.Int64 actual, ffi.Int32 hasRange, ffi.Int64 rangeStart, ffi.Int64 requestedStart);
typedef _PartValidateDart = int Function(int strict, int expected, int actual, int hasRange, int rangeStart, int requestedStart);
typedef _GoogleChunkC = ffi.Int64 Function(ffi.Pointer<Utf8> url, ffi.Int64 current, ffi.Int64 partTo, ffi.Int32 blind);
typedef _GoogleChunkDart = int Function(ffi.Pointer<Utf8> url, int current, int partTo, int blind);
typedef _ExceptionDescribeC = ffi.Int32 Function(ffi.Int32 kind, ffi.Int64 first, ffi.Int64 second, ffi.Int32 httpCode, ffi.Pointer<Utf8> firstText, ffi.Pointer<Utf8> secondText, ffi.Pointer<Utf8> message, ffi.Size capacity, ffi.Pointer<ffi.Int32> critical);
typedef _ExceptionDescribeDart = int Function(int kind, int first, int second, int httpCode, ffi.Pointer<Utf8> firstText, ffi.Pointer<Utf8> secondText, ffi.Pointer<Utf8> message, int capacity, ffi.Pointer<ffi.Int32> critical);
typedef _PathDuplicateC = ffi.Int32 Function(ffi.Pointer<Utf8> target, ffi.Pointer<Utf8> folder, ffi.Pointer<Utf8> filename);
typedef _PathDuplicateDart = int Function(ffi.Pointer<Utf8> target, ffi.Pointer<Utf8> folder, ffi.Pointer<Utf8> filename);
typedef _OneStringC = ffi.Int32 Function(ffi.Pointer<Utf8> value);
typedef _OneStringDart = int Function(ffi.Pointer<Utf8> value);
typedef _TwoStringIntC = ffi.Int32 Function(ffi.Pointer<Utf8> first, ffi.Pointer<Utf8> second);
typedef _TwoStringIntDart = int Function(ffi.Pointer<Utf8> first, ffi.Pointer<Utf8> second);
typedef _CategoryAcceptsC = ffi.Int32 Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> url, ffi.Pointer<Utf8> fileTypes, ffi.Pointer<Utf8> urlPatterns);
typedef _CategoryAcceptsDart = int Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> url, ffi.Pointer<Utf8> fileTypes, ffi.Pointer<Utf8> urlPatterns);
typedef _CompletionCallbackC = ffi.Void Function(ffi.Int32 eventKind, ffi.Int64 objectId, ffi.Pointer<ffi.Void> userData);
typedef _CompletionCallbackDart = void Function(int eventKind, int objectId, ffi.Pointer<ffi.Void> userData);
typedef _SetCompletionCallbackC = ffi.Void Function(ffi.Pointer<ffi.NativeFunction<_CompletionCallbackC>> callback, ffi.Pointer<ffi.Void> userData);
typedef _SetCompletionCallbackDart = void Function(ffi.Pointer<ffi.NativeFunction<_CompletionCallbackC>> callback, ffi.Pointer<ffi.Void> userData);
typedef _DispatchCompletionC = ffi.Void Function(ffi.Int32 eventKind, ffi.Int64 objectId);
typedef _DispatchCompletionDart = void Function(int eventKind, int objectId);
typedef _DuplicateStrategyC = ffi.Int32 Function(ffi.Int32 strategy);
typedef _DuplicateStrategyDart = int Function(int strategy);
typedef _ExtensionC = ffi.Int32 Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> out, ffi.Size capacity);
typedef _ExtensionDart = int Function(ffi.Pointer<Utf8> filename, ffi.Pointer<Utf8> out, int capacity);
typedef _NumberedCandidateC = ffi.Int32 Function(ffi.Pointer<Utf8> path, ffi.Int64 index, ffi.Pointer<Utf8> out, ffi.Size capacity);
typedef _NumberedCandidateDart = int Function(ffi.Pointer<Utf8> path, int index, ffi.Pointer<Utf8> out, int capacity);
typedef _DiskRemainingC = ffi.Int64 Function(ffi.Pointer<Utf8> path);
typedef _DiskRemainingDart = int Function(ffi.Pointer<Utf8> path);
typedef _SwapC = ffi.Int32 Function(ffi.Pointer<ffi.Int64> values, ffi.Int32 count, ffi.Int32 first, ffi.Int32 second);
typedef _SwapDart = int Function(ffi.Pointer<ffi.Int64> values, int count, int first, int second);
typedef _IntervalC = ffi.Int64 Function(ffi.Int64 now, ffi.Int64 interval);
typedef _IntervalDart = int Function(int now, int interval);
typedef _KeyLockC = ffi.Int32 Function(ffi.Pointer<Utf8> key);
typedef _KeyLockDart = int Function(ffi.Pointer<Utf8> key);
typedef _NativeLogC = ffi.Int32 Function(ffi.Int32 level, ffi.Pointer<Utf8> tag, ffi.Pointer<Utf8> message);
typedef _NativeLogDart = int Function(int level, ffi.Pointer<Utf8> tag, ffi.Pointer<Utf8> message);
typedef _ClassifyExceptionC = ffi.Int32 Function(ffi.Int32 kind, ffi.Int32 httpCode);
typedef _ClassifyExceptionDart = int Function(int kind, int httpCode);
typedef _DbWriteC = ffi.Int32 Function(ffi.Pointer<Utf8> folder, ffi.Int64 id, ffi.Pointer<ffi.Uint8> data, ffi.Size length);
typedef _DbWriteDart = int Function(ffi.Pointer<Utf8> folder, int id, ffi.Pointer<ffi.Uint8> data, int length);
typedef _DbReadC = ffi.Int64 Function(ffi.Pointer<Utf8> folder, ffi.Int64 id, ffi.Pointer<ffi.Uint8> out, ffi.Size capacity);
typedef _DbReadDart = int Function(ffi.Pointer<Utf8> folder, int id, ffi.Pointer<ffi.Uint8> out, int capacity);
typedef _DbRemoveC = ffi.Int32 Function(ffi.Pointer<Utf8> folder, ffi.Int64 id);
typedef _DbRemoveDart = int Function(ffi.Pointer<Utf8> folder, int id);
typedef _DbListC = ffi.Int32 Function(ffi.Pointer<Utf8> folder, ffi.Pointer<ffi.Int64> ids, ffi.Int32 capacity);
typedef _DbListDart = int Function(ffi.Pointer<Utf8> folder, ffi.Pointer<ffi.Int64> ids, int capacity);
typedef _DbLastC = ffi.Int64 Function(ffi.Pointer<Utf8> folder);
typedef _DbLastDart = int Function(ffi.Pointer<Utf8> folder);
typedef _DestOpenC = ffi.Int32 Function(ffi.Pointer<Utf8> path, ffi.Int64 seek, ffi.Int32 truncate, ffi.Pointer<ffi.Int64> handle);
typedef _DestOpenDart = int Function(ffi.Pointer<Utf8> path, int seek, int truncate, ffi.Pointer<ffi.Int64> handle);
typedef _DestWriteC = ffi.Int64 Function(ffi.Int64 handle, ffi.Pointer<ffi.Uint8> bytes, ffi.Size length);
typedef _DestWriteDart = int Function(int handle, ffi.Pointer<ffi.Uint8> bytes, int length);
typedef _DestHandleC = ffi.Int32 Function(ffi.Int64 handle);
typedef _DestHandleDart = int Function(int handle);
typedef _QueueSaveC = ffi.Int32 Function(ffi.Pointer<Utf8> path, ffi.Int64 queueId, ffi.Int32 maxActive, ffi.Int32 running, ffi.Pointer<ffi.Int64> ids, ffi.Int32 count);
typedef _QueueSaveDart = int Function(ffi.Pointer<Utf8> path, int queueId, int maxActive, int running, ffi.Pointer<ffi.Int64> ids, int count);
typedef _QueueLoadC = ffi.Int32 Function(ffi.Pointer<Utf8> path, ffi.Pointer<ffi.Int64> queueId, ffi.Pointer<ffi.Int32> maxActive, ffi.Pointer<ffi.Int32> running, ffi.Pointer<ffi.Int64> ids, ffi.Int32 capacity);
typedef _QueueLoadDart = int Function(ffi.Pointer<Utf8> path, ffi.Pointer<ffi.Int64> queueId, ffi.Pointer<ffi.Int32> maxActive, ffi.Pointer<ffi.Int32> running, ffi.Pointer<ffi.Int64> ids, int capacity);

typedef _KeepAliveC = ffi.Int32 Function(
  ffi.Int32 activeDownloads,
  ffi.Int32 mergingCount,
  ffi.Int32 ytdlpExtracting,
);
typedef _KeepAliveDart = int Function(
  int activeDownloads,
  int mergingCount,
  int ytdlpExtracting,
);

typedef _ManagerInitC = ffi.Int32 Function(ffi.Pointer<Utf8> storageDir);
typedef _ManagerInitDart = int Function(ffi.Pointer<Utf8> storageDir);
typedef _ManagerRecoverC = ffi.Int32 Function();
typedef _ManagerRecoverDart = int Function();
typedef _ManagerAddHttpC = ffi.Int64 Function(
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
);
typedef _ManagerAddHttpDart = int Function(
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
);
typedef _ManagerAddHlsC = ffi.Int64 Function(
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Int32,
);
typedef _ManagerAddHlsDart = int Function(
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int,
);
typedef _ManagerIdC = ffi.Int32 Function(ffi.Int64 id);
typedef _ManagerIdDart = int Function(int id);
typedef _ManagerRemoveC = ffi.Int32 Function(ffi.Int64 id, ffi.Int32 removeOutput);
typedef _ManagerRemoveDart = int Function(int id, int removeOutput);
typedef _ManagerJsonC = ffi.Int64 Function(ffi.Pointer<Utf8> output, ffi.Size capacity);
typedef _ManagerJsonDart = int Function(ffi.Pointer<Utf8> output, int capacity);
typedef _ManagerEventC = ffi.Void Function(
  ffi.Int32 kind, ffi.Int64 id, ffi.Int32 status, ffi.Int64 downloaded,
  ffi.Int64 total, ffi.Int32 hasError, ffi.Pointer<ffi.Void> userData,
);
typedef _ManagerEventDart = void Function(
  int kind, int id, int status, int downloaded, int total, int hasError,
  ffi.Pointer<ffi.Void> userData,
);
typedef _SetManagerEventC = ffi.Void Function(
  ffi.Pointer<ffi.NativeFunction<_ManagerEventC>> callback, ffi.Pointer<ffi.Void> userData,
);
typedef _SetManagerEventDart = void Function(
  ffi.Pointer<ffi.NativeFunction<_ManagerEventC>> callback, ffi.Pointer<ffi.Void> userData,
);

typedef NdmManagerEventHandler = void Function(
  int kind, int id, int status, int downloaded, int total, bool hasError,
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
  final int mediaSequence;
  final String? keyMethod;
  final String? keyUri;
  final String? keyIvHex;

  const HlsPlaylist({
    required this.isMaster,
    this.variants = const [],
    this.audioTracks = const [],
    this.segments = const [],
    this.initUrl,
    this.durationSec = 0,
    this.encrypted = false,
    this.mediaSequence = 0,
    this.keyMethod,
    this.keyUri,
    this.keyIvHex,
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
  static _AesDecryptFileDart? _fnAesDecryptFile;
  static _AesDecryptDart? _fnAesDecrypt;
  static _AdBlockExDart? _fnAdBlockEx;
  static _ResolveUrlDart? _fnResolveUrl;
  static _StrToStrDart? _fnMediaQuality;
  static _ValidateResumeDart? _fnValidateResume;
  static _FreeDiskDart? _fnFreeDisk;
  static _CheckSpaceDart? _fnCheckSpace;
  static _RetryDelayDart? _fnRetryDelay;
  static _YtDlpFallbackDart? _fnYtDlpFallback;
  static _PreallocDart? _fnPrealloc;
  static _AtomicWriteDart? _fnAtomicWrite;
  static _ReadFileDart? _fnReadFile;
  static _AppendFileDart? _fnAppendFile;
  static _DeleteFileDart? _fnDeleteFile;
  static _SchedulerStartDart? _fnSchedulerStart;
  static _SchedulerFinishDart? _fnSchedulerFinish;
  static _SchedulerCancelDart? _fnSchedulerCancel;
  static _SchedulerActiveDart? _fnSchedulerActive;
  static _SchedulerCountDart? _fnSchedulerCount;
  static _SchedulerCountDart? _fnSchedulerClearPending;
  static _SpeedLimitDart? _fnSpeedLimit;
  static _SpeedLimitResetDart? _fnSpeedLimitReset;
  static _RetryNextDart? _fnRetryNext;
  static _RetryResetDart? _fnRetryReset;
  static _EffectiveLimitDart? _fnEffectiveLimit;
  static _HttpGetDart? _fnHttpGet;
  static _HttpCancelDart? _fnHttpCancel;
  static _FileSizeDart? _fnFileSize;
  static _QueuePairDart? _fnQueueAdd;
  static _QueuePairDart? _fnQueueRemove;
  static _QueueMoveDart? _fnQueueMove;
  static _QueueStartDart? _fnQueueStartNext;
  static _QueuePairDart? _fnQueueFinish;
  static _QueueSetDart? _fnQueueSetRunning;
  static _QueueCountDart? _fnQueueActiveCount;
  static _QueueCountDart? _fnQueueItemCount;
  static _ScheduleNextDart? _fnScheduleNext;
  static _PartRemainingDart? _fnPartRemainingSafe;
  static _PartExtendDart? _fnPartExtendSafe;
  static _PercentDart? _fnCalcPercent;
  static _LastModifiedDart? _fnLastModified;
  static _HttpInfoDart? _fnHttpInfo;
  static _ReplaceExtDart? _fnReplaceExtension;
  static _PartRetryDart? _fnPartRetryAction;
  static _PartValidateDart? _fnPartValidateResponse;
  static _GoogleChunkDart? _fnGoogleChunkEnd;
  static _ExceptionDescribeDart? _fnExceptionDescribe;
  static _PathDuplicateDart? _fnPathDuplicate;
  static _OneStringDart? _fnCreateSparse;
  static _OneStringDart? _fnCanSparse;
  static _DuplicateStrategyDart? _fnDuplicateStrategy;
  static _ExtensionDart? _fnExtension;
  static _NumberedCandidateDart? _fnNumberedCandidate;
  static _DiskRemainingDart? _fnDiskRemaining;
  static _SwapDart? _fnSwap;
  static _IntervalDart? _fnInterval;
  static _KeyLockDart? _fnKeyLockAcquire;
  static _KeyLockDart? _fnKeyLockRelease;
  static _NativeLogDart? _fnNativeLog;
  static _ClassifyExceptionDart? _fnClassifyException;
  static _DbWriteDart? _fnDbWrite;
  static _DbReadDart? _fnDbRead;
  static _DbRemoveDart? _fnDbRemove;
  static _DbListDart? _fnDbList;
  static _DbLastDart? _fnDbLast;
  static _DestOpenDart? _fnDestOpen;
  static _DestWriteDart? _fnDestWrite;
  static _DestHandleDart? _fnDestFlush;
  static _DestHandleDart? _fnDestClose;
  static _QueueSaveDart? _fnQueueSave;
  static _QueueLoadDart? _fnQueueLoad;
  static _AdBlockDart? _fnFileExists;
  static _KeepAliveDart? _fnKeepAlive;
  static _StrToStrDart? _fnFaviconUrl;
  static _OneStringDart? _fnCategoriesValidate;
  static _TwoStringIntDart? _fnCategoriesWrite;
  static _StrToStrDart? _fnCategoriesRead;
  static _CategoryAcceptsDart? _fnCategoryAccepts;
  static _TwoStringIntDart? _fnPerHostMatch;
  static _SetCompletionCallbackDart? _fnSetCompletionCallback;
  static _DispatchCompletionDart? _fnDispatchCompletion;
  static ffi.NativeCallable<_CompletionCallbackC>? _completionNativeCallable;
  static _ManagerInitDart? _fnManagerInit;
  static _ManagerRecoverDart? _fnManagerRecover;
  static _ManagerAddHttpDart? _fnManagerAddHttp;
  static _ManagerAddHlsDart? _fnManagerAddHls;
  static _ManagerIdDart? _fnManagerStart;
  static _ManagerIdDart? _fnManagerPause;
  static _ManagerIdDart? _fnManagerResume;
  static _ManagerIdDart? _fnManagerCancel;
  static _ManagerRemoveDart? _fnManagerRemove;
  static _ManagerJsonDart? _fnManagerGetItemsJson;
  static _SetManagerEventDart? _fnSetManagerEventCallback;
  static ffi.NativeCallable<_ManagerEventC>? _managerNativeCallable;
  static NdmManagerEventHandler? _managerEventHandler;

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
        _fnAesDecryptFile = _lib!
            .lookup<ffi.NativeFunction<_AesDecryptFileC>>('ndm_aes128_cbc_decrypt_file')
            .asFunction();
        _fnAesDecrypt = _lib!
            .lookup<ffi.NativeFunction<_AesDecryptC>>('ndm_aes128_cbc_decrypt')
            .asFunction();
        _fnAdBlockEx = _lib!
            .lookup<ffi.NativeFunction<_AdBlockExC>>('ndm_adblock_should_block_ex')
            .asFunction();
        _fnResolveUrl = _lib!
            .lookup<ffi.NativeFunction<_ResolveUrlC>>('ndm_resolve_browser_input')
            .asFunction();
        _fnMediaQuality = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_extract_media_quality')
            .asFunction();
        _fnValidateResume = _lib!
            .lookup<ffi.NativeFunction<_ValidateResumeC>>('ndm_validate_resume_metadata')
            .asFunction();
        _fnFreeDisk = _lib!
            .lookup<ffi.NativeFunction<_FreeDiskC>>('ndm_get_free_disk_bytes')
            .asFunction();
        _fnCheckSpace = _lib!
            .lookup<ffi.NativeFunction<_CheckSpaceC>>('ndm_check_storage_space')
            .asFunction();
        _fnRetryDelay = _lib!
            .lookup<ffi.NativeFunction<_RetryDelayC>>('ndm_calc_retry_delay_ms')
            .asFunction();
        _fnYtDlpFallback = _lib!
            .lookup<ffi.NativeFunction<_YtDlpFallbackC>>('ndm_should_fallback_to_ytdlp')
            .asFunction();
        _fnPrealloc = _lib!
            .lookup<ffi.NativeFunction<_PreallocC>>('ndm_preallocate_file')
            .asFunction();
        _fnAtomicWrite = _lib!
            .lookup<ffi.NativeFunction<_AtomicWriteC>>('ndm_atomic_write_file')
            .asFunction();
        _fnReadFile = _lib!
            .lookup<ffi.NativeFunction<_ReadFileC>>('ndm_read_file')
            .asFunction();
        _fnAppendFile = _lib!
            .lookup<ffi.NativeFunction<_AppendFileC>>('ndm_append_file')
            .asFunction();
        _fnDeleteFile = _lib!
            .lookup<ffi.NativeFunction<_DeleteFileC>>('ndm_delete_file')
            .asFunction();
        _fnSchedulerStart = _lib!
            .lookup<ffi.NativeFunction<_SchedulerStartC>>('ndm_scheduler_start')
            .asFunction();
        _fnSchedulerFinish = _lib!
            .lookup<ffi.NativeFunction<_SchedulerFinishC>>('ndm_scheduler_finish')
            .asFunction();
        _fnSchedulerCancel = _lib!
            .lookup<ffi.NativeFunction<_SchedulerCancelC>>('ndm_scheduler_cancel')
            .asFunction();
        _fnSchedulerActive = _lib!
            .lookup<ffi.NativeFunction<_SchedulerActiveC>>('ndm_scheduler_is_active')
            .asFunction();
        _fnSchedulerCount = _lib!
            .lookup<ffi.NativeFunction<_SchedulerCountC>>('ndm_scheduler_active_count')
            .asFunction();
        _fnSchedulerClearPending = _lib!
            .lookup<ffi.NativeFunction<_SchedulerCountC>>('ndm_scheduler_clear_pending')
            .asFunction();
        _fnSpeedLimit = _lib!
            .lookup<ffi.NativeFunction<_SpeedLimitC>>('ndm_speed_limit_delay_ms')
            .asFunction();
        _fnSpeedLimitReset = _lib!
            .lookup<ffi.NativeFunction<_SpeedLimitResetC>>('ndm_speed_limit_reset')
            .asFunction();
        _fnRetryNext = _lib!
            .lookup<ffi.NativeFunction<_RetryNextC>>('ndm_retry_next_delay_ms')
            .asFunction();
        _fnRetryReset = _lib!
            .lookup<ffi.NativeFunction<_RetryResetC>>('ndm_retry_reset')
            .asFunction();
        _fnEffectiveLimit = _lib!
            .lookup<ffi.NativeFunction<_EffectiveLimitC>>('ndm_effective_speed_limit_bps')
            .asFunction();
        _fnHttpGet = _lib!
            .lookup<ffi.NativeFunction<_HttpGetC>>('ndm_http_get_to_file')
            .asFunction();
        _fnHttpCancel = _lib!
            .lookup<ffi.NativeFunction<_HttpCancelC>>('ndm_http_cancel')
            .asFunction();
        _fnFileSize = _lib!
            .lookup<ffi.NativeFunction<_FileSizeC>>('ndm_file_size_bytes')
            .asFunction();
        _fnQueueAdd = _lib!.lookup<ffi.NativeFunction<_QueuePairC>>('ndm_queue_add').asFunction();
        _fnQueueRemove = _lib!.lookup<ffi.NativeFunction<_QueuePairC>>('ndm_queue_remove').asFunction();
        _fnQueueMove = _lib!.lookup<ffi.NativeFunction<_QueueMoveC>>('ndm_queue_move').asFunction();
        _fnQueueStartNext = _lib!.lookup<ffi.NativeFunction<_QueueStartC>>('ndm_queue_start_next').asFunction();
        _fnQueueFinish = _lib!.lookup<ffi.NativeFunction<_QueuePairC>>('ndm_queue_finish').asFunction();
        _fnQueueSetRunning = _lib!.lookup<ffi.NativeFunction<_QueueSetC>>('ndm_queue_set_running').asFunction();
        _fnQueueActiveCount = _lib!.lookup<ffi.NativeFunction<_QueueCountC>>('ndm_queue_active_count').asFunction();
        _fnQueueItemCount = _lib!.lookup<ffi.NativeFunction<_QueueCountC>>('ndm_queue_item_count').asFunction();
        _fnScheduleNext = _lib!.lookup<ffi.NativeFunction<_ScheduleNextC>>('ndm_schedule_next_epoch_ms').asFunction();
        _fnPartRemainingSafe = _lib!.lookup<ffi.NativeFunction<_PartRemainingC>>('ndm_part_remaining_safe').asFunction();
        _fnPartExtendSafe = _lib!.lookup<ffi.NativeFunction<_PartExtendC>>('ndm_part_extend_safe_zone').asFunction();
        _fnCalcPercent = _lib!.lookup<ffi.NativeFunction<_PercentC>>('ndm_calc_percent').asFunction();
        _fnLastModified = _lib!.lookup<ffi.NativeFunction<_LastModifiedC>>('ndm_parse_last_modified_ms').asFunction();
        _fnHttpInfo = _lib!.lookup<ffi.NativeFunction<_HttpInfoC>>('ndm_http_response_info').asFunction();
        _fnReplaceExtension = _lib!.lookup<ffi.NativeFunction<_ReplaceExtC>>('ndm_replace_extension').asFunction();
        _fnPartRetryAction = _lib!.lookup<ffi.NativeFunction<_PartRetryC>>('ndm_part_retry_action').asFunction();
        _fnPartValidateResponse = _lib!.lookup<ffi.NativeFunction<_PartValidateC>>('ndm_part_validate_response').asFunction();
        _fnGoogleChunkEnd = _lib!.lookup<ffi.NativeFunction<_GoogleChunkC>>('ndm_googlevideo_chunk_end').asFunction();
        _fnExceptionDescribe = _lib!.lookup<ffi.NativeFunction<_ExceptionDescribeC>>('ndm_exception_describe').asFunction();
        _fnPathDuplicate = _lib!.lookup<ffi.NativeFunction<_PathDuplicateC>>('ndm_path_is_duplicate').asFunction();
        _fnCreateSparse = _lib!.lookup<ffi.NativeFunction<_OneStringC>>('ndm_create_sparse_file').asFunction();
        _fnCanSparse = _lib!.lookup<ffi.NativeFunction<_OneStringC>>('ndm_can_create_sparse_file').asFunction();
        _fnDuplicateStrategy = _lib!.lookup<ffi.NativeFunction<_DuplicateStrategyC>>('ndm_duplicate_strategy_or_default').asFunction();
        _fnExtension = _lib!.lookup<ffi.NativeFunction<_ExtensionC>>('ndm_get_extension').asFunction();
        _fnNumberedCandidate = _lib!.lookup<ffi.NativeFunction<_NumberedCandidateC>>('ndm_numbered_candidate').asFunction();
        _fnDiskRemaining = _lib!.lookup<ffi.NativeFunction<_DiskRemainingC>>('ndm_disk_remaining_bytes').asFunction();
        _fnSwap = _lib!.lookup<ffi.NativeFunction<_SwapC>>('ndm_swap_i64').asFunction();
        _fnInterval = _lib!.lookup<ffi.NativeFunction<_IntervalC>>('ndm_interval_next_deadline_ms').asFunction();
        _fnKeyLockAcquire = _lib!.lookup<ffi.NativeFunction<_KeyLockC>>('ndm_keyed_lock_acquire').asFunction();
        _fnKeyLockRelease = _lib!.lookup<ffi.NativeFunction<_KeyLockC>>('ndm_keyed_lock_release').asFunction();
        _fnNativeLog = _lib!.lookup<ffi.NativeFunction<_NativeLogC>>('ndm_log_message').asFunction();
        _fnClassifyException = _lib!.lookup<ffi.NativeFunction<_ClassifyExceptionC>>('ndm_classify_exception').asFunction();
        _fnDbWrite = _lib!.lookup<ffi.NativeFunction<_DbWriteC>>('ndm_db_write_record').asFunction();
        _fnDbRead = _lib!.lookup<ffi.NativeFunction<_DbReadC>>('ndm_db_read_record').asFunction();
        _fnDbRemove = _lib!.lookup<ffi.NativeFunction<_DbRemoveC>>('ndm_db_remove_record').asFunction();
        _fnDbList = _lib!.lookup<ffi.NativeFunction<_DbListC>>('ndm_db_list_ids').asFunction();
        _fnDbLast = _lib!.lookup<ffi.NativeFunction<_DbLastC>>('ndm_db_last_id').asFunction();
        _fnDestOpen = _lib!.lookup<ffi.NativeFunction<_DestOpenC>>('ndm_dest_writer_open').asFunction();
        _fnDestWrite = _lib!.lookup<ffi.NativeFunction<_DestWriteC>>('ndm_dest_writer_write').asFunction();
        _fnDestFlush = _lib!.lookup<ffi.NativeFunction<_DestHandleC>>('ndm_dest_writer_flush').asFunction();
        _fnDestClose = _lib!.lookup<ffi.NativeFunction<_DestHandleC>>('ndm_dest_writer_close').asFunction();
        _fnQueueSave = _lib!.lookup<ffi.NativeFunction<_QueueSaveC>>('ndm_queue_save_snapshot').asFunction();
        _fnQueueLoad = _lib!.lookup<ffi.NativeFunction<_QueueLoadC>>('ndm_queue_load_snapshot').asFunction();
        _fnFileExists = _lib!
            .lookup<ffi.NativeFunction<_AdBlockC>>('ndm_file_exists_on_disk')
            .asFunction();
        _fnKeepAlive = _lib!
            .lookup<ffi.NativeFunction<_KeepAliveC>>('ndm_should_keep_alive_service')
            .asFunction();
        _fnFaviconUrl = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_favicon_url_for_page')
            .asFunction();
        _fnCategoriesValidate = _lib!
            .lookup<ffi.NativeFunction<_OneStringC>>('ndm_categories_validate_json')
            .asFunction();
        _fnCategoriesWrite = _lib!
            .lookup<ffi.NativeFunction<_TwoStringIntC>>('ndm_categories_write_json')
            .asFunction();
        _fnCategoriesRead = _lib!
            .lookup<ffi.NativeFunction<_StrToStrC>>('ndm_categories_read_json')
            .asFunction();
        _fnCategoryAccepts = _lib!
            .lookup<ffi.NativeFunction<_CategoryAcceptsC>>('ndm_category_accepts')
            .asFunction();
        _fnPerHostMatch = _lib!
            .lookup<ffi.NativeFunction<_TwoStringIntC>>('ndm_per_host_settings_match')
            .asFunction();
        _fnSetCompletionCallback = _lib!
            .lookup<ffi.NativeFunction<_SetCompletionCallbackC>>('ndm_set_completion_callback')
            .asFunction();
        _fnDispatchCompletion = _lib!
            .lookup<ffi.NativeFunction<_DispatchCompletionC>>('ndm_dispatch_completion_event')
            .asFunction();
        _fnManagerInit = _lib!.lookup<ffi.NativeFunction<_ManagerInitC>>('ndm_manager_init').asFunction();
        _fnManagerRecover = _lib!.lookup<ffi.NativeFunction<_ManagerRecoverC>>('ndm_manager_recover').asFunction();
        _fnManagerAddHttp = _lib!.lookup<ffi.NativeFunction<_ManagerAddHttpC>>('ndm_manager_add_http').asFunction();
        _fnManagerAddHls = _lib!.lookup<ffi.NativeFunction<_ManagerAddHlsC>>('ndm_manager_add_hls').asFunction();
        _fnManagerStart = _lib!.lookup<ffi.NativeFunction<_ManagerIdC>>('ndm_manager_start').asFunction();
        _fnManagerPause = _lib!.lookup<ffi.NativeFunction<_ManagerIdC>>('ndm_manager_pause').asFunction();
        _fnManagerResume = _lib!.lookup<ffi.NativeFunction<_ManagerIdC>>('ndm_manager_resume').asFunction();
        _fnManagerCancel = _lib!.lookup<ffi.NativeFunction<_ManagerIdC>>('ndm_manager_cancel').asFunction();
        _fnManagerRemove = _lib!.lookup<ffi.NativeFunction<_ManagerRemoveC>>('ndm_manager_remove').asFunction();
        _fnManagerGetItemsJson = _lib!.lookup<ffi.NativeFunction<_ManagerJsonC>>('ndm_manager_get_items_json').asFunction();
        _fnSetManagerEventCallback = _lib!
            .lookup<ffi.NativeFunction<_SetManagerEventC>>('ndm_manager_set_event_callback')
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
        int mediaSeq = 0;
        String? keyMethod;
        String? keyUri;
        String? keyIvHex;
        String? initUrl;
        final segs = <String>[];
        for (final line in lines.skip(1)) {
          final f = line.split('\t');
          if (f[0] == 'SEQ' && f.length >= 2) {
            mediaSeq = int.tryParse(f[1]) ?? 0;
          } else if (f[0] == 'KEY' && f.length >= 3) {
            keyMethod = f[1];
            keyUri = f[2];
            keyIvHex = f.length >= 4 && f[3].isNotEmpty ? f[3] : null;
          } else if (f[0] == 'INIT' && f.length >= 2) {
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
          mediaSequence: mediaSeq,
          keyMethod: keyMethod,
          keyUri: keyUri,
          keyIvHex: keyIvHex,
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

  /// Decrypts an AES-128-CBC encrypted HLS segment file natively in C++20 with PKCS#7 unpadding.
  /// Returns decrypted byte length >= 0, or negative on failure.
  static Uint8List? decryptAes128Cbc(Uint8List data, List<int> key, List<int> iv, {bool unpadPkcs7 = true}) {
    if (key.length != 16 || iv.length != 16) return null;
    _ensureLoaded();
    final fn = _fnAesDecrypt;
    if (fn == null) return null;
    final input = calloc<ffi.Uint8>(data.isEmpty ? 1 : data.length);
    final output = calloc<ffi.Uint8>(data.isEmpty ? 1 : data.length);
    final nativeKey = calloc<ffi.Uint8>(16);
    final nativeIv = calloc<ffi.Uint8>(16);
    try {
      if (data.isNotEmpty) input.asTypedList(data.length).setAll(0, data);
      for (var i = 0; i < 16; i++) { nativeKey[i] = key[i]; nativeIv[i] = iv[i]; }
      final size = fn(input, data.length, nativeKey, nativeIv, output, unpadPkcs7 ? 1 : 0);
      if (size < 0 || size > data.length) return null;
      return Uint8List.fromList(output.asTypedList(size));
    } finally {
      calloc.free(input); calloc.free(output); calloc.free(nativeKey); calloc.free(nativeIv);
    }
  }

  static int decryptAes128CbcFile({
    required String inPath,
    required String outPath,
    required List<int> key,
    required List<int> iv,
  }) {
    if (key.length != 16 || iv.length != 16) return -10;
    _ensureLoaded();
    final fn = _fnAesDecryptFile;
    if (fn == null) return -100;
    final pIn = inPath.toNativeUtf8();
    final pOut = outPath.toNativeUtf8();
    final pKey = calloc<ffi.Uint8>(16);
    final pIv = calloc<ffi.Uint8>(16);
    try {
      for (var i = 0; i < 16; i++) {
        pKey[i] = key[i];
        pIv[i] = iv[i];
      }
      return fn(pIn, pOut, pKey, pIv);
    } finally {
      calloc.free(pIn);
      calloc.free(pOut);
      calloc.free(pKey);
      calloc.free(pIv);
    }
  }

  /// Exact port of OG AdBlocker.kt (first-party allow, parent-domain walk, static asset skip, 3rd-party markers).
  static bool shouldBlockUrlEx({
    required String requestUrl,
    required String pageUrl,
    bool isMainFrame = false,
  }) {
    _ensureLoaded();
    final fn = _fnAdBlockEx;
    if (fn == null) return shouldBlockUrl(requestUrl);
    final pReq = requestUrl.toNativeUtf8();
    final pPage = pageUrl.toNativeUtf8();
    try {
      return fn(pReq, pPage, isMainFrame ? 1 : 0) == 1;
    } finally {
      calloc.free(pReq);
      calloc.free(pPage);
    }
  }

  /// Exact port of OG NeoBrowserUrlResolver.kt + NeoSearchEngine.kt.
  /// engineId: 1=Google.
  static String resolveBrowserInput(String input, {int engineId = 1}) {
    _ensureLoaded();
    final fn = _fnResolveUrl;
    if (fn != null) {
      final pIn = input.toNativeUtf8();
      final outBuf = calloc<ffi.Uint8>(4096).cast<Utf8>();
      try {
        if (fn(pIn, engineId, outBuf, 4096) == 0) {
          return outBuf.toDartString();
        }
      } finally {
        calloc.free(pIn);
        calloc.free(outBuf);
      }
    }
    final t = input.trim();
    if (t.startsWith('http://') || t.startsWith('https://')) return t;
    if (!t.contains(' ') && t.contains('.')) return 'https://$t';
    return 'https://www.google.com/search?q=${Uri.encodeQueryComponent(t)}';
  }

  static String? extractMediaQuality(String url) {
    _ensureLoaded();
    final fn = _fnMediaQuality;
    if (fn == null) return null;
    final pIn = url.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(64).cast<Utf8>();
    try {
      if (fn(pIn, outBuf, 64) == 1) return outBuf.toDartString();
      return null;
    } finally {
      calloc.free(pIn);
      calloc.free(outBuf);
    }
  }

  /// Exact port of OG FileChangedException resume validation.
  /// Returns true if safe to resume, false if remote file changed.
  static bool validateResumeMetadata({
    String oldEtag = '',
    String newEtag = '',
    String oldLastMod = '',
    String newLastMod = '',
    int oldSize = 0,
    int newSize = 0,
  }) {
    _ensureLoaded();
    final fn = _fnValidateResume;
    if (fn == null) return true;
    final pOE = oldEtag.toNativeUtf8();
    final pNE = newEtag.toNativeUtf8();
    final pOL = oldLastMod.toNativeUtf8();
    final pNL = newLastMod.toNativeUtf8();
    try {
      return fn(pOE, pNE, pOL, pNL, oldSize, newSize) == 0;
    } finally {
      calloc.free(pOE);
      calloc.free(pNE);
      calloc.free(pOL);
      calloc.free(pNL);
    }
  }

  /// Native POSIX statvfs() free disk space in bytes. Returns -1 if unavailable.
  static int getFreeDiskBytes(String dirPath) {
    _ensureLoaded();
    final fn = _fnFreeDisk;
    if (fn == null) return -1;
    final pDir = dirPath.toNativeUtf8();
    try {
      return fn(pDir);
    } finally {
      calloc.free(pDir);
    }
  }

  /// Exact port of OG NoSpaceInStorageException check.
  static bool checkStorageSpace({
    required int requiredBytes,
    required int freeBytes,
    int safetyMarginBytes = 10 * 1024 * 1024,
  }) {
    _ensureLoaded();
    final fn = _fnCheckSpace;
    if (fn == null) return true;
    return fn(requiredBytes, freeBytes, safetyMarginBytes) == 1;
  }

  /// Exponential backoff retry delay in ms, or -1 if retries exhausted.
  static int calcRetryDelayMs(int attemptIndex, int maxRetries) {
    _ensureLoaded();
    final fn = _fnRetryDelay;
    if (fn == null) return attemptIndex < maxRetries ? 1000 : -1;
    return fn(attemptIndex, maxRetries);
  }

  /// Exact port of OG AndroidYtDlpFallbackHandler check.
  static bool shouldFallbackToYtDlp({
    required String url,
    required int httpStatus,
    String contentType = '',
  }) {
    _ensureLoaded();
    final fn = _fnYtDlpFallback;
    if (fn == null) return false;
    final pUrl = url.toNativeUtf8();
    final pCt = contentType.toNativeUtf8();
    try {
      return fn(pUrl, httpStatus, pCt) == 1;
    } finally {
      calloc.free(pUrl);
      calloc.free(pCt);
    }
  }

  /// Exact port of OG SparseFile.kt / EmptyFileCreator.kt pre-allocation.
  static bool preallocateFile(String filePath, int sizeBytes) {
    _ensureLoaded();
    final fn = _fnPrealloc;
    if (fn == null) return false;
    final pPath = filePath.toNativeUtf8();
    try {
      return fn(pPath, sizeBytes) == 0;
    } finally {
      calloc.free(pPath);
    }
  }

  /// Exact port of OG TransactionalFileSaver.kt (.tmp -> fsync -> atomic rename).
  static bool atomicWriteFile(String destPath, List<int> bytes) {
    _ensureLoaded();
    final fn = _fnAtomicWrite;
    if (fn == null) return false;
    final pPath = destPath.toNativeUtf8();
    final pData = calloc<ffi.Uint8>(bytes.length);
    try {
      for (var i = 0; i < bytes.length; i++) {
        pData[i] = bytes[i];
      }
      return fn(pPath, pData, bytes.length) == 0;
    } finally {
      calloc.free(pPath);
      calloc.free(pData);
    }
  }

  /// Reads a file through the native engine. Returns null when unavailable or
  /// when the file cannot be read.
  static List<int>? readFileBytes(String filePath) {
    _ensureLoaded();
    final fn = _fnReadFile;
    if (fn == null) {
      try {
        return File(filePath).readAsBytesSync();
      } catch (_) {
        return null;
      }
    }
    final pPath = filePath.toNativeUtf8();
    try {
      final required = fn(pPath, ffi.Pointer<ffi.Uint8>.fromAddress(0), 0);
      if (required < 0 || required > 64 * 1024 * 1024) return null;
      final buffer = calloc<ffi.Uint8>(required == 0 ? 1 : required);
      try {
        final read = fn(pPath, buffer, required);
        if (read < 0 || read != required) return null;
        return buffer.asTypedList(read).toList(growable: false);
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(pPath);
    }
  }

  static bool appendFileBytes(String filePath, List<int> bytes) {
    _ensureLoaded();
    final fn = _fnAppendFile;
    if (fn == null) return false;
    final pPath = filePath.toNativeUtf8();
    final pData = calloc<ffi.Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      for (var i = 0; i < bytes.length; i++) {
        pData[i] = bytes[i];
      }
      return fn(pPath, pData, bytes.length) == 0;
    } finally {
      calloc.free(pPath);
      calloc.free(pData);
    }
  }

  static bool deleteFile(String filePath) {
    _ensureLoaded();
    final fn = _fnDeleteFile;
    if (fn == null) return false;
    final pPath = filePath.toNativeUtf8();
    try {
      return fn(pPath) == 0;
    } finally {
      calloc.free(pPath);
    }
  }

  static int schedulerStart(int id, int maxActive) {
    _ensureLoaded();
    return _fnSchedulerStart?.call(id, maxActive) ?? -1;
  }

  static int schedulerFinish(int id) {
    _ensureLoaded();
    return _fnSchedulerFinish?.call(id) ?? -1;
  }

  static ({int result, int promotedId}) schedulerCancel(int id) {
    _ensureLoaded();
    final fn = _fnSchedulerCancel;
    if (fn == null) return (result: -1, promotedId: -1);
    final promoted = calloc<ffi.Int64>();
    try {
      final result = fn(id, promoted);
      return (result: result, promotedId: promoted.value);
    } finally {
      calloc.free(promoted);
    }
  }

  static bool schedulerIsActive(int id) {
    _ensureLoaded();
    return _fnSchedulerActive?.call(id) == 1;
  }

  static int get schedulerActiveCount {
    _ensureLoaded();
    return _fnSchedulerCount?.call() ?? 0;
  }

  static int schedulerClearPending() {
    _ensureLoaded();
    return _fnSchedulerClearPending?.call() ?? 0;
  }

  static int speedLimitDelayMs(int id, int chunkBytes, int limitBps) {
    _ensureLoaded();
    return _fnSpeedLimit?.call(id, chunkBytes, limitBps) ?? 0;
  }

  static void speedLimitReset(int id) {
    _ensureLoaded();
    _fnSpeedLimitReset?.call(id);
  }

  static int retryNextDelayMs(int id, int maxRetries) {
    _ensureLoaded();
    return _fnRetryNext?.call(id, maxRetries) ?? -1;
  }

  static void retryReset(int id) {
    _ensureLoaded();
    _fnRetryReset?.call(id);
  }

  static int effectiveSpeedLimitBps(int itemLimitKb, int globalLimitKb) {
    _ensureLoaded();
    final fn = _fnEffectiveLimit;
    if (fn != null) return fn(itemLimitKb, globalLimitKb);
    final item = itemLimitKb > 0 ? itemLimitKb : 0;
    final global = globalLimitKb > 0 ? globalLimitKb : 0;
    final effective = item > 0 && global > 0
        ? (item < global ? item : global)
        : (item > 0 ? item : global);
    return effective * 1024;
  }

  static ({int result, int httpStatus, int bytesWritten}) downloadHttpToFile({
    required int downloadId,
    required String url,
    required String headersLines,
    required String destPath,
    int rangeStart = -1,
    int rangeEnd = -1,
    int speedLimitBps = 0,
    bool append = false,
  }) {
    _ensureLoaded();
    final fn = _fnHttpGet;
    if (fn == null) return (result: -100, httpStatus: 0, bytesWritten: 0);
    final pUrl = url.toNativeUtf8();
    final pHeaders = headersLines.toNativeUtf8();
    final pDest = destPath.toNativeUtf8();
    final status = calloc<ffi.Int32>();
    final written = calloc<ffi.Int64>();
    try {
      final result = fn(
        downloadId,
        pUrl,
        pHeaders,
        pDest,
        rangeStart,
        rangeEnd,
        speedLimitBps,
        append ? 1 : 0,
        status,
        written,
      );
      return (result: result, httpStatus: status.value, bytesWritten: written.value);
    } finally {
      calloc.free(pUrl);
      calloc.free(pHeaders);
      calloc.free(pDest);
      calloc.free(status);
      calloc.free(written);
    }
  }

  static void cancelHttpDownload(int downloadId) {
    _ensureLoaded();
    _fnHttpCancel?.call(downloadId);
  }

  static int fileSizeBytes(String filePath) {
    _ensureLoaded();
    final fn = _fnFileSize;
    if (fn == null) {
      try {
        return File(filePath).lengthSync();
      } catch (_) {
        return -1;
      }
    }
    final pPath = filePath.toNativeUtf8();
    try {
      return fn(pPath);
    } finally {
      calloc.free(pPath);
    }
  }

  static int queueAdd(int queueId, int downloadId) { _ensureLoaded(); return _fnQueueAdd?.call(queueId, downloadId) ?? -1; }
  static int queueRemove(int queueId, int downloadId) { _ensureLoaded(); return _fnQueueRemove?.call(queueId, downloadId) ?? -1; }
  static int queueMove(int queueId, int downloadId, int offset) { _ensureLoaded(); return _fnQueueMove?.call(queueId, downloadId, offset) ?? -1; }
  static int queueStartNext(int queueId, int maxActive) { _ensureLoaded(); return _fnQueueStartNext?.call(queueId, maxActive) ?? -1; }
  static int queueFinish(int queueId, int downloadId) { _ensureLoaded(); return _fnQueueFinish?.call(queueId, downloadId) ?? -1; }
  static int queueSetRunning(int queueId, bool running) { _ensureLoaded(); return _fnQueueSetRunning?.call(queueId, running ? 1 : 0) ?? -1; }
  static int queueActiveCount(int queueId) { _ensureLoaded(); return _fnQueueActiveCount?.call(queueId) ?? 0; }
  static int queueItemCount(int queueId) { _ensureLoaded(); return _fnQueueItemCount?.call(queueId) ?? 0; }
  static bool queueSaveSnapshot(String path, int queueId, int maxActive, bool running, List<int> ids) {
    _ensureLoaded(); final fn = _fnQueueSave; if (fn == null) return false;
    final p = path.toNativeUtf8(); final values = calloc<ffi.Int64>(ids.length);
    try { for (var i = 0; i < ids.length; i++) { values[i] = ids[i]; } return fn(p, queueId, maxActive, running ? 1 : 0, values, ids.length) == 0; }
    finally { calloc.free(p); calloc.free(values); }
  }
  static ({int result, int queueId, int maxActive, bool running, List<int> ids}) queueLoadSnapshot(String path, int capacity) {
    _ensureLoaded(); final fn = _fnQueueLoad;
    if (fn == null || capacity < 0) return (result: -1, queueId: -1, maxActive: 0, running: false, ids: const []);
    final p = path.toNativeUtf8(); final id = calloc<ffi.Int64>(); final max = calloc<ffi.Int32>(); final run = calloc<ffi.Int32>(); final values = calloc<ffi.Int64>(capacity);
    try { final result = fn(p, id, max, run, values, capacity); final ids = result < 0 ? <int>[] : List<int>.generate(result, (i) => values[i]); return (result: result, queueId: id.value, maxActive: max.value, running: run.value != 0, ids: ids); }
    finally { calloc.free(p); calloc.free(id); calloc.free(max); calloc.free(run); calloc.free(values); }
  }
  static int scheduleNextEpochMs({required int nowMs, required int daysMask, required int hour, required int minute}) {
    _ensureLoaded();
    return _fnScheduleNext?.call(nowMs, daysMask, hour, minute) ?? -1;
  }
  static int partRemainingSafe(int current, int safeZone) {
    _ensureLoaded();
    if (_fnPartRemainingSafe case final fn?) return fn(current, safeZone);
    return (safeZone + 1 - current).clamp(0, 0x7fffffffffffffff);
  }
  static int calcPercent(int proceeded, int contentLength) {
    _ensureLoaded();
    return _fnCalcPercent?.call(proceeded, contentLength) ?? (contentLength == 0 ? 0 : (proceeded * 100 ~/ contentLength));
  }
  static int parseLastModifiedMs(String value) {
    _ensureLoaded(); final fn = _fnLastModified; if (fn == null) return -1;
    final p = value.toNativeUtf8();
    try { return fn(p); } finally { calloc.free(p); }
  }
  static ({bool success, int contentLength, int totalLength, bool resumeSupport, bool requiresAuth, bool requireBasicAuth, bool isWebPage, String filename}) httpResponseInfo(int status, String url, Map<String, String> headers) {
    _ensureLoaded(); final fn = _fnHttpInfo;
    if (fn == null) return (success: status >= 200 && status < 300, contentLength: -1, totalLength: -1, resumeSupport: false, requiresAuth: status == 401, requireBasicAuth: false, isWebPage: false, filename: '');
    final pUrl = url.toNativeUtf8(); final pHeaders = headers.entries.map((e) => '${e.key}: ${e.value}').join('\n').toNativeUtf8(); final ok = calloc<ffi.Int32>(); final len = calloc<ffi.Int64>(); final total = calloc<ffi.Int64>(); final resume = calloc<ffi.Int32>(); final auth = calloc<ffi.Int32>(); final basic = calloc<ffi.Int32>(); final web = calloc<ffi.Int32>(); final filename = calloc<ffi.Char>(4096);
    try {
      final result = fn(status, pUrl, pHeaders, ok, len, total, resume, auth, basic, web, filename.cast<Utf8>(), 4096);
      if (result != 0) return (success: status >= 200 && status < 300, contentLength: -1, totalLength: -1, resumeSupport: false, requiresAuth: status == 401, requireBasicAuth: false, isWebPage: false, filename: '');
      return (success: ok.value != 0, contentLength: len.value, totalLength: total.value, resumeSupport: resume.value != 0, requiresAuth: auth.value != 0, requireBasicAuth: basic.value != 0, isWebPage: web.value != 0, filename: filename.cast<Utf8>().toDartString());
    } finally { calloc.free(pUrl); calloc.free(pHeaders); calloc.free(ok); calloc.free(len); calloc.free(total); calloc.free(resume); calloc.free(auth); calloc.free(basic); calloc.free(web); calloc.free(filename); }
  }
  static String replaceExtension(String filename, String extension, {bool appendIfMissing = true}) {
    _ensureLoaded(); final fn = _fnReplaceExtension; if (fn == null) return filename;
    final input = filename.toNativeUtf8(); final ext = extension.toNativeUtf8(); final out = calloc<ffi.Char>(filename.length + extension.length + 16);
    try { if (fn(input, ext, appendIfMissing ? 1 : 0, out.cast<Utf8>(), filename.length + extension.length + 16) != 0) return filename; return out.cast<Utf8>().toDartString(); }
    finally { calloc.free(input); calloc.free(ext); calloc.free(out); }
  }
  static int partRetryAction({required int errorKind, int httpCode = 0, required int tries, int maxTries = 10}) {
    _ensureLoaded(); return _fnPartRetryAction?.call(errorKind, httpCode, tries, maxTries) ?? 1;
  }
  static bool partResponseLengthValid({required bool strict, required int expected, required int actual, int? responseRangeStart, required int requestedStart}) {
    _ensureLoaded();
    return (_fnPartValidateResponse?.call(strict ? 1 : 0, expected, actual, responseRangeStart == null ? 0 : 1, responseRangeStart ?? -1, requestedStart) ?? 0) == 0;
  }
  static int googleVideoChunkEnd(String url, int current, int partTo, {bool blind = false}) {
    _ensureLoaded(); final fn = _fnGoogleChunkEnd; if (fn == null) return partTo;
    final p = url.toNativeUtf8();
    try { final value = fn(p, current, partTo, blind ? 1 : 0); return value < 0 ? partTo : value; }
    finally { calloc.free(p); }
  }
  static ({int result, bool critical, String message}) describeNativeException({required int kind, int firstNumber = 0, int secondNumber = 0, int httpCode = 0, String firstText = '', String secondText = ''}) {
    _ensureLoaded(); final fn = _fnExceptionDescribe;
    if (fn == null) return (result: -1, critical: false, message: '');
    final a = firstText.toNativeUtf8(); final b = secondText.toNativeUtf8(); final out = calloc<ffi.Char>(4096); final critical = calloc<ffi.Int32>();
    try { final result = fn(kind, firstNumber, secondNumber, httpCode, a, b, out.cast<Utf8>(), 4096, critical); return (result: result, critical: critical.value != 0, message: result == 0 ? out.cast<Utf8>().toDartString() : ''); }
    finally { calloc.free(a); calloc.free(b); calloc.free(out); calloc.free(critical); }
  }
  static bool pathIsDuplicate(String targetPath, String folder, String filename) {
    _ensureLoaded(); final fn = _fnPathDuplicate; if (fn == null) return false;
    final a = targetPath.toNativeUtf8(); final b = folder.toNativeUtf8(); final c = filename.toNativeUtf8();
    try { return fn(a, b, c) == 1; } finally { calloc.free(a); calloc.free(b); calloc.free(c); }
  }
  static int duplicateStrategyOrDefault(int? strategy) {
    _ensureLoaded(); return _fnDuplicateStrategy?.call(strategy ?? -1) ?? (strategy ?? 0);
  }
  static bool createSparseFile(String path) {
    _ensureLoaded(); final fn = _fnCreateSparse; if (fn == null) return false;
    final p = path.toNativeUtf8(); try { return fn(p) == 1; } finally { calloc.free(p); }
  }
  static bool canCreateSparseFile(String path) {
    _ensureLoaded(); final fn = _fnCanSparse; if (fn == null) return true;
    final p = path.toNativeUtf8(); try { return fn(p) == 1; } finally { calloc.free(p); }
  }
  static String? getExtensionOrNull(String filename) {
    _ensureLoaded(); final fn = _fnExtension; if (fn == null) { final i = filename.lastIndexOf('.'); return i < 0 || i == filename.length - 1 ? null : filename.substring(i + 1); }
    final input = filename.toNativeUtf8(); final output = calloc<ffi.Char>(filename.length + 1);
    try { final result = fn(input, output.cast<Utf8>(), filename.length + 1); return result == 1 ? output.cast<Utf8>().toDartString() : null; }
    finally { calloc.free(input); calloc.free(output); }
  }
  static String? numberedCandidate(String path, int index) {
    _ensureLoaded();
    final fn = _fnNumberedCandidate;
    if (fn == null) return null;
    final p = path.toNativeUtf8();
    final capacity = path.length * 3 + 128;
    final out = calloc<ffi.Char>(capacity);
    try { return fn(p, index, out.cast<Utf8>(), capacity) == 0 ? out.cast<Utf8>().toDartString() : null; }
    finally { calloc.free(p); calloc.free(out); }
  }
  static int diskRemainingBytes(String path) {
    _ensureLoaded(); final fn = _fnDiskRemaining; if (fn == null) return -1;
    final p = path.toNativeUtf8(); try { return fn(p); } finally { calloc.free(p); }
  }
  static bool swapInt64(List<int> values, int first, int second) {
    _ensureLoaded(); final fn = _fnSwap; if (fn == null) return false;
    final p = calloc<ffi.Int64>(values.length);
    try { for (var i = 0; i < values.length; i++) { p[i] = values[i]; } if (fn(p, values.length, first, second) != 0) return false; for (var i = 0; i < values.length; i++) { values[i] = p[i]; } return true; }
    finally { calloc.free(p); }
  }
  static int intervalNextDeadlineMs(int nowMs, int intervalMs) { _ensureLoaded(); return _fnInterval?.call(nowMs, intervalMs) ?? -1; }
  static int keyedLockAcquire(String key) { _ensureLoaded(); final p = key.toNativeUtf8(); try { return _fnKeyLockAcquire?.call(p) ?? -1; } finally { calloc.free(p); } }
  static int keyedLockRelease(String key) { _ensureLoaded(); final p = key.toNativeUtf8(); try { return _fnKeyLockRelease?.call(p) ?? -1; } finally { calloc.free(p); } }
  static int nativeLog(int level, String tag, String message) { _ensureLoaded(); final t = tag.toNativeUtf8(); final m = message.toNativeUtf8(); try { return _fnNativeLog?.call(level, t, m) ?? -1; } finally { calloc.free(t); calloc.free(m); } }
  static bool validateCategoriesJson(String json) {
    _ensureLoaded();
    final fn = _fnCategoriesValidate;
    if (fn == null) return false;
    final value = json.toNativeUtf8();
    try { return fn(value) == 0; } finally { calloc.free(value); }
  }
  static bool writeCategoriesJson(String path, String json) {
    _ensureLoaded();
    final fn = _fnCategoriesWrite;
    if (fn == null) return false;
    final p = path.toNativeUtf8();
    final value = json.toNativeUtf8();
    try { return fn(p, value) == 0; } finally { calloc.free(p); calloc.free(value); }
  }
  static String? readCategoriesJson(String path) {
    _ensureLoaded();
    final fn = _fnCategoriesRead;
    if (fn == null) return null;
    final p = path.toNativeUtf8();
    var capacity = 4096;
    try {
      while (capacity <= 16 * 1024 * 1024) {
        final output = calloc<ffi.Char>(capacity);
        try {
          final result = fn(p, output.cast<Utf8>(), capacity);
          if (result >= 0) return output.cast<Utf8>().toDartString(length: result);
          if (result == -2 || result == -3) return null;
          capacity = -result;
        } finally { calloc.free(output); }
      }
      return null;
    } finally { calloc.free(p); }
  }
  static bool categoryAccepts({required String filename, required String url, List<String> fileTypes = const [], List<String> urlPatterns = const []}) {
    _ensureLoaded();
    final fn = _fnCategoryAccepts;
    if (fn == null) return false;
    final f = filename.toNativeUtf8();
    final u = url.toNativeUtf8();
    final types = fileTypes.join('\n').toNativeUtf8();
    final patterns = urlPatterns.join('\n').toNativeUtf8();
    try { return fn(f, u, types, patterns) == 1; }
    finally { calloc.free(f); calloc.free(u); calloc.free(types); calloc.free(patterns); }
  }
  static int perHostSettingsMatch(String host, List<String> patterns) {
    _ensureLoaded();
    final fn = _fnPerHostMatch;
    if (fn == null) return -1;
    final h = host.toNativeUtf8();
    final p = patterns.join('\n').toNativeUtf8();
    try { return fn(h, p); } finally { calloc.free(h); calloc.free(p); }
  }
  static void setCompletionCallback(ffi.Pointer<ffi.NativeFunction<_CompletionCallbackC>> callback, [ffi.Pointer<ffi.Void>? userData]) {
    _ensureLoaded();
    _fnSetCompletionCallback?.call(callback, userData ?? ffi.nullptr);
  }
  static bool registerCompletionCallback(void Function(int eventKind, int objectId) callback) {
    _ensureLoaded();
    if (_fnSetCompletionCallback == null) return false;
    _completionNativeCallable?.close();
    final _CompletionCallbackDart dartCallback =
        (int eventKind, int objectId, ffi.Pointer<ffi.Void> _) =>
            callback(eventKind, objectId);
    final nativeCallback = ffi.NativeCallable<_CompletionCallbackC>.listener(dartCallback);
    _completionNativeCallable = nativeCallback;
    _fnSetCompletionCallback!(nativeCallback.nativeFunction, ffi.nullptr);
    return true;
  }
  static void dispatchCompletionEvent(int eventKind, int objectId) {
    _ensureLoaded();
    _fnDispatchCompletion?.call(eventKind, objectId);
  }
  static int classifyException(int sourceKind, {int httpCode = 0}) { _ensureLoaded(); return _fnClassifyException?.call(sourceKind, httpCode) ?? 0; }
  static bool dbWriteRecord(String folder, int id, Uint8List data) {
    _ensureLoaded(); final fn=_fnDbWrite; if(fn==null)return false; final p=folder.toNativeUtf8(); final bytes=calloc<ffi.Uint8>(data.length);
    try { bytes.asTypedList(data.length).setAll(0,data); return fn(p,id,bytes,data.length)==0; } finally { calloc.free(p); calloc.free(bytes); }
  }
  static Uint8List? dbReadRecord(String folder, int id) {
    _ensureLoaded(); final fn=_fnDbRead; if(fn==null)return null; final p=folder.toNativeUtf8();
    try { final length=fn(p,id,ffi.nullptr,0); if(length<0||length>64*1024*1024)return null; final out=calloc<ffi.Uint8>(length); try { final read=fn(p,id,out,length); return read<0?null:Uint8List.fromList(out.asTypedList(read)); } finally { calloc.free(out); } } finally { calloc.free(p); }
  }
  static bool dbRemoveRecord(String folder,int id) { _ensureLoaded(); final fn=_fnDbRemove; if(fn==null)return false; final p=folder.toNativeUtf8(); try{return fn(p,id)>=0;}finally{calloc.free(p);} }
  static List<int> dbListIds(String folder) { _ensureLoaded(); final fn=_fnDbList; if(fn==null)return const[]; final p=folder.toNativeUtf8(); try{ final count=fn(p,ffi.nullptr,0); if(count<=0)return const[]; final ids=calloc<ffi.Int64>(count); try{final read=fn(p,ids,count);return read<0?const[]:List<int>.generate(read,(i)=>ids[i]);}finally{calloc.free(ids);} }finally{calloc.free(p);} }
  static int dbLastId(String folder) { _ensureLoaded(); final fn=_fnDbLast; if(fn==null)return -1; final p=folder.toNativeUtf8();try{return fn(p);}finally{calloc.free(p);} }
  static ({int result, int safeZone}) partExtendSafeZone({required int current, required int partTo, required bool blind, required int safeZone}) {
    _ensureLoaded();
    final fn = _fnPartExtendSafe;
    if (fn == null) return (result: -1, safeZone: safeZone);
    final out = calloc<ffi.Int64>();
    try {
      final result = fn(current, partTo, blind ? 1 : 0, safeZone, out);
      return (result: result, safeZone: out.value);
    } finally {
      calloc.free(out);
    }
  }
  static ({int result, int handle}) destWriterOpen(String path, {int seekPosition = 0, bool truncate = false}) {
    _ensureLoaded(); final fn = _fnDestOpen; if (fn == null) return (result: -1, handle: 0);
    final p = path.toNativeUtf8(); final out = calloc<ffi.Int64>();
    try { final result = fn(p, seekPosition, truncate ? 1 : 0, out); return (result: result, handle: out.value); }
    finally { calloc.free(p); calloc.free(out); }
  }
  static int destWriterWrite(int handle, Uint8List bytes) {
    _ensureLoaded(); final fn = _fnDestWrite; if (fn == null) return -1;
    final p = calloc<ffi.Uint8>(bytes.length);
    try { p.asTypedList(bytes.length).setAll(0, bytes); return fn(handle, p, bytes.length); }
    finally { calloc.free(p); }
  }
  static int destWriterFlush(int handle) { _ensureLoaded(); return _fnDestFlush?.call(handle) ?? -1; }
  static int destWriterClose(int handle) { _ensureLoaded(); return _fnDestClose?.call(handle) ?? -1; }

  /// Fast POSIX stat() check for OG RemovedDownloadsFromDiskTracker.kt.
  static bool fileExistsOnDisk(String filePath) {
    _ensureLoaded();
    final fn = _fnFileExists;
    if (fn == null) return File(filePath).existsSync();
    final pPath = filePath.toNativeUtf8();
    try {
      return fn(pPath) == 1;
    } finally {
      calloc.free(pPath);
    }
  }

  /// Exact port of OG KeepAliveServiceReason.kt check.
  static bool shouldKeepAliveService({
    required int activeDownloads,
    int mergingCount = 0,
    int ytdlpExtracting = 0,
  }) {
    _ensureLoaded();
    final fn = _fnKeepAlive;
    if (fn == null) return activeDownloads > 0;
    return fn(activeDownloads, mergingCount, ytdlpExtracting) == 1;
  }

  /// Computes <origin>/favicon.ico for OG BookmarkFavicon.kt.
  static String? faviconUrlForPage(String pageUrl) {
    _ensureLoaded();
    final fn = _fnFaviconUrl;
    if (fn == null) return null;
    final pUrl = pageUrl.toNativeUtf8();
    final outBuf = calloc<ffi.Uint8>(1024).cast<Utf8>();
    try {
      if (fn(pUrl, outBuf, 1024) == 0) return outBuf.toDartString();
      return null;
    } finally {
      calloc.free(pUrl);
      calloc.free(outBuf);
    }
  }

  static bool managerInit(String storageDir) {
    _ensureLoaded();
    final fn = _fnManagerInit;
    if (fn == null) return false;
    final path = storageDir.toNativeUtf8();
    try { return fn(path) == 0; } finally { calloc.free(path); }
  }

  static bool managerRecover() {
    _ensureLoaded();
    return _fnManagerRecover?.call() == 0;
  }

  static int managerAddHttp({required String url, String page = '', required String folder,
    required String name, String headers = '', String username = '', String password = '', String userAgent = ''}) {
    _ensureLoaded();
    final fn = _fnManagerAddHttp;
    if (fn == null) return -1;
    final values = [url, page, folder, name, headers, username, password, userAgent].map((v) => v.toNativeUtf8()).toList();
    try { return fn(values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7]); }
    finally { for (final value in values) { calloc.free(value); } }
  }

  static int managerAddHls({required String url, String page = '', required String folder,
    required String name, String headers = '', String username = '', String password = '',
    String userAgent = '', bool remuxToMp4 = true}) {
    _ensureLoaded();
    final fn = _fnManagerAddHls;
    if (fn == null) return -1;
    final values = [url, page, folder, name, headers, username, password, userAgent].map((v) => v.toNativeUtf8()).toList();
    try { return fn(values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7], remuxToMp4 ? 1 : 0); }
    finally { for (final value in values) { calloc.free(value); } }
  }

  static bool managerStart(int id) { _ensureLoaded(); return _fnManagerStart?.call(id) == 1; }
  static bool managerPause(int id) { _ensureLoaded(); return _fnManagerPause?.call(id) == 1; }
  static bool managerResume(int id) { _ensureLoaded(); return _fnManagerResume?.call(id) == 1; }
  static bool managerCancel(int id) { _ensureLoaded(); return _fnManagerCancel?.call(id) == 1; }
  static bool managerRemove(int id, {bool removeOutput = true}) {
    _ensureLoaded(); return _fnManagerRemove?.call(id, removeOutput ? 1 : 0) == 1;
  }

  static String? managerItemsJson() {
    _ensureLoaded();
    final fn = _fnManagerGetItemsJson;
    if (fn == null) return null;
    final required = fn(ffi.nullptr, 0);
    if (required <= 0 || required > 64 * 1024 * 1024) return null;
    final output = calloc<ffi.Uint8>(required).cast<Utf8>();
    try {
      if (fn(output, required) != required) return null;
      return output.toDartString();
    } finally { calloc.free(output); }
  }

  static void _receiveManagerEvent(int kind, int id, int status, int downloaded, int total,
      int hasError, ffi.Pointer<ffi.Void> userData) {
    _managerEventHandler?.call(kind, id, status, downloaded, total, hasError != 0);
  }

  static void registerManagerEventCallback(NdmManagerEventHandler? callback) {
    _ensureLoaded();
    final setCallback = _fnSetManagerEventCallback;
    if (setCallback == null) return;
    _managerEventHandler = callback;
    if (callback == null) {
      setCallback(ffi.nullptr, ffi.nullptr);
      return;
    }
    _managerNativeCallable ??= ffi.NativeCallable<_ManagerEventC>.listener(_receiveManagerEvent);
    setCallback(_managerNativeCallable!.nativeFunction, ffi.nullptr);
  }
}
