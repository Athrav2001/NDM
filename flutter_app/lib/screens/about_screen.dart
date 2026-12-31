import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _showUpdateSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        return Container(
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
              Row(
                children: [
                  Icon(Icons.system_update_rounded, color: p.accentBright),
                  const SizedBox(width: 8),
                  Text('Updater',
                      style: TextStyle(
                          color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 10),
              Text('Current version: 2.0.0 (arm64-v8a)',
                  style: TextStyle(color: p.textSecondary, fontSize: 13)),
              const SizedBox(height: 6),
              NeoBadge(label: 'UP TO DATE (DEMO)', color: p.statusCompleted),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCrashReport(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Crash Reports'),
        content: const Text('No crashes recorded. Clean session!'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(title: const Text('About & Credits')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NeoCard(
            borderRadius: NeoRadii.defaultRounded,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(Icons.download_rounded, color: p.accentBright, size: 34),
                ),
                const SizedBox(height: 12),
                Text('NDM',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
                Text('Version 2.0.0 • Story Studio Flutter UI',
                    style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NeoCard(
            borderRadius: NeoRadii.defaultRounded,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.system_update_rounded, color: p.accentBright),
                  title: const Text('Check for Updates'),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: () => _showUpdateSheet(context),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.code_rounded, color: p.textPrimary),
                  title: const Text('Third-Party Libraries'),
                  subtitle: const Text('Flutter, Material 3, Impeller'),
                  onTap: () {},
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.translate_rounded, color: p.textPrimary),
                  title: const Text('Translators & Community'),
                  subtitle: const Text('English, Hinglish & 25+ locales'),
                  onTap: () {},
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bug_report_outlined, color: p.textSecondary),
                  title: const Text('Crash Reports'),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: () => _showCrashReport(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
