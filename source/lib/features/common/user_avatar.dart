import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';

/// صورة المستخدم من السيرفر (`/users/avatar?u=`)، وبنتحول لحروف الاسم لو مفيش صورة.
/// الكاش في الذاكرة عشان القوائم ما تعملش طلب لكل عنصر في كل بناء.
class UserAvatar extends ConsumerStatefulWidget {
  const UserAvatar({super.key, required this.username, this.name = '', this.radius = 16});
  final String username;
  final String name;
  final double radius;

  static final Map<String, Uint8List?> _cache = {};

  @override
  ConsumerState<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends ConsumerState<UserAvatar> {
  Uint8List? _bytes;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _bytes = UserAvatar._cache[widget.username];
    _load();
  }

  Future<void> _load() async {
    if (_asked || widget.username.isEmpty) return;
    _asked = true;
    if (UserAvatar._cache.containsKey(widget.username)) return;
    try {
      final api = ref.read(apiClientProvider);
      final bytes = await api.getBytes('/users/avatar', query: {'u': widget.username});
      final data = bytes.isEmpty ? null : Uint8List.fromList(bytes);
      UserAvatar._cache[widget.username] = data;
      if (mounted) setState(() => _bytes = data);
    } catch (_) {
      UserAvatar._cache[widget.username] = null;
    }
  }

  String get _initials {
    final s = (widget.name.isNotEmpty ? widget.name : widget.username).trim();
    if (s.isEmpty) return '؟';
    final parts = s.split(RegExp(r'\s+')).take(2);
    return parts.map((p) => p.substring(0, 1)).join();
  }

  @override
  Widget build(BuildContext context) {
    final b = _bytes;
    if (b != null) {
      return CircleAvatar(radius: widget.radius, backgroundImage: MemoryImage(b));
    }
    return CircleAvatar(
      radius: widget.radius,
      child: Text(_initials, style: TextStyle(fontSize: widget.radius * 0.8)),
    );
  }
}
