/// نماذج التشغيل والجودة والمخازن والرسايل — مطابقة لردود السيرفر الحالي.

import '../../core/time_fmt.dart';

String _s(dynamic v) => v == null ? '' : v.toString();
int _i(dynamic v, [int d = 0]) => v is num ? v.toInt() : int.tryParse(_s(v)) ?? d;
double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

String _day(String raw) => raw.length >= 10 ? raw.substring(0, 10) : raw;

const deptAr = {
  'manager': 'الإدارة',
  'technician': 'الفنيين',
  'production': 'الإنتاج',
  'quality': 'الجودة',
  'maintenance': 'الصيانة',
  'accounts': 'الحسابات',
};

const shiftAr = {'morning': 'صباحي', 'evening': 'مسائي', 'night': 'ليلي'};

class ShiftReport {
  ShiftReport({
    required this.id,
    required this.department,
    required this.shift,
    required this.reportDate,
    required this.countNe,
    required this.kg,
    required this.efficiency,
    required this.breakage,
    required this.wasteKg,
    required this.notes,
    required this.status,
    required this.createdByName,
    required this.reviewedByName,
  });

  final String id;
  final String department;
  final String shift;
  final String reportDate;
  final double? countNe;
  final double? kg;
  final double? efficiency;
  final double? breakage;
  final double? wasteKg;
  final String notes;
  final String status;
  final String createdByName;
  final String reviewedByName;

  String get deptLabel => deptAr[department] ?? department;
  String get shiftLabel => shiftAr[shift] ?? shift;
  String get statusLabel => switch (status) {
        'submitted' => 'مستلم للمراجعة',
        'approved' => 'معتمد',
        'rejected' => 'مرفوض',
        'draft' => 'مسودة',
        _ => status,
      };

  factory ShiftReport.fromJson(Map<String, dynamic> j) => ShiftReport(
        id: _s(j['id']),
        department: _s(j['department']),
        shift: _s(j['shift']),
        reportDate: _day(_s(j['report_date'])),
        countNe: _d(j['count_ne']),
        kg: _d(j['kg']),
        efficiency: _d(j['efficiency']),
        breakage: _d(j['breakage']),
        wasteKg: _d(j['waste_kg']),
        notes: _s(j['notes']),
        status: _s(j['status']),
        createdByName: _s(j['created_by_name'] ?? j['created_by']),
        reviewedByName: _s(j['reviewed_by_name']),
      );
}

class OpsNote {
  OpsNote({
    required this.id,
    required this.department,
    required this.noteDate,
    required this.level,
    required this.title,
    required this.body,
    required this.status,
    required this.createdByName,
  });

  final String id;
  final String department;
  final String noteDate;
  final String level;
  final String title;
  final String body;
  final String status;
  final String createdByName;

  String get deptLabel => deptAr[department] ?? department;
  String get levelLabel => switch (level) {
        'urgent' => 'عاجل',
        'important' => 'مهم',
        _ => 'عادي',
      };

  factory OpsNote.fromJson(Map<String, dynamic> j) => OpsNote(
        id: _s(j['id']),
        department: _s(j['department']),
        noteDate: _day(_s(j['note_date'])),
        level: _s(j['level']),
        title: _s(j['title']),
        body: _s(j['body']),
        status: _s(j['status']),
        createdByName: _s(j['created_by_name'] ?? j['created_by']),
      );
}

class QcCheck {
  QcCheck({
    required this.id,
    required this.checkDate,
    required this.product,
    required this.lotNo,
    required this.machineName,
    required this.testName,
    required this.value,
    required this.minLimit,
    required this.maxLimit,
    required this.result,
    required this.notes,
  });

  final String id;
  final String checkDate;
  final String product;
  final String lotNo;
  final String machineName;
  final String testName;
  final double value;
  final double? minLimit;
  final double? maxLimit;
  final String result;
  final String notes;

  bool get failed => result == 'fail';

