import 'package:flutter/material.dart';
import '../theme/neo_themes.dart';
import '../widgets/directory_picker_sheet.dart';
import '../widgets/neo_card.dart';

class NeoCategoryRule {
  String name;
  IconData icon;
  String fileTypes;
  String urlPatterns;
  String defaultFolder;

  NeoCategoryRule({
    required this.name,
    required this.icon,
    required this.fileTypes,
    this.urlPatterns = '',
    required this.defaultFolder,
  });
}

const List<IconData> kCuratedCategoryIcons = [
  Icons.movie_outlined, Icons.music_note_outlined, Icons.folder_zip_outlined,
  Icons.android_outlined, Icons.image_outlined, Icons.description_outlined,
  Icons.code_rounded, Icons.picture_as_pdf_outlined, Icons.videocam_outlined,
  Icons.headphones_outlined, Icons.book_outlined, Icons.gamepad_outlined,
  Icons.archive_outlined, Icons.cloud_download_outlined, Icons.extension_outlined,
  Icons.photo_library_outlined, Icons.library_music_outlined, Icons.work_outline_rounded,
  Icons.school_outlined, Icons.terminal_rounded, Icons.camera_alt_outlined,
  Icons.graphic_eq_rounded, Icons.podcasts_rounded, Icons.slideshow_outlined,
  Icons.table_chart_outlined, Icons.text_snippet_outlined, Icons.install_mobile_rounded,
  Icons.folder_outlined, Icons.star_outline_rounded, Icons.favorite_border_rounded,
  Icons.bolt_rounded, Icons.public_rounded, Icons.layers_outlined,
  Icons.inventory_2_outlined, Icons.build_outlined, Icons.apps_rounded,
];

