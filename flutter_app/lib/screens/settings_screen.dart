import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';
import 'about_screen.dart';
import 'per_host_settings_screen.dart';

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
  // OG AndroidSettingsComponent.kt parity states
  String _language = 'English';
  double _uiScale = 1.0;
  bool _relativeDateTime = true;
  bool _playSound = true;
  bool _autoStart = false;
  String _sizeUnit = 'MB (Binary)';
  String _speedUnit = 'MB/s';
  bool _useAverageSpeed = false;
  bool _autoShowProgress = true;
  bool _showFinishWindow = true;
  String _defaultFolder = '/storage/emulated/0/Download/NDM';
  bool _useCategoryByDefault = true;
  double _speedLimitKb = 0;
  double _defaultThreads = 8;
  double _maxConcurrent = 3;
  double _maxRetries = 5;
  bool _dynamicPartDownload = true;
  bool _adBlockAutoUpdate = true;
  String _proxyMode = 'System';
  bool _browserAdBlock = true;
  String _userAgent = 'Default';
  bool _ignoreSsl = false;
  bool _useServerLastModified = true;
  bool _trackDeletedFiles = true;
  bool _appendPartExtension = true;
  bool _deletePartialOnCancel = true;
  bool _sparseFileAllocation = true;
  bool _browserIconInLauncher = true;

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final platformDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      children: [
        SafeArea(
          bottom: false,
          child: Text(
            'Settings',
            style: TextStyle(color: p.textPrimary, fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 16),

        // Group 1: Theme (Violet Glass AMOLED, Minimal Mono AMOLED, Daylight Light + Auto)
        _sectionLabel(p, 'APPEARANCE & THEME'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(Icons.brightness_auto_rounded, color: p.accentBright),
                title: const Text('Auto with Phone Theme'),
                subtitle: Text('Detected: ${platformDark ? "Dark (AMOLED)" : "Light"}'),
                value: widget.autoSystemTheme,
                onChanged: widget.onAutoChanged,
              ),
              const SizedBox(height: 8),
              if (widget.autoSystemTheme) ...[
                Text('Dark Mode Preset',
                    style: TextStyle(color: p.textSecondary, fontSize: 12)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _ThemeOptionCard(
                        preset: NeoThemePreset.violetGlass,
                        selected: widget.preferredDarkPreset == NeoThemePreset.violetGlass,
                        onTap: () => widget.onPreferredDarkChanged(NeoThemePreset.violetGlass),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ThemeOptionCard(
                        preset: NeoThemePreset.minimalMono,
                        selected: widget.preferredDarkPreset == NeoThemePreset.minimalMono,
                        onTap: () => widget.onPreferredDarkChanged(NeoThemePreset.minimalMono),
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: NeoThemePreset.values.map((preset) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                            right: preset == NeoThemePreset.daylightLight ? 0 : 8),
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
          ),
        ),
        const SizedBox(height: 14),

        // Group 2: Language & UI Scale
        _sectionLabel(p, 'LANGUAGE & DISPLAY'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.translate_rounded, color: p.textPrimary),
                title: const Text('Language'),
                trailing: Text(_language, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _language = _language == 'English' ? 'Hinglish' : 'English';
                }),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('UI Scale'),
                  NeoBadge(label: '${(_uiScale * 100).round()}%', color: p.accentBright),
                ],
              ),
              Slider(
                value: _uiScale,
                min: 0.85,
                max: 1.25,
                divisions: 8,
                onChanged: (v) => setState(() => _uiScale = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use relative date & time'),
                value: _relativeDateTime,
                onChanged: (v) => setState(() => _relativeDateTime = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Play sound notification'),
                value: _playSound,
                onChanged: (v) => setState(() => _playSound = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-start on boot'),
                value: _autoStart,
                onChanged: (v) => setState(() => _autoStart = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Group 5 & 6: Units & Windows
        _sectionLabel(p, 'UNITS & NOTIFICATIONS'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Size Unit'),
                trailing: Text(_sizeUnit, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _sizeUnit = _sizeUnit.startsWith('MB') ? 'MiB (IEC)' : 'MB (Binary)';
                }),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Speed Unit'),
                trailing: Text(_speedUnit, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _speedUnit = _speedUnit == 'MB/s' ? 'Mbps' : 'MB/s';
                }),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use average speed'),
                value: _useAverageSpeed,
                onChanged: (v) => setState(() => _useAverageSpeed = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-show progress sheet'),
                value: _autoShowProgress,
                onChanged: (v) => setState(() => _autoShowProgress = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show download finish window'),
                value: _showFinishWindow,
                onChanged: (v) => setState(() => _showFinishWindow = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Group 7 & 8: Download Engine
        _sectionLabel(p, 'DOWNLOAD ENGINE'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.folder_outlined, color: p.accentBright),
                title: const Text('Default download folder'),
                subtitle: Text(_defaultFolder, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => setState(() {
                  _defaultFolder = _defaultFolder.endsWith('NDM')
                      ? '/storage/emulated/0/Download'
                      : '/storage/emulated/0/Download/NDM';
                }),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use category by default'),
                value: _useCategoryByDefault,
                onChanged: (v) => setState(() => _useCategoryByDefault = v),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              _sliderRow(p, 'Speed Limit (KB/s)', _speedLimitKb, 0, 10240, 20,
                  _speedLimitKb == 0 ? 'Unlimited' : '${_speedLimitKb.round()} KB/s',
                  (v) => setState(() => _speedLimitKb = v)),
              _sliderRow(p, 'Thread Count', _defaultThreads, 1, 16, 15,
                  '${_defaultThreads.round()}x',
                  (v) => setState(() => _defaultThreads = v)),
              _sliderRow(p, 'Max Concurrent Downloads', _maxConcurrent, 1, 8, 7,
                  '${_maxConcurrent.round()}',
                  (v) => setState(() => _maxConcurrent = v)),
              _sliderRow(p, 'Max Download Retries', _maxRetries, 0, 15, 15,
                  '${_maxRetries.round()}',
                  (v) => setState(() => _maxRetries = v)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dynamic part splitting'),
                value: _dynamicPartDownload,
                onChanged: (v) => setState(() => _dynamicPartDownload = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Group 9 & 10: Network, Per-Host & Browser
        _sectionLabel(p, 'NETWORK, PER-HOST & BROWSER'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.dns_outlined, color: p.accentBright),
                title: const Text('Per-Host Settings'),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PerHostSettingsScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.shield_outlined, color: p.statusCompleted),
                title: const Text('AdBlock Hosts & Filters'),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: widget.onOpenAdBlock,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('AdBlock auto-update'),
                value: _adBlockAutoUpdate,
                onChanged: (v) => setState(() => _adBlockAutoUpdate = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Browser AdBlock enabled'),
                value: _browserAdBlock,
                onChanged: (v) => setState(() => _browserAdBlock = v),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Proxy'),
                trailing: Text(_proxyMode, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _proxyMode = _proxyMode == 'System' ? 'Direct' : 'System';
                }),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Default User Agent'),
                trailing: Text(_userAgent, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _userAgent = _userAgent == 'Default' ? 'Desktop Linux' : 'Default';
                }),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ignore SSL certificates'),
                value: _ignoreSsl,
                onChanged: (v) => setState(() => _ignoreSsl = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use server Last-Modified'),
                value: _useServerLastModified,
                onChanged: (v) => setState(() => _useServerLastModified = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Group 11, 12, 13: Files, System & About
        _sectionLabel(p, 'FILES & SYSTEM'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Track deleted files on disk'),
                value: _trackDeletedFiles,
                onChanged: (v) => setState(() => _trackDeletedFiles = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Append .part to incomplete files'),
                value: _appendPartExtension,
                onChanged: (v) => setState(() => _appendPartExtension = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Delete partial file on cancel'),
                value: _deletePartialOnCancel,
                onChanged: (v) => setState(() => _deletePartialOnCancel = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sparse file allocation'),
                value: _sparseFileAllocation,
                onChanged: (v) => setState(() => _sparseFileAllocation = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Browser icon in launcher'),
                value: _browserIconInLauncher,
                onChanged: (v) => setState(() => _browserIconInLauncher = v),
              ),
              const Divider(height: 1),
              if (widget.onOpenOnboarding != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome_outlined, color: p.accentBright),
                  title: const Text('Onboarding & Permissions'),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: widget.onOpenOnboarding,
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline_rounded, color: p.textPrimary),
                title: const Text('About, Updates & Credits'),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(NeoPalette p, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        label,
        style: TextStyle(
          color: p.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
        ),
      ),
    );
  }

  Widget _sliderRow(
    NeoPalette p,
    String title,
    double value,
    double min,
    double max,
    int divisions,
    String badge,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
            NeoBadge(label: badge, color: p.accentBright),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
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
    final activeColor = context.neo.accentBright;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: preview.scaffoldBg,
          borderRadius: BorderRadius.circular(16),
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
                if (selected)
                  Icon(Icons.check_circle_rounded, color: preview.accentBright, size: 16),
              ],
            ),
            const SizedBox(height: 12),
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
