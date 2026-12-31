import 'package:flutter/material.dart';
import '../engine/ndm_android_bridge.dart';
import '../engine/ndm_storage.dart';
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
  late String _defaultFolder;
  late bool _useCategoryByDefault;
  late bool _autoStartOnBoot;
  late bool _autoShowProgressSheet;
  late bool _showFinishWindow;
  late double _speedLimitKb;
  late double _defaultThreads;
  late double _maxConcurrent;
  late double _maxRetries;
  late bool _dynamicPartDownload;
  late bool _adBlockAutoUpdate;
  late ProxyConfigResult _proxyConfig;
  late bool _browserAdBlock;
  late String _userAgent;
  late bool _ignoreSsl;
  late bool _useServerLastModified;
  late bool _trackDeletedFiles;
  late bool _appendPartExtension;
  late bool _deletePartialOnCancel;
  late bool _sparseFileAllocation;
  late bool _browserIconInLauncher;
  late bool _batteryOptimizationIgnored;

  @override
  void initState() {
    super.initState();
    _defaultFolder = NdmStorage.defaultFolder;
    _useCategoryByDefault = NdmStorage.useCategoryByDefault;
    _autoStartOnBoot = NdmStorage.autoStartOnBoot;
    _autoShowProgressSheet = NdmStorage.autoShowProgressSheet;
    _showFinishWindow = NdmStorage.showFinishWindow;
    _speedLimitKb = NdmStorage.globalSpeedLimitKb.toDouble();
    _defaultThreads = NdmStorage.defaultThreads.toDouble();
    _maxConcurrent = NdmStorage.maxConcurrentDownloads.toDouble();
    _maxRetries = NdmStorage.maxDownloadRetries.toDouble();
    _dynamicPartDownload = NdmStorage.dynamicPartSplitting;
    _adBlockAutoUpdate = NdmStorage.adBlockAutoUpdate;
    _proxyConfig = NdmStorage.loadProxyConfig();
    _browserAdBlock = NdmStorage.browserAdBlock;
    _userAgent = NdmStorage.userAgentPreset;
    _ignoreSsl = NdmStorage.ignoreSslCertificates;
    _useServerLastModified = NdmStorage.useServerLastModified;
    _trackDeletedFiles = NdmStorage.trackDeletedFiles;
    _appendPartExtension = NdmStorage.appendPartExtension;
    _deletePartialOnCancel = NdmStorage.deletePartialOnCancel;
    _sparseFileAllocation = NdmStorage.sparseFileAllocation;
    _browserIconInLauncher = NdmStorage.browserIconInLauncher;
    _batteryOptimizationIgnored = NdmStorage.getBoolSetting('ndm_battery_opt', false);
    NdmAndroidBridge.isBatteryOptimizationIgnored().then((val) {
      if (mounted) setState(() => _batteryOptimizationIgnored = val);
    });
  }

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
                    NdmStorage.setDefaultFolder(picked);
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
                onChanged: (v) {
                  setState(() => _useCategoryByDefault = v);
                  NdmStorage.setBoolSetting('ndm_use_cat', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-start on boot'),
                value: _autoStartOnBoot,
                onChanged: (v) {
                  setState(() => _autoStartOnBoot = v);
                  NdmStorage.setBoolSetting('ndm_autostart', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-show progress sheet'),
                value: _autoShowProgressSheet,
                onChanged: (v) {
                  setState(() => _autoShowProgressSheet = v);
                  NdmStorage.setBoolSetting('ndm_auto_prog', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show finish window'),
                value: _showFinishWindow,
                onChanged: (v) {
                  setState(() => _showFinishWindow = v);
                  NdmStorage.setBoolSetting('ndm_show_finish', v);
                },
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              _sliderRow(p, 'Speed Limit (KB/s)', _speedLimitKb, 0, 10240, 20,
                  _speedLimitKb == 0 ? 'Unlimited' : '${_speedLimitKb.round()} KB/s', (v) {
                setState(() => _speedLimitKb = v);
                NdmStorage.setDoubleSetting('ndm_speed_limit', v);
              }),
              _sliderRow(p, 'Thread Count', _defaultThreads, 1, 32, 31,
                  '${_defaultThreads.round()}x', (v) {
                setState(() => _defaultThreads = v);
                NdmStorage.setDefaultThreads(v.round());
              }),
              _sliderRow(p, 'Max Concurrent Downloads', _maxConcurrent, 0, 8, 8,
                  _maxConcurrent == 0 ? 'Unlimited' : '${_maxConcurrent.round()}', (v) {
                setState(() => _maxConcurrent = v);
                NdmStorage.setDoubleSetting('ndm_max_conc', v);
              }),
              _sliderRow(p, 'Max Download Retries', _maxRetries, 0, 15, 15,
                  '${_maxRetries.round()}', (v) {
                setState(() => _maxRetries = v);
                NdmStorage.setDoubleSetting('ndm_max_retries', v);
              }),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dynamic part splitting'),
                value: _dynamicPartDownload,
                onChanged: (v) {
                  setState(() => _dynamicPartDownload = v);
                  NdmStorage.setBoolSetting('ndm_dyn_parts', v);
                },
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
                onChanged: (v) {
                  setState(() => _adBlockAutoUpdate = v);
                  NdmStorage.setBoolSetting('ndm_adblock_auto', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Browser AdBlock enabled'),
                value: _browserAdBlock,
                onChanged: (v) {
                  setState(() => _browserAdBlock = v);
                  NdmStorage.setBrowserAdBlock(v);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.search_rounded, color: p.accentBright),
                title: const Text('Search engine'),
                trailing: DropdownButton<int>(
                  value: NdmStorage.searchEngineId,
                  underline: const SizedBox.shrink(),
                  dropdownColor: p.surfaceElevated,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('DuckDuckGo')),
                    DropdownMenuItem(value: 1, child: Text('Google')),
                    DropdownMenuItem(value: 2, child: Text('Brave')),
                    DropdownMenuItem(value: 3, child: Text('Bing')),
                    DropdownMenuItem(value: 4, child: Text('Startpage')),
                  ],
                  onChanged: (v) async {
                    if (v != null) {
                      await NdmStorage.setSearchEngineId(v);
                      if (mounted) setState(() {});
                    }
                  },
                ),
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
                    NdmStorage.saveProxyConfig(res);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Default User Agent'),
                trailing: Text(_userAgent, style: TextStyle(color: p.accentBright)),
                onTap: () {
                  final next = _userAgent == 'Android'
                      ? 'iPhone'
                      : (_userAgent == 'iPhone' ? 'Desktop' : 'Android');
                  setState(() => _userAgent = next);
                  NdmStorage.setUserAgentPreset(next);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ignore SSL certificates'),
                value: _ignoreSsl,
                onChanged: (v) {
                  setState(() => _ignoreSsl = v);
                  NdmStorage.setBoolSetting('ndm_ignore_ssl', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use server Last-Modified'),
                value: _useServerLastModified,
                onChanged: (v) {
                  setState(() => _useServerLastModified = v);
                  NdmStorage.setBoolSetting('ndm_last_mod', v);
                },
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
                onChanged: (v) {
                  setState(() => _trackDeletedFiles = v);
                  NdmStorage.setBoolSetting('ndm_track_del', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Append .part to incomplete files'),
                value: _appendPartExtension,
                onChanged: (v) {
                  setState(() => _appendPartExtension = v);
                  NdmStorage.setBoolSetting('ndm_part_ext', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Delete partial file on cancel'),
                value: _deletePartialOnCancel,
                onChanged: (v) {
                  setState(() => _deletePartialOnCancel = v);
                  NdmStorage.setBoolSetting('ndm_del_part', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sparse file allocation'),
                value: _sparseFileAllocation,
                onChanged: (v) {
                  setState(() => _sparseFileAllocation = v);
                  NdmStorage.setBoolSetting('ndm_sparse', v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Browser icon in launcher'),
                value: _browserIconInLauncher,
                onChanged: (v) async {
                  setState(() => _browserIconInLauncher = v);
                  await NdmStorage.setBoolSetting('ndm_browser_icon', v);
                  await NdmAndroidBridge.setBrowserLauncherIconEnabled(v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(Icons.battery_saver_rounded, color: p.statusMerging),
                title: const Text('Ignore battery optimization'),
                subtitle: Text(_batteryOptimizationIgnored
                    ? 'Allowed to run unrestricted in background'
                    : 'Tap to exempt NDM from Doze limits'),
                value: _batteryOptimizationIgnored,
                onChanged: (v) async {
                  setState(() => _batteryOptimizationIgnored = v);
                  await NdmStorage.setBoolSetting('ndm_battery_opt', v);
                  if (v) {
                    await NdmAndroidBridge.requestIgnoreBatteryOptimization();
                  }
                },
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
