import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// سجل المراجعة: كل حركة على بيانات الشركة (للمدير).
class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final q = _q.text.trim();
    final api = ref.read(apiClientProvider);
    final me = ref.read(sessionProvider).value;
    // المدير: مسار المالك بيرجّع نفس الحركات بشكل {rows, total} — ولو مش متاح
    // بنرجع للمسار العادي /audit.
    if (me != null && me.isManager && me.companyId.isNotEmpty) {
      try {
        final raw = await api.get('/owner/audit', query: {
          if (q.isNotEmpty) 'q': q,
        });
        final rows = raw is Map ? raw['rows'] : raw;
        return (rows as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      } on ApiException {
        // fallback تحت
      }
    }
    final raw = await api.get('/audit', query: q.isEmpty ? null : {'q': q});
    return (raw as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  }

  void _search() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(
        title: const Text('سجل المراجعة'),
        actions: [IconButton(onPressed: _search, icon: const Icon(Icons.refresh))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, size: 20),
                hintText: 'ابحث في الحركات أو الأسماء…',
                suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.arrow_forward, size: 18)),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                    ),
                  );
                }
                final rows = snap.data ?? const <Map<String, dynamic>>[];
                if (rows.isEmpty) return const Center(child: Text('مفيش حركات مسجلة'));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final r = rows[i];
                    return Card(
                      child: ListTile(
                        dense: true,
                        title: Text((r['action'] ?? '').toString(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          [
                            if ((r['detail'] ?? '').toString().isNotEmpty) r['detail'].toString(),
                            (r['user_name'] ?? '').toString(),
                            (r['at'] ?? '').toString().replaceAll('T', ' ').split('.').first,
                          ].join(' · '),
                          style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
