import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class BrowserScreen extends StatefulWidget {
  final void Function(DemoGrabbedMedia media) onDownloadGrabbed;
  final VoidCallback onOpenAdBlock;

  const BrowserScreen({
    super.key,
    required this.onDownloadGrabbed,
    required this.onOpenAdBlock,
  });

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _urlCtrl = TextEditingController(text: 'https://example.com');
  bool _adBlockEnabled = true;
  bool _desktopMode = false;
  int _tabsCount = 2;

  final List<({String name, String url, IconData icon})> _bookmarks = const [
    (name: 'YouTube', url: 'https://youtube.com', icon: Icons.play_circle_outline),
    (name: 'GitHub', url: 'https://github.com', icon: Icons.code_rounded),
    (name: 'Reddit', url: 'https://reddit.com', icon: Icons.forum_outlined),
    (name: 'Archive', url: 'https://archive.org', icon: Icons.inventory_2_outlined),
    (name: 'Vimeo', url: 'https://vimeo.com', icon: Icons.videocam_outlined),
    (name: 'SoundCloud', url: 'https://soundcloud.com', icon: Icons.graphic_eq_rounded),
  ];

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _openGrabberSheet() {
    final p = context.neo;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: NeoCard(
          borderRadius: 24,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.video_collection_outlined, color: p.accent),
                      const SizedBox(width: 8),
                      Text(
                        'Media Grabber',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  NeoBadge(label: '${kDemoGrabbedMedia.length} FOUND', color: p.success),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'HLS qualities parsed • Ads & static assets filtered',
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 14),
              ...kDemoGrabbedMedia.map((m) => NeoCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            m.format,
                            style: TextStyle(
                              color: p.accent,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${m.quality} • ${m.sizeLabel}',
                                style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () {
                            widget.onDownloadGrabbed(m);
                            Navigator.pop(context);
                          },
                          child: const Text('Get'),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Stack(
      children: [
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: NeoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  borderRadius: 16,
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.onOpenAdBlock,
                        icon: Icon(
                          _adBlockEnabled ? Icons.shield_rounded : Icons.shield_outlined,
                          color: _adBlockEnabled ? p.success : p.textSecondary,
                          size: 20,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _urlCtrl,
                          style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            hintText: 'Search or enter URL...',
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _desktopMode = !_desktopMode),
                        icon: Icon(
                          _desktopMode ? Icons.desktop_windows_rounded : Icons.phone_android_rounded,
                          color: _desktopMode ? p.accent : p.textSecondary,
                          size: 19,
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _tabsCount = _tabsCount >= 9 ? 1 : _tabsCount + 1),
                        child: Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: p.textSecondary, width: 1.5),
                          ),
                          child: Text(
                            '$_tabsCount',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Bookmarks',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _adBlockEnabled = !_adBlockEnabled),
                          icon: Icon(
                            Icons.block_rounded,
                            size: 15,
                            color: _adBlockEnabled ? p.success : p.textSecondary,
                          ),
                          label: Text(_adBlockEnabled ? 'AdBlock ON' : 'AdBlock OFF'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GridView.builder(
                      itemCount: _bookmarks.length,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.15,
                      ),
                      itemBuilder: (context, index) {
                        final bm = _bookmarks[index];
                        return NeoCard(
                          padding: const EdgeInsets.all(10),
                          onTap: () => setState(() => _urlCtrl.text = bm.url),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(bm.icon, color: p.accent, size: 24),
                              const SizedBox(height: 8),
                              Text(
                                bm.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    NeoCard(
                      child: Row(
                        children: [
                          Icon(Icons.tips_and_updates_outlined, color: p.accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'UI Preview Mode: WebView, cookie flushing, and live C++20 AdBlock interception plug in next.',
                              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 100,
          child: FloatingActionButton.extended(
            heroTag: 'grabber_fab',
            onPressed: _openGrabberSheet,
            icon: const Icon(Icons.video_collection_rounded),
            label: Text('Grab (${kDemoGrabbedMedia.length})'),
          ),
        ),
      ],
    );
  }
}
