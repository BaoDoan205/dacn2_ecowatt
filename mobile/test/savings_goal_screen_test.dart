import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/recommendation_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sets a kWh goal and renders a partial plan with its shortfall', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _GoalApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: RecommendationScreen(api: api))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiết kiệm theo mục tiêu'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '10,50');
    await tester.tap(find.text('7 ngày'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tìm phương án'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn ít nhất một thiết bị.'), findsOneWidget);

    await tester.tap(find.text('Điều hòa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), '25');
    await tester.tap(find.text('Quạt'));
    await tester.pumpAndSettle();
    final submit = find.text('Tìm phương án');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.payload, {
      'target_kwh': '10.50',
      'days': 7,
      'devices': [
        {'device_id': 'ac', 'max_reduction_minutes': 25},
        {'device_id': 'fan', 'max_reduction_minutes': 30},
      ],
    });
    expect(find.text('Chưa đạt mục tiêu với giới hạn đã chọn'), findsOneWidget);
    expect(find.text('Còn thiếu 7,00 kWh'), findsOneWidget);
    expect(find.text('Giảm 25 phút/ngày · 3,50 kWh'), findsOneWidget);
    expect(find.textContaining('Quạt (Bếp)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _GoalApi extends Api {
  Object? payload;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    if (path == 'recommendations') return <Map<String, dynamic>>[];
    if (path == 'devices') {
      return [
        {'id': 'ac', 'name': 'Điều hòa', 'room': 'Phòng ngủ'},
        {'id': 'fan', 'name': 'Quạt', 'room': 'Bếp'},
      ];
    }
    expect(path, 'energy/savings-goal');
    expect(method, 'POST');
    payload = data;
    return {
      'days': 7,
      'target_kwh': '10.50',
      'status': 'below_target',
      'saved_kwh': '3.50',
      'saved_vnd': '8750',
      'shortfall_kwh': '7',
      'forecast_total_kwh': '60',
      'forecast_method': 'household_ridge_v1',
      'actions': [
        {
          'device_id': 'ac',
          'name': 'Điều hòa',
          'room': 'Phòng ngủ',
          'basis': 'history',
          'recorded_days': 6,
          'reduction_minutes': 25,
          'saved_kwh': '3.50',
        },
      ],
      'unavailable_devices': [
        {
          'device_id': 'fan',
          'name': 'Quạt',
          'room': 'Bếp',
          'reason': 'insufficient_data',
        },
      ],
    };
  }
}
