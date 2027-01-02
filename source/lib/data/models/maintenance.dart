/// نماذج الصيانة: الخطط الوقائية، سجل الصيانات، أوامر الشغل، ومؤشرات الأداء.
/// الحقول مأخوذة من نفس ردود السيرفر الحالي (Cloudflare Worker).

String _s(dynamic v) => v == null ? '' : v.toString();
int _i(dynamic v, [int d = 0]) => v is num ? v.toInt() : int.tryParse(_s(v)) ?? d;
double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// حقل checklist بيرجع أحيانًا String (سطور) وأحيانًا List — بنقبل الاتنين.
List<String> _checklist(dynamic v) {
  if (v == null) return const <String>[];
  if (v is List) {
    return v
        .map((e) => e is Map ? (e['t'] ?? e['title'] ?? e.toString()).toString() : e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList();
  }
  final s = v.toString();
  return s
      .split(RegExp(r'[\n,;]+'))
      .map((e) => e.replaceAll(RegExp(r'^[-•\s]+'), '').trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

class PmSchedule {
  PmSchedule({
    required this.id,
    required this.machineId,
    required this.machineName,
    required this.title,
    required this.nextDue,
    required this.daysLeft,
    required this.overdue,
    required this.dueSoon,
    required this.remindDays,
    required this.intervalDays,
    required this.intervalMonths,
    required this.mode,
    required this.lastDoneAt,
    this.checklist = const <String>[],
  });

  final String id;
  final String machineId;
  final String machineName;
  final String title;
  final String nextDue;
  final int daysLeft;
  final bool overdue;
  final bool dueSoon;
  final int remindDays;
  final int intervalDays;
  final int intervalMonths;
  final String mode;
  final String lastDoneAt;
  final List<String> checklist;

  factory PmSchedule.fromJson(Map<String, dynamic> j) => PmSchedule(
        id: _s(j['id']),
        machineId: _s(j['machine_id']),
        machineName: _s(j['machine_name']),
        title: _s(j['title']),
        nextDue: _s(j['next_due']),
        daysLeft: _i(j['days_left']),
        overdue: j['overdue'] == true,
        dueSoon: j['due_soon'] == true,
        remindDays: _i(j['remind_days']),
        intervalDays: _i(j['interval_days']),
        intervalMonths: _i(j['interval_months']),
        mode: _s(j['mode']),
        lastDoneAt: _s(j['last_done_at']),
        checklist: _checklist(j['checklist']),
      );

  String get intervalLabel =>
      intervalMonths > 0 ? 'كل $intervalMonths شهر' : 'كل $intervalDays يوم';

  String get dueLabel {
    if (overdue) return 'متأخرة ${daysLeft.abs()} يوم';
    if (daysLeft == 0) return 'مستحقة النهاردة';
    return 'باقي $daysLeft يوم';
  }
}

class MaintLog {
  MaintLog({
    required this.id,
    required this.machineId,
    required this.machineName,
    required this.kind,
    required this.notes,
    required this.downtimeHours,
    required this.createdAt,
    required this.createdByName,
    required this.doneDate,
    this.ringNo = '',
    this.ringQty,
  });

  final String id;
  final String machineId;
  final String machineName;
  final String kind;
  final String notes;
  final double? downtimeHours;
  final String createdAt;
  final String createdByName;
  final String doneDate;
  /// رقم الدبلة اللي اتغيّرت في السجل ده (بيرجع من السيرفر كـ ring_no، وممكن يبقى فاضي في السجلات القديمة).
  final String ringNo;
  final double? ringQty;

  static const kindAr = {'pm': 'وقائية', 'breakdown': 'عطل', 'repair': 'إصلاح'};
  String get kindLabel => kindAr[kind] ?? kind;

  factory MaintLog.fromJson(Map<String, dynamic> j) => MaintLog(
        id: _s(j['id']),
        machineId: _s(j['machine_id']),
        machineName: _s(j['machine_name']),
        kind: _s(j['kind']),
        notes: _s(j['notes']),
        downtimeHours: _d(j['downtime_hours']),
        createdAt: _s(j['created_at']),
        createdByName: _s(j['created_by_name'] ?? j['created_by']),
        doneDate: _s(j['done_date']),
        ringNo: _s(j['ring_no']),
        ringQty: _d(j['ring_qty']),
      );

  String get dateLabel {
    final raw = doneDate.isNotEmpty ? doneDate : createdAt;
    if (raw.length >= 10) return raw.substring(0, 10);
    return raw;
  }
}

class WorkOrder {
  WorkOrder({
    required this.id,
    required this.machineId,
    required this.machineName,
    required this.kind,
    required this.title,
    required this.notes,
    required this.status,
    required this.priority,
    required this.assignee,
    required this.dueAt,
    required this.overdue,
    required this.createdAt,
    required this.minutes,
  });

  final String id;
  final String machineId;
  final String machineName;
  final String kind;
  final String title;
  final String notes;
  final String status;
  final String priority;
  final String assignee;
  final String dueAt;
  final bool overdue;
  final String createdAt;
  final int? minutes;

  static const statusAr = {
    'open': 'مفتوح',
    'in_progress': 'جاري',
    'done': 'منتهي',
    'cancelled': 'ملغي',
  };
  static const kindAr = {'pm': 'وقائية', 'breakdown': 'عطل', 'repair': 'إصلاح'};
  static const priorityAr = {'low': 'منخفضة', 'normal': 'عادية', 'high': 'عالية'};

  String get statusLabel => statusAr[status] ?? status;
  String get kindLabel => kindAr[kind] ?? kind;
  String get priorityLabel => priorityAr[priority] ?? priority;
  bool get isOpen => status == 'open' || status == 'in_progress';

  factory WorkOrder.fromJson(Map<String, dynamic> j) => WorkOrder(
        id: _s(j['id']),
        machineId: _s(j['machine_id']),
        machineName: _s(j['machine_name']),
        kind: _s(j['kind']),
        title: _s(j['title']),
        notes: _s(j['notes']),
        status: _s(j['status']),
        priority: _s(j['priority']),
        assignee: _s(j['assignee']),
        dueAt: _s(j['due_at']),
        overdue: j['overdue'] == true,
        createdAt: _s(j['created_at']),
        minutes: j['minutes'] == null ? null : _i(j['minutes']),
      );
}

class MaintKpi {
  MaintKpi({
    required this.machines,
    required this.downtimeHours,
    required this.jobs,
    required this.availabilityPct,
    required this.pareto,
    this.overdue = 0,
    this.dueToday = 0,
    this.dueTotal = 0,
  });

  final int machines;
  final double downtimeHours;
  final int jobs;
  final double? availabilityPct;
  final List<({String name, double hours, int jobs})> pareto;
  final int overdue;
  final int dueToday;
  final int dueTotal;

  factory MaintKpi.fromJson(Map<String, dynamic> j) => MaintKpi(
        machines: _i(j['machines']),
        downtimeHours: _d(j['downtime_hours']) ?? 0,
        jobs: _i(j['jobs']),
        availabilityPct: _d(j['availability_pct']),
        overdue: _i(j['overdue']),
        dueToday: _i(j['due_today']),
        dueTotal: _i(j['due_total']),
        pareto: ((j['pareto'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((r) => (name: _s(r['name']), hours: _d(r['hours']) ?? 0, jobs: _i(r['jobs'])))
            .toList(),
      );
}
