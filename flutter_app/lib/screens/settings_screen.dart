import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class SettingsScreen extends StatefulWidget {
  final bool autoSystemTheme;
  final NeoThemePreset manualPreset;
  final NeoThemePreset preferredDarkPreset;
  final ValueChanged<bool> onAutoChanged;
  final ValueChanged<NeoThemePreset> onManualPresetChanged;
  final ValueChanged<NeoThemePreset> onPreferredDarkChanged;
  final VoidCallback onOpenAdBlock;
  final VoidCallback? onOpenOnboarding;

  const SettingsScreen({
    super.key,
    required this.autoSystemTheme,
    required this.manualPreset,
    required this.preferredDarkPreset,
    required this.onAutoChanged,
    required this.onManualPresetChanged,
    required this.onPreferredDarkChanged,
    required this.onOpenAdBlock,
    this.onOpenOnboarding,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _defaultThreads = 8;
  bool _hlsAutoRemux = true;

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final platformDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Text(
          'Settings',
          style: TextStyle(color: p.textPrimary, fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        Text(
          'Appearance',
          style: TextStyle(color: p.textSecondary, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        NeoCard(
          child: Row(
            children: [
              Icon(Icons.brightness_auto_rounded, color: p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Auto with Phone Theme',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Detected: ${platformDark ? "Dark Mode" : "Light Mode"}',
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(
                value: widget.autoSystemTheme,
                onChanged: widget.onAutoChanged,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (widget.autoSystemTheme) ...[
          Text(
            'Dark Mode Preset (when phone is dark)',
            style: TextStyle(color: p.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ThemeOptionCard(
                  preset: NeoThemePreset.minimalMono,
                  selected: widget.preferredDarkPreset == NeoThemePreset.minimalMono,
                  onTap: () => widget.onPreferredDarkChanged(NeoThemePreset.minimalMono),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ThemeOptionCard(
                  preset: NeoThemePreset.violetGlass,
                  selected: widget.preferredDarkPreset == NeoThemePreset.violetGlass,
                  onTap: () => widget.onPreferredDarkChanged(NeoThemePreset.violetGlass),
                ),
              ),
            ],
          ),
        ] else ...[
          Row(
            children: NeoThemePreset.values.map((preset) {
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: preset == NeoThemePreset.daylightLight ? 0 : 8),
                  child: _ThemeOptionCard(
                    preset: preset,
                    selected: widget.manualPreset == preset,
                    onTap: () => widget.onManualPresetChanged(preset),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Engine & Browser',
          style: TextStyle(color: p.textSecondary, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        NeoCard(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Default Threads',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  NeoBadge(label: '${_defaultThreads.round()}x', color: p.accent),
                ],
              ),
              Slider(
                value: _defaultThreads,
                min: 1,
                max: 16,
                divisions: 15,
                onChanged: (v) => setState(() => _defaultThreads = v),
              ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Auto-remux HLS to MP4',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  Switch(
                    value: _hlsAutoRemux,
                    onChanged: (v) => setState(() => _hlsAutoRemux = v),
                  ),
                ],
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.shield_outlined, color: p.success),
                title: Text('AdBlocker Filter Lists',
                    style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: widget.onOpenAdBlock,
              ),
              if (widget.onOpenOnboarding != null) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome_outlined, color: p.accentBright),
                  title: Text('Preview Onboarding & Permissions',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: widget.onOpenOnboarding,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        NeoCard(
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, color: p.accent, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('NDM',
                        style: TextStyle(
                            color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w800)),
                    Text('Version 2.0.0 • UI Preview • C++20 Engine ready',
                        style: TextStyle(color: p.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  final NeoThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final preview = NeoThemes.paletteFor(preset);
    final activeColor = context.neo.accent;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: preview.scaffoldBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? activeColor : preview.cardBorder,
            width: selected ? 2.2 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: preview.accent, shape: BoxShape.circle),
                ),
                const Spacer(),
                if (selected) Icon(Icons.check_circle_rounded, color: preview.accent, size: 16),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              preview.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: preview.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
