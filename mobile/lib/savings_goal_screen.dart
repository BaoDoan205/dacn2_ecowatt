import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class SavingsGoalScreen extends StatefulWidget {
  const SavingsGoalScreen({super.key, required this.api});

  final Api api;

  @override
  State<SavingsGoalScreen> createState() => _SavingsGoalScreenState();
}

class _SavingsGoalScreenState extends State<SavingsGoalScreen> {
  late var devices = loadDevices();
  final form = GlobalKey<FormState>();
  final resultsKey = GlobalKey();
  final target = TextEditingController();
  final limits = <String, String>{};
  int days = 30;
  bool loading = false;
  String? error;
  Map<String, dynamic>? result;

  Future<List<Map<String, dynamic>>> loadDevices() async =>
      (await widget.api.request('devices') as List).cast<Map<String, dynamic>>();

  @override
  void dispose() {
    target.dispose();
    super.dispose();
  }

  void clearResult() {
    result = null;
    error = null;
  }

  String? targetError(String? value) {
    final normalized = (value ?? '').trim().replaceAll(',', '.');
    final parsed = double.tryParse(normalized);
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(normalized) ||
        parsed == null ||
        parsed < 0.01 ||
        parsed > 100000) {
      return 'Nhập từ 0,01 đến 100.000 kWh, tối đa 2 số lẻ.';
    }
    return null;
  }

  Future<void> propose() async {
    if (!form.currentState!.validate()) return;
    if (limits.isEmpty) {
      setState(() => error = 'Chọn ít nhất một thiết bị.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      clearResult();
      loading = true;
    });
    try {
      final response = await widget.api.request(
        'energy/savings-goal',
        method: 'POST',
        data: {
          'days': days,
          'target_kwh': target.text.trim().replaceAll(',', '.'),
          'devices': [
            for (final entry in limits.entries)
              {
                'device_id': entry.key,
                'max_reduction_minutes': int.parse(entry.value),
              },
          ],
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => result = response);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final resultContext = resultsKey.currentContext;
        if (resultContext != null) {
          Scrollable.ensureVisible(
            resultContext,
            alignment: 0.08,
            duration: const Duration(milliseconds: 250),
          );
        }
      });
    } catch (failure) {
      if (mounted) setState(() => error = errorMessage(failure));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget deviceField(Map<String, dynamic> device) {
    final id = device['id'] as String;
    final selected = limits.containsKey(id);
    return Column(
      key: ValueKey(id),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(device['name'] as String),
          subtitle: Text(device['room'] as String),
          value: selected,
          onChanged: loading || (!selected && limits.length >= 50)
              ? null
              : (checked) => setState(() {
                  if (checked == true) {
                    limits[id] = '30';
                  } else {
                    limits.remove(id);
                  }
                  clearResult();
                }),
        ),
        if (selected)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextFormField(
              initialValue: limits[id],
              enabled: !loading,
              decoration: const InputDecoration(
                labelText: 'Mức giảm tối đa',
                suffixText: 'phút/ngày',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (value) {
                final minutes = int.tryParse(value ?? '');
                return minutes == null || minutes < 1 || minutes > 1440
                    ? 'Nhập từ 1 đến 1440 phút.'
                    : null;
              },
              onChanged: (value) => setState(() {
                limits[id] = value;
                clearResult();
              }),
            ),
          ),
      ],
    );
  }

  String energy(Object? value) {
    final amount = number(value);
    if (amount != null && amount > 0 && amount < 0.01) return '< 0,01 kWh';
    return '${kwh(value)} kWh';
  }

  Widget resultCard(Map<String, dynamic> plan) {
    final status = plan['status'];
    final actions = (plan['actions'] as List).cast<Map<String, dynamic>>();
    final unavailable = (plan['unavailable_devices'] as List).cast<Map<String, dynamic>>();
    return EnergyCard(
      key: resultsKey,
      children: [
        Text(
          switch (status) {
            'reached' => 'Dự kiến đạt mục tiêu',
            'insufficient_data' => 'Chưa đủ dữ liệu để đề xuất',
            _ => 'Chưa đạt mục tiêu với giới hạn đã chọn',
          },
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text('Mục tiêu ${energy(plan['target_kwh'])} trong ${plan['days']} ngày'),
        Text(
          'Ước tính tiết kiệm ${energy(plan['saved_kwh'])}',
          style: const TextStyle(color: ecoGreen, fontWeight: FontWeight.w800),
        ),
        if (plan['saved_vnd'] != null) Text('Khoảng ${dong(plan['saved_vnd'])} theo đơn giá tham khảo'),
        if (status == 'below_target') Text('Còn thiếu ${energy(plan['shortfall_kwh'])}'),
        for (final action in actions) ...[
          const SizedBox(height: 8),
          EcoPanel(
            tint: ecoMint,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${action['name']} · ${action['room']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('Giảm ${action['reduction_minutes']} phút/ngày · ${energy(action['saved_kwh'])}'),
                Text(
                  action['basis'] == 'history'
                      ? 'Dựa trên ${action['recorded_days']} ngày đã ghi'
                      : 'Dựa trên thời lượng dự kiến của thiết bị',
                  style: const TextStyle(color: ecoMuted),
                ),
              ],
            ),
          ),
        ],
        for (final device in unavailable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${device['name']} (${device['room']}) · '
              '${device['reason'] == 'insufficient_data' ? 'Cần ghi thêm nhật ký hoặc cài thời lượng dự kiến.' : 'Mức sử dụng hiện có cho mức tiết kiệm bằng 0.'}',
              style: const TextStyle(color: ecoMuted),
            ),
          ),
        if (plan['forecast_total_kwh'] != null) ...[
          const SizedBox(height: 8),
          Text(
            'Dự báo tổng từ nhật ký · ${energy(plan['forecast_total_kwh'])} · '
            '${(plan['forecast_method']?.toString().startsWith('household_ridge') ?? false) ? 'Mô hình học máy' : 'Trung bình tuần'}',
            style: const TextStyle(color: ecoMuted),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ecoMint,
    appBar: AppBar(title: const Text('Tiết kiệm theo mục tiêu')),
    body: FutureBuilder(
      future: devices,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => devices = loadDevices()),
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            ),
          );
        }
        final rows = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (rows.isEmpty)
              const EnergyCard(children: [Text('Thêm thiết bị để lập phương án tiết kiệm.')])
            else
              Form(
                key: form,
                child: EnergyCard(
                  children: [
                    TextFormField(
                      controller: target,
                      enabled: !loading,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Mục tiêu tiết kiệm',
                        hintText: 'Ví dụ 10',
                        suffixText: 'kWh',
                        border: OutlineInputBorder(),
                      ),
                      validator: targetError,
                      onChanged: (_) => setState(clearResult),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final period in [7, 30])
                          ChoiceChip(
                            label: Text('$period ngày'),
                            selected: days == period,
                            onSelected: loading ? null : (_) => setState(() {
                              days = period;
                              clearResult();
                            }),
                          ),
                      ],
                    ),
                    const Divider(height: 24),
                    const Text(
                      'Thiết bị có thể giảm sử dụng',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (limits.length == 50) const Text('Đã chọn tối đa 50 thiết bị.'),
                    for (final device in rows) deviceField(device),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: loading ? null : propose,
                      child: Text(loading ? 'Đang tính…' : 'Tìm phương án'),
                    ),
                    if (error case final message?) ...[
                      const SizedBox(height: 8),
                      Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                  ],
                ),
              ),
            if (result case final plan?) resultCard(plan),
          ],
        );
      },
    ),
  );
}
