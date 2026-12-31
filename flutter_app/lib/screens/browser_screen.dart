import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../engine/ndm_ffi.dart';
import '../engine/ndm_storage.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';
import 'adblock_screen.dart';

class BrowserScreen extends StatefulWidget {
  final void Function(DemoGrabbedMedia media) onDownloadGrabbed;
  final void Function(List<DemoGrabbedMedia> mediaList) onDownloadBulk;
  final VoidCallback onOpenAdBlock;
  final VoidCallback onReturnHome;

  const BrowserScreen({
    super.key,
    required this.onDownloadGrabbed,
    required this.onDownloadBulk,
    required this.onOpenAdBlock,
    required this.onReturnHome,
  });

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _urlCtrl = TextEditingController();
  late bool _adBlockEnabled;
  late String _userAgent;
  bool _isLoading = false;
  double _loadProgress = 0.0;
  late final WebViewController _webCtrl;
  final List<DemoGrabbedMedia> _grabbedMedia = [];

  final List<DemoBrowserTab> _tabs = [
    DemoBrowserTab(id: 1, title: 'NDM Browser Home', url: ''),
  ];
  int _activeTabIndex = 0;

  late final List<DemoBookmark> _bookmarks;
  late final List<DemoHistoryEntry> _history;

  static const Map<String, String> _uaStrings = {
    'Android':
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'iPhone':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1',
    'Desktop':
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  };

  static const List<({String name, String url, IconData icon})> _quickAccess = [
    (name: 'YouTube', url: 'https://youtube.com', icon: Icons.play_circle_outline_rounded),
    (name: 'Instagram', url: 'https://instagram.com', icon: Icons.camera_alt_outlined),
    (name: 'X', url: 'https://x.com', icon: Icons.alternate_email_rounded),
    (name: 'Reddit', url: 'https://reddit.com', icon: Icons.forum_outlined),
    (name: 'GitHub', url: 'https://github.com', icon: Icons.code_rounded),
    (name: 'Wikipedia', url: 'https://wikipedia.org', icon: Icons.menu_book_outlined),
    (name: 'Facebook', url: 'https://facebook.com', icon: Icons.groups_outlined),
    (name: 'Twitch', url: 'https://twitch.tv', icon: Icons.live_tv_outlined),
  ];

  DemoBrowserTab get _activeTab => _tabs[_activeTabIndex.clamp(0, _tabs.length - 1)];

