import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/natural_sort.dart';
import '../../core/session.dart';
import '../../core/time_fmt.dart';
import '../../data/models/machine.dart';
import '../../data/models/maintenance.dart';
import '../common/company_logo.dart';

/// تقرير الصيانة الوقائية لكل قسم — تقرير مستقل عن تقرير الصيانات الموجود.
/// بيقرأ نفس مسارين السيرفر: /machines و /pm/schedules، ويجمّع حسب نوع الصيانة.
class PmReportScreen extends ConsumerStatefulWidget {
  const PmReportScreen({super.key});

  @override
  ConsumerState<PmReportScreen> createState() => _PmReportScreenState();
}

/// ماكينة واحدة في تقرير الصيانة الوقائية.
class PmRow {
  PmRow({
    required this.machineName,
    required this.machineType,
    required this.yarn,
    required this.period,
    required this.lastDone,
    required this.nextDue,
    this.ring = '—',
  });
  final String machineName;
  final String machineType;
  final String yarn;
  final String period;
  final String lastDone;
  final String nextDue;

  /// رقم الدبلة من آخر سجل صيانة فيه دبلة (ring_no) — «—» لو مفيش.
  final String ring;
}

/// نوع صيانة واحد (بلوك) داخل القسم.
class PmBlock {
  PmBlock(this.title, this.rows);
  final String title;
  final List<PmRow> rows;
}

/// قسم واحد: ماكيناته مجمّعة حسب نوع الصيانة.
class PmDept {
  PmDept(this.type, this.label, this.blocks, this.machineCount);
  final String type;
  final String label;
  final List<PmBlock> blocks;
  final int machineCount;
}

const _noPlanTitle = 'ماكينات من غير خطة صيانة';

