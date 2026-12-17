import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class SavingsScenarioScreen extends StatefulWidget {
  const SavingsScenarioScreen({super.key, required this.api});

  final Api api;

  @override
  State<SavingsScenarioScreen> createState() => _SavingsScenarioScreenState();
}

class _SavingsScenarioScreenState extends State<SavingsScenarioScreen> {
  late var devices = loadDevices();
  final form = GlobalKey<FormState>();
  final first = TextEditingController(text: '30');
  final second = TextEditingController(text: '60');
  String? deviceId;
  int days = 7;
  bool comparing = false;
  Map<String, dynamic>? result;
  String? error;

  Future<List<Map<String, dynamic>>> loadDevices() async =>
      (await widget.api.request('devices') as List)
          .cast<Map<String, dynamic>>();

  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  void clearResult() {
    result = null;
    error = null;
  }

  String? validateReduction(String? value, {required bool isSecond}) {
    final minutes = int.tryParse(value ?? '');
    if (minutes == null || minutes < 1 || minutes > 1440) {
      return 'Nhập từ 1 đến 1440 phút.';
    }
    if (isSecond && minutes <= (int.tryParse(first.text) ?? 0)) {
      return 'Nhập số phút lớn hơn mức 1.';
    }
    return null;
  }

  Future<void> compare() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      comparing = true;
      clearResult();
    });
    try {
      final response =
          await widget.api.request(
                'energy/savings-scenarios',
                method: 'POST',
                data: {
                  'device_id': deviceId,
                  'days': days,
                  'first_reduction_minutes': int.parse(first.text),
                  'second_reduction_minutes': int.parse(second.text),
                },
              )
              as Map<String, dynamic>;
      if (mounted) setState(() => result = response);
    } catch (failure) {
      if (mounted) setState(() => error = errorMessage(failure));
    } finally {
      if (mounted) setState(() => comparing = false);
    }
  }

  Widget reductionField(
    TextEditingController controller, {
    required bool isSecond,
  }) => TextFormField(
    controller: controller,
    enabled: !comparing,
    decoration: InputDecoration(
      labelText: isSecond ? 'Mức giảm 2' : 'Mức giảm 1',
      suffixText: 'phút/ngày',
      border: const OutlineInputBorder(),
    ),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    validator: (value) => validateReduction(value, isSecond: isSecond),
    onChanged: (_) => setState(clearResult),
  );

  Widget resultCard(Map<String, dynamic> comparison) => EnergyCard(
    children: [
      Text(
        'Ước tính trong ${comparison['days']} ngày',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      Text(
        comparison['basis'] == 'history'
            ? 'Dựa trên ${comparison['recorded_days']} ngày đã ghi trong 7 ngày trước hôm nay.'
            : 'Dựa trên công suất và thời lượng dự kiến đã cài cho thiết bị.',
        style: const TextStyle(color: ecoMuted),
      ),
      for (final option
          in (comparison['scenarios'] as List)
              .cast<Map<String, dynamic>>()) ...[
        const SizedBox(height: 10),
        EcoPanel(
          tint: option['reduction_minutes'] == 0 ? Colors.white : ecoMint,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                option['reduction_minutes'] == 0
                    ? 'Giữ nguyên'
                    : 'Giảm ${option['reduction_minutes']} phút/ngày',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                '${kwh(option['total_kwh'])} kWh'
                '${option['cost_vnd'] == null ? '' : ' · ${dong(option['cost_vnd'])}'}',
              ),
              if (option['reduction_minutes'] != 0)
                Text(
                  'Tiết kiệm ${kwh(option['saved_kwh'])} kWh'
                  '${option['saved_vnd'] == null ? '' : ' · ${dong(option['saved_vnd'])}'}',
                  style: const TextStyle(
                    color: ecoGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 10),
      Text(
        comparison['rate_vnd'] == null
            ? 'Đặt đơn giá tham khảo trong Hồ sơ để xem ước tính tiền điện.'
            : 'Chi phí tham khảo theo đơn giá ${dong(comparison['rate_vnd'])}/kWh.',
        style: const TextStyle(color: ecoMuted),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ecoMint,
    appBar: AppBar(title: const Text('So sánh kịch bản')),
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
              const EnergyCard(
                children: [
                  Text(
                    'Thêm một thiết bị để so sánh các mức giảm thời lượng sử dụng.',
                  ),
                ],
              )
            else
              Form(
                key: form,
                child: EnergyCard(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: deviceId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Thiết bị',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final device in rows)
                          DropdownMenuItem(
                            value: device['id'] as String,
                            child: Text(
                              '${device['name']} · ${device['room']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: comparing
                          ? null
                          : (value) => setState(() {
                              deviceId = value;
                              clearResult();
                            }),
                      validator: (value) =>
                          value == null ? 'Chọn một thiết bị.' : null,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final period in [7, 30])
                          ChoiceChip(
                            label: Text('$period ngày'),
                            selected: days == period,
                            onSelected: comparing
                                ? null
                                : (_) => setState(() {
                                    days = period;
                                    clearResult();
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    reductionField(first, isSecond: false),
                    const SizedBox(height: 12),
                    reductionField(second, isSecond: true),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: comparing ? null : compare,
                      child: Text(comparing ? 'Đang tính…' : 'So sánh'),
                    ),
                    if (error case final message?) ...[
                      const SizedBox(height: 8),
                      Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (result case final comparison?) resultCard(comparison),
          ],
        );
      },
    ),
  );
}
