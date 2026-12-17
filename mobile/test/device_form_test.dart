import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/device_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('estimate uses entered power and saves the chosen period', (
    tester,
  ) async {
    final api = _DeviceApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceForm(
          api: api,
          device: const {
            'id': 'ac-1',
            'name': 'Điều hòa',
            'category': 'ac',
            'room': 'Phòng ngủ',
            'watts': '1200.00',
            'minutes': 360,
            'inverter': true,
            'preferred_period': 'overnight',
          },
        ),
      ),
    );
    final power = find.widgetWithText(TextFormField, 'Công suất định mức');
    await tester.scrollUntilVisible(
      power,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(power, '1000');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ước tính tiêu thụ'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('6.00 kWh/ngày'), findsOneWidget);
    final overnight = find.widgetWithText(ChoiceChip, 'Ban đêm');
    expect(tester.widget<ChoiceChip>(overnight).selected, isTrue);
    final evening = find.widgetWithText(ChoiceChip, 'Buổi tối');
    await tester.ensureVisible(evening);
    await tester.tap(evening);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(api.saved?['preferred_period'], 'evening');
    expect(tester.takeException(), isNull);
  });
}

class _DeviceApi extends Api {
  Map<String, dynamic>? saved;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    if (path == 'settings/rate') return {'rate_vnd': '2500'};
    expect(path, 'devices/ac-1');
    expect(method, 'PUT');
    saved = data as Map<String, dynamic>;
    return saved;
  }
}
