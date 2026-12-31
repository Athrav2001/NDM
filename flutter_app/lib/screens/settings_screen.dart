import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/directory_picker_sheet.dart';
import '../widgets/neo_card.dart';
import '../widgets/proxy_config_dialog.dart';
import 'categories_screen.dart';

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
  String _defaultFolder = '/storage/emulated/0/Download/NDM';
  bool _useCategoryByDefault = true;
  bool _autoStartOnBoot = true;
  bool _autoShowProgressSheet = true;
  bool _showFinishWindow = true;
  double _speedLimitKb = 0;
  double _defaultThreads = 8;
  double _maxConcurrent = 3;
  double _maxRetries = 5;
  bool _dynamicPartDownload = true;
  bool _adBlockAutoUpdate = true;
  ProxyConfigResult _proxyConfig = const ProxyConfigResult(mode: 'Direct');
  bool _browserAdBlock = true;
  String _userAgent = 'Android';
  bool _ignoreSsl = false;
  bool _useServerLastModified = true;
  bool _trackDeletedFiles = true;
  bool _appendPartExtension = true;
  bool _deletePartialOnCancel = true;
  bool _sparseFileAllocation = true;
  bool _browserIconInLauncher = true;
  bool _batteryOptimizationIgnored = false;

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

        // Theme (Violet Glass AMOLED, Minimal Mono AMOLED, Daylight Light + Auto)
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
              const SizedBox(height: 10),
              Text(
                widget.autoSystemTheme
                    ? 'Tap Violet Glass or Minimal Mono for Dark mode (Light uses Daylight Light):'
                    : 'Choose Theme:',
                style: TextStyle(color: p.textSecondary, fontSize: 11.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: NeoThemePreset.values.map((preset) {
                  final selected = widget.autoSystemTheme
                      ? (preset == widget.preferredDarkPreset ||
                          preset == NeoThemePreset.daylightLight)
                      : widget.manualPreset == preset;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                          right: preset == NeoThemePreset.daylightLight ? 0 : 8),
                      child: _ThemeOptionCard(
                        preset: preset,
                        selected: selected,
                        onTap: () {
                          if (widget.autoSystemTheme) {
                            if (preset == NeoThemePreset.daylightLight) {
                              widget.onAutoChanged(false);
                              widget.onManualPresetChanged(preset);
                            } else {
                              widget.onPreferredDarkChanged(preset);
                            }
                          } else {
                            widget.onManualPresetChanged(preset);
                          }
                        },
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Download Engine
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
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: () async {
                  final picked = await showDirectoryPickerSheet(
                    context,
                    initialPath: _defaultFolder,
                  );
                  if (picked != null && mounted) {
                    setState(() => _defaultFolder = picked);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.category_outlined, color: p.accentBright),
                title: const Text('Categories'),
                subtitle: const Text('Icons, file extensions, URL rules & folders'),
                trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use category by default'),
                value: _useCategoryByDefault,
                onChanged: (v) => setState(() => _useCategoryByDefault = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-start on boot'),
                value: _autoStartOnBoot,
                onChanged: (v) => setState(() => _autoStartOnBoot = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-show progress sheet'),
                value: _autoShowProgressSheet,
                onChanged: (v) => setState(() => _autoShowProgressSheet = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show finish window'),
                value: _showFinishWindow,
                onChanged: (v) => setState(() => _showFinishWindow = v),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              _sliderRow(p, 'Speed Limit (KB/s)', _speedLimitKb, 0, 10240, 20,
                  _speedLimitKb == 0 ? 'Unlimited' : '${_speedLimitKb.round()} KB/s',
                  (v) => setState(() => _speedLimitKb = v)),
              _sliderRow(p, 'Thread Count', _defaultThreads, 1, 32, 31,
                  '${_defaultThreads.round()}x',
                  (v) => setState(() => _defaultThreads = v)),
              _sliderRow(p, 'Max Concurrent Downloads', _maxConcurrent, 0, 8, 8,
                  _maxConcurrent == 0 ? 'Unlimited' : '${_maxConcurrent.round()}',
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

        // Network & Browser
        _sectionLabel(p, 'NETWORK & BROWSER'),
        NeoCard(
          borderRadius: NeoRadii.defaultRounded,
          child: Column(
            children: [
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
                leading: Icon(Icons.router_outlined, color: p.accentBright),
                title: const Text('Proxy'),
                subtitle: Text(
                  _proxyConfig.mode == 'Manual'
                      ? '${_proxyConfig.type} • ${_proxyConfig.host}:${_proxyConfig.port}'
                      : 'Direct connection',
                ),
                trailing: Text(_proxyConfig.mode, style: TextStyle(color: p.accentBright)),
                onTap: () async {
                  final res = await showProxyConfigDialog(context, current: _proxyConfig);
                  if (res != null && mounted) {
                    setState(() => _proxyConfig = res);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Default User Agent'),
                trailing: Text(_userAgent, style: TextStyle(color: p.accentBright)),
                onTap: () => setState(() {
                  _userAgent = _userAgent == 'Android'
                      ? 'iPhone'
                      : (_userAgent == 'iPhone' ? 'Desktop' : 'Android');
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

        // Files & System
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(Icons.battery_saver_rounded, color: p.statusMerging),
                title: const Text('Ignore battery optimization'),
                subtitle: Text(_batteryOptimizationIgnored
                    ? 'Allowed to run unrestricted in background'
                    : 'Tap to exempt NDM from Doze limits'),
                value: _batteryOptimizationIgnored,
                onChanged: (v) => setState(() => _batteryOptimizationIgnored = v),
              ),
              if (widget.onOpenOnboarding != null) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.security_rounded, color: p.accentBright),
                  title: const Text('Permissions & Onboarding'),
                  subtitle: const Text('Re-run storage & notification permission wizard'),
                  trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                  onTap: widget.onOpenOnboarding,
                ),
              ],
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
