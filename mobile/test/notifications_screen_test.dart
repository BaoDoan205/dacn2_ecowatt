import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/bills_screen.dart';
import 'package:ecowatt_ai/notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bill OCR prepares an editable draft before a separate save', (
    tester,
  ) async {
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    const ocr = MethodChannel('google_mlkit_text_recognizer');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      picker,
      (_) async => '../docs/ui/hoa-don.png',
    );
    messenger.setMockMethodCallHandler(
      ocr,
      (call) async => call.method == 'vision#startTextRecognizer'
          ? {'text': 'Tổng thanh toán: 301.250 đ', 'blocks': []}
          : null,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(picker, null);
      messenger.setMockMethodCallHandler(ocr, null);
    });
    final api = _InboxApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(MaterialApp(home: BillsScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhập hóa đơn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đọc ảnh hóa đơn bằng OCR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh hóa đơn'));
    await tester.pumpAndSettle();
    final amount = find.widgetWithText(TextFormField, 'Số tiền trên hóa đơn');
    expect(tester.widget<TextFormField>(amount).controller!.text, '301250');
    expect(api.billCreated, isFalse);
    await tester.enterText(amount, '310000');
    final save = find.text('Lưu hóa đơn');
    await tester.drag(find.byType(ListView), const Offset(0, -220));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(api.billCreated, isTrue);
    expect(api.bill?['amount_vnd'], 310000);
  });

  testWidgets('a manual bill can be edited and deleted after confirmation', (
    tester,
  ) async {
    final api = _InboxApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(MaterialApp(home: BillsScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sửa hóa đơn'));
    await tester.pumpAndSettle();
    final amount = find.widgetWithText(TextFormField, 'Số tiền trên hóa đơn');
    await tester.enterText(amount, '150000');
    await tester.tap(find.text('Lưu hóa đơn'));
    await tester.pumpAndSettle();
    expect(api.bill?['amount_vnd'], 150000);
    await tester.tap(find.text('Xóa hóa đơn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(api.bill, isNotNull);
    await tester.tap(find.text('Xóa hóa đơn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(api.bill, isNull);
    expect(find.text('Chưa có hóa đơn.'), findsOneWidget);
  });

  testWidgets('inbox marks an alert read and persists its preference', (
    tester,
  ) async {
    final api = _InboxApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(MaterialApp(home: NotificationsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Chưa đọc'), findsOneWidget);
    await tester.tap(find.text('Đánh dấu đã đọc'));
    await tester.pumpAndSettle();
    expect(api.read, isTrue);
    expect(find.text('Đã đọc'), findsOneWidget);
    await tester.tap(find.text('Tùy chọn cảnh báo'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(SwitchListTile, 'Hóa đơn sắp đến hạn hoặc quá hạn'),
    );
    await tester.pumpAndSettle();
    expect(api.billAlerts, isFalse);
    expect(
      find.text('Hiện không có cảnh báo hóa đơn hoặc ngân sách.'),
      findsOneWidget,
    );
  });
}

class _InboxApi extends Api {
  bool read = false;
  bool billAlerts = true;
  bool billCreated = false;
  Map<String, dynamic>? bill = {
    'id': 'bill',
    'period': '2026-11-01',
    'due_on': '2026-11-10',
    'kwh': '60.25',
    'amount_vnd': 120000,
    'paid': false,
    'status': 'due_soon',
  };

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    if (path == 'bills') {
      if (method == 'POST') {
        billCreated = true;
        bill!.addAll((data as Map).cast<String, dynamic>());
        return bill;
      }
      return [if (bill != null) bill];
    }
    if (path == 'ai/parse-bill') {
      expect(method, 'POST');
      return {
        'period': '2026-10-01',
        'due_on': '2026-11-14',
        'kwh': '125.50',
        'amount_vnd': 301250,
      };
    }
    if (path == 'bills/bill') {
      if (method == 'DELETE') {
        bill = null;
        return null;
      }
      expect(method, 'PUT');
      bill!.addAll((data as Map).cast<String, dynamic>());
      return bill;
    }
    if (path == 'notifications/bill_due%3Abill%3A2026-11-10/read') {
      expect(method, 'PATCH');
      read = true;
      return;
    }
    if (path == 'notifications/preferences') {
      expect(method, 'PUT');
      billAlerts = (data as Map)['bill_alerts'] as bool;
      return;
    }
    expect(path, 'notifications');
    return {
      'preferences': {'bill_alerts': billAlerts, 'budget_alerts': true},
      'items': [
        if (billAlerts)
          {
            'id': 'bill_due:bill:2026-11-10',
            'kind': 'bill_due',
            'date': '2026-11-10',
            'amount_vnd': '120000',
            'read': read,
          },
      ],
    };
  }
}
