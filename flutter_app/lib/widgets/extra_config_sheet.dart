import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

class ExtraConfigData {
  int speedLimitKb;
  String checksumAlgorithm; // MD5 / SHA-1 / SHA-256 / SHA-512
  String checksumValue;
  int threads; // 1..32
  bool useWebpageTitleAsName;
  String username;
  String password;
  String userAgent;
  String downloadPage;
  String headersRaw;
  bool useFfmpegMp4Conversion;

  ExtraConfigData({
    this.speedLimitKb = 0,
    this.checksumAlgorithm = 'SHA-256',
    this.checksumValue = '',
    this.threads = 8,
    this.useWebpageTitleAsName = false,
    this.username = '',
    this.password = '',
    this.userAgent = '',
    this.downloadPage = '',
    this.headersRaw = '',
    this.useFfmpegMp4Conversion = true,
  });

  ExtraConfigData copy() => ExtraConfigData(
        speedLimitKb: speedLimitKb,
        checksumAlgorithm: checksumAlgorithm,
        checksumValue: checksumValue,
        threads: threads,
        useWebpageTitleAsName: useWebpageTitleAsName,
        username: username,
        password: password,
        userAgent: userAgent,
        downloadPage: downloadPage,
        headersRaw: headersRaw,
        useFfmpegMp4Conversion: useFfmpegMp4Conversion,
      );
}

Future<ExtraConfigData?> showExtraConfigSheet(
  BuildContext context, {
  required ExtraConfigData initial,
  bool isHls = false,
  String? title,
}) {
  return showModalBottomSheet<ExtraConfigData>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ExtraConfigSheet(
      initial: initial.copy(),
      isHls: isHls,
      title: title,
    ),
  );
}

class _ExtraConfigSheet extends StatefulWidget {
  final ExtraConfigData initial;
  final bool isHls;
  final String? title;

  const _ExtraConfigSheet({
    required this.initial,
    required this.isHls,
    this.title,
  });

  @override
  State<_ExtraConfigSheet> createState() => _ExtraConfigSheetState();
}

class _ExtraConfigSheetState extends State<_ExtraConfigSheet> {
  static const List<String> _algorithms = ['MD5', 'SHA-1', 'SHA-256', 'SHA-512'];

  late double _speedLimitKb;
  late String _checksumAlg;
  late TextEditingController _checksumCtrl;
  late double _threads;
  late bool _useWebpageTitle;
  late TextEditingController _userCtrl;
  late TextEditingController _passCtrl;
  late TextEditingController _uaCtrl;
  late TextEditingController _pageCtrl;
  late bool _useFfmpeg;
  bool _obscurePass = true;

  @override
  void initState() {
    super.initState();
    final d = widget.initial;
    _speedLimitKb = d.speedLimitKb.toDouble().clamp(0, 10240);
    _checksumAlg = d.checksumAlgorithm;
    _checksumCtrl = TextEditingController(text: d.checksumValue);
    _threads = d.threads.toDouble().clamp(1, 32);
    _useWebpageTitle = d.useWebpageTitleAsName;
    _userCtrl = TextEditingController(text: d.username);
    _passCtrl = TextEditingController(text: d.password);
    _uaCtrl = TextEditingController(text: d.userAgent);
    _pageCtrl = TextEditingController(text: d.downloadPage);
    _useFfmpeg = d.useFfmpegMp4Conversion;
  }

  @override
  void dispose() {
    _checksumCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _uaCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: const EdgeInsets.only(top: 64),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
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
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: p.textSecondary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(NeoRadii.pill),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Icons.tune_rounded, color: p.accentBright),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Extra Download Config',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (widget.title != null && widget.title!.isNotEmpty)
                        Text(
                          widget.title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.textSecondary, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: p.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NeoCard(
              borderRadius: NeoRadii.defaultRounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Threads', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                      NeoBadge(label: '${_threads.round()}x', color: p.accentBright),
                    ],
                  ),
                  Slider(
                    value: _threads,
                    min: 1,
                    max: 32,
                    divisions: 31,
                    onChanged: (v) => setState(() => _threads = v),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Speed Limit (KB/s)', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                      NeoBadge(
                        label: _speedLimitKb == 0 ? 'Unlimited' : '${_speedLimitKb.round()} KB/s',
                        color: p.accentBright,
                      ),
                    ],
                  ),
                  Slider(
                    value: _speedLimitKb,
                    min: 0,
                    max: 10240,
                    divisions: 20,
                    onChanged: (v) => setState(() => _speedLimitKb = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            NeoCard(
              borderRadius: NeoRadii.defaultRounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Checksum Verification',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _algorithms.map((alg) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(alg),
                            selected: _checksumAlg == alg,
                            onSelected: (_) => setState(() => _checksumAlg = alg),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _checksumCtrl,
                    decoration: InputDecoration(
                      labelText: 'Expected $_checksumAlg hash (optional)',
                      prefixIcon: const Icon(Icons.verified_user_outlined),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            NeoCard(
              borderRadius: NeoRadii.defaultRounded,
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use webpage title as file name'),
                    subtitle: const Text('Override filename from HTML <title> when available'),
                    value: _useWebpageTitle,
                    onChanged: (v) => setState(() => _useWebpageTitle = v),
                  ),
                  if (widget.isHls) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use FFmpeg MP4 conversion'),
                      subtitle: const Text('Remux HLS segments cleanly into a single .mp4'),
                      value: _useFfmpeg,
                      onChanged: (v) => setState(() => _useFfmpeg = v),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            NeoCard(
              borderRadius: NeoRadii.defaultRounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Auth & Request Headers',
                      style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _userCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscurePass,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscurePass = !_obscurePass),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _uaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom User-Agent',
                      prefixIcon: Icon(Icons.devices_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pageCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Download Page / Referer URL',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () {
                  Navigator.pop(
                    context,
                    ExtraConfigData(
                      speedLimitKb: _speedLimitKb.round(),
                      checksumAlgorithm: _checksumAlg,
                      checksumValue: _checksumCtrl.text.trim(),
                      threads: _threads.round(),
                      useWebpageTitleAsName: _useWebpageTitle,
                      username: _userCtrl.text.trim(),
                      password: _passCtrl.text,
                      userAgent: _uaCtrl.text.trim(),
                      downloadPage: _pageCtrl.text.trim(),
                      useFfmpegMp4Conversion: _useFfmpeg,
                    ),
                  );
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Apply Config'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
