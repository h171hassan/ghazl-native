/// تحويل التواريخ اللي جاية من السيرفر للتوقيت المحلي للجهاز.
///
/// السيرفر بيبعت UTC. لو النص مش فيه منطقة زمنية (Z أو +02:00) بنعتبره UTC
/// ونحوّله، لأن `DateTime.parse` بيعتبره توقيت محلي وده اللي كان بيخلي
/// المكالمات والرسايل تظهر متأخرة ساعتين في مصر.
DateTime? parseServerTime(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  var iso = s;
  final hasTz = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(iso);
  if (!hasTz) iso = '${iso}Z';
  return DateTime.tryParse(iso)?.toLocal();
}

String _two(int x) => x.toString().padLeft(2, '0');

/// 31/12 09:45 بتوقيت الجهاز
String fmtDayHM(dynamic v) {
  final t = parseServerTime(v);
  if (t == null) return v?.toString() ?? '';
  return '${_two(t.day)}/${_two(t.month)} ${_two(t.hour)}:${_two(t.minute)}';
}

/// 2026-12-31 09:45 بتوقيت الجهاز
String fmtDateTime(dynamic v) {
  final t = parseServerTime(v);
  if (t == null) return v?.toString() ?? '';
  return '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}';
}

/// 31/12/2026 بتوقيت الجهاز
String fmtDate(dynamic v) {
  final t = parseServerTime(v);
  if (t == null) return v?.toString() ?? '';
  return '${_two(t.day)}/${_two(t.month)}/${t.year}';
}

/// 09:45 بتوقيت الجهاز
String fmtHM(dynamic v) {
  final t = parseServerTime(v);
  if (t == null) return v?.toString() ?? '';
  return '${_two(t.hour)}:${_two(t.minute)}';
}

/// «من ٥ دقايق» / «آخر ظهور» — من وقت السيرفر.
String fmtAgo(dynamic v) {
  final t = parseServerTime(v);
  if (t == null) return v?.toString() ?? '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'الآن';
  if (d.inMinutes < 60) return 'من ${d.inMinutes} دقيقة';
  if (d.inHours < 24) return 'من ${d.inHours} ساعة';
  if (d.inDays < 30) return 'من ${d.inDays} يوم';
  return fmtDate(t);
}
