import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/export_service.dart';
import '../../core/session.dart';
import '../../data/models/maintenance.dart';

/// تفاصيل سجل صيانة واحد: كل الحقول اللي راجعة من السيرفر + PDF بالـid.
Future<void> showLogDetail(BuildContext context, MaintLog log) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${log.machineName} — ${log.kindLabel}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: GhazlTheme.navy),
            ),
            const SizedBox(height: 12),
            _row('التاريخ', log.dateLabel),
            _row('النوع', log.kindLabel),
            _row('سجّلها', log.createdByName.isEmpty ? '—' : log.createdByName),
            _row('مدة التوقف', log.downtimeHours == null ? '—' : '${log.downtimeHours} ساعة'),
            _row('الماكينة', log.machineName),
            _row('رقم الدبلة', log.ringNo.isEmpty ? '—' : log.ringNo),
            if (log.ringQty != null) _row('كمية الدبلة', '${log.ringQty}'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F7FA),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الملاحظات',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: GhazlTheme.muted)),
                  const SizedBox(height: 6),
                  Text(log.notes.isEmpty ? 'مفيش ملاحظات' : log.notes,
                      style: const TextStyle(fontSize: 12.5, height: 1.5)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _LogPdfButton(log: log),
          ],
        ),
      ),
    ),
  );
}

Widget _row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

/// PDF سجل الصيانة بالـid — المسار الأول `/maintenance/reports/<id>/pdf`،
/// ولو السيرفر رجّع خطأ بنجرّب `/reports/pdf?id=<id>`.
class _LogPdfButton extends ConsumerStatefulWidget {
  const _LogPdfButton({required this.log});
  final MaintLog log;

  @override
  ConsumerState<_LogPdfButton> createState() => _LogPdfButtonState();
}

class _LogPdfButtonState extends ConsumerState<_LogPdfButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final api = ref.read(apiClientProvider);
    final id = widget.log.id;
    try {
      try {
        await exportServerPdf(api, '/maintenance/reports/$id/pdf', filename: 'maintenance-$id');
      } catch (_) {
        await exportServerPdf(api, '/reports/pdf', filename: 'maintenance-$id', query: {'id': id});
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _busy ? null : _run,
      icon: _busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
      label: const Text('تقرير PDF'),
    );
  }
}
