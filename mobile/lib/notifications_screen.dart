import 'package:flutter/material.dart';

import 'api.dart';
import 'bills_screen.dart';
import 'budget_screen.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.api});

  final Api api;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<Map<String, dynamic>> inbox = load();
  bool busy = false;

  Future<Map<String, dynamic>> load() async =>
      await widget.api.request('notifications') as Map<String, dynamic>;

  void reload() => setState(() {
    inbox = load();
  });

  Future<void> update(String path, String method, {Object? data}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.api.request(path, method: method, data: data);
      if (mounted) reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openRelated(bool bill) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            bill ? BillsScreen(api: widget.api) : BudgetScreen(api: widget.api),
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thông báo')),
    body: FutureBuilder(
      future: inbox,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: reload,
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            ),
          );
        }
        final data = snapshot.data!;
        final preferences = data['preferences'] as Map<String, dynamic>;
        final items = (data['items'] as List).cast<Map<String, dynamic>>();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EcoPanel(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                title: const Text('Tùy chọn cảnh báo'),
                children: [
                  for (final (key, title) in [
                    ('bill_alerts', 'Hóa đơn sắp đến hạn hoặc quá hạn'),
                    (
                      'budget_alerts',
                      'Ngân sách sắp chạm hoặc đã chạm hạn mức',
                    ),
                  ])
                    SwitchListTile(
                      title: Text(title),
                      value: preferences[key] as bool,
                      onChanged: busy
                          ? null
                          : (value) => update(
                              'notifications/preferences',
                              'PUT',
                              data: {...preferences, key: value},
                            ),
                    ),
                ],
              ),
            ),
            if (items.isEmpty)
              const EcoPanel(
                child: Text('Hiện không có cảnh báo hóa đơn hoặc ngân sách.'),
              ),
            for (final item in items) alertCard(item),
          ],
        );
      },
    ),
  );

  Widget alertCard(Map<String, dynamic> item) {
    final kind = item['kind'] as String;
    final bill = kind.startsWith('bill_');
    final read = item['read'] as bool;
    final amount = dong(item['amount_vnd']);
    final title = switch (kind) {
      'bill_overdue' => 'Hóa đơn quá hạn',
      'bill_due' => 'Hóa đơn sắp đến hạn',
      'budget_reached' => 'Đã chạm hạn mức ngân sách',
      _ => 'Sắp chạm hạn mức ngân sách',
    };
    final detail = bill
        ? '$amount · Hạn thanh toán ${shortDate(item['date'])}'
        : '$amount / ${dong(item['limit_vnd'])} · Chi phí ước tính';
    return EcoPanel(
      tint: read ? Colors.white : const Color(0xFFF0F9F4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                bill ? Icons.receipt_long_outlined : Icons.savings_outlined,
                color: ecoGreen,
              ),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              EcoBadge(read ? 'Đã đọc' : 'Chưa đọc'),
            ],
          ),
          const SizedBox(height: 8),
          Text(detail),
          Wrap(
            spacing: 6,
            children: [
              TextButton(
                onPressed: busy ? null : () => openRelated(bill),
                child: Text(bill ? 'Xem hóa đơn' : 'Xem ngân sách'),
              ),
              if (!read)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => update(
                          'notifications/${Uri.encodeComponent(item['id'] as String)}/read',
                          'PATCH',
                        ),
                  child: const Text('Đánh dấu đã đọc'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
