import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'neo_card.dart';

class EditDownloadSheet extends StatefulWidget {
  final DemoDownload item;
  final void Function({
    required String name,
    required String url,
    required String folder,
    required int threads,
    required int speedLimitKb,
    required String headers,
  }) onSave;

  const EditDownloadSheet({
    super.key,
    required this.item,
    required this.onSave,
  });

  @override
  State<EditDownloadSheet> createState() => _EditDownloadSheetState();
}

class _EditDownloadSheetState extends State<EditDownloadSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  final _folderCtrl = TextEditingController(text: '/storage/emulated/0/Download/NDM');
  final _speedCtrl = TextEditingController(text: '0');
  final _headersCtrl = TextEditingController();
  late double _threads;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.item.name);
    _urlCtrl = TextEditingController(text: widget.item.url);
    _threads = widget.item.threads.toDouble();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _folderCtrl.dispose();
    _speedCtrl.dispose();
    _headersCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: const EdgeInsets.only(top: 64),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottom),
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Edit Download',
                    style: TextStyle(
                        color: p.textPrimary, fontSize: 19, fontWeight: FontWeight.w800)),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: p.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _field(p, _nameCtrl, 'File Name'),
            const SizedBox(height: 10),
            _field(p, _urlCtrl, 'Download URL'),
            const SizedBox(height: 10),
            _field(p, _folderCtrl, 'Save Folder'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Connections (Threads)', style: TextStyle(color: p.textSecondary)),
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
            _field(p, _speedCtrl, 'Speed Limit (KB/s, 0 = Unlimited)',
                keyboardType: TextInputType.number),
            const SizedBox(height: 10),
            _field(
              p,
              _headersCtrl,
              'Custom Headers / Cookies',
              hint: 'Referer: https://example.com\nCookie: session=abc',
              maxLines: 3,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    onPressed: () {
                      final name = _nameCtrl.text.trim();
                      final url = _urlCtrl.text.trim();
                      if (name.isEmpty || url.isEmpty) return;
                      widget.onSave(
                        name: name,
                        url: url,
                        folder: _folderCtrl.text.trim(),
                        threads: _threads.round(),
                        speedLimitKb: int.tryParse(_speedCtrl.text.trim()) ?? 0,
                        headers: _headersCtrl.text.trim(),
                      );
                      Navigator.pop(context);
                    },
                    child: const Text('Save Changes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    NeoPalette p,
    TextEditingController ctrl,
    String label, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(color: p.textPrimary, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: p.surfaceAlt,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: p.cardBorder),
        ),
      ),
    );
  }
}
