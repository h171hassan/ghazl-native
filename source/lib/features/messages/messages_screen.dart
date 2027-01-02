import 'dart:async';

import 'dart:typed_data';

import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api_cache.dart';
import '../../core/api_client.dart';
import '../../core/push_service.dart';
import '../../core/session.dart';
import '../../core/unread.dart';
import '../../data/models/ops.dart';
import '../common/user_avatar.dart';
import 'call_controller.dart';
import '../../core/time_fmt.dart';
import '../../app/ui.dart';

/// الرسايل: قائمة المحادثات، والشاشة الداخلية للمحادثة.
class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  late Future<List<Conversation>> _future;

  @override
  void initState() {
    super.initState();
    _loadHidden();
    _future = _load();
  }

  Future<List<Conversation>> _load() async {
    // كاش الأول عشان القايمة تظهر فورًا، وبعدين تحديث من الشبكة.
    final cached = await ApiCache.read('conv');
    if (cached != null) {
      final list = cached is Map ? cached['conversations'] : cached;
      final parsed = (list as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .toList();
      if (parsed.isNotEmpty) {
        // تحديث صامت في الخلفية بعد ما القايمة تظهر.
        Future<void>(() async {
          try {
            final raw = await ref.read(apiClientProvider).get('/conv');
            await ApiCache.write('conv', raw);
            if (mounted) setState(() => _future = _loadFromNetwork());
          } catch (_) {}
        });
        return parsed;
      }
    }
    return _loadFromNetwork();
  }

  Future<List<Conversation>> _loadFromNetwork() async {
    final raw = await ref.read(apiClientProvider).get('/conv');
    await ApiCache.write('conv', raw);
    final list = raw is Map ? raw['conversations'] : raw;
    return (list as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Conversation.fromJson)
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  /// محادثات مخفية عند المستخدم ده بس (مش بتتحذف للطرف التاني).
  Set<String> _hidden = <String>{};

  Future<void> _loadHidden() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final list = sp.getStringList('hidden_convs') ?? const <String>[];
      if (mounted) setState(() => _hidden = list.toSet());
    } catch (_) {}
  }

  Future<void> _hideConv(Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المحادثة'),
        content: const Text('هتختفي من قائمتك انت بس — الرسايل هتفضل موجودة للطرف التاني.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف من عندي')),
        ],
      ),
    );
    if (ok != true) return;
    // السيرفر بيخفيها عند المستخدم ده بس، وبيرجّعها لو وصلت رسالة جديدة.
    setState(() => _hidden = {..._hidden, c.id});
    try {
      await ref.read(apiClientProvider).post('/conv/hide', body: {'id': c.id});
    } catch (e) {
      if (!mounted) return;
      setState(() => _hidden = {..._hidden}..remove(c.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحذف: $e')));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتشالت من قائمتك — هترجع لو وصلت رسالة جديدة')));
  }

  /// محادثة جديدة: فردية أو مجموعة — POST /conv {kind, title, members}.
  Future<void> _newChat() async {
    List<Map<String, dynamic>> people = const [];
    String? why;
    try {
      final raw = await ref.read(apiClientProvider).get('/members');
      final list = raw is Map ? (raw['members'] ?? raw['users'] ?? raw['rows']) : raw;
      people = (list as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    } on ApiException catch (e) {
      why = e.isUnauthorized ? 'صلاحيتك مابتسمحش بجلب الزمايل' : e.message;
    } catch (e) {
      why = '$e';
    }
    // fallback: /directory متاح لكل الأعضاء (اسم + دور) — القايمة تظهر على طول.
    if (people.isEmpty) {
      try {
        final raw = await ref.read(apiClientProvider).get('/directory');
        final list = raw is Map ? (raw['members'] ?? raw['users'] ?? raw['rows'] ?? raw['directory']) : raw;
        people = (list as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      } catch (_) {}
    }
    if (!mounted) return;
    final myName = ref.read(sessionProvider).value?.username ?? '';
    people = people.where((m) {
      final u = '${m['username'] ?? m['user'] ?? ''}';
      return u.isNotEmpty && u != myName;
    }).toList();
    if (people.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text(why == null
              ? 'مفيش زمايل متاحين — كلّم المدير يضيفك للشركة'
              : 'مش قادر أجيب قايمة الزمايل ($why) — كلّم المدير'),
        ),
      );
      return;
    }
    String kind = 'dm';
    final picked = <String>{};
    final title = TextEditingController();
    String? err;
    bool busy = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> submit() async {
            if (picked.isEmpty) {
              setSheet(() => err = kind == 'dm' ? 'اختار زميل واحد' : 'اختار أعضاء المجموعة');
              return;
            }
            if (kind == 'dm' && picked.length != 1) {
              setSheet(() => err = 'المحادثة الفردية بزميل واحد بس');
              return;
            }
            if (kind == 'group' && title.text.trim().length < 2) {
              setSheet(() => err = 'اكتب اسم المجموعة');
              return;
            }
            setSheet(() {
              busy = true;
              err = null;
            });
            try {
              final res = await ref.read(apiClientProvider).post('/conv', body: {
                'kind': kind,
                'title': kind == 'group' ? title.text.trim() : '',
                'members': picked.toList(),
              });
              final id = '${(res is Map ? (res['id'] ?? (res['conversation'] is Map ? res['conversation']['id'] : null)) : null) ?? ''}';
              if (!mounted) return;
              closeDialog(ctx);
              if (id.isEmpty) {
                _reload();
                return;
              }
              await context.push('/messages/$id');
              if (mounted) _reload();
            } catch (e) {
              setSheet(() {
                busy = false;
                err = '$e';
              });
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('محادثة جديدة',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'dm', label: Text('فردية'), icon: Icon(Icons.person_outline, size: 16)),
                      ButtonSegment(value: 'group', label: Text('مجموعة'), icon: Icon(Icons.groups_outlined, size: 16)),
                    ],
                    selected: {kind},
                    onSelectionChanged: (v) => setSheet(() {
                      kind = v.first;
                      picked.clear();
                      err = null;
                    }),
                  ),
                  if (kind == 'group') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: title,
                      decoration: const InputDecoration(labelText: 'اسم المجموعة'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in people)
                          CheckboxListTile(
                            dense: true,
                            value: picked.contains('${m['username'] ?? m['user']}'),
                            title: Text(
                              '${m['name'] ?? m['full_name'] ?? m['username'] ?? m['user']}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text('${m['role'] ?? ''}',
                                style: const TextStyle(fontSize: 10.5, color: GhazlTheme.muted)),
                            onChanged: (on) => setSheet(() {
                              final u = '${m['username'] ?? m['user']}';
                              if (on == true) {
                                if (kind == 'dm') picked.clear();
                                picked.add(u);
                              } else {
                                picked.remove(u);
                              }
                              err = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(err!, style: const TextStyle(color: GhazlTheme.danger, fontSize: 12)),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy ? null : submit,
                    child: Text(busy ? 'جاري الإنشاء…' : 'إنشاء المحادثة'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    title.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرسايل'),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _newChat,
          ),
        ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: FutureBuilder<List<Conversation>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _reload, child: const Text('جرّب تاني')),
                  ],
                ),
              ),
            );
          }
          final rows = (snap.data ?? const <Conversation>[])
              .where((c) => !_hidden.contains(c.id))
              .toList();
          if (rows.isEmpty) return const Center(child: Text('مفيش محادثات'));
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final c = rows[i];
                return Card(
                  child: ListTile(
                    onLongPress: () => _hideConv(c),
                    leading: CircleAvatar(
                      backgroundColor: GhazlTheme.navy.withValues(alpha: 0.12),
                      child: Icon(
                        c.kind == 'group' ? Icons.groups_outlined : Icons.person_outline,
                        color: GhazlTheme.navy,
                      ),
                    ),
                    title: Text(c.displayName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      c.lastBody.isEmpty ? '—' : c.lastBody,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: GhazlTheme.muted),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(c.lastAt, style: const TextStyle(fontSize: 10, color: GhazlTheme.muted)),
                        if (c.unread > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: GhazlTheme.navy,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('${c.unread}',
                                style: const TextStyle(fontSize: 10, color: Colors.white)),
                          ),
                      ],
                    ),
                    onTap: () async {
                      await context.push('/messages/${c.id}');
                      if (mounted) _reload();
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<ChatMessage> _messages = const [];
  String _title = '';
  String _presence = '';
  bool _loading = true;
  String? _error;
  bool _sending = false;
  Timer? _poll;
  final Set<String> _selected = {};
  static const _hiddenKey = 'hidden_msgs';
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  String? _recPath;

  @override
  void initState() {
    super.initState();
    _load();
    // تقليل الاستهلاك: كل ٦٠ ثانية بدل ١٥، والمصدر الأساسي للتحديث بقى الإشعار (FCM).
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _recTimer?.cancel();
    _recorder.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final raw = await ref.read(apiClientProvider).get('/conv/messages', query: {'id': widget.id});
      final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      final list = (map['messages'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
      final hidden = await _hiddenIds();
      if (!mounted) return;
      // الاسم الظاهر: عنوان المجموعة، وللمحادثة الفردية اسم الطرف التاني.
      final members = (map['members'] as List? ?? const []).whereType<Map>().toList();
      final myUser = ref.read(sessionProvider).value?.username ?? '';
      Map? peer;
      for (final m in members) {
        if ('${m['username'] ?? ''}' != myUser) {
          peer = m;
          break;
        }
      }
      final rawTitle = (map['title'] ?? '').toString();
      final peerName = '${peer?['name'] ?? peer?['username'] ?? ''}'.trim();
      final online = peer?['online'] == true;
      final lastSeen = '${peer?['last_seen'] ?? ''}';
      final presence = peer == null
          ? ''
          : (online ? 'متصل الآن' : (lastSeen.isEmpty ? '' : 'آخر ظهور ${_agoLabel(lastSeen)}'));
      if (!mounted) return;
      setState(() {
        _messages = list.where((m) => !hidden.contains(m.id)).toList();
        _title = rawTitle.isNotEmpty ? rawTitle : peerName;
        _presence = presence;
        _loading = false;
        _error = null;
      });
      try {
        await ref.read(apiClientProvider).post('/conv/read', body: {'id': widget.id});
        // بعد ما المحادثة اتقريت، حدّث شارة العدد.
        unawaited(ref.read(unreadProvider.notifier).refresh());
        // المستخدم فتح المحادثة: امسح إشعارات الرسايل والبادج.
        unawaited(clearMessageNotifications());
      } catch (_) {}
      if (!silent && _scroll.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  /// «آخر ظهور» بصيغة مقروءة من وقت ISO.
  String _agoLabel(String iso) => fmtAgo(iso);

  Future<Set<String>> _hiddenIds() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('${_hiddenKey}_${widget.id}');
      if (raw == null || raw.isEmpty) return <String>{};
      return raw.split(',').where((e) => e.isNotEmpty).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// مسح الرسايل عند المستخدم ده بس (السيرفر بيحفظ cleared_before).
  Future<void> _clearMyCopy() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مسح الرسايل عندي'),
        content: const Text('الرسايل هتختفي من عندك انت بس — الطرف التاني هيفضل شايفها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('امسح عندي')),
        ],
      ),
    );
    if (ok != true) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(apiClientProvider).post('/conv/clear', body: {'id': widget.id});
      await clearMessageNotifications();
      if (!mounted) return;
      await _load(silent: true);
      messenger.showSnackBar(const SnackBar(content: Text('اتمسحت من عندك — لسه موجودة للطرف التاني')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر المسح: $e')));
    }
  }

  Future<void> _hideForMe(Set<String> ids) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final cur = await _hiddenIds();
      cur.addAll(ids);
      await sp.setString('${_hiddenKey}_${widget.id}', cur.join(','));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _messages = _messages.where((m) => !ids.contains(m.id)).toList();
      _selected.clear();
    });
  }

  /// حذف للطرفين — محتاج مسار السيرفر /conv/delete.
  Future<void> _deleteForAll(Set<String> ids) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(apiClientProvider).post('/conv/delete', body: {
        'id': widget.id,
        'message_ids': ids.toList(),
        'scope': 'all',
      });
      if (!mounted) return;
      setState(() => _selected.clear());
      await _load(silent: true);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('الحذف للطرفين مش متاح على السيرفر دلوقتي')));
    }
  }

  /// إعادة توجيه: بنعيد إرسال نفس المحتوى لمحادثة تانية.
  Future<void> _forward(Set<String> ids) async {
    final msgs = _messages.where((m) => ids.contains(m.id)).toList();
    if (msgs.isEmpty) return;
    List<Map<String, dynamic>> convs = const [];
    try {
      final raw = await ref.read(apiClientProvider).get('/conv');
      final list = raw is Map ? raw['conversations'] : raw;
      convs = (list as List? ?? const []).whereType<Map<String, dynamic>>().toList();
    } catch (_) {}
    if (!mounted) return;
    final target = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('إعادة التوجيه إلى', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ),
            for (final c2 in convs)
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text((c2['title'] ?? 'محادثة').toString(),
                    style: const TextStyle(fontSize: 13)),
                onTap: () => Navigator.pop(c, (c2['id'] ?? '').toString()),
              ),
          ],
        ),
      ),
    );
    if (target == null || target.isEmpty) return;
    final api = ref.read(apiClientProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      for (final m in msgs) {
        final kind = m.kind == 'text' ? 'text' : m.kind;
        await api.post('/conv/send', body: {
          'id': target,
          'kind': kind,
          'body': m.body,
          if ((m.mediaKey ?? '').isNotEmpty) 'media_key': m.mediaKey,
        });
      }
      if (!mounted) return;
      setState(() => _selected.clear());
      messenger.showSnackBar(const SnackBar(content: Text('اتحوّلت الرسائل')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر التحويل: $e')));
    }
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(apiClientProvider).post('/conv/send', body: {'id': widget.id, 'body': text, 'kind': 'text'});
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendImage() async {
    if (_sending) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (picked == null) return;
    setState(() => _sending = true);
    try {
      final bytes = await picked.readAsBytes();
      final up = await ref.read(apiClientProvider).postBinary(
            '/media/upload',
            query: {'kind': 'image', 'name': picked.name},
            bytes: bytes,
            contentType: picked.mimeType ?? 'image/jpeg',
          );
      final key = (up is Map ? up['key'] : null)?.toString() ?? '';
      if (key.isEmpty) throw ApiException(message: 'تعذر رفع الصورة');
      await ref.read(apiClientProvider).post('/conv/send', body: {'id': widget.id, 'kind': 'image', 'media_key': key});
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// إرسال ملف من الجهاز: اختيار الملف ثم رفع على /media/upload ورسالة kind=file.
  Future<void> _sendFile() async {
    if (_sending) return;
    final XFile? picked;
    try {
      picked = await openFile();
    } catch (e) {
      _snack('تعذر فتح مستعرض الملفات: $e');
      return;
    }
    if (picked == null) return;
    setState(() => _sending = true);
    try {
      final bytes = await picked.readAsBytes();
      final name = picked.name;
      final up = await ref.read(apiClientProvider).postBinary(
            '/media/upload',
            query: {'kind': 'file', 'name': name},
            bytes: bytes,
            contentType: picked.mimeType ?? 'application/octet-stream',
          );
      final key = (up is Map ? up['key'] : null)?.toString() ?? '';
      if (key.isEmpty) throw ApiException(message: 'تعذر رفع الملف');
      await ref.read(apiClientProvider).post('/conv/send', body: {
        'id': widget.id,
        'kind': 'file',
        'media_key': key,
        'body': name,
      });
      await _load();
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('تعذر رفع الملف: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// تسجيل صوتي: يبدأ/يقف، وبعد الوقوف يرفع الملف ويبعته kind=voice.
  Future<void> _toggleRecord() async {
    if (_sending) return;
    if (!_recording) {
      try {
        if (!await _recorder.hasPermission()) {
          _snack('محتاج إذن الميكروفون من إعدادات الجهاز');
          return;
        }
        final dir = await getTemporaryDirectory();
        _recPath = '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: _recPath!);
        if (!mounted) return;
        setState(() {
          _recording = true;
          _recSeconds = 0;
        });
        _recTimer?.cancel();
        _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _recSeconds++);
        });
      } catch (e) {
        _snack('تعذر بدء التسجيل: $e');
      }
      return;
    }

    _recTimer?.cancel();
    setState(() => _recording = false);
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    path ??= _recPath;
    if (path == null) return;
    setState(() => _sending = true);
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.length < 1200) {
        _snack('التسجيل قصير جدًا');
        return;
      }
      final up = await ref.read(apiClientProvider).postBinary(
            '/media/upload',
            query: {'kind': 'voice', 'name': 'voice.m4a'},
            bytes: bytes,
            contentType: 'audio/mp4',
          );
      final key = (up is Map ? up['key'] : null)?.toString() ?? '';
      if (key.isEmpty) throw ApiException(message: 'تعذر رفع التسجيل');
      await ref.read(apiClientProvider).post('/conv/send', body: {
        'id': widget.id,
        'kind': 'voice',
        'media_key': key,
        'body': '',
      });
      await _load();
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('تعذر رفع التسجيل: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attachMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('صورة'),
              onTap: () => Navigator.pop(c, 'image'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('ملف'),
              onTap: () => Navigator.pop(c, 'file'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (choice == 'image') {
      await _sendImage();
    } else if (choice == 'file') {
      await _sendFile();
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _zoom(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(8),
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 5,
              boundaryMargin: const EdgeInsets.all(20),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                onPressed: () => Navigator.pop(c),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(
        leading: _selected.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _selected.clear()),
              ),
        title: _selected.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_title.isEmpty ? 'محادثة' : _title, style: const TextStyle(fontSize: 16)),
                  if (_presence.isNotEmpty)
                    Text(_presence,
                        style: TextStyle(
                          fontSize: 11,
                          color: _presence == 'متصل الآن' ? const Color(0xFF2E7D32) : Colors.grey,
                        )),
                ],
              )
            : Text('${_selected.length} محددة'),
        actions: _selected.isEmpty
            ? [
                IconButton(
                  tooltip: 'مكالمة صوتية',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () {
                    // الشاشة تفتح فورًا (الحالة بتتظبط قبل أول await)، والاتصال
                    // يبدأ بعدها — مش نستنى الشبكة الأول.
                    unawaited(ref.read(callControllerProvider.notifier).startOutgoing(widget.id, _title));
                    context.push('/call');
                  },
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات',
                  onSelected: (v) {
                    if (v == 'clear') _clearMyCopy();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'clear', child: Text('مسح الرسايل عندي')),
                  ],
                ),
              ]
            : [
                IconButton(
                  tooltip: 'إعادة توجيه',
                  icon: const Icon(Icons.forward),
                  onPressed: () => _forward(_selected),
                ),
                IconButton(
                  tooltip: 'حذف لدي فقط',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _hideForMe(_selected),
                ),
                IconButton(
                  tooltip: 'حذف للطرفين',
                  icon: const Icon(Icons.delete_forever),
                  onPressed: () => _deleteForAll(_selected),
                ),
              ],
      ),
      backgroundColor: GhazlTheme.bg,
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: GhazlTheme.danger)),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(12),
                        itemCount: _messages.length,
                        itemBuilder: (context, i) {
                          final m = _messages[i];
                          final mine = m.sender == me?.username;
                          final picked = _selected.contains(m.id);
                          return Align(
                            alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                            child: GestureDetector(
                              onLongPress: () => setState(() => _selected.add(m.id)),
                              onTap: _selected.isEmpty
                                  ? null
                                  : () => setState(() {
                                        if (picked) {
                                          _selected.remove(m.id);
                                        } else {
                                          _selected.add(m.id);
                                        }
                                      }),
                              child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              constraints: const BoxConstraints(maxWidth: 280),
                              decoration: BoxDecoration(
                                color: mine ? GhazlTheme.navy : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: GhazlTheme.line),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!mine)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        UserAvatar(username: m.sender, name: m.senderName, radius: 8),
                                        const SizedBox(width: 4),
                                        Text(m.senderName,
                                            style: const TextStyle(fontSize: 10, color: GhazlTheme.muted)),
                                      ],
                                    ),
                                  if (m.kind == 'image' && (m.mediaKey ?? '').isNotEmpty)
                                    _ChatImage(api: ref.read(apiClientProvider), mediaKey: m.mediaKey!, onTap: _zoom)
                                  else if ((m.kind == 'voice' || m.kind == 'audio') && (m.mediaKey ?? '').isNotEmpty)
                                    _VoiceBubble(api: ref.read(apiClientProvider), mediaKey: m.mediaKey!, mine: mine)
                                  else if (m.kind == 'file' && (m.mediaKey ?? '').isNotEmpty)
                                    _FileBubble(
                                      api: ref.read(apiClientProvider),
                                      mediaKey: m.mediaKey!,
                                      name: m.body.isEmpty ? 'ملف' : m.body,
                                      mine: mine,
                                    )
                                  else
                                    Text(
                                      m.kind == 'text' ? m.body : '[${m.kind}] ${m.body}',
                                      style: TextStyle(fontSize: 12.5, color: mine ? Colors.white : GhazlTheme.ink),
                                    ),
                                  const SizedBox(height: 2),
                                  Text(m.timeLabel,
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: mine ? Colors.white70 : GhazlTheme.muted,
                                      )),
                                ],
                              ),
                            ),
                            ),
                          );
                        },
                      ),
          ),
          if (_recording)
            Container(
              color: GhazlTheme.danger.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.fiber_manual_record, size: 12, color: GhazlTheme.danger),
                  const SizedBox(width: 6),
                  Text('جاري التسجيل  ${_recSeconds ~/ 60}:${(_recSeconds % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 12, color: GhazlTheme.danger, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'إرفاق',
                    onPressed: _sending ? null : _attachMenu,
                    icon: const Icon(Icons.attach_file),
                  ),
                  IconButton(
                    tooltip: _recording ? 'إيقاف التسجيل' : 'تسجيل صوتي',
                    onPressed: _sending ? null : _toggleRecord,
                    icon: Icon(
                      _recording ? Icons.stop_circle : Icons.mic_none,
                      color: _recording ? GhazlTheme.danger : null,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالة',
                        isDense: true,
                        filled: true,
                        fillColor: GhazlTheme.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: const BorderSide(color: GhazlTheme.line),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: GhazlTheme.navy),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send, size: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// صورة داخل الرسالة: بتحمّل البايتس من السيرفر وتفتح بالزوم لما تتضغط.
class _ChatImage extends StatefulWidget {
  const _ChatImage({required this.api, required this.mediaKey, required this.onTap});
  final ApiClient api;
  final String mediaKey;
  final void Function(Uint8List bytes) onTap;

  @override
  State<_ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<_ChatImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await widget.api.getBytes('/media/get', query: {'key': widget.mediaKey});
      if (mounted) setState(() => _bytes = Uint8List.fromList(b));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const Text('[صورة غير متاحة]', style: TextStyle(fontSize: 11.5));
    if (_bytes == null) {
      return const SizedBox(width: 120, height: 80, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    return GestureDetector(
      onTap: () => widget.onTap(_bytes!),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(_bytes!, width: 180, fit: BoxFit.cover),
      ),
    );
  }
}


/// رسالة صوتية: تنزيل البايتس مرة واحدة ثم تشغيل/إيقاف محلي.
class _VoiceBubble extends StatefulWidget {
  const _VoiceBubble({required this.api, required this.mediaKey, required this.mine});
  final ApiClient api;
  final String mediaKey;
  final bool mine;

  @override
  State<_VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<_VoiceBubble> {
  final AudioPlayer _player = AudioPlayer();
  bool _busy = false;
  bool _playing = false;
  String? _path;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy) return;
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_path == null) {
        final bytes = await widget.api.getBytes('/media/get', query: {'key': widget.mediaKey});
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/voice-${widget.mediaKey.hashCode}.m4a');
        await f.writeAsBytes(bytes);
        _path = f.path;
      }
      await _player.play(DeviceFileSource(_path!));
      if (mounted) setState(() => _playing = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تشغيل التسجيل')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : GhazlTheme.navy;
    return InkWell(
      onTap: _toggle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_busy)
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
          else
            Icon(_playing ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 26, color: fg),
          const SizedBox(width: 6),
          Text('رسالة صوتية', style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// مرفق ملف: تنزيل ثم مشاركة/فتح بالبرامج المتاحة على الجهاز.
class _FileBubble extends StatefulWidget {
  const _FileBubble({required this.api, required this.mediaKey, required this.name, required this.mine});
  final ApiClient api;
  final String mediaKey;
  final String name;
  final bool mine;

  @override
  State<_FileBubble> createState() => _FileBubbleState();
}

class _FileBubbleState extends State<_FileBubble> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await widget.api.getBytes('/media/get', query: {'key': widget.mediaKey});
      final dir = await getTemporaryDirectory();
      final safe = widget.name.replaceAll(RegExp(r'[^\w\u0600-\u06FF.\-]'), '_');
      final f = File('${dir.path}/$safe');
      await f.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: widget.name));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح الملف')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : GhazlTheme.navy;
    return InkWell(
      onTap: _open,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_busy)
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
          else
            Icon(Icons.insert_drive_file_outlined, size: 22, color: fg),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 170),
            child: Text(widget.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
