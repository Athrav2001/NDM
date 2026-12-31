import 'package:flutter/material.dart';
import '../engine/ndm_android_bridge.dart';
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

enum _PermWizardStep { initial, storage, notifications, done }

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  int _page = 0; // 0 = Welcome, 1 = Multi-step Permissions Wizard
  _PermWizardStep _permStep = _PermWizardStep.initial;

  bool _storageGranted = false;
  bool _storageDenied = false;
  bool _notifGranted = false;
  bool _notifDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _page == 1 &&
        _permStep == _PermWizardStep.storage) {
      _refreshStoragePermission();
    }
  }

  Future<void> _refreshStoragePermission() async {
    final granted = await NdmAndroidBridge.isStoragePermissionGranted();
    if (!mounted || _page != 1 || _permStep != _PermWizardStep.storage) return;
    setState(() {
      _storageGranted = granted;
      _storageDenied = !granted;
      if (granted) _permStep = _PermWizardStep.notifications;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      body: SafeArea(
        child: _page == 0 ? _buildWelcome(p) : _buildPermissionsWizard(p),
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
                  onPressed: () => setState(() {
                    _page = 1;
                    _permStep = _PermWizardStep.initial;
                  }),
                  child: const Text('Next', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionsWizard(NeoPalette p) {
    final stepIndex = _permStep.index; // 0..3
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          child: Row(
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () {
                  setState(() {
                    if (_permStep == _PermWizardStep.initial) {
                      _page = 0;
                    } else {
                      _permStep = _PermWizardStep.values[stepIndex - 1];
                    }
                  });
                },
                icon: Icon(Icons.arrow_back_rounded, color: p.textPrimary),
              ),
              Text(
                'Permissions',
                style: TextStyle(color: p.textPrimary, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              NeoBadge(label: 'STEP ${stepIndex + 1}/4', color: p.accentBright),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NeoRadii.pill),
            child: LinearProgressIndicator(
              value: (stepIndex + 1) / 4,
              minHeight: 4,
              backgroundColor: p.surfaceAlt,
              color: p.accent,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: switch (_permStep) {
                _PermWizardStep.initial => _wizardCard(
                    p,
                    icon: Icons.security_rounded,
                    color: p.accentBright,
                    title: 'Permissions Setup',
                    description:
                        'NDM needs Storage access to save your files and optional Notifications permission to show live download progress.',
                    badge: 'READY',
                  ),
                _PermWizardStep.storage => _wizardCard(
                    p,
                    icon: Icons.folder_outlined,
                    color: _storageGranted
                        ? p.statusCompleted
                        : (_storageDenied ? p.statusError : p.statusMerging),
                    title: 'Storage Access',
                    description: _storageDenied
                        ? 'Storage permission was denied. Open app Settings to allow file access so NDM can save downloads.'
                        : 'Required to save downloaded videos, music, APKs, and archives directly to your chosen folder.',
                    badge: _storageGranted
                        ? 'GRANTED'
                        : (_storageDenied ? 'DENIED' : 'REQUIRED'),
                  ),
                _PermWizardStep.notifications => _wizardCard(
                    p,
                    icon: Icons.notifications_outlined,
                    color: _notifGranted
                        ? p.statusCompleted
                        : (_notifDenied ? p.statusError : p.accentBright),
                    title: 'Notifications',
                    description: _notifDenied
                        ? 'Notifications were denied. You can enable them later in Android Settings for live speed & pause controls.'
                        : 'Optional — lets NDM show live progress bars, speeds, and pause/resume actions while downloading.',
                    badge: _notifGranted
                        ? 'GRANTED'
                        : (_notifDenied ? 'DENIED' : 'OPTIONAL'),
                  ),
                _PermWizardStep.done => _wizardCard(
                    p,
                    icon: Icons.check_circle_outline_rounded,
                    color: p.statusCompleted,
                    title: "You're All Set!",
                    description:
                        'Storage and notification preferences are configured. Battery optimization can be adjusted anytime inside Settings.',
                    badge: 'DONE',
                  ),
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: _buildWizardButtons(p),
        ),
      ],
    );
  }

  Widget _wizardCard(
    NeoPalette p, {
    required IconData icon,
    required Color color,
    required String title,
    required String description,
    required String badge,
  }) {
    return NeoCard(
      borderRadius: NeoRadii.card,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, color: color, size: 34),
          ),
          const SizedBox(height: 16),
          NeoBadge(label: badge, color: color),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.textPrimary, fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.textSecondary, fontSize: 13.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildWizardButtons(NeoPalette p) {
    switch (_permStep) {
      case _PermWizardStep.initial:
        return SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(shape: const StadiumBorder()),
            onPressed: () => setState(() => _permStep = _PermWizardStep.storage),
            child: const Text('Start Setup'),
          ),
        );
      case _PermWizardStep.storage:
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: () async {
                  if (_storageDenied) {
                    await NdmAndroidBridge.openAppSettings();
                    return;
                  }
                  final granted = await NdmAndroidBridge.requestStoragePermission();
                  if (!mounted) return;
                  setState(() {
                    if (granted) {
                      _storageGranted = true;
                      _storageDenied = false;
                      _permStep = _PermWizardStep.notifications;
                    } else {
                      _storageDenied = true;
                    }
                  });
                },
                child: Text(_storageDenied ? 'Open Settings' : 'Grant Storage Access'),
              ),
            ),
          ],
        );
      case _PermWizardStep.notifications:
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const StadiumBorder()),
                onPressed: () async {
                  if (_notifDenied) {
                    await NdmAndroidBridge.openAppSettings();
                    return;
                  }
                  final granted = await NdmAndroidBridge.requestNotificationPermission();
                  if (!mounted) return;
                  setState(() {
                    if (granted) {
                      _notifGranted = true;
                      _notifDenied = false;
                      _permStep = _PermWizardStep.done;
                    } else {
                      _notifDenied = true;
                    }
                  });
                },
                child: Text(_notifDenied ? 'Open Settings' : 'Allow Notifications'),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _permStep = _PermWizardStep.done),
              child: const Text('Skip'),
            ),
          ],
        );
      case _PermWizardStep.done:
        return SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(shape: const StadiumBorder()),
            onPressed: widget.onFinished,
            child: const Text('Get Started', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        );
    }
  }
}
