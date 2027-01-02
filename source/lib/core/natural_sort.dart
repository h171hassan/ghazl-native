/// ترتيب طبيعي: اسم الماكينة بيتعامل كرقم مش كنص، فـ 1C قبل 2C قبل 10C.
/// بيقارن النوع/الحرف الأول ثم الرقم ثم باقي الاسم.
int compareMachineNames(String a, String b) {
  final ta = _tokens(a);
  final tb = _tokens(b);
  for (var i = 0; i < ta.length && i < tb.length; i++) {
    final x = ta[i];
    final y = tb[i];
    final nx = int.tryParse(x);
    final ny = int.tryParse(y);
    int c;
    if (nx != null && ny != null) {
      c = nx.compareTo(ny);
    } else {
      c = x.toLowerCase().compareTo(y.toLowerCase());
    }
    if (c != 0) return c;
  }
  return ta.length.compareTo(tb.length);
}

List<String> _tokens(String s) =>
    RegExp(r'\d+|\D+').allMatches(s.trim()).map((m) => m.group(0)!).toList();

/// ترتيب قائمة ماكينات (أو أي عناصر باسم) بالترتيب الطبيعي.
List<T> sortByMachineName<T>(Iterable<T> items, String Function(T) name) {
  final list = items.toList();
  list.sort((a, b) => compareMachineNames(name(a), name(b)));
  return list;
}
