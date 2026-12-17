import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'registration reveals name and confirmation on a compact screen with larger text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = Api();
      addTearDown(api.http.close);
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(api: api, onSignedIn: (_, _) {}),
        ),
      );
      expect(find.text('Đăng nhập vào EcoWatt'), findsOneWidget);
      await tester.tap(find.text('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.text('Họ và tên'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('submit-auth')),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Xác nhận mật khẩu'), findsOneWidget);
    },
  );

  testWidgets('registration checks confirmation and sends the chosen region', (
    tester,
  ) async {
    final api = _AuthApi();
    addTearDown(api.http.close);
    var authenticated = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(
          api: api,
          onSignedIn: (_, created) => authenticated = created,
        ),
      ),
    );
    await tester.tap(find.text('Đăng ký'));
    await tester.pumpAndSettle();
    final scroll = find.byType(Scrollable).first;
    Future<void> type(String label, String value) async {
      final field = find.byKey(ValueKey(label));
      await tester.scrollUntilVisible(field, 90, scrollable: scroll);
      await tester.enterText(field, value);
      await tester.pump();
    }

    await type('Họ và tên', 'Nguyễn Văn An');
    await type('Số điện thoại hoặc Email', 'an@example.com');
    final middle = find.widgetWithText(ChoiceChip, 'Miền Trung');
    await tester.ensureVisible(middle);
    await tester.pumpAndSettle();
    await tester.tap(middle);
    await type('Mật khẩu', 'Example-Pass75');
    await type('Xác nhận mật khẩu', 'Different75!');
    final submit = find.byKey(const Key('submit-auth'));
    await tester.scrollUntilVisible(submit, 90, scrollable: scroll);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Hai mật khẩu chưa khớp.'), findsOneWidget);
    expect(api.registered, isNull);
    await type('Xác nhận mật khẩu', 'Example-Pass75');
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.scrollUntilVisible(submit, 90, scrollable: scroll);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(authenticated, isTrue);
    expect(api.registered, {
      'email': 'an@example.com',
      'name': 'Nguyễn Văn An',
      'password': 'Example-Pass75',
      'region': 'central',
    });
  });

  testWidgets(
    'login passes the remember preference to secure session handling',
    (tester) async {
      final api = _AuthApi();
      addTearDown(api.http.close);
      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(api: api, onSignedIn: (_, _) {}),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('Số điện thoại hoặc Email')),
        'an@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('Mật khẩu')),
        'Example-Pass75',
      );
      await tester.tap(find.byType(Checkbox));
      await tester.tap(find.byKey(const Key('submit-auth')));
      await tester.pumpAndSettle();
      expect(api.remembered, isFalse);
    },
  );
}

class _AuthApi extends Api {
  Object? registered;
  bool? remembered;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    expect(path, 'auth/register');
    registered = data;
  }

  @override
  Future<Map<String, dynamic>> signIn(
    String email,
    String password, {
    bool remember = true,
  }) async {
    remembered = remember;
    return {'id': 'user', 'name': 'Nguyễn Văn An'};
  }
}
