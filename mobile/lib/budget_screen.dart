import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';
import 'tariff_screen.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key, required this.api});

  final Api api;

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final form = GlobalKey<FormState>();
  final limit = TextEditingController();
  late Future<Map<String, dynamic>> budget = load();
  bool saving = false;

  Future<Map<String, dynamic>> load() async {
    final data =
        await widget.api.request('settings/budget') as Map<String, dynamic>;
    if (mounted) limit.text = data['limit_vnd']?.toString() ?? '';
    return data;
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final updated =
          await widget.api.request(
                'settings/budget',
                method: 'PUT',
                data: {'limit_vnd': int.tryParse(limit.text)},
              )
              as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        budget = Future.value(updated);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã lưu ngân sách tháng.')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    limit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ngân sách tháng')),
    body: FutureBuilder(
      future: budget,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                budget = load();
              }),
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            ),
          );
        }
        final data = snapshot.data!;
        final month = DateTime.parse(data['month'] as String);
        final cost = number(data['estimated_cost_vnd']);
        final savedLimit = number(data['limit_vnd']);
        final status = switch (data['status']) {
          'reached' => 'Đã chạm hạn mức',
          'near_limit' => 'Sắp chạm hạn mức',
          'no_rate' => 'Cần đặt đơn giá tham khảo',
          'no_usage' => 'Chưa có nhật ký trong tháng',
          'ok' => 'Trong hạn mức',
          _ => 'Chưa đặt hạn mức',
        };
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EnergyCard(
              children: [
                Text('Tháng ${month.month}/${month.year}'),
                const SizedBox(height: 8),
                Text(
                  '${dong(cost)} / ${dong(savedLimit)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                EcoBadge(status),
                if (cost != null && savedLimit != null) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (cost / savedLimit).clamp(0.0, 1.0).toDouble(),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  '${data['recorded_days']} ngày có bản ghi. Chi phí tính theo nhật ký và đơn giá tham khảo hiện tại.',
                ),
              ],
            ),
            EcoPanel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.calculate_outlined, color: ecoGreen),
                title: const Text('Tính tiền điện 5 bậc'),
                subtitle: const Text('Ước tính trước VAT cho cả hộ'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => TariffScreen(
                      api: widget.api,
                      recordedKwh: data['recorded_kwh']?.toString(),
                    ),
                  ),
                ),
              ),
            ),
            EcoPanel(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: limit,
                      enabled: !saving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Hạn mức mỗi tháng',
                        suffixText: 'đ',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return null;
                        final amount = int.tryParse(value);
                        return amount == null ||
                                amount < 1 ||
                                amount > 1000000000
                            ? 'Nhập số từ 1 đến 1.000.000.000 đ.'
                            : null;
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Để trống nếu muốn bỏ hạn mức. App báo sắp chạm hạn mức từ 80%.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: saving ? null : save,
                      child: const Text('Lưu hạn mức'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