class _PmReportScreenState extends ConsumerState<PmReportScreen> {
  bool _loading = true;
  String? _error;
  List<PmDept> _depts = const [];
  String _dept = 'all';
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final machinesRaw = await api.get('/machines');
      final plansRaw = await api.get('/pm/schedules');
      // سجل الصيانات — منه بنجيب رقم الدبلة (ring_no). فشله مايوقفش التقرير.
      List<MaintLog> logs = const [];
      try {
        final logsRaw = await api.get('/machines/log');
        logs = ((logsRaw is Map ? (logsRaw['logs'] ?? logsRaw['items']) : logsRaw) as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(MaintLog.fromJson)
            .toList();
      } catch (_) {}
      final machines = ((machinesRaw is Map ? (machinesRaw['machines'] ?? machinesRaw['items']) : machinesRaw) as List? ??
              const [])
          .whereType<Map<String, dynamic>>()
          .map(Machine.fromJson)
          .toList();
      final plans = ((plansRaw is Map ? (plansRaw['schedules'] ?? plansRaw['items']) : plansRaw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PmSchedule.fromJson)
          .toList();
      if (!mounted) return;
      setState(() {
        _depts = _build(machines, plans, logs);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<PmDept> _build(List<Machine> machines, List<PmSchedule> plans, List<MaintLog> logs) {
    // آخر رقم دبلة اتسجل لكل ماكينة.
    final ringByMachine = <String, String>{};
    final sortedLogs = [...logs]..sort((a, b) => b.dateLabel.compareTo(a.dateLabel));
    for (final l in sortedLogs) {
      if (l.ringNo.trim().isEmpty) continue;
      ringByMachine.putIfAbsent(l.machineId, () => l.ringNo.trim());
    }
    final byMachine = <String, Machine>{for (final m in machines) m.id: m};
    final plansByMachine = <String, List<PmSchedule>>{};
    for (final p in plans) {
      plansByMachine.putIfAbsent(p.machineId, () => []).add(p);
    }

    // الماكينات اللي في الخطط بس ومش موجودة في /machines — بنحسبها بالاسم.
    final allIds = <String>{...machines.map((m) => m.id), ...plansByMachine.keys};

    String typeOf(String id) {
      final m = byMachine[id];
      if (m != null && m.type.isNotEmpty) return m.type;
      return 'general';
    }

    final depts = <String, List<String>>{};
    for (final id in allIds) {
      depts.putIfAbsent(typeOf(id), () => []).add(id);
    }

    final out = <PmDept>[];
    depts.forEach((type, ids) {
      final label = byMachine[ids.first]?.typeLabel ?? (type == 'general' ? 'عام' : type);
      final blocks = <String, List<PmRow>>{};
      for (final id in ids) {
        final m = byMachine[id];
        final machineName = m?.name ?? (plansByMachine[id]?.first.machineName ?? id);
        final machineType = m?.typeLabel ?? label;
        final yarn = _yarn(m);
        final list = plansByMachine[id] ?? const <PmSchedule>[];
        if (list.isEmpty) {
          blocks.putIfAbsent(_noPlanTitle, () => []).add(PmRow(
                machineName: machineName,
                machineType: machineType,
                yarn: yarn,
                period: (m?.pmIntervalDays ?? 0) > 0 ? 'كل ${m!.pmIntervalDays} يوم' : '—',
                lastDone: _d(m?.lastServiceAt ?? ''),
                nextDue: _d(m?.nextDueAt ?? ''),
                ring: ringByMachine[id] ?? '—',
              ));
          continue;
        }
        for (final p in list) {
          final period = p.intervalDays > 0
              ? 'كل ${p.intervalDays} يوم'
              : (p.intervalMonths > 0 ? 'كل ${p.intervalMonths} شهر' : '—');
          blocks.putIfAbsent(p.title.isEmpty ? 'صيانة وقائية' : p.title, () => []).add(PmRow(
                machineName: machineName,
                machineType: machineType,
                yarn: yarn,
                period: period,
                lastDone: _d(p.lastDoneAt),
                nextDue: _d(p.nextDue),
                ring: ringByMachine[id] ?? '—',
              ));
        }
      }
      final ordered = blocks.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
      for (final b in ordered) {
        b.value.sort((x, y) => compareMachineNames(x.machineName, y.machineName));
      }
      out.add(PmDept(type, 'قسم $label', [for (final b in ordered) PmBlock(b.key, b.value)], ids.length));
    });
    out.sort((a, b) => a.label.compareTo(b.label));
    return out;
  }

  static String _yarn(Machine? m) {
    final c = (m?.count ?? '').trim();
    if (c.isEmpty) return '—';
    final u = (m?.unit ?? '').trim();
    return u.isEmpty ? c.replaceAll('.0', '') : '${c.replaceAll('.0', '')} $u';
  }

  static String _d(String raw) {
    if (raw.trim().isEmpty) return '—';
    final p = fmtDate(raw);
    return p.isEmpty ? raw.substring(0, raw.length > 10 ? 10 : raw.length) : p;
  }

  List<PmDept> get _shown =>
      _dept == 'all' ? _depts : _depts.where((d) => d.type == _dept).toList();

  // ---------- التصدير ----------

  Future<File> _writeFile(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(Uint8List.fromList(bytes));
    return f;
  }

  Future<void> _shareCsv() async {
    final depts = _shown;
    if (depts.isEmpty) {
      _snack('مفيش ماكينات تتصدّر');
      return;
    }
    final b = StringBuffer('القسم,نوع الصيانة,الماكينة,نوع الماكينة,النمرة,الدبلة,الفترة,آخر تنفيذ,الميعاد القادم\n');
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    for (final d in depts) {
      for (final blk in d.blocks) {
        for (final r in blk.rows) {
          // رقم الدبلة لقسم الغزل بس.
          final ring = d.type == 'spinning' ? r.ring : '';
          b.writeln([d.label, blk.title, r.machineName, r.machineType, r.yarn, ring, r.period, r.lastDone, r.nextDue]
              .map(q)
              .join(','));
        }
      }
    }
    setState(() => _exporting = true);
    try {
      final f = await _writeFile('pm-report-${DateTime.now().millisecondsSinceEpoch}.csv', utf8Bom(b.toString()));
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'تقرير الصيانة الوقائية'));
    } catch (e) {
      _snack('تعذر التصدير: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _sharePdf() async {
    final depts = _shown;
    if (depts.isEmpty) {
      _snack('مفيش ماكينات تتصدّر');
      return;
    }
    setState(() => _exporting = true);
    try {
      final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Regular.ttf'));
      final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Tajawal-Bold.ttf'));
      final doc = pw.Document();
      final day = DateTime.now();
      final dayTxt = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      final title = _dept == 'all' ? 'كل الأقسام' : depts.first.label;

      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        margin: const pw.EdgeInsets.all(24),
        header: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('إدارة شركات الغزل', style: pw.TextStyle(font: bold, fontSize: 15)),
          pw.SizedBox(height: 2),
          pw.Text('تقرير الصيانة الوقائية — $title', style: pw.TextStyle(font: bold, fontSize: 12)),
          pw.Text('تاريخ التقرير: $dayTxt', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Divider(),
        ]),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        ),
        build: (ctx) {
          final children = <pw.Widget>[];
          for (final d in depts) {
            children.add(pw.SizedBox(height: 8));
            children.add(pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              color: PdfColors.blueGrey100,
              child: pw.Text('${d.label} — ${d.machineCount} ماكينة',
                  style: pw.TextStyle(font: bold, fontSize: 11)),
            ));
            final withRing = d.type == 'spinning';
            for (final blk in d.blocks) {
              children.add(pw.SizedBox(height: 6));
              children.add(pw.Text('نوع الصيانة: ${blk.title}',
                  style: pw.TextStyle(font: bold, fontSize: 10, color: PdfColors.blueGrey800)));
              children.add(pw.SizedBox(height: 3));
              children.add(pw.TableHelper.fromTextArray(
                headers: [
                  'الماكينة',
                  'النوع',
                  'النمرة',
                  if (withRing) 'الدبلة',
                  'الفترة',
                  'آخر تنفيذ',
                  'الميعاد القادم'
                ],
                data: [
                  for (final r in blk.rows)
                    [
                      r.machineName,
                      r.machineType,
                      r.yarn,
                      if (withRing) r.ring,
                      r.period,
                      r.lastDone,
                      r.nextDue
                    ]
                ],
                headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey700),
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellAlignment: pw.Alignment.centerRight,
                cellAlignments: {
                  for (var i = 0; i < (withRing ? 7 : 6); i++)
                    i: i == 0 ? pw.Alignment.centerRight : pw.Alignment.center,
                },
                border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              ));
            }
          }
          return children;
        },
      ));

