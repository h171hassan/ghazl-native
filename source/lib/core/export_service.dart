import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'api_client.dart';

/// تصدير Excel من السيرفر (/export/xlsx) ومشاركته مع أي تطبيق على الجهاز.
Future<String?> exportXlsx(ApiClient api, String kind) async {
  final bytes = await api.getBytes('/export/xlsx', query: {'kind': kind});
  if (bytes.isEmpty) return null;
  final dir = await getTemporaryDirectory();
  final day = DateTime.now().toIso8601String().split('T').first;
  final name = '${kind == 'wo' ? 'work-orders' : (kind == 'pm' ? 'maintenance-plan' : 'stock')}-$day.xlsx';
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(Uint8List.fromList(bytes));
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: name));
  return f.path;
}

/// اسم عربي لكل نوع تصدير — الاسم على الزرار = المحتوى اللي بينزل.
const exportKindLabels = <String, String>{
  'due': 'الصيانات المستحقة (Excel)',
  'wo': 'أوامر الشغل (Excel)',
  'pm': 'خطة الصيانة (Excel)',
  'stock': 'تقرير المخزون (Excel)',
};

/// زر تصدير Excel جاهز للشاشات. الأيقونة مختلفة عن PDF عشان مايتلخبطش.
class ExportButton extends StatelessWidget {
  const ExportButton({
    super.key,
    required this.api,
    required this.kind,
    this.tooltip = 'تصدير Excel',
    this.label,
    this.icon = Icons.grid_on_rounded,
    this.onBefore,
  });
  final ApiClient api;
  final String kind;
  final String tooltip;
  final String? label;
  final IconData icon;

  /// بيرجع نص لو التنزيل لازم يتوقف (زي «مفيش بيانات») — أو null يكمل.
  final String? Function()? onBefore;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label ?? tooltip,
      icon: Icon(icon),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final stop = onBefore?.call();
        if (stop != null && stop.isNotEmpty) {
          messenger.showSnackBar(SnackBar(content: Text(stop)));
          return;
        }
        try {
          final path = await exportXlsx(api, kind);
          if (path == null) {
            messenger.showSnackBar(const SnackBar(content: Text('الملف رجع فاضي من السيرفر')));
          }
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
        }
      },
    );
  }
}

/// قائمة تنزيل واحدة بأسماء واضحة — بدل أزرار بنفس الشكل.
class ExportMenuButton extends StatelessWidget {
  const ExportMenuButton({super.key, required this.api, required this.items, this.tooltip = 'تنزيل', this.onBefore, this.fallback});
  final ApiClient api;

  /// لو النوع رجع 400/404 (مش مدعوم على السيرفر) ننزّل البديل ونقول للمستخدم.
  final Map<String, String>? fallback;

  /// (kind, label) — بالترتيب اللي هيظهر في القائمة.
  final List<({String kind, String label})> items;
  final String tooltip;
  final String? Function(String kind)? onBefore;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: tooltip,
      icon: const Icon(Icons.download_rounded),
      onSelected: (kind) async {
        final messenger = ScaffoldMessenger.of(context);
        final stop = onBefore?.call(kind);
        if (stop != null && stop.isNotEmpty) {
          messenger.showSnackBar(SnackBar(content: Text(stop)));
          return;
        }
        try {
          final path = await exportXlsx(api, kind);
          if (path == null) {
            messenger.showSnackBar(const SnackBar(content: Text('الملف رجع فاضي من السيرفر')));
          }
        } on ApiException catch (e) {
          String? alt;
          if (e.status == 400 || e.status == 404) {
            final fb = fallback;
            if (fb != null) alt = fb[kind];
          }
          if (alt != null) {
            try {
              await exportXlsx(api, alt);
              messenger.showSnackBar(SnackBar(
                content: Text('النوع المطلوب مش متاح على السيرفر — نزّلنا «${exportKindLabels[alt] ?? alt}»'),
              ));
              return;
            } catch (_) {}
          }
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
        }
      },
      itemBuilder: (c) => [
        for (final it in items)
          PopupMenuItem(
            value: it.kind,
            child: Row(children: [
              const Icon(Icons.grid_on_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(it.label, style: const TextStyle(fontSize: 13))),
            ]),
          ),
      ],
    );
  }
}


/// PDF عربي مولّد على السيرفر (نفس مولّد الموقع) وبيتشارك/يتفتح على الجهاز.
Future<void> exportServerPdf(ApiClient api, String path, {String filename = 'export', Map<String, dynamic>? query}) async {
  final bytes = await api.getBytes(path, query: query);
  if (bytes.isEmpty) throw ApiException(message: 'الملف رجع فاضي من السيرفر');
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$filename-${DateTime.now().millisecondsSinceEpoch}.pdf');
  await f.writeAsBytes(bytes);
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: filename));
}

/// زرار تصدير PDF على السيرفر.
class PdfButton extends StatelessWidget {
  const PdfButton({super.key, required this.api, required this.path, this.filename = 'export', this.tooltip = 'تصدير PDF', this.query});
  final ApiClient api;
  final String path;
  final String filename;
  final String tooltip;
  final Map<String, dynamic>? query;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        try {
          await exportServerPdf(api, path, filename: filename, query: query);
        } on ApiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
        }
      },
    );
  }
}
