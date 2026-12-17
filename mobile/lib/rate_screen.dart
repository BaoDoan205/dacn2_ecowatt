import 'package:flutter/material.dart';

import 'api.dart';

/// Chuẩn hoá đơn giá người dùng nhập theo cách ghi Việt Nam.
///
/// `3.000` → `3000`, `3,5` → `3.5`, `3.000,5` và `3,000.5` → `3000.5`.
/// Trả về `null` nếu chuỗi không phải số hợp lệ.
String? normalizeVndInput(String input) {
  final raw = input.trim().replaceAll(RegExp(r'[\s\u00A0]'), '');
  if (raw.isEmpty) return null;

  // 3.000 · 3.000,5 (dấu chấm ngăn nghìn, dấu phẩy thập phân)
  final vi = RegExp(r'^(\d{1,3}(?:\.\d{3})*)(?:,(\d{1,2}))?$').firstMatch(raw);
  if (vi != null && (vi[2] != null || raw.contains('.'))) {
    return _joinNumber(vi[1]!.replaceAll('.', ''), vi[2]);
  }

  // 3,000 · 3,000.5 (dấu phẩy ngăn nghìn, dấu chấm thập phân)
  final en = RegExp(r'^(\d{1,3}(?:,\d{3})*)(?:\.(\d{1,2}))?$').firstMatch(raw);
  if (en != null && (en[2] != null || raw.contains(','))) {
    return _joinNumber(en[1]!.replaceAll(',', ''), en[2]);
  }

  // 3,5 · 3.5 · 0,05 (chỉ có phần thập phân)
  final decimal = RegExp(r'^(\d+)[.,](\d{1,2})$').firstMatch(raw);
  if (decimal != null) return '${decimal[1]}.${decimal[2]}';

  // 2500 (số nguyên)
  if (RegExp(r'^\d+$').hasMatch(raw)) return raw;

  return null;
}

String _joinNumber(String whole, String? fraction) =>
    fraction == null ? whole : '$whole.$fraction';

class RateScreen extends StatefulWidget {
  const RateScreen({super.key, required this.api});

  final Api api;

  @override
  State<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends State<RateScreen> {
  final rate = TextEditingController();
  late Future<void> initial = load();
  bool saving = false;

  Future<void> load() async {
    final data = await widget.api.request('settings/rate') as Map;
    if (mounted) rate.text = (data['rate_vnd'] as String?) ?? '';
  }

  Future<void> save() async {
    if (saving) return;
    final value = normalizeVndInput(rate.text);
    if (rate.text.trim().isNotEmpty && value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đơn giá chưa hợp lệ. Ví dụ: 3.000 hoặc 3.500,5'),
        ),
      );
      return;
    }
    setState(() => saving = true);
    try {
      await widget.api.request(
        'settings/rate',
        method: 'PUT',
        data: {'rate_vnd': value},
      );
      if (mounted) Navigator.pop(context, value != null);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
        setState(() => saving = false);
      }
    }
  }

  @override
  void dispose() {
    rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đơn giá tham khảo')),
    body: FutureBuilder(
      future: initial,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                initial = load();
              }),
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: rate,
              enabled: !saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Đơn giá',
                suffixText: 'đ/kWh',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Dùng một đơn giá do bạn nhập để ước tính chi phí. Để trống nếu chưa muốn tính chi phí.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: saving ? null : save,
              child: const Text('Lưu đơn giá'),
            ),
          ],
        );
      },
    ),
  );
}
