import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/household.dart';
import 'package:ecowatt_ai/scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extracts W and kW and ignores voltage, current, frequency and kWh', () {
    expect(
      wattCandidates('220 V · 2 A · 50 Hz · 75 W · 0,12 kW · 22 kWh · 5 mW'),
      {'75.00', '120.00'},
    );
  });

  test('rejects out-of-range and ambiguous readings', () {
    expect(wattCandidates('0 W · 100001 W · 1,200 W · 1.2.3 W'), isEmpty);
  });

  for (final multiple in [false, true]) {
    testWidgets('uses OCR power in the device form (multiple: $multiple)', (
      tester,
    ) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const picker = MethodChannel('plugins.flutter.io/image_picker');
      const ocr = MethodChannel('google_mlkit_text_recognizer');
      messenger.setMockMethodCallHandler(
        picker,
        (call) async =>
            call.method == 'pickImage' ? '../docs/ui/quet-nhan.png' : null,
      );
      messenger.setMockMethodCallHandler(
        ocr,
        (call) async => call.method == 'vision#startTextRecognizer'
            ? {
                'text': multiple ? 'Quạt điện 75 W / 90 W' : 'Quạt điện 75 W',
                'blocks': [],
              }
            : null,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(picker, null);
        messenger.setMockMethodCallHandler(ocr, null);
      });
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _ScanApi();
      addTearDown(api.http.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Household(
            api: api,
            account: const {'name': 'Demo', 'email': 'demo@example.com'},
            onSignedOut: () {},
            initialPage: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thư viện'));
      await tester.pumpAndSettle();
      if (multiple) {
        final unselected = find.widgetWithText(
          FilledButton,
          'Chọn công suất để tiếp tục',
        );
        expect(tester.widget<FilledButton>(unselected).onPressed, isNull);
        await tester.tap(find.widgetWithText(ChoiceChip, '90,00 W'));
        await tester.pumpAndSettle();
      }
      final action = find.text(multiple ? 'Dùng 90,00 W' : 'Dùng 75,00 W');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      final power = find.widgetWithText(TextFormField, 'Công suất định mức');
      expect(
        tester.widget<TextFormField>(power).controller!.text,
        multiple ? '90.00' : '75.00',
      );
    });
  }
}

class _ScanApi extends Api {
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    return switch (path) {
      'ai/suggest-appliance-from-label' => {'category': 'fan'},
      'settings/rate' => {'rate_vnd': null},
      _ => throw StateError('Unexpected request $path'),
    };
  }
}
