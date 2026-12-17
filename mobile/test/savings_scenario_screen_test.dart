import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/recommendation_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('compares two edited reductions from the savings tab', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _SavingsApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RecommendationScreen(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('So sánh kịch bản'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Điều hòa · Phòng ngủ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 ngày'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(fields.first).controller!.text, '30');
    expect(tester.widget<TextFormField>(fields.last).controller!.text, '60');
    await tester.enterText(fields.first, '45');
    await tester.enterText(fields.last, '75');
    await tester.tap(find.text('So sánh'));
    await tester.pumpAndSettle();
    expect(api.payload, {
      'device_id': 'ac',
      'days': 30,
      'first_reduction_minutes': 45,
      'second_reduction_minutes': 75,
    });

    await tester.scrollUntilVisible(
      find.text('Tiết kiệm 2,00 kWh · 5.000 đ'),
      160,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(find.text('Giữ nguyên'), findsOneWidget);
    expect(find.text('Giảm 75 phút/ngày'), findsOneWidget);
    expect(find.text('Tiết kiệm 2,00 kWh · 5.000 đ'), findsOneWidget);
  });
}

class _SavingsApi extends Api {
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
      ];
    }
    expect(path, 'energy/savings-scenarios');
    expect(method, 'POST');
    payload = data;
    return {
      'basis': 'history',
      'days': 30,
      'recorded_days': 6,
      'rate_vnd': '2500',
      'scenarios': [
        for (final (minutes, total, savings) in [
          (0, 3, 0),
          (45, 2, 1),
          (75, 1, 2),
        ])
          {
            'reduction_minutes': minutes,
            'total_kwh': '$total',
            'saved_kwh': '$savings',
            'cost_vnd': '${total * 2500}',
            'saved_vnd': '${savings * 2500}',
          },
      ],
    };
  }
}
