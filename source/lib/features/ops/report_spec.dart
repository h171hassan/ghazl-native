/// حقول تقرير الوردية لكل قسم — كل قسم ليه حقوله، والقيم بتتبعت في `fields[]`
/// أو في المفاتيح الأصلية اللي السيرفر بيعرفها (count_ne/kg/efficiency/...).
class ReportFieldSpec {
  const ReportFieldSpec(
    this.key,
    this.label, {
    this.required = false,
    this.numeric = false,
    this.serverKey,
    this.optionsFrom,
  });

  /// مفتاح داخلي للفورم.
  final String key;
  final String label;
  final bool required;
  final bool numeric;

  /// لو موجود: بيتبعت كده في جسم الطلب بدل fields[].
  final String? serverKey;

  /// قايمة بتتحمّل من السيرفر: machines أو items.
  final String? optionsFrom;
}

/// القسم -> حقوله بالترتيب.
const Map<String, List<ReportFieldSpec>> reportFieldsByDept = {
  'production': [
    ReportFieldSpec('count_ne', 'عدد النمر', required: true, numeric: true, serverKey: 'count_ne'),
    ReportFieldSpec('kg', 'الكيلو', required: true, numeric: true, serverKey: 'kg'),
    ReportFieldSpec('efficiency', 'الكفاءة %', numeric: true, serverKey: 'efficiency'),
    ReportFieldSpec('breakage', 'التالف', numeric: true, serverKey: 'breakage'),
    ReportFieldSpec('waste_kg', 'الهالك كجم', numeric: true, serverKey: 'waste_kg'),
  ],
  'maintenance': [
    ReportFieldSpec('machine', 'الماكينة', required: true, optionsFrom: 'machines'),
    ReportFieldSpec('work_type', 'نوع العمل', required: true),
    ReportFieldSpec('details', 'تفاصيل التنفيذ', required: true),
    ReportFieldSpec('downtime_hours', 'ساعات التوقف', numeric: true),
    ReportFieldSpec('spare_parts', 'قطع غيار مستخدمة'),
  ],
  'quality': [
    ReportFieldSpec('checks', 'عدد الفحوص', required: true, numeric: true),
    ReportFieldSpec('defects', 'عدد العيوب', required: true, numeric: true),
    ReportFieldSpec('defect_type', 'نوع العيب'),
    ReportFieldSpec('open_cases', 'حالات مفتوحة', numeric: true),
  ],
  'technician': [
    ReportFieldSpec('machine', 'الماكينة', required: true, optionsFrom: 'machines'),
    ReportFieldSpec('problem_type', 'نوع المشكلة', required: true),
    ReportFieldSpec('action_taken', 'الإجراء اللي اتعمل', required: true),
    ReportFieldSpec('downtime_hours', 'ساعات التوقف', numeric: true),
    ReportFieldSpec('location', 'المكان'),
  ],
  'accounts': [
    ReportFieldSpec('title', 'عنوان التقرير', required: true),
    ReportFieldSpec('details', 'التفاصيل', required: true),
    ReportFieldSpec('importance', 'الأهمية'),
  ],
  'manager': [
    ReportFieldSpec('title', 'عنوان التقرير', required: true),
    ReportFieldSpec('details', 'التفاصيل', required: true),
    ReportFieldSpec('importance', 'الأهمية'),
  ],
  'stores': [
    ReportFieldSpec('item', 'الصنف', required: true, optionsFrom: 'items'),
    ReportFieldSpec('move', 'نوع الحركة', required: true),
    ReportFieldSpec('qty', 'الكمية', required: true, numeric: true),
    ReportFieldSpec('unit', 'الوحدة'),
    ReportFieldSpec('warehouse', 'المخزن'),
    ReportFieldSpec('lot', 'رقم اللوت'),
  ],
};

/// الحقول الإجبارية لكل قسم — نفس القايمة اللي لازم السيرفر يفرضها.
Map<String, List<String>> requiredLabelsByDept() => {
      for (final e in reportFieldsByDept.entries)
        e.key: [
          for (final f in e.value)
            if (f.required) f.label,
        ],
    };