  @override
  void initState() {
    super.initState();
    _adBlockEnabled = NdmStorage.browserAdBlock;
    _userAgent = NdmStorage.userAgentPreset;
    _bookmarks = NdmStorage.loadBookmarks();
    _history = NdmStorage.loadHistory();
    if (NdmFfi.adBlockRuleCount == 0) {
      NdmFfi.loadAdBlockRules(kStarterAdBlockRules);
    }

    _webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_uaStrings[_userAgent] ?? _uaStrings['Android'])
      ..addJavaScriptChannel(
        'NdmSniffer',
        onMessageReceived: (JavaScriptMessage msg) {
          _recordSniffedUrl(msg.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            setState(() {
              _loadProgress = progress / 100.0;
              _isLoading = progress < 100;
            });
          },
          onPageStarted: (String url) {
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _activeTab.url = url;
              _urlCtrl.text = url;
            });
          },
          onPageFinished: (String url) async {
            if (!mounted) return;
            final title = await _webCtrl.getTitle();
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _activeTab.url = url;
              if (title != null && title.isNotEmpty) {
                _activeTab.title = title;
              }
              _urlCtrl.text = url;
            });
            _sniffPageMedia();
          },
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url;
            if (_adBlockEnabled && NdmFfi.shouldBlockUrl(url)) {
              return NavigationDecision.prevent;
            }
            if (_looksLikeDirectMedia(url)) {
              _recordSniffedUrl(url);
            }
            return NavigationDecision.navigate;
          },
        ),
      );
  }

  bool _looksLikeDirectMedia(String url) {
    final lower = url.toLowerCase().split('?').first;
    const exts = [
      '.mp4', '.mkv', '.webm', '.mov', '.m3u8', '.mpd',
      '.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg',
      '.zip', '.rar', '.7z', '.apk', '.pdf',
    ];
    return exts.any(lower.endsWith);
  }

  void _recordSniffedUrl(String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty || !url.startsWith('http')) return;
    if (_grabbedMedia.any((m) => m.url == url)) return;
    final lower = url.toLowerCase().split('?').first;
    final isHls = lower.endsWith('.m3u8') || lower.endsWith('.mpd');
    final isAudio = ['.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg'].any(lower.endsWith);
    final isFile = ['.zip', '.rar', '.7z', '.apk', '.pdf'].any(lower.endsWith);
    final ext = lower.contains('.') ? lower.split('.').last.toUpperCase() : 'FILE';
    final namePart = url.split('/').last.split('?').first;
    final title = namePart.isNotEmpty ? namePart : 'media_${_grabbedMedia.length + 1}';

    if (!mounted) return;
    setState(() {
      _grabbedMedia.insert(
        0,
        DemoGrabbedMedia(
          title: title,
          group: isHls
              ? 'Streams'
              : (isAudio ? 'Audio' : (isFile ? 'Files' : 'Video')),
          format: isHls ? 'HLS' : ext,
          quality: isHls ? 'Adaptive' : (isAudio ? 'Audio' : 'Direct'),
          codec: 'Sniffed',
          sizeBytes: 0,
          sizeLabel: 'Detected',
          source: 'SNIFFED',
          url: url,
          hasVideo: !isAudio && !isFile,
          hasAudio: !isFile,
          autoMerge: isHls,
        ),
      );
    });
  }

  Future<void> _sniffPageMedia() async {
    const js = r'''
      (function() {
        var re = /\.(mp4|mkv|webm|mov|m3u8|mpd|mp3|m4a|flac|wav|zip|rar|apk|pdf)(\?|$)/i;
        var seen = {};
        function send(u) {
          if (u && /^https?:\/\//i.test(u) && re.test(u) && !seen[u]) {
            seen[u] = true;
            if (window.NdmSniffer) window.NdmSniffer.postMessage(u);
          }
        }
        document.querySelectorAll('video, audio, source').forEach(function(el) {
          send(el.currentSrc || el.src);
        });
        document.querySelectorAll('a[href]').forEach(function(a) {
          send(a.href);
        });
      })();
    ''';
    try {
      await _webCtrl.runJavaScript(js);
    } catch (_) {}
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _navigateTo(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final target = trimmed.contains('://')
        ? trimmed
        : (trimmed.contains('.') && !trimmed.contains(' ')
            ? 'https://$trimmed'
            : 'https://www.google.com/search?q=${Uri.encodeComponent(trimmed)}');

    setState(() {
      _activeTab.url = target;
      _activeTab.title = Uri.tryParse(target)?.host ?? trimmed;
      _urlCtrl.text = target;
      _isLoading = true;
      _loadProgress = 0.15;
      _history.insert(
        0,
        DemoHistoryEntry(title: _activeTab.title, url: target, timeLabel: 'Just now'),
      );
    });
    NdmStorage.saveHistory(_history);
    _webCtrl.loadRequest(Uri.parse(target));
  }

  void _openGrabberSheet() {
    final displayList = _grabbedMedia.isNotEmpty ? _grabbedMedia : kDemoGrabbedMedia;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GrabberSheet(
        mediaList: displayList,
        onRescan: _sniffPageMedia,
        onDownloadOne: widget.onDownloadGrabbed,
        onDownloadBulk: widget.onDownloadBulk,
      ),
    );
  }

  void _openTabsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.78,
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(NeoRadii.bottomSheetTop),
              ),
              border: Border.all(color: p.cardBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: p.cardBorder,
                      borderRadius: BorderRadius.circular(NeoRadii.pill),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text('Tabs (${_tabs.length})',
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    if (_tabs.length > 1)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _tabs
                              ..clear()
                              ..add(DemoBrowserTab(
                                id: DateTime.now().millisecondsSinceEpoch,
                                title: 'NDM Browser Home',
                                url: '',
                              ));
                            _activeTabIndex = 0;
                            _urlCtrl.clear();
                          });
                          setSheetState(() {});
                        },
                        child: Text('Close All', style: TextStyle(color: p.textSecondary)),
                      ),
                    const SizedBox(width: 4),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        setState(() {
                          _tabs.add(DemoBrowserTab(
                            id: DateTime.now().millisecondsSinceEpoch,
                            title: 'NDM Browser Home',
                            url: '',
                          ));
                          _activeTabIndex = _tabs.length - 1;
                          _urlCtrl.clear();
                        });
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New Tab'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: _tabs.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    itemBuilder: (ctx, i) {
                      final t = _tabs[i];
                      final selected = i == _activeTabIndex;
                      final isHome = t.url.isEmpty;
                      final host = isHome ? 'New Tab' : (Uri.tryParse(t.url)?.host ?? t.url);
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          setState(() {
                            _activeTabIndex = i;
                            _urlCtrl.text = t.url;
                          });
                          Navigator.pop(ctx);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.surfaceAlt,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected ? p.borderActive : p.cardBorder,
                              width: selected ? 2.0 : 1.0,
                            ),
                          ),
                          child: Column(
                            children: [
                              // Chrome-style tab card header
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 6, 4, 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      isHome ? Icons.home_rounded : Icons.public_rounded,
                                      size: 15,
                                      color: selected ? p.accentBright : p.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (_tabs.length > 1)
                                      InkWell(
                                        borderRadius: BorderRadius.circular(999),
                                        onTap: () {
                                          setState(() {
                                            _tabs.removeAt(i);
                                            if (_activeTabIndex >= _tabs.length) {
                                              _activeTabIndex = _tabs.length - 1;
                                            }
                                            _urlCtrl.text = _activeTab.url;
                                          });
                                          setSheetState(() {});
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(Icons.close_rounded,
                                              size: 15, color: p.textSecondary),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              // Preview thumbnail body
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                                  decoration: BoxDecoration(
                                    color: p.scaffoldBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.cardBorder, width: 0.6),
                                  ),
                                  child: isHome
                                      ? Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Color(0xFF6D28D9),
                                                    Color(0xFFF97316),
                                                  ],
                                                ),
                                              ),
                                              child: const Icon(Icons.public_rounded,
                                                  color: Colors.white, size: 20),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'NDM Home',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                height: 8,
                                                width: double.infinity,
                                                decoration: BoxDecoration(
                                                  color: p.surfaceAlt,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Container(
                                                height: 8,
                                                width: 72,
                                                decoration: BoxDecoration(
                                                  color: p.accentSoft,
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                host,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openEditBookmarkSheet({DemoBookmark? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? _activeTab.title);
    final urlCtrl = TextEditingController(text: existing?.url ?? _activeTab.url);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottom),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(NeoRadii.bottomSheetTop),
            ),
            border: Border.all(color: p.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Add Bookmark' : 'Edit Bookmark',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'URL'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        final t = titleCtrl.text.trim();
                        final u = urlCtrl.text.trim();
                        if (t.isNotEmpty && u.isNotEmpty) {
                          setState(() {
                            if (existing != null) {
                              existing.title = t;
                              existing.url = u;
                            } else {
                              _bookmarks.insert(0, DemoBookmark(title: t, url: u));
                            }
                          });
                        }
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _openLinkContextMenu(String url, {String? title}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(NeoRadii.bottomSheetTop),
            ),
            border: Border.all(color: p.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  title ?? url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.tab_rounded),
                title: const Text('Open in new tab'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(DemoBrowserTab(
                      id: DateTime.now().millisecondsSinceEpoch,
                      title: title ?? (Uri.tryParse(url)?.host ?? url),
                      url: url,
                    ));
                    _activeTabIndex = _tabs.length - 1;
                    _urlCtrl.text = url;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded),
                title: const Text('Open in background tab'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _tabs.add(DemoBrowserTab(
                      id: DateTime.now().millisecondsSinceEpoch,
                      title: title ?? (Uri.tryParse(url)?.host ?? url),
                      url: url,
                    ));
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Opened in background tab')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Download link'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onDownloadGrabbed(DemoGrabbedMedia(
                    title: (title ?? 'downloaded_file').replaceAll(' ', '_'),
                    group: 'Files',
                    format: 'FILE',
                    quality: 'RAW',
                    codec: 'HTTP',
                    sizeBytes: 0,
                    sizeLabel: '—',
                    source: 'SNIFFED',
                    url: url,
                    hasVideo: false,
                    hasAudio: false,
                  ));
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy link'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: url));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('Share link'),
                onTap: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Share link (demo UI)')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_add_outlined),
                title: const Text('Add to bookmarks'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _bookmarks.insert(
                      0,
                      DemoBookmark(title: title ?? (Uri.tryParse(url)?.host ?? url), url: url),
                    );
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _openPopupRequestSheet(String popupUrl) {
    bool openInBg = true;
    bool closeCurrent = false;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(NeoRadii.bottomSheetTop),
              ),
              border: Border.all(color: p.cardBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Popup Window Request',
                    style: TextStyle(color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(popupUrl,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textSecondary, fontSize: 12)),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Open in background tab'),
                  value: openInBg,
                  onChanged: (v) => setSheetState(() => openInBg = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Close current tab'),
                  value: closeCurrent,
                  onChanged: (v) => setSheetState(() => closeCurrent = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Popup preview (demo UI)')),
                        );
                      },
                      child: const Text('Preview'),
                    ),
                    const Spacer(),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('No'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        setState(() {
                          if (closeCurrent && _tabs.length > 1) {
                            _tabs.removeAt(_activeTabIndex);
                            _activeTabIndex = (_activeTabIndex - 1).clamp(0, _tabs.length - 1);
                          }
                          _tabs.add(DemoBrowserTab(
                            id: DateTime.now().millisecondsSinceEpoch,
                            title: Uri.tryParse(popupUrl)?.host ?? popupUrl,
                            url: popupUrl,
                          ));
                          if (!openInBg) {
                            _activeTabIndex = _tabs.length - 1;
                            _urlCtrl.text = popupUrl;
                          }
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('Yes'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openHistorySheet() {
    final Set<int> selectedIndices = {};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final multi = selectedIndices.isNotEmpty;
            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.72),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(NeoRadii.bottomSheetTop),
                ),
                border: Border.all(color: p.cardBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        multi ? '${selectedIndices.length} selected' : 'History',
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      if (_history.isNotEmpty) ...[
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              if (selectedIndices.length == _history.length) {
                                selectedIndices.clear();
                              } else {
                                selectedIndices.addAll(List.generate(_history.length, (i) => i));
                              }
                            });
                          },
                          child: Text(selectedIndices.length == _history.length ? 'None' : 'Select All'),
                        ),
                        if (multi)
                          IconButton(
                            onPressed: () {
                              final sorted = selectedIndices.toList()..sort((a, b) => b.compareTo(a));
                              setState(() {
                                for (final idx in sorted) {
                                  if (idx >= 0 && idx < _history.length) _history.removeAt(idx);
                                }
                              });
                              setSheetState(() => selectedIndices.clear());
                            },
                            icon: Icon(Icons.delete_outline_rounded, color: p.statusError),
                          )
                        else
                          TextButton(
                            onPressed: () {
                              setState(() => _history.clear());
                              setSheetState(() {});
                            },
                            child: const Text('Clear All'),
                          ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('No history yet', style: TextStyle(color: p.textSecondary)),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _history.length,
                        itemBuilder: (ctx, i) {
                          final h = _history[i];
                          final checked = selectedIndices.contains(i);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: multi
                                ? Checkbox(
                                    value: checked,
                                    onChanged: (v) {
                                      setSheetState(() {
                                        if (v == true) {
                                          selectedIndices.add(i);
                                        } else {
                                          selectedIndices.remove(i);
                                        }
                                      });
                                    },
                                  )
                                : Icon(Icons.history_rounded, color: p.textSecondary),
                            title: Text(h.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text('${h.url} • ${h.timeLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                            onLongPress: () {
                              setSheetState(() {
                                if (checked) {
                                  selectedIndices.remove(i);
                                } else {
                                  selectedIndices.add(i);
                                }
                              });
                            },
                            onTap: () {
                              if (multi) {
                                setSheetState(() {
                                  if (checked) {
                                    selectedIndices.remove(i);
                                  } else {
                                    selectedIndices.add(i);
                                  }
                                });
                              } else {
                                Navigator.pop(ctx);
                                _navigateTo(h.url);
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openUserAgentSheet() {
    const presets = [
      (name: 'Android', desc: 'Mobile Chrome (Android)'),
      (name: 'iPhone', desc: 'Mobile Safari (iOS)'),
      (name: 'Desktop', desc: 'Desktop Linux / Chrome'),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(NeoRadii.bottomSheetTop),
            ),
            border: Border.all(color: p.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('User Agent',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              ...presets.map((preset) {
                final active = _userAgent == preset.name;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    active ? Icons.check_circle_rounded : Icons.devices_outlined,
                    color: active ? p.accentBright : p.textSecondary,
                  ),
                  title: Text(active ? '${preset.name} (Active)' : preset.name,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      )),
                  subtitle: Text(preset.desc, style: TextStyle(color: p.textSecondary, fontSize: 12)),
                  onTap: () {
                    setState(() => _userAgent = preset.name);
                    NdmStorage.setUserAgentPreset(preset.name);
                    _webCtrl.setUserAgent(_uaStrings[preset.name] ?? _uaStrings['Android']);
                    if (_activeTab.url.isNotEmpty) {
                      _webCtrl.reload();
                    }
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _openBrowserMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(NeoRadii.bottomSheetTop),
            ),
            border: Border.all(color: p.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.bookmark_add_outlined, color: p.accentBright),
                title: const Text('Bookmark this page'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openEditBookmarkSheet();
                },
              ),
              ListTile(
                leading: Icon(Icons.history_rounded, color: p.textPrimary),
                title: const Text('History'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openHistorySheet();
                },
              ),
              ListTile(
                leading: Icon(Icons.devices_rounded, color: p.textPrimary),
                title: Text('User Agent ($_userAgent)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openUserAgentSheet();
                },
              ),
              SwitchListTile(
                secondary: Icon(Icons.shield_outlined,
                    color: _adBlockEnabled ? p.statusCompleted : p.textSecondary),
                title: const Text('AdBlock'),
                value: _adBlockEnabled,
                onChanged: (v) {
                  setState(() => _adBlockEnabled = v);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: Icon(Icons.tune_rounded, color: p.textSecondary),
                title: const Text('Manage AdBlock Lists'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onOpenAdBlock();
                },
              ),
              ListTile(
                leading: Icon(Icons.open_in_new_rounded, color: p.textSecondary),
                title: const Text('Popup Window Settings'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openPopupRequestSheet(
                    _activeTab.url.isNotEmpty
                        ? _activeTab.url
                        : 'https://popup.example.com',
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final onHome = _activeTab.url.isEmpty;

    return SafeArea(
      child: Column(
        children: [
          if (_isLoading)
            LinearProgressIndicator(
              value: _loadProgress,
              minHeight: 2,
              backgroundColor: Colors.transparent,
              color: p.accent,
            ),
          Expanded(
            child: onHome ? _buildCustomBrowserHome(p) : _buildWebPreview(p),
          ),
          _buildBottomChrome(p),
        ],
      ),
    );
  }

  Widget _buildCustomBrowserHome(NeoPalette p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
      children: [
        Center(
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF6D28D9), Color(0xFFF97316)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6D28D9).withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.public_rounded, color: Colors.white, size: 34),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'NDM Browser',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _urlCtrl,
          onSubmitted: _navigateTo,
          textInputAction: TextInputAction.search,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: 'Search Google or enter URL',
            prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
            suffixIcon: IconButton(
              icon: Icon(Icons.arrow_forward_rounded, color: p.accentBright),
              onPressed: () => _navigateTo(_urlCtrl.text),
            ),
            filled: true,
            fillColor: p.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(NeoRadii.pill),
              borderSide: BorderSide(color: p.cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(NeoRadii.pill),
              borderSide: BorderSide(color: p.cardBorder),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text('QUICK ACCESS',
            style: TextStyle(
                color: p.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7)),
        const SizedBox(height: 10),
        GridView.builder(
          itemCount: _quickAccess.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (ctx, i) {
            final q = _quickAccess[i];
            return NeoCard(
              borderRadius: 20,
              padding: const EdgeInsets.all(8),
              onTap: () => _navigateTo(q.url),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(q.icon, color: p.accentBright, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    q.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('BOOKMARKS',
                style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7)),
            TextButton.icon(
              onPressed: () => _openEditBookmarkSheet(),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (_bookmarks.isNotEmpty) ...[
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _bookmarks.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final bm = _bookmarks[i];
                return ActionChip(
                  avatar: Icon(Icons.bookmark_rounded, size: 15, color: p.accentBright),
                  label: Text(bm.title, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => _navigateTo(bm.url),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
        ..._bookmarks.map((bm) => NeoCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderRadius: 20,
              onTap: () => _navigateTo(bm.url),
              onLongPress: () => _openEditBookmarkSheet(existing: bm),
              child: Row(
                children: [
                  Icon(Icons.bookmark_rounded, color: p.accentBright, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(bm.title,
                            style: TextStyle(
                                color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        Text(bm.url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                    onPressed: () => _openLinkContextMenu(bm.url, title: bm.title),
                    icon: Icon(Icons.more_vert_rounded, color: p.textSecondary, size: 18),
                  ),
                ],
              ),
            )),
      ],
    );
  }

  Widget _buildWebPreview(NeoPalette p) {
    return Stack(
      children: [
        WebViewWidget(controller: _webCtrl),
        if (_isLoading)
          Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(
              value: _loadProgress,
              minHeight: 3,
              backgroundColor: Colors.transparent,
              color: p.accent,
            ),
          ),
      ],
    );
  }

  Widget _buildBottomChrome(NeoPalette p) {
    final radius = BorderRadius.circular(NeoRadii.pill);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 48dp Pill Address Bar
          ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: radius,
                  border: Border.all(color: p.cardBorder),
                ),
                child: Row(
                  children: [
                    Icon(
                      _adBlockEnabled ? Icons.shield_rounded : Icons.public_rounded,
                      color: _adBlockEnabled ? p.statusCompleted : p.textSecondary,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        onSubmitted: _navigateTo,
                        style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: 'Search or enter URL',
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () {
                        if (_activeTab.url.isEmpty) {
                          _navigateTo(_urlCtrl.text);
                        } else {
                          _navigateTo(_activeTab.url);
                        }
                      },
                      icon: Icon(Icons.refresh_rounded, color: p.textSecondary, size: 19),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Frosted Pill Toolbar: Home, Tabs, Grabber, Back, Menu
          ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: radius,
                  border: Border.all(color: p.cardBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Home',
                      onPressed: () {
                        if (_activeTab.url.isEmpty) {
                          widget.onReturnHome();
                        } else {
                          setState(() {
                            _activeTab.url = '';
                            _activeTab.title = 'NDM Browser Home';
                            _urlCtrl.clear();
                          });
                        }
                      },
                      icon: Icon(Icons.home_outlined, color: p.textPrimary),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Tabs',
                      onPressed: _openTabsSheet,
                      icon: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: p.textPrimary, width: 1.5),
                        ),
                        child: Text(
                          '${_tabs.length}',
                          style: TextStyle(
                              color: p.textPrimary, fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Grabber',
                      onPressed: _openGrabberSheet,
                      icon: Badge(
                        label: Text('${_grabbedMedia.length}'),
                        backgroundColor: p.accent,
                        child: Icon(Icons.video_collection_outlined, color: p.accentBright),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      tooltip: 'Menu',
                      onPressed: _openBrowserMenu,
                      icon: Icon(Icons.more_horiz_rounded, color: p.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrabberSheet extends StatefulWidget {
  final List<DemoGrabbedMedia> mediaList;
  final Future<void> Function() onRescan;
  final void Function(DemoGrabbedMedia media) onDownloadOne;
  final void Function(List<DemoGrabbedMedia> list) onDownloadBulk;

  const _GrabberSheet({
    required this.mediaList,
    required this.onRescan,
    required this.onDownloadOne,
    required this.onDownloadBulk,
  });

  @override
  State<_GrabberSheet> createState() => _GrabberSheetState();
}

class _GrabberSheetState extends State<_GrabberSheet> {
  String _filter = 'All';
  bool _hideVideoOnly = false;
  String _ytState = 'idle'; // idle / starting / extracting / done
  bool _bulkMode = false;
  final Set<String> _selectedUrls = {};

  List<DemoGrabbedMedia> get _items {
    return widget.mediaList.where((m) {
      if (_hideVideoOnly && m.hasVideo && !m.hasAudio) return false;
      if (_filter == 'All') return true;
      return m.group == _filter;
    }).toList();
  }

  void _triggerYtDlp() {
    setState(() => _ytState = 'starting');
    widget.onRescan();
    Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() => _ytState = 'extracting');
    });
    Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() => _ytState = 'done');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final items = _items;

    return Container(
      margin: const EdgeInsets.only(top: 90),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NeoRadii.bottomSheetTop),
        ),
        border: Border.all(color: p.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('Grabber',
                  style: TextStyle(
                      color: p.textPrimary, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              NeoBadge(label: '${items.length} FOUND', color: p.statusCompleted),
              const Spacer(),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: _triggerYtDlp,
                icon: Icon(Icons.refresh_rounded, color: p.textSecondary),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: p.textSecondary),
              ),
            ],
          ),
          // Filter chips (no Sort)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...['All', 'Video', 'Audio', 'Streams', 'Files'].map((f) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  );
                }),
                FilterChip(
                  label: const Text('Hide video-only'),
                  selected: _hideVideoOnly,
                  onSelected: (v) => setState(() => _hideVideoOnly = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // yt-dlp extraction status card
          NeoCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            borderRadius: 18,
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: p.accentBright, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    switch (_ytState) {
                      'starting' => 'Starting yt-dlp…',
                      'extracting' => 'Extracting formats…',
                      'done' => 'Found ${widget.mediaList.length} formats',
                      _ => 'Extract with yt-dlp (demo)',
                    },
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: _ytState == 'starting' || _ytState == 'extracting'
                      ? () => setState(() => _ytState = 'idle')
                      : _triggerYtDlp,
                  child: Text(_ytState == 'starting' || _ytState == 'extracting'
                      ? 'Cancel'
                      : 'Extract'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final m = items[i];
                final checked = _selectedUrls.contains(m.url);
                return NeoCard(
                  borderRadius: 22,
                  padding: const EdgeInsets.all(12),
                  onTap: _bulkMode
                      ? () {
                          setState(() {
                            if (checked) {
                              _selectedUrls.remove(m.url);
                            } else {
                              _selectedUrls.add(m.url);
                            }
                          });
                        }
                      : null,
                  child: Row(
                    children: [
                      if (_bulkMode)
                        Checkbox(
                          value: checked,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selectedUrls.add(m.url);
                              } else {
                                _selectedUrls.remove(m.url);
                              }
                            });
                          },
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(m.format,
                            style: TextStyle(
                                color: p.accentBright,
                                fontSize: 11,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: p.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13)),
                            const SizedBox(height: 3),
                            Text(
                              '${m.quality} • ${m.codec} • ${m.sizeLabel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.textSecondary, fontSize: 11),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                NeoBadge(
                                  label: m.streamBadge,
                                  color: m.autoMerge
                                      ? p.statusMerging
                                      : (!m.hasAudio && m.hasVideo
                                          ? p.statusError
                                          : p.accentBright),
                                ),
                                NeoBadge(
                                  label: m.source,
                                  color: m.source == 'yt-dlp' ? p.statusAudio : p.statusCompleted,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!_bulkMode)
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(shape: const StadiumBorder()),
                          onPressed: () {
                            widget.onDownloadOne(m);
                            Navigator.pop(context);
                          },
                          child: const Text('Get'),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    setState(() {
                      _bulkMode = !_bulkMode;
                      if (_bulkMode && _selectedUrls.isEmpty) {
                        _selectedUrls.addAll(items.map((e) => e.url));
                      }
                    });
                  },
                  child: Text(_bulkMode ? 'Cancel Bulk' : 'Select Multiple'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    final chosen = _bulkMode
                        ? items.where((m) => _selectedUrls.contains(m.url)).toList()
                        : items;
                    if (chosen.isNotEmpty) {
                      widget.onDownloadBulk(chosen);
                    }
                    Navigator.pop(context);
                  },
                  child: Text(_bulkMode
                      ? 'Download (${_selectedUrls.length})'
                      : 'Download All'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
