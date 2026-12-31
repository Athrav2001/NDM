import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class HostRule {
  String host;
  int maxThreads;
  int speedLimitKb;
  String userAgent;
  bool ignoreSsl;
  String headers;

  HostRule({
    required this.host,
    this.maxThreads = 8,
    this.speedLimitKb = 0,
    this.userAgent = 'Default',
    this.ignoreSsl = false,
    this.headers = '',
  });
}

class PerHostSettingsScreen extends StatefulWidget {
  const PerHostSettingsScreen({super.key});

  @override
  State<PerHostSettingsScreen> createState() => _PerHostSettingsScreenState();
}

class _PerHostSettingsScreenState extends State<PerHostSettingsScreen> {
  final List<HostRule> _rules = [
    HostRule(host: 'github.com', maxThreads: 8, speedLimitKb: 0, userAgent: 'Default'),
    HostRule(host: 'archive.org', maxThreads: 4, speedLimitKb: 2048, userAgent: 'Mobile Chrome'),
  ];

  void _openEditRule({HostRule? existing}) {
    final hostCtrl = TextEditingController(text: existing?.host ?? '');
    double threads = (existing?.maxThreads ?? 8).toDouble();
    final speedCtrl = TextEditingController(text: '${existing?.speedLimitKb ?? 0}');
    final headersCtrl = TextEditingController(text: existing?.headers ?? '');
    String ua = existing?.userAgent ?? 'Default';
    bool ignoreSsl = existing?.ignoreSsl ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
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
                  Text(existing == null ? 'Add Host Rule' : 'Edit Host Rule',
                      style: TextStyle(
                          color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: hostCtrl,
                    style: TextStyle(color: p.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Domain / Host',
                      hintText: 'cdn.example.com',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Max Connections', style: TextStyle(color: p.textSecondary)),
                      NeoBadge(label: '${threads.round()}x', color: p.accentBright),
                    ],
                  ),
                  Slider(
                    value: threads,
                    min: 1,
                    max: 16,
                    divisions: 15,
                    onChanged: (v) => setSheetState(() => threads = v),
                  ),
                  TextField(
                    controller: speedCtrl,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: p.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Speed Limit (KB/s, 0 = Unlimited)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: ['Default', 'Mobile Chrome', 'Desktop Linux'].map((u) {
                      return ChoiceChip(
                        label: Text(u),
                        selected: ua == u,
                        onSelected: (_) => setSheetState(() => ua = u),
                      );
                    }).toList(),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ignore SSL Certificates'),
                    value: ignoreSsl,
                    onChanged: (v) => setSheetState(() => ignoreSsl = v),
                  ),
                  TextField(
                    controller: headersCtrl,
                    maxLines: 3,
                    style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                    decoration: const InputDecoration(
                      labelText: 'Custom Headers / Cookies',
                      hintText: 'Referer: https://example.com\nCookie: token=abc',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(shape: const StadiumBorder()),
                      onPressed: () {
                        final h = hostCtrl.text.trim();
                        if (h.isNotEmpty) {
                          setState(() {
                            if (existing != null) {
                              existing.host = h;
                              existing.maxThreads = threads.round();
                              existing.speedLimitKb = int.tryParse(speedCtrl.text.trim()) ?? 0;
                              existing.userAgent = ua;
                              existing.ignoreSsl = ignoreSsl;
                              existing.headers = headersCtrl.text.trim();
                            } else {
                              _rules.add(HostRule(
                                host: h,
                                maxThreads: threads.round(),
                                speedLimitKb: int.tryParse(speedCtrl.text.trim()) ?? 0,
                                userAgent: ua,
                                ignoreSsl: ignoreSsl,
                                headers: headersCtrl.text.trim(),
                              ));
                            }
                          });
                        }
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save Rule'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Per-Host Settings'),
        actions: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => _openEditRule(),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _rules.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final r = _rules[i];
          return NeoCard(
            borderRadius: NeoRadii.defaultRounded,
            onTap: () => _openEditRule(existing: r),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.dns_outlined, color: p.accentBright),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.host,
                          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        '${r.maxThreads}T • ${r.speedLimitKb == 0 ? "Unlimited" : "${r.speedLimitKb} KB/s"} • ${r.userAgent}',
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => setState(() => _rules.removeAt(i)),
                  icon: Icon(Icons.delete_outline_rounded, color: p.statusError, size: 20),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
