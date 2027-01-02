import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../app/theme.dart';
import '../../core/natural_sort.dart';
import '../../app/ui.dart';
import '../../core/session.dart';
import '../../data/models/machine.dart';

/// ملصقات QR للماكينات: كل ماكينة بملصق يحمل معرّفها، يتطبع ويتلزق على الماكينة.
class QrLabelsScreen extends ConsumerStatefulWidget {
  const QrLabelsScreen({super.key});

  @override
  ConsumerState<QrLabelsScreen> createState() => _QrLabelsScreenState();
}

class _QrLabelsScreenState extends ConsumerState<QrLabelsScreen> {
  late Future<List<Machine>> _f = _load();
  Machine? _selected;

  Future<List<Machine>> _load() async {
    final raw = await ref.read(apiClientProvider).get('/machines');
    final list = raw is List ? raw : const [];
    return list.whereType<Map<String, dynamic>>().map(Machine.fromJson).toList()..sort((a, b) => compareMachineNames(a.name, b.name));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ملصقات QR')),
      backgroundColor: GhazlTheme.bg,
      body: FutureBuilder<List<Machine>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}', style: const TextStyle(color: GhazlTheme.danger)));
          }
          final machines = snap.data ?? const <Machine>[];
          final sel = _selected ?? (machines.isNotEmpty ? machines.first : null);
          if (machines.isEmpty) {
            return const Center(child: Text('لا ماكينات مسجلة', style: TextStyle(fontSize: 13)));
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              GhazlCard(
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      value: sel?.id,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الماكينة'),
                      items: [
                        for (final m in machines)
                          DropdownMenuItem(value: m.id, child: Text(m.name, style: const TextStyle(fontSize: 13))),
                      ],
                      onChanged: (v) => setState(
                          () => _selected = machines.firstWhere((m) => m.id == v, orElse: () => machines.first)),
                    ),
                    const SizedBox(height: 14),
                    if (sel != null) ...[
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(10),
                        child: QrImageView(data: sel.id, size: 220),
                      ),
                      const SizedBox(height: 10),
                      Text(sel.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      Text('${sel.type} · ${sel.id}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 11, color: GhazlTheme.muted)),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final dir = await getTemporaryDirectory();
                          final f = File('${dir.path}/qr-${sel.id}.txt');
                          await f.writeAsString('${sel.name}\t${sel.id}');
                          await SharePlus.instance
                              .share(ShareParams(files: [XFile(f.path)], text: 'ملصق ${sel.name}'));
                        },
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('مشاركة بيانات الملصق'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'الملصق بيحمل معرّف الماكينة، وبيتقرأ من شاشة المسح في البرنامج.',
                style: TextStyle(fontSize: 11.5, color: GhazlTheme.muted, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }
}
