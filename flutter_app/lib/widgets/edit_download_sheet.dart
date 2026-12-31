import 'package:flutter/material.dart';
import '../models/demo_models.dart';
import '../theme/neo_themes.dart';
import 'directory_picker_sheet.dart';
import 'extra_config_sheet.dart';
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
  late final TextEditingController _folderCtrl;
  final _speedCtrl = TextEditingController(text: '0');
  final _headersCtrl = TextEditingController();
  late double _threads;
  late ExtraConfigData _extraConfig;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.item.name);
    _urlCtrl = TextEditingController(text: widget.item.url);
    _folderCtrl = TextEditingController(text: widget.item.folder);
    _threads = widget.item.threads.toDouble().clamp(1, 32);
    _extraConfig = ExtraConfigData(threads: widget.item.threads);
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

  Future<void> _showBrowserImportDialog() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Import Link from Browser'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'https://cdn.example.com/fresh_signed_link.mp4'),
            child: const Text('Active Tab — Fresh signed video URL'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'https://stream.example.com/master_v2.m3u8'),
            child: const Text('Grabber — HLS master playlist'),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _urlCtrl.text = chosen);
    }
  }

  Future<bool> _confirmWarningsIfNeeded(String newUrl, String newFolder) async {
    final urlChanged = newUrl != widget.item.url;
    final folderChanged = newFolder != widget.item.folder;
    if (!urlChanged && !folderChanged) return true;
    if (widget.item.status == DownloadStatus.completed) return true;

    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Warning'),
        content: Text(
          [
            if (urlChanged) '• Changing the download URL may reset partial progress if the server file differs.',
            if (folderChanged) '• Moving the save folder will relocate incomplete .part files.',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Change Anyway'),
          ),
        ],
      ),
    );
    return res == true;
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
            _field(
              p,
              _urlCtrl,
              'Download URL',
              suffix: IconButton(
                tooltip: 'Import from Browser',
                icon: Icon(Icons.public_rounded, color: p.accentBright),
                onPressed: _showBrowserImportDialog,
              ),
            ),
            const SizedBox(height: 10),
            _field(
              p,
              _folderCtrl,
              'Save Folder',
              suffix: IconButton(
                tooltip: 'Browse Folder',
                icon: Icon(Icons.folder_open_rounded, color: p.accentBright),
                onPressed: () async {
                  final picked = await showDirectoryPickerSheet(
                    context,
                    initialPath: _folderCtrl.text.trim(),
                  );
                  if (picked != null && mounted) {
                    setState(() => _folderCtrl.text = picked);
                  }
                },
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  final updated = await showExtraConfigSheet(
                    context,
                    initial: _extraConfig,
                    isHls: widget.item.kind == 'HLS',
                    title: widget.item.name,
                  );
                  if (updated != null && mounted) {
                    setState(() {
                      _extraConfig = updated;
                      _threads = updated.threads.toDouble();
                      _speedCtrl.text = updated.speedLimitKb.toString();
                    });
                  }
                },
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('Extra Config'),
              ),
            ),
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
                    onPressed: () async {
                      final name = _nameCtrl.text.trim();
                      final url = _urlCtrl.text.trim();
                      final folder = _folderCtrl.text.trim();
                      if (name.isEmpty || url.isEmpty) return;
                      final ok = await _confirmWarningsIfNeeded(url, folder);
                      if (!ok || !mounted) return;
                      widget.onSave(
                        name: name,
                        url: url,
                        folder: folder,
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
    Widget? suffix,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(color: p.textPrimary, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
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
