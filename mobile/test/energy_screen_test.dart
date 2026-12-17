import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/energy_history_screen.dart';
import 'package:ecowatt_ai/energy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('history changes period and keeps an explicit zero distinct', (
    tester,
  ) async {
    final api = _HistoryApi();
    addTearDown(api.http.close);
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: EnergyHistoryScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có nhật ký'), findsOneWidget);
    await tester.tap(find.text('30 ngày'));
    await tester.pumpAndSettle();
    expect(api.paths, [
      'energy/history?period=7d',
      'energy/history?period=30d',
    ]);
    expect(find.text('1/30 ngày có bản ghi'), findsOneWidget);
    expect(find.byTooltip('8/11: chưa ghi'), findsOneWidget);
    expect(find.byTooltip('9/11: 0,00 kWh'), findsOneWidget);
    await tester.tap(find.text('Tháng này'));
    await tester.pumpAndSettle();
    expect(api.paths.last, 'energy/history?period=month');
    expect(tester.takeException(), isNull);
  });

  testWidgets('weekly bars distinguish an unrecorded day and zero kWh', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WeeklyBars(
            days: [
              {'day': '2026-11-08', 'kwh': null},
              {'day': '2026-11-09', 'kwh': '0'},
            ],
          ),
        ),
      ),
    );
    expect(find.byTooltip('8/11: chưa ghi'), findsOneWidget);
    expect(find.byTooltip('9/11: 0,00 kWh'), findsOneWidget);
  });

  testWidgets('dashboard fits the reference width and shows missing cost', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EnergyDashboard(
            name: 'Lan',
            report: {
              'today': '2026-11-09',
              'today_kwh': '1.2',
              'today_cost_vnd': null,
              'device_count': 1,
              'series': [
                for (var day = 3; day <= 9; day++)
                  {
                    'day': '2026-11-0$day',
                    'kwh': {8: '1.5', 9: '1.2'}[day],
                  },
              ],
              'top_devices': [
                {
                  'id': 'fan',
                  'name': 'Quạt đứng',
                  'room': 'Phòng khách',
                  'category': 'fan',
                  'kwh': '0.6',
                },
              ],
            },
            onDevices: () {},
            onUsage: (_) {},
            onRefresh: () async {},
          ),
        ),
      ),
    );
    expect(find.text('1,20 kWh'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Chiếm 50%'), 140);
    expect(find.text('Chiếm 50%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _HistoryApi extends Api {
  final paths = <String>[];

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    paths.add(path);
    final long = path.endsWith('30d');
    final count = long
        ? 30
        : path.endsWith('month')
        ? 9
        : 7;
    final end = DateTime(2026, 11, 9);
    return {
      'start': end.subtract(Duration(days: count - 1)).toIso8601String(),
      'end': end.toIso8601String(),
      'recorded_days': long ? 1 : 0,
      'total_kwh': long ? '0' : null,
      'average_daily_kwh': long ? '0' : null,
      'estimated_cost_vnd': null,
      'series': [
        for (var offset = count - 1; offset >= 0; offset--)
          {
            'day': end.subtract(Duration(days: offset)).toIso8601String(),
            'kwh': long && offset == 0 ? '0' : null,
          },
      ],
    };
  }
}
