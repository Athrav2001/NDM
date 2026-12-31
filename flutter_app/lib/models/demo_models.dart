enum DownloadStatus {
  downloading,
  audio,
  merging,
  paused,
  completed,
  failed,
  queued,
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

enum SortOrder {
  dateAdded,
  name,
  size,
  status,
}

class DemoPart {
  final int index;
  final double progress;
  final bool active;

  const DemoPart({
    required this.index,
    required this.progress,
    required this.active,
  });
}

class DemoDownload {
  final int id;
  String name;
  final String url;
  final String kind; // HTTP / HLS
  DownloadStatus status;
  final MediaCategory category;
  final String queueName;
  final double progress;
  final int sizeBytes;
  final String downloadedLabel;
  final String totalLabel;
  final String speedLabel;
  final String etaLabel;
  final String resumeSupport; // Yes / No / Preparing
  final int threads;
  final DateTime addedAt;
  final String? errorDetails;
  final List<DemoPart> parts;

  DemoDownload({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    required this.status,
    required this.category,
    required this.queueName,
    required this.progress,
    required this.sizeBytes,
    required this.downloadedLabel,
    required this.totalLabel,
    required this.speedLabel,
    required this.etaLabel,
    this.resumeSupport = 'Yes',
    required this.threads,
    DateTime? addedAt,
    this.errorDetails,
    required this.parts,
  }) : addedAt = addedAt ?? DateTime.now();

  bool get isActiveStage =>
      status == DownloadStatus.downloading ||
      status == DownloadStatus.audio ||
      status == DownloadStatus.merging ||
      status == DownloadStatus.paused;

  String get stageBadge {
    switch (status) {
      case DownloadStatus.audio:
        return 'AUD';
      case DownloadStatus.merging:
        return 'MUX';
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
        return 'Downloading';
      case DownloadStatus.audio:
        return 'Audio';
      case DownloadStatus.merging:
        return 'Merging';
      case DownloadStatus.paused:
        return 'Paused';
      case DownloadStatus.completed:
        return 'Completed';
      case DownloadStatus.failed:
        return 'Failed';
      case DownloadStatus.queued:
        return 'Queued';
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
  final String source; // SNIFFED / yt-dlp
  final String url;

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
  });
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

class DemoQueue {
  final String name;
  final int maxConcurrent;
  bool running;
  final int itemCount;

  DemoQueue({
    required this.name,
    required this.maxConcurrent,
    required this.running,
    required this.itemCount,
  });
}

class DemoAdBlockList {
  final String name;
  final String description;
  final int rulesCount;
  bool enabled;

  DemoAdBlockList({
    required this.name,
    required this.description,
    required this.rulesCount,
    required this.enabled,
  });
}

List<DemoDownload> buildInitialDemoDownloads() => [
      DemoDownload(
        id: 1,
        name: 'Cyberpunk_2077_Trailer_4K.mp4',
        url: 'https://cdn.example.com/trailers/cyberpunk_4k.mp4',
        kind: 'HTTP',
        status: DownloadStatus.downloading,
        category: MediaCategory.videos,
        queueName: 'Default',
        progress: 0.68,
        sizeBytes: 2147483648,
        downloadedLabel: '1.36 GB',
        totalLabel: '2.00 GB',
        speedLabel: '14.8 MB/s',
        etaLabel: '43s',
        resumeSupport: 'Yes',
        threads: 8,
        parts: const [
          DemoPart(index: 1, progress: 1.0, active: false),
          DemoPart(index: 2, progress: 0.84, active: true),
          DemoPart(index: 3, progress: 0.72, active: true),
          DemoPart(index: 4, progress: 0.61, active: true),
          DemoPart(index: 5, progress: 0.59, active: true),
          DemoPart(index: 6, progress: 0.77, active: true),
          DemoPart(index: 7, progress: 0.52, active: true),
          DemoPart(index: 8, progress: 0.39, active: true),
        ],
      ),
      DemoDownload(
        id: 2,
        name: 'Flutter_Conf_Keynote_1080p.mp4',
        url: 'https://stream.example.com/live/keynote/master.m3u8',
        kind: 'HLS',
        status: DownloadStatus.merging,
        category: MediaCategory.videos,
        queueName: 'Videos',
        progress: 0.91,
        sizeBytes: 796917760,
        downloadedLabel: '692 MB',
        totalLabel: '760 MB',
        speedLabel: 'Merging…',
        etaLabel: '12s',
        resumeSupport: 'Yes',
        threads: 6,
        parts: const [
          DemoPart(index: 1, progress: 1.0, active: false),
          DemoPart(index: 2, progress: 1.0, active: false),
          DemoPart(index: 3, progress: 1.0, active: false),
          DemoPart(index: 4, progress: 0.92, active: true),
          DemoPart(index: 5, progress: 0.85, active: true),
          DemoPart(index: 6, progress: 0.70, active: true),
        ],
      ),
      DemoDownload(
        id: 3,
        name: 'Podcast_Episode_42_Master.m4a',
        url: 'https://audio.example.com/ep42/stream.m3u8',
        kind: 'HLS',
        status: DownloadStatus.audio,
        category: MediaCategory.music,
        queueName: 'Default',
        progress: 0.44,
        sizeBytes: 120586240,
        downloadedLabel: '50.6 MB',
        totalLabel: '115 MB',
        speedLabel: '3.2 MB/s',
        etaLabel: '20s',
        resumeSupport: 'Preparing',
        threads: 4,
        parts: const [
          DemoPart(index: 1, progress: 0.82, active: true),
          DemoPart(index: 2, progress: 0.54, active: true),
          DemoPart(index: 3, progress: 0.28, active: true),
          DemoPart(index: 4, progress: 0.12, active: true),
        ],
      ),
      DemoDownload(
        id: 4,
        name: 'LoFi_Night_Coding_Mix.mp3',
        url: 'https://audio.example.com/mixes/lofi_night.mp3',
        kind: 'HTTP',
        status: DownloadStatus.completed,
        category: MediaCategory.music,
        queueName: 'Default',
        progress: 1.0,
        sizeBytes: 88290099,
        downloadedLabel: '84.2 MB',
        totalLabel: '84.2 MB',
        speedLabel: 'Done',
        etaLabel: '—',
        resumeSupport: 'Yes',
        threads: 4,
        parts: const [
          DemoPart(index: 1, progress: 1.0, active: false),
          DemoPart(index: 2, progress: 1.0, active: false),
          DemoPart(index: 3, progress: 1.0, active: false),
          DemoPart(index: 4, progress: 1.0, active: false),
        ],
      ),
      DemoDownload(
        id: 5,
        name: 'Android_NDK_r27_Samples.zip',
        url: 'https://dl.example.com/ndk/samples_r27.zip',
        kind: 'HTTP',
        status: DownloadStatus.paused,
        category: MediaCategory.archives,
        queueName: 'Default',
        progress: 0.31,
        sizeBytes: 524288000,
        downloadedLabel: '155 MB',
        totalLabel: '500 MB',
        speedLabel: 'Paused',
        etaLabel: '—',
        resumeSupport: 'Yes',
        threads: 4,
        parts: const [
          DemoPart(index: 1, progress: 0.60, active: false),
          DemoPart(index: 2, progress: 0.34, active: false),
          DemoPart(index: 3, progress: 0.18, active: false),
          DemoPart(index: 4, progress: 0.12, active: false),
        ],
      ),
      DemoDownload(
        id: 6,
        name: 'NDM_Release_v2.0.0_arm64.apk',
        url: 'https://github.com/Athrav2001/Neo-downloader-2/releases/download/v2.0.0/ndm.apk',
        kind: 'HTTP',
        status: DownloadStatus.failed,
        category: MediaCategory.programs,
        queueName: 'Default',
        progress: 0.19,
        sizeBytes: 58720256,
        downloadedLabel: '10.6 MB',
        totalLabel: '56.0 MB',
        speedLabel: 'Timeout',
        etaLabel: 'Retry',
        resumeSupport: 'No',
        threads: 4,
        errorDetails: 'SocketTimeoutException: Read timed out after 30000ms at byte offset 11114905',
        parts: const [
          DemoPart(index: 1, progress: 0.42, active: false),
          DemoPart(index: 2, progress: 0.21, active: false),
          DemoPart(index: 3, progress: 0.10, active: false),
          DemoPart(index: 4, progress: 0.03, active: false),
        ],
      ),
    ];

const List<DemoGrabbedMedia> kDemoGrabbedMedia = [
  DemoGrabbedMedia(
    title: 'Big_Buck_Bunny_Master',
    group: 'Streams',
    format: 'HLS',
    quality: '1080p',
    codec: 'H.264 / AAC',
    sizeBytes: 440401920,
    sizeLabel: '420 MB',
    source: 'SNIFFED',
    url: 'https://stream.example.com/bbb/1080p/master.m3u8',
  ),
  DemoGrabbedMedia(
    title: 'Big_Buck_Bunny_HD',
    group: 'Video',
    format: 'MP4',
    quality: '1080p',
    codec: 'H.264 / AAC',
    sizeBytes: 309329920,
    sizeLabel: '295 MB',
    source: 'yt-dlp',
    url: 'https://cdn.example.com/bbb/hd_1080p.mp4',
  ),
  DemoGrabbedMedia(
    title: 'Big_Buck_Bunny_Balanced',
    group: 'Video',
    format: 'MP4',
    quality: '720p',
    codec: 'H.264 / AAC',
    sizeBytes: 155608678,
    sizeLabel: '148.4 MB',
    source: 'yt-dlp',
    url: 'https://cdn.example.com/bbb/720p.mp4',
  ),
  DemoGrabbedMedia(
    title: 'Soundtrack_High',
    group: 'Audio',
    format: 'M4A',
    quality: '192k',
    codec: 'AAC-LC',
    sizeBytes: 24117248,
    sizeLabel: '23.0 MB',
    source: 'yt-dlp',
    url: 'https://cdn.example.com/audio/soundtrack.m4a',
  ),
  DemoGrabbedMedia(
    title: 'Soundtrack_MP3',
    group: 'Audio',
    format: 'MP3',
    quality: '128k',
    codec: 'MP3',
    sizeBytes: 19503513,
    sizeLabel: '18.6 MB',
    source: 'SNIFFED',
    url: 'https://cdn.example.com/audio/soundtrack.mp3',
  ),
  DemoGrabbedMedia(
    title: 'Project_Assets_Pack',
    group: 'Files',
    format: 'ZIP',
    quality: 'RAW',
    codec: 'Archive',
    sizeBytes: 67108864,
    sizeLabel: '64.0 MB',
    source: 'SNIFFED',
    url: 'https://cdn.example.com/files/assets_pack.zip',
  ),
];

List<DemoQueue> buildInitialQueues() => [
      DemoQueue(name: 'Default', maxConcurrent: 3, running: true, itemCount: 5),
      DemoQueue(name: 'Videos', maxConcurrent: 2, running: true, itemCount: 1),
      DemoQueue(name: 'Night Batch', maxConcurrent: 1, running: false, itemCount: 0),
    ];

List<DemoAdBlockList> buildInitialAdBlockLists() => [
      DemoAdBlockList(
        name: 'EasyList Lite (ABP)',
        description: 'Blocks common web ads & popups',
        rulesCount: 48210,
        enabled: true,
      ),
      DemoAdBlockList(
        name: 'StevenBlack Hosts',
        description: 'Unified adware + malware hosts',
        rulesCount: 162400,
        enabled: true,
      ),
      DemoAdBlockList(
        name: 'EasyPrivacy Trackers',
        description: 'Blocks analytics & fingerprinting',
        rulesCount: 31520,
        enabled: false,
      ),
    ];

List<DemoBookmark> buildInitialBookmarks() => [
      DemoBookmark(title: 'GitHub', url: 'https://github.com/Athrav2001/Neo-downloader-2'),
      DemoBookmark(title: 'YouTube', url: 'https://youtube.com'),
      DemoBookmark(title: 'Internet Archive', url: 'https://archive.org'),
    ];

List<DemoHistoryEntry> buildInitialHistory() => const [
      DemoHistoryEntry(title: 'Neo Downloader 2 — GitHub', url: 'https://github.com/Athrav2001/Neo-downloader-2', timeLabel: '2m ago'),
      DemoHistoryEntry(title: 'Big Buck Bunny 4K', url: 'https://archive.org/details/BigBuckBunny', timeLabel: '18m ago'),
      DemoHistoryEntry(title: 'Flutter Docs', url: 'https://docs.flutter.dev', timeLabel: '1h ago'),
    ];
