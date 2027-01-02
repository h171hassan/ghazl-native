class Machine {
  Machine({required this.id, required this.name, required this.type, required this.status, this.count, this.unit, this.pmIntervalDays, this.lastServiceAt, this.nextDueAt});

  final String id;
  final String name;
  final String type;
  final String status;
  final String? count;
  /// وحدة النمرة (Ne/Nm/tex/dtex/denier/ktex) — إجبارية مع النمرة على السيرفر.
  final String? unit;
  final int? pmIntervalDays;
  final String? lastServiceAt;
  final String? nextDueAt;

  static const _typeAr = {
    'carding': 'كرد',
    'drawing': 'سحب',
    'spinning': 'غزل',
    'twisting': 'برم',
    'winding': 'تدوير',
    'general': 'عام',
  };

  String get typeLabel => _typeAr[type] ?? type;

  factory Machine.fromJson(Map<String, dynamic> j) => Machine(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        type: (j['machine_type'] ?? j['type'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        count: (j['yarn_count'] ?? j['count'])?.toString(),
        unit: (j['yarn_unit'] ?? j['unit'])?.toString(),
        pmIntervalDays: j['pm_interval_days'] is num ? (j['pm_interval_days'] as num).toInt() : null,
        lastServiceAt: j['last_service_at']?.toString(),
        nextDueAt: j['next_due_at']?.toString(),
      );
}
