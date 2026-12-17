import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/budget_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('budget saves a limit and can clear it again', (tester) async {
    final api = _BudgetApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(MaterialApp(home: BudgetScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đặt hạn mức'), findsOneWidget);

    final field = find.byType(TextFormField);
    final save = find.text('Lưu hạn mức');
    await tester.enterText(field, '1000');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(api.limit, 1000);
    expect(find.text('Sắp chạm hạn mức'), findsOneWidget);

    await tester.enterText(field, '');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(api.limit, isNull);
    expect(find.text('Chưa đặt hạn mức'), findsOneWidget);
  });

  testWidgets('tariff opens with logged kWh and accepts a decimal edit', (
    tester,
  ) async {
    final api = _BudgetApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(MaterialApp(home: BudgetScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tính tiền điện 5 bậc'));
    await tester.pumpAndSettle();
    final field = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(field).controller!.text, '250,500000');
    await tester.enterText(field, '250,25');
    await tester.tap(find.text('Tính tiền điện'));
    await tester.pumpAndSettle();
    expect(api.tariffKwh, '250.25');
    expect(find.text('Ước tính trước VAT'), findsOneWidget);
    expect(find.text('564.424 đ'), findsOneWidget);
    expect(find.text('50,25 kWh · 145.424 đ'), findsOneWidget);
  });
}

class _BudgetApi extends Api {
  int? limit;
  String? tariffKwh;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    if (path == 'energy/tariff-estimate') {
      expect(method, 'POST');
      tariffKwh = (data as Map)['kwh'] as String;
      return {
        'subtotal_vnd': '564423.5',
        'decision': '2892/QĐ-BCT',
        'effective_from': '2026-11-01',
        'tiers': [
          {
            'tier': 3,
            'rate_vnd': 2894,
            'kwh': '50.25',
            'amount_vnd': '145423.5',
          },
        ],
      };
    }
    expect(path, 'settings/budget');
    if (method == 'PUT') limit = (data as Map)['limit_vnd'] as int?;
    return {
      'month': '2026-11-01',
      'limit_vnd': limit,
      'recorded_days': 3,
      'recorded_kwh': '250.500000',
      'estimated_cost_vnd': '850',
      'status': limit == null ? 'unconfigured' : 'near_limit',
    };
  }
}