      final f = await _writeFile('pm-report-${DateTime.now().millisecondsSinceEpoch}.pdf', await doc.save());
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'تقرير الصيانة الوقائية'));
    } catch (e) {
      _snack('تعذر إنشاء الـPDF: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تقرير الصيانة الوقائية'),
        actions: [
          IconButton(
            tooltip: 'تنزيل PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _exporting ? null : _sharePdf,
          ),
          IconButton(
            tooltip: 'تنزيل CSV',
            icon: const Icon(Icons.grid_on_rounded),
            onPressed: _exporting ? null : _shareCsv,
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('تعذر تحميل بيانات التقرير', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      const SizedBox(height: 10),
                      FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                    ]),
                  ),
                )
              : _body(),
    );
  }

  Widget _body() {
    if (_depts.isEmpty) {
      return const Center(child: Text('مفيش ماكينات مسجّلة'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
      children: [
        const CompanyHeader(subtitle: 'تقرير الصيانة الوقائية'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip('all', 'كل الأقسام (${_depts.fold<int>(0, (s, d) => s + d.machineCount)})'),
              for (final d in _depts) _chip(d.type, '${d.label} (${d.machineCount})'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final d in _shown) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 4),
            child: Text(d.label,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: GhazlTheme.navy)),
          ),
          for (final blk in d.blocks)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GhazlCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(blk.title,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${blk.rows.length} ماكينة',
                        style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 34,
                        dataRowMinHeight: 32,
                        dataRowMaxHeight: 40,
                        columnSpacing: 14,
                        columns: [
                          DataColumn(label: Text('الماكينة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('النمرة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          if (d.type == 'spinning')
                            DataColumn(label: Text('الدبلة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('الفترة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('آخر تنفيذ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('الميعاد القادم', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                        ],
                        rows: [
                          for (final r in blk.rows)
                            DataRow(cells: [
                              DataCell(Text(r.machineName, style: const TextStyle(fontSize: 11))),
                              DataCell(Text(r.yarn, style: const TextStyle(fontSize: 11))),
                              if (d.type == 'spinning')
                                DataCell(Text(r.ring, style: const TextStyle(fontSize: 11))),
                              DataCell(Text(r.period, style: const TextStyle(fontSize: 11))),
                              DataCell(Text(r.lastDone, style: const TextStyle(fontSize: 11))),
                              DataCell(Text(r.nextDue, style: const TextStyle(fontSize: 11))),
                            ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _chip(String key, String label) {
    final on = _dept == key;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 11.5, color: on ? Colors.white : GhazlTheme.ink)),
        selected: on,
        selectedColor: GhazlTheme.navy,
        onSelected: (_) => setState(() => _dept = key),
      ),
    );
  }
}

/// BOM عشان Excel يقرأ العربي صح.
List<int> utf8Bom(String s) => [0xEF, 0xBB, 0xBF, ...utf8.encode(s)];
