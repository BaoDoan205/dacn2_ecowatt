import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'setup actions update the progress and scan calls the next route',
    (tester) async {
      final api = _SetupApi();
      addTearDown(api.http.close);
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      var scanning = false;
      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingScreen(
            api: api,
            onHome: () {},
            onScan: () => scanning = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1/3 bước sẵn sàng'), findsOneWidget);
      final rate = find.text('Đặt đơn giá tham khảo');
      await tester.scrollUntilVisible(rate, 160);
      await tester.tap(rate);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2500');
      await tester.tap(find.text('Lưu đơn giá'));
      await tester.pumpAndSettle();
      expect(api.saved, {'rate_vnd': '2500'});
      tester.state<ScrollableState>(find.byType(Scrollable)).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('2/3 bước sẵn sàng'), findsOneWidget);
      await tester.tap(find.text('Bắt đầu khám phá (Quét thiết bị ngay)'));
      expect(scanning, isTrue);
    },
  );
}

class _SetupApi extends Api {
  Object? saved;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    switch (path) {
      case 'energy/summary':
        return {'device_count': 0, 'rate_vnd': null};
      case 'settings/rate':
        if (method == 'PUT') saved = data;
        return {'rate_vnd': null};
      default:
        throw StateError(path);
    }
  }
}
