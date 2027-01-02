import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';

/// المساعد الذكي: أسئلة على أرقام المصنع (السيرفر بيرد من بيانات الشركة فقط).
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _q = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, String>> _msgs = [];
  bool _busy = false;

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final q = _q.text.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _msgs.add({'role': 'user', 'text': q});
      _busy = true;
    });
    _q.clear();
    _jump();
    try {
      final raw = await ref.read(apiClientProvider).post('/ai/chat', body: {'q': q});
      final m = raw is Map ? raw : <String, dynamic>{};
      final answer = (m['answer'] ?? m['reply'] ?? m['text'] ?? '').toString();
      final report = m['facts'];
      setState(() {
        _msgs.add({
          'role': 'bot',
          'text': answer.isEmpty ? 'مفيش رد من المساعد.' : answer,
          if (report is String && report.isNotEmpty) 'report': report,
        });
      });
    } on ApiException catch (e) {
      setState(() => _msgs.add({'role': 'bot', 'text': e.message}));
    } finally {
      if (mounted) setState(() => _busy = false);
      _jump();
    }
  }

  void _jump() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 80, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GhazlTheme.bg,
      appBar: AppBar(title: const Text('المساعد الذكي')),
      body: Column(
        children: [
          Expanded(
            child: _msgs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Text(
                        'اسأل عن أرقام المصنع: الماكينات، الصيانات المستحقة، أوامر الشغل، المخزون، وتقارير الورديات.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: GhazlTheme.muted),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _msgs.length,
                    itemBuilder: (context, i) {
                      final m = _msgs[i];
                      final mine = m['role'] == 'user';
                      return Align(
                        alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: mine ? GhazlTheme.navy : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: mine ? null : Border.all(color: GhazlTheme.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m['text'] ?? '',
                                style: TextStyle(fontSize: 12.5, height: 1.45, color: mine ? Colors.white : GhazlTheme.ink),
                              ),
                              if (m['report'] != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: GhazlTheme.bg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(m['report']!, style: const TextStyle(fontSize: 11, height: 1.5)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _q,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: 'اكتب سؤالك…'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : _send,
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send, size: 18),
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
