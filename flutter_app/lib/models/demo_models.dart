enum DownloadStatus {
  downloading,
  audio,
  merging,
  retrying,
  paused,
  completed,
  failed,
  queued,
}

enum PartDownloadStatus {
  idle,
  downloading,
  completed,
  paused,
  failed,
}

enum MediaCategory {
  all,
  videos,
  music,
  documents,
  archives,
  programs,
  general,
}

class DemoPart {
  final int index;
  final int startByte;
  final int endByte;
  int downloadedBytes;
  final double progress;
  final bool active;
  final PartDownloadStatus status;

  DemoPart({
    required this.index,
    this.startByte = 0,
    this.endByte = 0,
    this.downloadedBytes = 0,
    required this.progress,
    required this.active,
    this.status = PartDownloadStatus.idle,
  });

  PartDownloadStatus get resolvedStatus {
    if (status != PartDownloadStatus.idle) return status;
    if (progress >= 1.0) return PartDownloadStatus.completed;
    if (active) return PartDownloadStatus.downloading;
    if (progress > 0) return PartDownloadStatus.paused;
    return PartDownloadStatus.idle;
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'startByte': startByte,
        'endByte': endByte,
        'downloadedBytes': downloadedBytes,
        'progress': progress,
        'active': active,
        'status': status.name,
      };

  factory DemoPart.fromJson(Map<String, dynamic> m) => DemoPart(
        index: m['index'] as int? ?? 1,
        startByte: m['startByte'] as int? ?? 0,
        endByte: m['endByte'] as int? ?? 0,
        downloadedBytes: m['downloadedBytes'] as int? ?? 0,
        progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
        active: m['active'] as bool? ?? false,
        status: PartDownloadStatus.values.firstWhere(
          (s) => s.name == (m['status'] as String? ?? 'idle'),
          orElse: () => PartDownloadStatus.idle,
        ),
      );
}

class DemoDownload {
  final int id;
  String name;
  String url;
  final String kind; // HTTP / HLS
  DownloadStatus status;
  MediaCategory category;
  String categoryLabel;
  final String queueName;
  double progress;
  int sizeBytes;
  String downloadedLabel;
  String totalLabel;
  String speedLabel;
  int speedBps;
  String etaLabel;
  String resumeSupport; // Yes / No / Preparing
  int threads;
  final DateTime addedAt;
  String? errorDetails;
  List<DemoPart> parts;
  String folder;
  int speedLimitKb;
  String headersRaw;
  String userAgent;
  String referer;
  String username;
  String password;
  String checksumAlgorithm; // MD5 / SHA-1 / SHA-256 / SHA-512
  String expectedChecksum;
  String calculatedChecksum;
  String onCompletion; // Do Nothing / Open File / Open Folder
  int duplicateStrategy; // 0=AddNumbered, 1=Override, 2=Abort
  bool useFfmpegMp4Conversion;
  bool isMissingOnDisk;
  String etag;
  String lastModified;
  String pairedAudioUrl;
  String pairedAudioExt;
  String pairedAudioHeaders;
  String ytDlpPageUrl;
  String ytDlpFormatId;
  String ytDlpAudioFormatId;
  bool ytDlpUsedCookies;
  String ytDlpInfoJsonPath;
  bool useYtDlpFallback;

  DemoDownload({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    required this.status,
    required this.category,
    this.categoryLabel = 'General',
    this.queueName = 'Default',
    required this.progress,
    required this.sizeBytes,
    required this.downloadedLabel,
    required this.totalLabel,
    required this.speedLabel,
    this.speedBps = 0,
    required this.etaLabel,
    this.resumeSupport = 'Preparing',
    required this.threads,
    DateTime? addedAt,
    this.errorDetails,
    required this.parts,
    this.folder = '/storage/emulated/0/Download/NDM',
    this.speedLimitKb = 0,
    this.headersRaw = '',
    this.userAgent = '',
    this.referer = '',
    this.username = '',
    this.password = '',
    this.checksumAlgorithm = 'SHA-256',
    this.expectedChecksum = '',
    this.calculatedChecksum = '',
    this.onCompletion = 'Do Nothing',
    this.duplicateStrategy = 0,
    this.useFfmpegMp4Conversion = true,
    this.isMissingOnDisk = false,
    this.etag = '',
    this.lastModified = '',
    this.pairedAudioUrl = '',
    this.pairedAudioExt = 'm4a',
    this.pairedAudioHeaders = '',
    this.ytDlpPageUrl = '',
    this.ytDlpFormatId = '',
    this.ytDlpAudioFormatId = '',
    this.ytDlpUsedCookies = false,
    this.ytDlpInfoJsonPath = '',
    this.useYtDlpFallback = false,
  }) : addedAt = addedAt ?? DateTime.now();

  bool get isActiveStage =>
      status == DownloadStatus.downloading ||
      status == DownloadStatus.audio ||
      status == DownloadStatus.merging ||
      status == DownloadStatus.retrying ||
      status == DownloadStatus.paused;

  bool get isRunning =>
      status == DownloadStatus.downloading ||
      status == DownloadStatus.audio ||
      status == DownloadStatus.merging ||
      status == DownloadStatus.retrying;

  String get fullPath => '$folder/$name';

