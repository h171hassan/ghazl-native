import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// ملفات العمل: عرض، رفع صورة أو ملف، وتنزيل/مشاركة.
class WorkFilesScreen extends ConsumerStatefulWidget {
  const WorkFilesScreen({super.key});

  @override
  ConsumerState<WorkFilesScreen> createState() => _WorkFilesScreenState();
}

class _WorkFilesScreenState extends ConsumerState<WorkFilesScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<List<Map<String, dynamic>>> _load() async {
    final raw = await _api.get('/files');
    return ((raw is Map ? raw['files'] : raw) as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  String _size(dynamic bytes) {
    final n = bytes is num ? bytes.toInt() : int.tryParse('${bytes ?? 0}') ?? 0;
    if (n >= 1048576) return '${(n / 1048576).toStringAsFixed(1)} م.ب';
    if (n >= 1024) return '${(n / 1024).toStringAsFixed(0)} ك.ب';
    return '$n بايت';
  }

  void _snack(String t, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy),
    );
  }

  Future<void> _pickAndUpload({required bool image}) async {
    final me = ref.read(sessionProvider).value;
    final role = me?.role ?? 'production';
    String dept = role;
    final title = TextEditingController();
    String visibility = 'shared';

    String? path;
    try {
      if (image) {
        final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88);
        path = picked?.path;
      } else {
        final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
        path = picked?.path;
      }
    } catch (e) {
      _snack('تعذر اختيار الملف: $e', bad: true);
      return;
    }
    if (path == null) return;
    final fileName = path.split('/').last;
    if (title.text.isEmpty) title.text = fileName;

    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('رفع ملف'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم الملف')),
                const SizedBox(height: 10),
                DropdownButton<String>(
                  value: dept,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'manager', child: Text('الإدارة')),
                    DropdownMenuItem(value: 'production', child: Text('الإنتاج')),
                    DropdownMenuItem(value: 'quality', child: Text('الجودة')),
                    DropdownMenuItem(value: 'maintenance', child: Text('الصيانة')),
                    DropdownMenuItem(value: 'technician', child: Text('الفنيين')),
                    DropdownMenuItem(value: 'accounts', child: Text('الحسابات')),
                  ],
                  onChanged: (v) => setSt(() => dept = v ?? dept),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'shared', label: Text('مشترك')),
                    ButtonSegment(value: 'private', label: Text('خاص')),
                  ],
                  selected: {visibility},
                  onSelectionChanged: (s) => setSt(() => visibility = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('رفع')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await _api.postMultipart(
        '/files',
        query: {'binary': '1'},
        fields: {'title': title.text.trim(), 'department': dept, 'visibility': visibility},
        filePath: path,
      );
      _snack('تم رفع الملف');
      _reload();
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Map<String, dynamic> f) async {
    final id = (f['id'] ?? '').toString();
    final mime = (f['mime'] ?? '').toString();
    final title = (f['title'] ?? 'ملف').toString();
    if ((f['kind'] ?? '') != 'binary') {
      _showText(f);
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await _api.getBytes('/files/download', query: {'id': id});
      if (!mounted) return;
      if (mime.startsWith('image/')) {
        _showImage(bytes, title);
      } else {
        final dir = await getTemporaryDirectory();
        final safe = title.replaceAll(RegExp(r'[^\w\u0600-\u06FF. -]'), '_');
        final file = File('${dir.path}/$safe');
        await file.writeAsBytes(bytes.map((e) => e.toInt()).toList());
        await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: title));
      }
    } on ApiException catch (e) {
      _snack(e.message, bad: true);
    } catch (e) {
      _snack('تعذر فتح الملف: $e', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showImage(List<int> bytes, String title) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(10),
        backgroundColor: Colors.black,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                onPressed: () => Navigator.pop(c),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                boundaryMargin: const EdgeInsets.all(20),
                child: Image.memory(
                  Uint8List.fromList(bytes),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ),
          ],
        ),
      ),
    );
  }

  /// حذف ملف: تأكيد أولًا، وبعد الحذف القايمة بتتحدث فورًا.
  /// السيرفر: DELETE /files?id=f_... (اللي رفعه أو المدير).
  Future<void> _deleteFile(Map<String, dynamic> f) async {
    final id = (f['id'] ?? '').toString();
    if (id.isEmpty) return;
    final title = (f['title'] ?? 'الملف').toString();
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف ملف'),
        content: Text('متأكد إنك عايز تحذف «$title»؟ الحذف نهائي ومش هينفع ترجّعه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: GhazlTheme.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => _busy = true);
    try {
      await _api.delete('/files?id=$id');
      _snack('اتحذف الملف');
      _reload();
    } on ApiException catch (e) {
      _snack(
        e.status == 403 ? 'مش مسموح تحذف الملف ده — اللي رفعه أو المدير بس' : 'تعذر الحذف: ${e.message}',
        bad: true,
      );
    } catch (e) {
      _snack('تعذر الحذف: $e', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// تعديل ملف: الاسم (والمحتوى للملفات النصية) والقسم والخصوصية.
  /// السيرفر: PATCH /files?id=f_... — لو المسار لسه مش منشور بنقولها بصراحة.
  Future<void> _editFile(Map<String, dynamic> f) async {
    final id = (f['id'] ?? '').toString();
    if (id.isEmpty) return;
    final binary = (f['kind'] ?? '') == 'binary';
    final title = TextEditingController(text: (f['title'] ?? '').toString());
    final body = TextEditingController(text: (f['body'] ?? '').toString());
    String dept = (f['department'] ?? 'production').toString();
    String visibility = (f['visibility'] ?? 'shared').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('تعديل الملف'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'اسم الملف'),
                ),
                if (!binary) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: body,
                    maxLines: 6,
                    decoration: const InputDecoration(labelText: 'محتوى الملف'),
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButton<String>(
                  value: dept,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'manager', child: Text('الإدارة')),
                    DropdownMenuItem(value: 'production', child: Text('الإنتاج')),
                    DropdownMenuItem(value: 'quality', child: Text('الجودة')),
                    DropdownMenuItem(value: 'maintenance', child: Text('الصيانة')),
                    DropdownMenuItem(value: 'technician', child: Text('الفنيين')),
                    DropdownMenuItem(value: 'accounts', child: Text('الحسابات')),
                  ],
                  onChanged: (v) => setSt(() => dept = v ?? dept),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'shared', label: Text('مشترك')),
                    ButtonSegment(value: 'private', label: Text('خاص')),
                  ],
                  selected: {visibility},
                  onSelectionChanged: (s) => setSt(() => visibility = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (title.text.trim().isEmpty) {
      _snack('اسم الملف مطلوب', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _api.patch('/files?id=$id', body: {
        'title': title.text.trim(),
        if (!binary) 'body': body.text,
        'department': dept,
        'visibility': visibility,
      });
      _snack('اتعدل الملف');
      _reload();
    } on ApiException catch (e) {
      if (e.status == 404) {
        _snack('التعديل غير متاح مؤقتًا — هيشتغل بعد تحديث السيرفر', bad: true);
      } else if (e.status == 403) {
        _snack('مش مسموح تعدل الملف ده — اللي رفعه أو المدير بس', bad: true);
      } else {
        _snack('تعذر التعديل: ${e.message}', bad: true);
      }
    } catch (e) {
      _snack('تعذر التعديل: $e', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showText(Map<String, dynamic> f) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text((f['title'] ?? '').toString()),
        content: SingleChildScrollView(child: Text((f['body'] ?? '').toString())),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق'))],
      ),
    );
  }

  /// مشاركة ملف مع موظفين بأسمائهم (GET/POST /files/shares + GET /files/employees).
  Future<void> _share() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final filesRaw = await _api.get('/files');
      final files = (filesRaw is List ? filesRaw : const []).whereType<Map>().toList();
      final empRaw = await _api.get('/files/employees');
      final emps = (empRaw is List ? empRaw : const []).whereType<Map>().toList();
      if (files.isEmpty || emps.isEmpty || !mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('مفيش ملفات أو موظفين للمشاركة')));
        return;
      }
      String fileId = (files.first['id'] ?? '').toString();
      final picked = <String>{};
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSt) => AlertDialog(
            title: const Text('مشاركة ملف'),
            content: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: fileId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الملف'),
                      items: [
                        for (final f in files)
                          DropdownMenuItem(
                            value: (f['id'] ?? '').toString(),
                            child: Text((f['title'] ?? f['name'] ?? '').toString(),
                                style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) => setSt(() => fileId = v ?? fileId),
                    ),
                    const SizedBox(height: 8),
                    for (final e in emps)
                      CheckboxListTile(
                        dense: true,
                        value: picked.contains((e['id'] ?? '').toString()),
                        title: Text((e['name'] ?? e['username'] ?? '').toString(),
                            style: const TextStyle(fontSize: 13)),
                        subtitle: Text((e['role'] ?? '').toString(),
                            style: const TextStyle(fontSize: 11)),
                        onChanged: (v) => setSt(() {
                          final id = (e['id'] ?? '').toString();
                          if (v == true) {
                            picked.add(id);
                          } else {
                            picked.remove(id);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مشاركة')),
            ],
          ),
        ),
      );
      if (ok != true || picked.isEmpty) return;
      await _api.post('/files/shares', body: {'file_id': fileId, 'user_ids': picked.toList()});
      messenger.showSnackBar(const SnackBar(content: Text('اتشارك الملف')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر المشاركة: $e')));
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ملفات العمل'),
        actions: [
          IconButton(
            tooltip: 'مشاركة ملف',
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(onPressed: _busy ? null : _reload, icon: const Icon(Icons.refresh)),
          IconButton(
            tooltip: 'رفع صورة',
            onPressed: _busy ? null : () => _pickAndUpload(image: true),
            icon: const Icon(Icons.image_outlined),
          ),
          IconButton(
            tooltip: 'رفع ملف',
            onPressed: _busy ? null : () => _pickAndUpload(image: false),
            icon: const Icon(Icons.upload_file),
          ),
        ],
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                  ],
                ),
              ),
            );
          }
          final rows = snap.data ?? const <Map<String, dynamic>>[];
          if (rows.isEmpty) {
            return const Center(child: Text('مفيش ملفات — ارفع أول ملف من فوق'));
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final f = rows[i];
                final mime = (f['mime'] ?? '').toString();
                final binary = (f['kind'] ?? '') == 'binary';
                return GhazlCard(
                  onTap: () => _open(f),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      IconTile(
                        icon: binary
                            ? (mime.startsWith('image/') ? Icons.image_outlined : Icons.insert_drive_file_outlined)
                            : Icons.description_outlined,
                        size: 40,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((f['title'] ?? 'ملف').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(
                              [
                                (f['department'] ?? '').toString(),
                                if (binary) _size(f['size']),
                                (f['created_at'] ?? '').toString().replaceAll('T', ' ').split('.').first,
                              ].join(' · '),
                              style: TextStyle(fontSize: 10.5, color: Theme.of(context).textTheme.bodySmall?.color),
                            ),
                          ],
                        ),
                      ),
                      StatusPill((f['visibility'] ?? '') == 'private' ? 'خاص' : 'مشترك',
                          color: (f['visibility'] ?? '') == 'private' ? const Color(0xFFB45309) : GhazlTheme.navy),
                      PopupMenuButton<String>(
                        tooltip: 'خيارات الملف',
                        icon: const Icon(Icons.more_vert, size: 18),
                        onSelected: (v) {
                          if (v == 'edit') _editFile(f);
                          if (v == 'delete') _deleteFile(f);
                        },
                        itemBuilder: (c) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.edit_outlined, size: 18),
                              title: Text('تعديل', style: TextStyle(fontSize: 13)),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete_outline, size: 18, color: GhazlTheme.danger),
                              title: Text('حذف', style: TextStyle(fontSize: 13, color: GhazlTheme.danger)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

}
