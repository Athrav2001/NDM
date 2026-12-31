import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';

class ProxyConfigResult {
  final String mode; // Direct / Manual
  final String type; // HTTP / SOCKS5
  final String host;
  final String port;
  final String username;
  final String password;
  final String excludePatterns;

  const ProxyConfigResult({
    required this.mode,
    this.type = 'HTTP',
    this.host = '',
    this.port = '',
    this.username = '',
    this.password = '',
    this.excludePatterns = '',
  });
}

Future<ProxyConfigResult?> showProxyConfigDialog(
  BuildContext context, {
  required ProxyConfigResult current,
}) {
  String mode = current.mode;
  String type = current.type;
  final hostCtrl = TextEditingController(text: current.host);
  final portCtrl = TextEditingController(text: current.port);
  final userCtrl = TextEditingController(text: current.username);
  final passCtrl = TextEditingController(text: current.password);
  final exclCtrl = TextEditingController(text: current.excludePatterns);

  return showDialog<ProxyConfigResult>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final p = ctx.neo;
        return AlertDialog(
          title: const Text('Proxy Settings'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: ['Direct', 'Manual'].map((m) {
                    return ChoiceChip(
                      label: Text(m),
                      selected: mode == m,
                      onSelected: (_) => setState(() => mode = m),
                    );
                  }).toList(),
                ),
                if (mode == 'Manual') ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: ['HTTP', 'SOCKS5'].map((t) {
                      return ChoiceChip(
                        label: Text(t),
                        selected: type == t,
                        onSelected: (_) => setState(() => type = t),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: hostCtrl,
                          style: TextStyle(color: p.textPrimary),
                          decoration: const InputDecoration(labelText: 'Host'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: portCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: p.textPrimary),
                          decoration: const InputDecoration(labelText: 'Port'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: userCtrl,
                    style: TextStyle(color: p.textPrimary),
                    decoration: const InputDecoration(labelText: 'Username (optional)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    style: TextStyle(color: p.textPrimary),
                    decoration: const InputDecoration(labelText: 'Password (optional)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: exclCtrl,
                    maxLines: 2,
                    style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                    decoration: const InputDecoration(
                      labelText: 'Exclude URL patterns',
                      hintText: 'localhost 127.0.0.1 *.local',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                ProxyConfigResult(
                  mode: mode,
                  type: type,
                  host: hostCtrl.text.trim(),
                  port: portCtrl.text.trim(),
                  username: userCtrl.text.trim(),
                  password: passCtrl.text.trim(),
                  excludePatterns: exclCtrl.text.trim(),
                ),
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}