List<NeoCategoryRule> buildDefaultCategories() => [
      NeoCategoryRule(
        name: 'Compressed',
        icon: Icons.folder_zip_outlined,
        fileTypes: 'zip rar 7z tar gz',
        defaultFolder: '/storage/emulated/0/Download/NDM/Compressed',
      ),
      NeoCategoryRule(
        name: 'Programs',
        icon: Icons.android_outlined,
        fileTypes: 'apk exe msi deb dmg',
        defaultFolder: '/storage/emulated/0/Download/NDM/Programs',
      ),
      NeoCategoryRule(
        name: 'Videos',
        icon: Icons.movie_outlined,
        fileTypes: 'mp4 mkv webm avi mov m3u8',
        defaultFolder: '/storage/emulated/0/Download/NDM/Videos',
      ),
      NeoCategoryRule(
        name: 'Music',
        icon: Icons.music_note_outlined,
        fileTypes: 'mp3 m4a flac wav ogg aac',
        defaultFolder: '/storage/emulated/0/Download/NDM/Music',
      ),
      NeoCategoryRule(
        name: 'Pictures',
        icon: Icons.image_outlined,
        fileTypes: 'jpg jpeg png webp gif svg',
        defaultFolder: '/storage/emulated/0/Download/NDM/Pictures',
      ),
      NeoCategoryRule(
        name: 'Documents',
        icon: Icons.description_outlined,
        fileTypes: 'pdf doc docx xls xlsx ppt epub txt',
        defaultFolder: '/storage/emulated/0/Download/NDM/Documents',
      ),
    ];

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late List<NeoCategoryRule> _categories;

  @override
  void initState() {
    super.initState();
    _categories = buildDefaultCategories();
  }

  void _openCategoryEditor({NeoCategoryRule? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final typesCtrl = TextEditingController(text: existing?.fileTypes ?? '');
    final urlsCtrl = TextEditingController(text: existing?.urlPatterns ?? '');
    String folder = existing?.defaultFolder ?? '/storage/emulated/0/Download/NDM';
    IconData icon = existing?.icon ?? Icons.folder_outlined;
    bool useTypes = typesCtrl.text.isNotEmpty || existing == null;
    bool useUrls = urlsCtrl.text.isNotEmpty;
    bool usePath = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = ctx.neo;
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Container(
            margin: const EdgeInsets.only(top: 56),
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
                  Text(existing == null ? 'Add Category' : 'Edit Category',
                      style: TextStyle(
                          color: p.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          showModalBottomSheet(
                            context: ctx,
                            backgroundColor: Colors.transparent,
                            builder: (iconCtx) => Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(NeoRadii.bottomSheetTop),
                                ),
                                border: Border.all(color: p.cardBorder),
                              ),
                              child: GridView.builder(
                                shrinkWrap: true,
                                itemCount: kCuratedCategoryIcons.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 6,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                                itemBuilder: (_, idx) {
                                  final ic = kCuratedCategoryIcons[idx];
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      setSheetState(() => icon = ic);
                                      Navigator.pop(iconCtx);
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: ic == icon ? p.accentSoft : p.surfaceAlt,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: ic == icon ? p.borderActive : p.cardBorder,
                                        ),
                                      ),
                                      child: Icon(ic, color: p.accentBright, size: 22),
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: p.borderActive),
                          ),
                          child: Icon(icon, color: p.accentBright),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          style: TextStyle(color: p.textPrimary),
                          decoration: const InputDecoration(
                            labelText: 'Category Name',
                            hintText: 'Something...',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: useTypes,
                    onChanged: (v) => setSheetState(() => useTypes = v ?? false),
                    title: const Text('Auto file types'),
                  ),
                  if (useTypes)
                    TextField(
                      controller: typesCtrl,
                      maxLines: 2,
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                      decoration: const InputDecoration(hintText: 'ext1 ext2 ext3'),
                    ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: useUrls,
                    onChanged: (v) => setSheetState(() => useUrls = v ?? false),
                    title: const Text('Auto URL patterns'),
                  ),
                  if (useUrls)
                    TextField(
                      controller: urlsCtrl,
                      maxLines: 2,
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'dl.example.com/pics example.com/*/path',
                      ),
                    ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: usePath,
                    onChanged: (v) => setSheetState(() => usePath = v ?? false),
                    title: const Text('Default download location'),
                  ),
                  if (usePath)
                    NeoCard(
                      borderRadius: 14,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      onTap: () async {
                        final picked = await showDirectoryPickerSheet(ctx, initialPath: folder);
                        if (picked != null) setSheetState(() => folder = picked);
                      },
                      child: Row(
                        children: [
                          Icon(Icons.folder_outlined, color: p.accentBright, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(folder,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textPrimary, fontSize: 12.5)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (existing != null) ...[
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                          onPressed: () {
                            setState(() => _categories.remove(existing));
                            Navigator.pop(ctx);
                          },
                          child: Text('Delete', style: TextStyle(color: p.statusError)),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(shape: const StadiumBorder()),
                          onPressed: () {
                            final n = nameCtrl.text.trim();
                            if (n.isEmpty) return;
                            setState(() {
                              if (existing != null) {
                                existing.name = n;
                                existing.icon = icon;
                                existing.fileTypes = useTypes ? typesCtrl.text.trim() : '';
                                existing.urlPatterns = useUrls ? urlsCtrl.text.trim() : '';
                                existing.defaultFolder = folder;
                              } else {
                                _categories.add(NeoCategoryRule(
                                  name: n,
                                  icon: icon,
                                  fileTypes: useTypes ? typesCtrl.text.trim() : '',
                                  urlPatterns: useUrls ? urlsCtrl.text.trim() : '',
                                  defaultFolder: folder,
                                ));
                              }
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(existing == null ? 'Add' : 'Save'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.neo;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Reset to default',
            onPressed: () => setState(() => _categories = buildDefaultCategories()),
            icon: const Icon(Icons.restore_rounded),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Add category',
            onPressed: () => _openCategoryEditor(),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _categories.length,
        onReorder: (oldIdx, newIdx) {
          setState(() {
            if (newIdx > oldIdx) newIdx -= 1;
            final moved = _categories.removeAt(oldIdx);
            _categories.insert(newIdx, moved);
          });
        },
        itemBuilder: (ctx, i) {
          final c = _categories[i];
          return NeoCard(
            key: ValueKey('cat_${c.name}_$i'),
            margin: const EdgeInsets.only(bottom: 10),
            borderRadius: NeoRadii.defaultRounded,
            onTap: () => _openCategoryEditor(existing: c),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(c.icon, color: p.accentBright),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name,
                          style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                      Text(c.fileTypes.isEmpty ? 'No extensions' : c.fileTypes,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.textSecondary, fontSize: 12)),
                    ],
                  ),
                ),
                Icon(Icons.drag_handle_rounded, color: p.textSecondary),
              ],
            ),
          );
        },
      ),
    );
  }
}
