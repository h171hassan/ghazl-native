import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/access.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../common/user_avatar.dart';

/// صلاحيات الصفحات لكل مستخدم — للمدير بس.
/// الافتراضي بييجي من الدور، والمدير بيزوّد أو يمنع صفحة بعينها (استثناء فردي).
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _members = const [];

  ApiClient get _api => ref.read(apiClientProvider);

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
      final raw = await _api.get('/members');
      final list = ((raw is Map ? raw['members'] : raw) as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((m) => (m['status'] ?? 'active') == 'active')
          .toList();
      list.sort((a, b) => (a['name'] ?? a['username'] ?? '').toString().compareTo((b['name'] ?? b['username'] ?? '').toString()));
      if (!mounted) return;
      setState(() {
        _members = list;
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

  void _snack(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: bad ? GhazlTheme.danger : GhazlTheme.navy,
    ));
  }

  Future<void> _openUser(Map<String, dynamic> m) async {
    final username = (m['username'] ?? '').toString();
    final name = (m['name'] ?? username).toString();
    if (username.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _UserPermissionsSheet(username: username, name: name, api: _api, onSaved: _snack),
    );
    // أي تعديل ممكن يغيّر صلاحياتي أنا كمان (نادر) — بنقرا /me تاني عشان
    // الواجهة تطابق السيرفر من غير إعادة تشغيل.
    await ref.read(sessionProvider.notifier).restore();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صلاحيات الصفحات')),
      backgroundColor: GhazlTheme.bg,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('تعذر تحميل المستخدمين', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                      const SizedBox(height: 10),
                      FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                    ]),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
                  children: [
                    GhazlCard(
                      child: Row(
                        children: [
                          const IconTile(icon: Icons.lock_outline, color: GhazlTheme.navy, size: 40),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'كل مستخدم بيشوف صفحات شغله بس. اختار مستخدم وحدد الصفحات اللي تظهر له — '
                              'أي صفحة مقفولة بتختفي من البرنامج خالص.',
                              style: TextStyle(fontSize: 11.5, height: 1.5, color: Theme.of(context).textTheme.bodySmall?.color),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: Text('مفيش مستخدمين')),
                      ),
                    for (final m in _members)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GhazlCard(
                          onTap: () => _openUser(m),
                          child: Row(
                            children: [
                              UserAvatar(
                                username: (m['username'] ?? '').toString(),
                                name: (m['name'] ?? '').toString(),
                                radius: 19,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text((m['name'] ?? m['username'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${roleAr[(m['role'] ?? '').toString()] ?? (m['role'] ?? '')} · ${(m['username'] ?? '').toString()}',
                                      style: const TextStyle(fontSize: 11, color: GhazlTheme.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_left, size: 18, color: GhazlTheme.muted),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

/// شيت مستخدم واحد: مفتاح لكل صفحة (ظاهر/مخفي) + الفرق عن افتراضي الدور.
class _UserPermissionsSheet extends StatefulWidget {
  const _UserPermissionsSheet({required this.username, required this.name, required this.api, required this.onSaved});
  final String username;
  final String name;
  final ApiClient api;
  final void Function(String, {bool bad}) onSaved;

  @override
  State<_UserPermissionsSheet> createState() => _UserPermissionsSheetState();
}

class _UserPermissionsSheetState extends State<_UserPermissionsSheet> {
  bool _loading = true;
  String? _error;
  String _role = '';
  Map<String, bool> _defaults = {};
  Map<String, bool> _overrides = {};
  bool _fromServer = false;
  String? _busyKey;
  String _diagGet = '';
  String _diagPut = '';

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
      final raw = await widget.api.get('/members/${widget.username}/permissions');
      final j = raw is Map ? raw : const {};
      final role = (j['role'] ?? '').toString();
      Map<String, bool> parse(dynamic v) {
        bool on(dynamic x) =>
            x == true || x == 'true' || x == 1 || x == 'allow' || x == 'allowed';
        if (v is Map) {
          return {for (final e in v.entries) e.key.toString(): on(e.value)};
        }
        if (v is List) return {for (final k in v) k.toString(): true};
        return {};
      }

      // بنقبل أكتر من شكل رد: defaults/overrides أو permissions/page_access.
      final defaults = parse(j['defaults'] ?? j['role_defaults'] ?? j['permissions']);
      final overrides = parse(j['overrides'] ?? j['page_access'] ?? j['exceptions']);
      if (!mounted) return;
      setState(() {
        _role = role;
        _defaults = defaults;
        _overrides = overrides;
        _fromServer = true;
        _loading = false;
        _diagGet = raw.toString();
      });
    } catch (e) {
      // السيرفر لسه مش مدعّم؟ بنعرض افتراضي الدور من التطبيق بدل شاشة فاضية.
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _fromServer = false;
      });
    }
  }

  bool _isAllowed(String key) {
    if (_overrides.containsKey(key)) return _overrides[key]!;
    if (_defaults.containsKey(key)) return _defaults[key]!;
    return false;
  }

  bool _isManagerOnly(String key) => pageSpec(key)?.managerOnly == true && _role != 'manager';

  Future<void> _toggle(String key, bool value) async {
    setState(() => _busyKey = key);
    final label = pageSpec(key)?.labelAr ?? key;
    try {
      final res = await widget.api.put(
        '/members/${widget.username}/permissions',
        body: {'page': key, 'allowed': value},
      );
      // مانفترضش إن الحفظ نجح: بنقرا الحقيقة من السيرفر تاني.
      final raw = await widget.api.get('/members/${widget.username}/permissions');
      final j = raw is Map ? raw : const {};
      Map<String, bool> parse(dynamic v) {
        bool on(dynamic x) =>
            x == true || x == 'true' || x == 1 || x == 'allow' || x == 'allowed';
        if (v is Map) {
          return {for (final e in v.entries) e.key.toString(): on(e.value)};
        }
        if (v is List) return {for (final k in v) k.toString(): true};
        return {};
      }

      final overrides = parse(j['overrides'] ?? j['page_access'] ?? j['exceptions']);
      final defaults = parse(j['defaults'] ?? j['role_defaults'] ?? j['permissions']);
      final applied = overrides.containsKey(key) ? overrides[key] == value : defaults[key] == value;
      if (!mounted) return;
      setState(() {
        _overrides = overrides;
        _defaults = defaults.isEmpty ? _defaults : defaults;
        _diagPut = 'PUT: $res\nGET: $j';
      });
      if (applied) {
        widget.onSaved(value ? 'اتفتحت: $label' : 'اتقفلت: $label');
      } else {
        widget.onSaved('السيرفر ما طبّقش التغيير على «$label» — راجع التشخيص', bad: true);
      }
    } on ApiException catch (e) {
      widget.onSaved('السيرفر رفض: ${e.message}', bad: true);
    } catch (e) {
      widget.onSaved('تعذر الحفظ: $e', bad: true);
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = roleAr[_role] ?? _role;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('الدور: $roleLabel · ${widget.username}',
                      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : !_fromServer
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Text('صلاحيات المستخدم مش متاحة من السيرفر لسه',
                                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Text('$_error', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                            const SizedBox(height: 10),
                            FilledButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                          ]),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 24),
                          children: [
                            for (final p in pageCatalog)
                              SwitchListTile(
                                dense: true,
                                value: _isAllowed(p.key),
                                onChanged: _isManagerOnly(p.key) || _busyKey != null
                                    ? null
                                    : (v) => _toggle(p.key, v),
                                title: Text(p.labelAr, style: const TextStyle(fontSize: 13)),
                                subtitle: Text(
                                  _isManagerOnly(p.key)
                                      ? 'للمدير فقط — مينفعش تتفك'
                                      : (_overrides.containsKey(p.key)
                                          ? 'مخصص (${_overrides[p.key]! ? 'مفتوح' : 'مقفول'}) — الافتراضي ${_defaults[p.key] == true ? 'مفتوح' : 'مقفول'}'
                                          : 'افتراضي الدور: ${_defaults[p.key] == true ? 'مفتوح' : 'مقفول'}'),
                                  style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted),
                                ),
                              ),
                            if (_diagGet.isNotEmpty || _diagPut.isNotEmpty)
                              ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                                title: const Text('تشخيص (للمراجعة مع السيرفر)',
                                    style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted)),
                                children: [
                                  if (_diagPut.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: SelectableText(_diagPut, style: const TextStyle(fontSize: 10)),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: SelectableText(_diagGet, style: const TextStyle(fontSize: 10)),
                                  ),
                                ],
                              ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
