import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/neo_themes.dart';

Future<bool?> showNeoDeleteDialog(BuildContext context, {required String title}) {
  bool alsoDeleteFile = false;
  return showDialog<bool>(
    context: context,
    builder: (ctx) {
      final p = ctx.neo;
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Remove Download'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Remove "$title" from library?',
                style: TextStyle(color: p.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: alsoDeleteFile,
                onChanged: (v) => setState(() => alsoDeleteFile = v ?? false),
                title: Text(
                  'Also delete file from disk',
                  style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.statusError),
              onPressed: () => Navigator.pop(ctx, alsoDeleteFile),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
    },
  );
}

Future<String?> showNeoRenameDialog(BuildContext context, {required String currentName}) {
  final ctrl = TextEditingController(text: currentName);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Rename Download'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'File name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

void showNeoErrorDialog(BuildContext context, {required String title, required String errorText}) {
  showDialog(
    context: context,
    builder: (ctx) {
      final p = ctx.neo;
      return AlertDialog(
        title: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: p.statusError),
            const SizedBox(width: 8),
            const Text('Error Details'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.cardBorder),
              ),
              child: SelectableText(
                errorText,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: errorText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Error copied')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}
