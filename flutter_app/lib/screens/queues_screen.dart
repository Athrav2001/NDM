import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class _CategoryEntry {
  String name;
  String extensions;
  String folder;
  IconData icon;

  _CategoryEntry({
    required this.name,
    required this.extensions,
    required this.folder,
    required this.icon,
  });
}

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
  final Map<String, Set<String>> _queueDays = {
    'Default': {'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'},
    'Videos': {'Mon', 'Wed', 'Fri'},
    'Night Batch': {'Sat', 'Sun'},
  };
  final Map<String, TimeOfDay> _startTimes = {
    'Night Batch': const TimeOfDay(hour: 23, minute: 0),
  };
  final Map<String, TimeOfDay> _stopTimes = {
    'Night Batch': const TimeOfDay(hour: 6, minute: 0),
  };
  final Map<String, bool> _scheduleEnabled = {
    'Night Batch': true,
  };

  final List<_CategoryEntry> _categories = [
    _CategoryEntry(
      name: 'Videos',
      extensions: 'mp4, mkv, webm, m3u8',
      folder: '/Download/NDM/Videos',
      icon: Icons.movie_outlined,
    ),
    _CategoryEntry(
      name: 'Music',
      extensions: 'mp3, m4a, flac, ogg',
      folder: '/Download/NDM/Music',
      icon: Icons.music_note_outlined,
    ),
    _CategoryEntry(
      name: 'Archives',
      extensions: 'zip, rar, 7z, tar',
      folder: '/Download/NDM/Archives',
      icon: Icons.folder_zip_outlined,
    ),
    _CategoryEntry(
      name: 'Programs',
      extensions: 'apk, exe, deb, dmg',
      folder: '/Download/NDM/Programs',
      icon: Icons.android_outlined,
    ),
  ];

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

  void _openQueueScheduleSheet(DemoQueue queue) {
    final days = Set<String>.from(_queueDays[queue.name] ?? {'Mon', 'Tue', 'Wed', 'Thu', 'Fri'});
    bool enabled = _scheduleEnabled[queue.name] ?? false;
    TimeOfDay start = _startTimes[queue.name] ?? const TimeOfDay(hour: 22, minute: 0);
    TimeOfDay stop = _stopTimes[queue.name] ?? const TimeOfDay(hour: 6, minute: 0);
    const allDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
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
                Text('${queue.name} Schedule',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable automatic schedule'),
                  value: enabled,
                  onChanged: (v) => setSheetState(() => enabled = v),
                ),
                const SizedBox(height: 6),
                Text('Days of Week',
                    style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: allDays.map((d) {
                    final sel = days.contains(d);
                    return FilterChip(
                      label: Text(d),
                      selected: sel,
                      onSelected: (v) {
                        setSheetState(() {
                          if (v) {
                            days.add(d);
                          } else {
                            days.remove(d);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () async {
                          final picked = await showTimePicker(context: ctx, initialTime: start);
                          if (picked != null) setSheetState(() => start = picked);
                        },
                        icon: const Icon(Icons.play_circle_outline, size: 18),
                        label: Text('Start ${start.format(ctx)}'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () async {
                          final picked = await showTimePicker(context: ctx, initialTime: stop);
                          if (picked != null) setSheetState(() => stop = picked);
                        },
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: Text('Stop ${stop.format(ctx)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () {
                      setState(() {
                        _scheduleEnabled[queue.name] = enabled;
                        _queueDays[queue.name] = days;
                        _startTimes[queue.name] = start;
                        _stopTimes[queue.name] = stop;
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Save Schedule'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openCategorySheet({_CategoryEntry? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final extCtrl = TextEditingController(text: existing?.extensions ?? '');
    final folderCtrl = TextEditingController(
      text: existing?.folder ?? '/Download/NDM/Custom',
    );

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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'New Category' : 'Edit Category',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  style: TextStyle(color: p.textPrimary),
                  decoration: const InputDecoration(labelText: 'Category Name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: extCtrl,
                  style: TextStyle(color: p.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'File Extensions (comma separated)',
                    hintText: 'pdf, epub, docx',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: folderCtrl,
                  style: TextStyle(color: p.textPrimary),
                  decoration: const InputDecoration(labelText: 'Save Folder'),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (existing != null) ...[
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () {
                          setState(() => _categories.remove(existing));
                          Navigator.pop(ctx);
                        },
                        child: Text('Delete', style: TextStyle(color: p.statusError)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(shape: const StadiumBorder()),
                        onPressed: () {
                          final n = nameCtrl.text.trim();
                          if (n.isNotEmpty) {
                            setState(() {
                              if (existing != null) {
                                existing.name = n;
                                existing.extensions = extCtrl.text.trim();
                                existing.folder = folderCtrl.text.trim();
                              } else {
                                _categories.add(_CategoryEntry(
                                  name: n,
                                  extensions: extCtrl.text.trim(),
                                  folder: folderCtrl.text.trim(),
                                  icon: Icons.folder_outlined,
                                ));
                              }
                            });
                          }
                          Navigator.pop(ctx);
                        },
                        child: const Text('Save Category'),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        SafeArea(
          bottom: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Queues',
                style: TextStyle(color: p.textPrimary, fontSize: 24, fontWeight: FontWeight.w800),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: _showNewQueueDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Queue'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...widget.queues.map((q) {
          final scheduled = _scheduleEnabled[q.name] ?? false;
          return NeoCard(
            margin: const EdgeInsets.only(bottom: 10),
            borderRadius: NeoRadii.defaultRounded,
            onTap: () => _openQueueScheduleSheet(q),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (q.running ? p.statusCompleted : p.statusMerging)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(NeoRadii.iconTile),
                  ),
                  child: Icon(
                    scheduled ? Icons.schedule_rounded : Icons.queue_play_next_rounded,
                    color: q.running ? p.statusCompleted : p.statusMerging,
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
                        '${q.itemCount} items • Max ${q.maxConcurrent} • ${scheduled ? "Scheduled" : "Tap to schedule"}',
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
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Categories',
              style: TextStyle(color: p.textPrimary, fontSize: 19, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: () => _openCategorySheet(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          itemCount: _categories.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
          ),
          itemBuilder: (ctx, i) {
            final c = _categories[i];
            return NeoCard(
              padding: const EdgeInsets.all(12),
              borderRadius: 20,
              onTap: () => _openCategorySheet(existing: c),
              child: Row(
                children: [
                  Icon(c.icon, color: p.accentBright, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                        Text(c.extensions,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textSecondary, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
