import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import '../widgets/neo_card.dart';

class AdBlockScreen extends StatefulWidget {
  const AdBlockScreen({super.key});

  @override
  State<AdBlockScreen> createState() => _AdBlockScreenState();
}

class _AdBlockScreenState extends State<AdBlockScreen> {
  final List<DemoAdBlockList> _lists = buildInitialAdBlockLists();
  final _testCtrl = TextEditingController();
  String? _testResult;

  @override
  void dispose() {
    _testCtrl.dispose();
    super.dispose();
  }

  int get _activeRules =>
      _lists.where((l) => l.enabled).fold(0, (sum, l) => sum + l.rulesCount);

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(title: const Text('AdBlocker')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NeoCard(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.shield_rounded, color: p.success, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Active Filter Rules',
                          style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                      Text(
                        '${(_activeRules / 1000).toStringAsFixed(1)}k rules',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Filter Lists',
              style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ..._lists.map((list) => NeoCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(list.name,
                              style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('${list.description} • ${list.rulesCount} rules',
                              style: TextStyle(color: p.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    Switch(
                      value: list.enabled,
                      onChanged: (v) => setState(() => list.enabled = v),
                    ),
                  ],
                ),
              )),
          const SizedBox(height: 14),
          Text('Quick URL Tester',
              style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
            controller: _testCtrl,
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              hintText: 'https://ads.doubleclick.net/pixel',
              filled: true,
              fillColor: p.surface,
              suffixIcon: TextButton(
                onPressed: () {
                  final u = _testCtrl.text.toLowerCase();
                  final blocked = u.contains('ads.') ||
                      u.contains('doubleclick') ||
                      u.contains('tracker') ||
                      u.contains('googlesyndication');
                  setState(() {
                    _testResult = blocked ? 'BLOCKED by filter rule' : 'ALLOWED';
                  });
                },
                child: const Text('Test'),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: p.cardBorder),
              ),
            ),
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 8),
            Text(
              _testResult!,
              style: TextStyle(
                color: _testResult!.startsWith('BLOCKED') ? p.danger : p.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