  String get stageBadge {
    switch (status) {
      case DownloadStatus.audio:
        return 'AUD';
      case DownloadStatus.merging:
        return 'MUX';
      case DownloadStatus.retrying:
        return 'TRY';
      case DownloadStatus.paused:
      case DownloadStatus.queued:
        return 'PAU';
      case DownloadStatus.completed:
        return 'OK';
      case DownloadStatus.failed:
        return 'ERR';
      case DownloadStatus.downloading:
        return kind == 'HLS' ? 'HLS' : 'DL';
    }
  }

  String get statusLabel {
    switch (status) {
      case DownloadStatus.downloading:
        return useYtDlpFallback ? 'Downloading video' : 'Downloading';
      case DownloadStatus.audio:
        return 'Downloading audio';
      case DownloadStatus.merging:
        return 'Merging';
      case DownloadStatus.retrying:
        return 'Retrying';
      case DownloadStatus.paused:
        return 'Paused';
      case DownloadStatus.completed:
        return 'Completed';
      case DownloadStatus.failed:
        return 'Failed';
      case DownloadStatus.queued:
        return 'Pending';
    }
  }
}

class DemoGrabbedMedia {
  final String title;
  final String group; // Video / Audio / Streams / Files
  final String format; // MP4 / M4A / HLS / MP3
  final String quality;
  final String codec;
  final int sizeBytes;
  final String sizeLabel;
  final String source; // SNIFFED / HLS
  final String url;
  final bool hasVideo;
  final bool hasAudio;
  final bool autoMerge;
  final String headersRaw;
  final String pairedAudioUrl;
  final String pairedAudioExt;
  final String pairedAudioHeaders;
  final String pageUrl;
  final String ytDlpFormatId;
  final String ytDlpAudioFormatId;
  final bool ytDlpUsedCookies;
  final String ytDlpInfoJsonPath;
  final int partsCount;
  final int durationSeconds;

  const DemoGrabbedMedia({
    required this.title,
    required this.group,
    required this.format,
    required this.quality,
    required this.codec,
    required this.sizeBytes,
    required this.sizeLabel,
    required this.source,
    required this.url,
    this.hasVideo = true,
    this.hasAudio = true,
    this.autoMerge = false,
    this.headersRaw = '',
    this.pairedAudioUrl = '',
    this.pairedAudioExt = 'm4a',
    this.pairedAudioHeaders = '',
    this.pageUrl = '',
    this.ytDlpFormatId = '',
    this.ytDlpAudioFormatId = '',
    this.ytDlpUsedCookies = false,
    this.ytDlpInfoJsonPath = '',
    this.partsCount = 0,
    this.durationSeconds = 0,
  });

  String get streamBadge {
    if (group == 'Files') return 'FILE';
    if (autoMerge) return 'Auto-merge';
    if (hasVideo && hasAudio) return 'Video+Audio';
    if (hasVideo && !hasAudio) return 'Video only';
    if (!hasVideo && hasAudio) return 'Audio only';
    return format;
  }
}

class DemoBookmark {
  String title;
  String url;

  DemoBookmark({required this.title, required this.url});
}

class DemoHistoryEntry {
  final String title;
  final String url;
  final String timeLabel;

  const DemoHistoryEntry({
    required this.title,
    required this.url,
    required this.timeLabel,
  });
}

class DemoBrowserTab {
  final int id;
  String title;
  String url;

  DemoBrowserTab({required this.id, required this.title, required this.url});
}

class DemoAdBlockList {
  String name;
  String description;
  String url;
  String lastUpdated;
  int rulesCount;
  bool enabled;

  DemoAdBlockList({
    required this.name,
    required this.description,
    this.url = '',
    this.lastUpdated = 'Never',
    required this.rulesCount,
    required this.enabled,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'url': url,
        'lastUpdated': lastUpdated,
        'rulesCount': rulesCount,
        'enabled': enabled,
      };

  factory DemoAdBlockList.fromJson(Map<String, dynamic> m) => DemoAdBlockList(
        name: m['name'] as String? ?? 'Filter List',
        description: m['description'] as String? ?? '',
        url: m['url'] as String? ?? '',
        lastUpdated: m['lastUpdated'] as String? ?? 'Never',
        rulesCount: m['rulesCount'] as int? ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

List<DemoAdBlockList> buildDefaultAdBlockLists() => [
      DemoAdBlockList(
        name: 'uBlock filters',
        description: 'Core web ad, popup & annoyance blocking rules',
        url: 'https://ublockorigin.github.io/uAssets/filters/filters.txt',
        lastUpdated: 'Not synced',
        rulesCount: 0,
        enabled: true,
      ),
      DemoAdBlockList(
        name: 'AdGuard DNS filter',
        description: 'Domains list blocking ads, trackers & telemetry',
        url: 'https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt',
        lastUpdated: 'Not synced',
        rulesCount: 0,
        enabled: true,
      ),
      DemoAdBlockList(
        name: 'EasyPrivacy Trackers',
        description: 'Blocks analytics & fingerprinting scripts',
        url: 'https://easylist.to/easylist/easyprivacy.txt',
        lastUpdated: 'Not synced',
        rulesCount: 0,
        enabled: false,
      ),
    ];

List<DemoBookmark> buildDefaultBookmarks() => [
      DemoBookmark(title: 'GitHub', url: 'https://github.com'),
      DemoBookmark(title: 'Internet Archive', url: 'https://archive.org'),
      DemoBookmark(title: 'Wikipedia', url: 'https://wikipedia.org'),
    ];
