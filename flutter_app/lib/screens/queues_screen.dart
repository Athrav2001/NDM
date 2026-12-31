import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class QueuesScreen extends StatefulWidget {
  final List<DemoQueue> queues;
  final void Function(String name) onAddQueue;

  const QueuesScreen({
    super.key,
    required this.queues,
    required this.onAddQueue,
  });

  @override
  State<QueuesScreen> createState() => _QueuesScreenState();
}

class _QueuesScreenState extends State<QueuesScreen> {
  void _showNewQueueDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New Queue'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Queue name (e.g. Movies)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                widget.onAddQueue(name);
                Navigator.pop(context);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Queues',
              style: TextStyle(color: p.textPrimary, fontSize: 22, fontWeight: FontWeight.w800),
            ),
            FilledButton.tonalIcon(
              onPressed: _showNewQueueDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Queue'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...widget.queues.map((q) {
          return NeoCard(
            margin: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (q.running ? p.success : p.warning).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.queue_play_next_rounded,
                    color: q.running ? p.success : p.warning,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q.name,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${q.itemCount} items • Max ${q.maxConcurrent} concurrent',
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: q.running,
                  onChanged: (v) => setState(() => q.running = v),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 18),
        Text(
          'Categories',
          style: TextStyle(color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: const [
            _CatTile(label: 'Videos', ext: 'mp4, mkv, m3u8', icon: Icons.movie_outlined),
            _CatTile(label: 'Music', ext: 'mp3, m4a, flac', icon: Icons.music_note_outlined),
            _CatTile(label: 'Archives', ext: 'zip, rar, 7z', icon: Icons.folder_zip_outlined),
            _CatTile(label: 'Programs', ext: 'apk, exe, deb', icon: Icons.android_outlined),
          ],
        ),
      ],
    );
  }
}

class _CatTile extends StatelessWidget {
  final String label;
  final String ext;
  final IconData icon;

  const _CatTile({required this.label, required this.ext, required this.icon});

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return NeoCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: p.accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                Text(ext,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textSecondary, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
