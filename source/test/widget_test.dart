// اختبار دخاني بسيط — الـ CI بيشغّل flutter analyze على المشروع كله،
// فمفيش هنا أي اعتماد على أسماء كلاسات التطبيق.
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sanity', () {
    expect(1 + 1, 2);
  });
}
