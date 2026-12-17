import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class EnergyHistoryScreen extends StatefulWidget {
  const EnergyHistoryScreen({super.key, required this.api});

  final Api api;

  @override
  State<EnergyHistoryScreen> createState() => _EnergyHistoryScreenState();
}

class _EnergyHistoryScreenState extends State<EnergyHistoryScreen> {
  static const periods = {
    '7d': '7 ngày',
    '30d': '30 ngày',
    'month': 'Tháng này',
  };
  String period = '7d';
  late Future<Map<String, dynamic>> history = load();

  Future<Map<String, dynamic>> load() async =>
      await widget.api.request('energy/history?period=$period')
          as Map<String, dynamic>;

  void select(String value) {
    setState(() {
      period = value;
      history = load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lịch sử điện năng')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final option in periods.entries)
              ChoiceChip(
                label: Text(option.value),
                selected: period == option.key,
                onSelected: (_) {
                  if (period != option.key) select(option.key);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        FutureBuilder(
          future: history,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => select(period),
                child: Text('${errorMessage(snapshot.error)} Thử lại'),
              );
            }
            final data = snapshot.data!;
            final days = (data['series'] as List).cast<Map<String, dynamic>>();
            final recorded = data['recorded_days'] as int;
            final total = data['total_kwh'];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EnergyCard(
                  children: [
                    Text(
                      '${shortDate(data['start'])} – ${shortDate(data['end'])}',
                    ),
                    const SizedBox(height: 6),
                    Text(
                      total == null ? 'Chưa có nhật ký' : '${kwh(total)} kWh',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: ecoInk,
                          ),
                    ),
                    const SizedBox(height: 8),
                    EcoBadge('$recorded/${days.length} ngày có bản ghi'),
                    const Divider(height: 22, color: ecoLine),
                    Text(
                      'Trung bình ngày có bản ghi · ${data['average_daily_kwh'] == null ? '—' : '${kwh(data['average_daily_kwh'])} kWh'}',
                    ),
                    Text(
                      'Chi phí tham khảo · ${dong(data['estimated_cost_vnd'])}',
                    ),
                  ],
                ),
                EnergyCard(
                  children: [
                    Text(
                      'Điện năng theo ngày',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (recorded == 0)
                      const Text(
                        'Ghi thời lượng sử dụng để xem lịch sử trong kỳ này.',
                      )
                    else ...[
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final minBarWidth = MediaQuery.textScalerOf(
                            context,
                          ).scale(29);
                          final width = math.max(
                            constraints.maxWidth,
                            32 + days.length * minBarWidth,
                          );
                          return SingleChildScrollView(
                            key: ValueKey(period),
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: width,
                              child: WeeklyBars(days: days, showDates: true),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Đơn vị kWh · Dấu — là ngày chưa ghi. Vuốt ngang nếu cần và nhấn giữ cột để xem số liệu.',
                        style: TextStyle(color: ecoMuted, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
