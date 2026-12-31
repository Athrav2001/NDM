import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class OnboardingScreen extends StatefulWidget {
  final NeoThemePreset selectedPreset;
  final ValueChanged<NeoThemePreset> onPresetChanged;
  final VoidCallback onFinished;

  const OnboardingScreen({
    super.key,
    required this.selectedPreset,
    required this.onPresetChanged,
    required this.onFinished,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  String _language = 'English';
  bool _notifGranted = true;
  bool _storageGranted = false;
  bool _batteryGranted = false;

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      body: SafeArea(
        child: _step == 0 ? _buildWelcome(p) : _buildPermissions(p),
      ),
    );
  }

  Widget _buildWelcome(NeoPalette p) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            'NDM',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Let's set things up",
                  style: TextStyle(color: p.textSecondary, fontSize: 15),
                ),
                const SizedBox(height: 22),
                NeoCard(
                  borderRadius: NeoRadii.defaultRounded,
                  onTap: () {
                    setState(() {
                      _language = _language == 'English' ? 'Hinglish' : 'English';
                    });
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(NeoRadii.iconTile),
                        ),
                        child: Icon(Icons.translate_rounded, color: p.accentBright),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Language',
                                style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            Text(_language,
                                style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                NeoCard(
                  borderRadius: NeoRadii.defaultRounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Theme',
                          style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('Violet Glass & Minimal Mono use pure AMOLED black',
                          style: TextStyle(color: p.textSecondary, fontSize: 12)),
                      const SizedBox(height: 14),
                      Row(
                        children: NeoThemePreset.values.map((preset) {
                          final preview = NeoThemes.paletteFor(preset);
                          final selected = preset == widget.selectedPreset;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                  right: preset == NeoThemePreset.daylightLight ? 0 : 8),
                              child: GestureDetector(
                                onTap: () => widget.onPresetChanged(preset),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: preview.scaffoldBg,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: selected ? preview.accentBright : preview.cardBorder,
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 16,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: preview.accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        preview.displayName,
                                        maxLines: 2,
                                        style: TextStyle(
                                          color: preview.textPrimary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            children: [
              Text(
                'You can switch themes or enable Auto mode anytime in Settings.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () => setState(() => _step = 1),
                  child: const Text('Next', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissions(NeoPalette p) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          child: Row(
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => setState(() => _step = 0),
                icon: Icon(Icons.arrow_back_rounded, color: p.textPrimary),
              ),
              Text(
                'Permissions',
                style: TextStyle(
                    color: p.textPrimary, fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _permCard(
                p,
                icon: Icons.notifications_outlined,
                title: 'Notifications',
                reason: 'Show live progress & pause/resume controls',
                granted: _notifGranted,
                onAction: () => setState(() => _notifGranted = true),
              ),
              const SizedBox(height: 12),
              _permCard(
                p,
                icon: Icons.folder_outlined,
                title: 'Storage Access',
                reason: 'Save downloaded videos, music & archives',
                granted: _storageGranted,
                onAction: () => setState(() => _storageGranted = true),
              ),
              const SizedBox(height: 12),
              _permCard(
                p,
                icon: Icons.battery_saver_outlined,
                title: 'Battery Optimization',
                reason: 'Keep large downloads running in background',
                granted: _batteryGranted,
                onAction: () => setState(() => _batteryGranted = true),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              onPressed: widget.onFinished,
              child: const Text('Continue', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _permCard(
    NeoPalette p, {
    required IconData icon,
    required String title,
    required String reason,
    required bool granted,
    required VoidCallback onAction,
  }) {
    return NeoCard(
      borderRadius: NeoRadii.defaultRounded,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: (granted ? p.statusCompleted : p.accent).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(NeoRadii.iconTile),
            ),
            child: Icon(icon, color: granted ? p.statusCompleted : p.accentBright),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(reason, style: TextStyle(color: p.textSecondary, fontSize: 12)),
                const SizedBox(height: 6),
                NeoBadge(
                  label: granted ? 'GRANTED' : 'REQUIRED',
                  color: granted ? p.statusCompleted : p.statusMerging,
                ),
              ],
            ),
          ),
          if (!granted)
            FilledButton.tonal(
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              onPressed: onAction,
              child: const Text('Allow'),
            ),
        ],
      ),
    );
  }
}
