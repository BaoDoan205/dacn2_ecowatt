import 'package:flutter/material.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class TariffScreen extends StatefulWidget {
  const TariffScreen({super.key, required this.api, this.recordedKwh});

  final Api api;
  final String? recordedKwh;

  @override
  State<TariffScreen> createState() => _TariffScreenState();
}

class _TariffScreenState extends State<TariffScreen> {
  final form = GlobalKey<FormState>();
  late final consumption = TextEditingController(
    text: widget.recordedKwh?.replaceAll('.', ','),
  );
  Map<String, dynamic>? estimate;
  String? error;
  bool busy = false;

  Future<void> calculate() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      estimate = null;
      error = null;
    });
    try {
      final data =
          await widget.api.request(
                'energy/tariff-estimate',
                method: 'POST',
                data: {'kwh': consumption.text.trim().replaceAll(',', '.')},
              )
              as Map<String, dynamic>;
      if (mounted) setState(() => estimate = data);
    } catch (failure) {
      if (mounted) setState(() => error = errorMessage(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    consumption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = estimate;
    return Scaffold(
      appBar: AppBar(title: const Text('Tính tiền điện 5 bậc')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EcoPanel(
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.recordedKwh == null
                        ? 'Nhập tổng kWh cả hộ trong kỳ bạn muốn ước tính.'
                        : 'Đã điền kWh từ nhật ký tháng này. Bạn có thể thay bằng tổng kWh cả hộ trong kỳ.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: consumption,
                    enabled: !busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Điện năng cả hộ',
                      suffixText: 'kWh',
                    ),
                    validator: (value) {
                      final raw = (value ?? '').trim().replaceAll(',', '.');
                      if (!RegExp(r'^\d+(\.\d{1,6})?$').hasMatch(raw) ||
                          double.parse(raw) > 1000000) {
                        return 'Nhập từ 0 đến 1000000 kWh, tối đa 6 số lẻ.';
                      }
                      return null;
                    },
                    onChanged: (_) => setState(() {
                      estimate = null;
                      error = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy ? null : calculate,
                    child: Text(busy ? 'Đang tính…' : 'Tính tiền điện'),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (result != null)
            EnergyCard(
              children: [
                const Text('Ước tính trước VAT'),
                Text(
                  dong(result['subtotal_vnd']),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const Divider(),
                for (final row
                    in (result['tiers'] as List).cast<Map<String, dynamic>>())
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Bậc ${row['tier']} · ${dong(row['rate_vnd'])}/kWh',
                    ),
                    subtitle: Text(
                      '${_quantity(row['kwh'])} kWh · ${dong(row['amount_vnd'])}',
                    ),
                  ),
                const Divider(),
                Text(
                  'Quyết định ${result['decision']} · Hiệu lực từ ${_effectiveDate(result['effective_from'] as String)}.',
                ),
                const Text('Mỗi mức giá áp dụng cho phần kWh thuộc bậc đó.'),
              ],
            ),
        ],
      ),
    );
  }

  String _quantity(Object? value) => number(value)!
      .toStringAsFixed(6)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');

  String _effectiveDate(String value) => value.split('-').reversed.join('/');
}