  factory QcCheck.fromJson(Map<String, dynamic> j) => QcCheck(
        id: _s(j['id']),
        checkDate: _day(_s(j['check_date'])),
        product: _s(j['product']),
        lotNo: _s(j['lot_no']),
        machineName: _s(j['machine_name']),
        testName: _s(j['test_name']),
        value: _d(j['value']) ?? 0,
        minLimit: _d(j['min_limit']),
        maxLimit: _d(j['max_limit']),
        result: _s(j['result']),
        notes: _s(j['notes']),
      );
}

class QcSummary {
  QcSummary({required this.test, required this.n, required this.fail, required this.avg});
  final String test;
  final int n;
  final int fail;
  final double avg;

  factory QcSummary.fromJson(Map<String, dynamic> j) => QcSummary(
        test: _s(j['test']),
        n: _i(j['n']),
        fail: _i(j['fail']),
        avg: _d(j['avg']) ?? 0,
      );
}

class StockItem {
  StockItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.warehouseName,
    required this.balance,
    required this.reorderPoint,
    required this.quarantineLots,
  });

  final String id;
  final String name;
  final String unit;
  final String warehouseName;
  final double balance;
  final double? reorderPoint;
  final int quarantineLots;

  bool get low => reorderPoint != null && balance <= reorderPoint!;

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
        id: _s(j['id']),
        name: _s(j['name']),
        unit: _s(j['unit']),
        warehouseName: _s(j['warehouse_name']),
        balance: _d(j['balance']) ?? 0,
        reorderPoint: _d(j['reorder_point']),
        quarantineLots: _i(j['quarantine_lots']),
      );
}

class StockMove {
  StockMove({
    required this.id,
    required this.dir,
    required this.qty,
    required this.reason,
    required this.ref,
    required this.itemName,
    required this.itemUnit,
    required this.warehouseName,
    required this.lotNo,
    required this.createdAt,
    required this.createdBy,
  });

  final String id;
  final String dir;
  final double qty;
  final String reason;
  final String ref;
  final String itemName;
  final String itemUnit;
  final String warehouseName;
  final String lotNo;
  final String createdAt;
  final String createdBy;

  bool get isIn => dir == 'in';

  factory StockMove.fromJson(Map<String, dynamic> j) => StockMove(
        id: _s(j['id']),
        dir: _s(j['dir']),
        qty: _d(j['qty']) ?? 0,
        reason: _s(j['reason']),
        ref: _s(j['ref']),
        itemName: _s(j['item_name']),
        itemUnit: _s(j['item_unit']),
        warehouseName: _s(j['warehouse_name']),
        lotNo: _s(j['lot_no']),
        createdAt: _day(_s(j['created_at'])),
        createdBy: _s(j['created_by']),
      );
}

class Conversation {
  Conversation({
    required this.id,
    required this.kind,
    required this.title,
    required this.peerName,
    required this.lastBody,
    required this.lastAt,
    required this.unread,
  });

  final String id;
  final String kind;
  final String title;
  final String peerName;
  final String lastBody;
  final String lastAt;
  final int unread;

  String get displayName => title.isNotEmpty ? title : (peerName.isNotEmpty ? peerName : 'محادثة');

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: _s(j['id']),
        kind: _s(j['kind']),
        title: _s(j['title']),
        peerName: _s(j['peer_name']),
        lastBody: _s(j['last_body']),
        lastAt: _day(_s(j['last_at'])),
        unread: _i(j['unread']),
      );
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.sender,
    required this.senderName,
    this.mediaKey,
    required this.body,
    required this.kind,
    required this.createdAt,
  });

  final String id;
  final String sender;
  final String senderName;
  final String? mediaKey;
  final String body;
  final String kind;
  final String createdAt;

  String get timeLabel => fmtDayHM(createdAt);

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: _s(j['id']),
        sender: _s(j['sender']),
        senderName: _s(j['sender_name'] ?? j['sender']),
        mediaKey: j['media_key']?.toString(),
        body: _s(j['body']),
        kind: _s(j['kind']),
        createdAt: _s(j['created_at']),
      );
}
