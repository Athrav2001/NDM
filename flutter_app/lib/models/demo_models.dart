enum DownloadStatus {
  downloading,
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

class DemoPart {
  final int index;
  final double progress; // 0.0 - 1.0
  final bool active;

  const DemoPart({
    required this.index,
    required this.progress,
    required this.active,
  });
}

class DemoDownload {
  final int id;
  final String name;
  final String url;
  final String kind; // HTTP / HLS
  DownloadStatus status;
  final MediaCategory category;
  final String queueName;
  final double progress; // 0.0 - 1.0
  final String downloadedLabel;
  final String totalLabel;
  final String speedLabel;
  final String etaLabel;
  final int threads;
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
    required this.downloadedLabel,
    required this.totalLabel,
    required this.speedLabel,
    required this.etaLabel,
    required this.threads,
    required this.parts,
  });
}

class DemoGrabbedMedia {
  final String title;
  final String format; // HLS / MP4 / MP3
  final String quality;
  final String sizeLabel;
  final String url;

  const DemoGrabbedMedia({
    required this.title,
    required this.format,
    required this.quality,
    required this.sizeLabel,
    required this.url,
  });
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
        downloadedLabel: '1.36 GB',
        totalLabel: '2.00 GB',
        speedLabel: '14.8 MB/s',
        etaLabel: '43s',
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
        status: DownloadStatus.downloading,
        category: MediaCategory.videos,
        queueName: 'Videos',
        progress: 0.42,
        downloadedLabel: '320 MB',
        totalLabel: '760 MB',
        speedLabel: '6.4 MB/s',
        etaLabel: '1m 08s',
        threads: 6,
        parts: const [
          DemoPart(index: 1, progress: 1.0, active: false),
          DemoPart(index: 2, progress: 0.62, active: true),
          DemoPart(index: 3, progress: 0.45, active: true),
          DemoPart(index: 4, progress: 0.28, active: true),
          DemoPart(index: 5, progress: 0.17, active: true),
          DemoPart(index: 6, progress: 0.0, active: false),
        ],
      ),
      DemoDownload(
        id: 3,
        name: 'LoFi_Night_Coding_Mix.mp3',
        url: 'https://audio.example.com/mixes/lofi_night.mp3',
        kind: 'HTTP',
        status: DownloadStatus.completed,
        category: MediaCategory.music,
        queueName: 'Default',
        progress: 1.0,
        downloadedLabel: '84.2 MB',
        totalLabel: '84.2 MB',
        speedLabel: 'Done',
        etaLabel: '—',
        threads: 4,
        parts: const [
          DemoPart(index: 1, progress: 1.0, active: false),
          DemoPart(index: 2, progress: 1.0, active: false),
          DemoPart(index: 3, progress: 1.0, active: false),
          DemoPart(index: 4, progress: 1.0, active: false),
        ],
      ),
      DemoDownload(
        id: 4,
        name: 'Android_NDK_r27_Samples.zip',
        url: 'https://dl.example.com/ndk/samples_r27.zip',
        kind: 'HTTP',
        status: DownloadStatus.paused,
        category: MediaCategory.archives,
        queueName: 'Default',
        progress: 0.31,
        downloadedLabel: '155 MB',
        totalLabel: '500 MB',
        speedLabel: 'Paused',
        etaLabel: '—',
        threads: 4,
        parts: const [
          DemoPart(index: 1, progress: 0.60, active: false),
          DemoPart(index: 2, progress: 0.34, active: false),
          DemoPart(index: 3, progress: 0.18, active: false),
          DemoPart(index: 4, progress: 0.12, active: false),
        ],
      ),
      DemoDownload(
        id: 5,
        name: 'Neo_Release_v2.0.0.apk',
        url: 'https://github.com/Athrav2001/Neo-downloader-2/releases/download/v2.0.0/app.apk',
        kind: 'HTTP',
        status: DownloadStatus.failed,
        category: MediaCategory.programs,
        queueName: 'Default',
        progress: 0.19,
        downloadedLabel: '10.6 MB',
        totalLabel: '56.0 MB',
        speedLabel: 'Timeout',
        etaLabel: 'Retry',
        threads: 4,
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
    format: 'HLS',
    quality: '1080p • 60fps',
    sizeLabel: '~420 MB',
    url: 'https://stream.example.com/bbb/1080p/master.m3u8',
  ),
  DemoGrabbedMedia(
    title: 'Big_Buck_Bunny_Balanced',
    format: 'HLS',
    quality: '720p • 30fps',
    sizeLabel: '~210 MB',
    url: 'https://stream.example.com/bbb/720p/prog.m3u8',
  ),
  DemoGrabbedMedia(
    title: 'Direct_Stream_Clip',
    format: 'MP4',
    quality: '1080p H.264',
    sizeLabel: '148.4 MB',
    url: 'https://cdn.example.com/videos/clip_1080p.mp4',
  ),
  DemoGrabbedMedia(
    title: 'Soundtrack_Only',
    format: 'MP3',
    quality: '320 kbps',
    sizeLabel: '18.6 MB',
    url: 'https://cdn.example.com/audio/soundtrack.mp3',
  ),
];

List<DemoQueue> buildInitialQueues() => [
      DemoQueue(name: 'Default', maxConcurrent: 3, running: true, itemCount: 4),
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
