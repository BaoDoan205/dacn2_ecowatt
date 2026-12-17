import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/auth_screen.dart';
import 'package:ecowatt_ai/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final messenger = binding.defaultBinaryMessenger;

  late _SessionServer server;
  late Api api;
  late bool failDeletion;
  late String? storedToken;

  setUp(() async {
    failDeletion = false;
    storedToken = 'saved-session';
    messenger.setMockMethodCallHandler(storage, (call) async {
      switch (call.method) {
        case 'read':
          return storedToken;
        case 'delete':
          if (failDeletion) throw PlatformException(code: 'storage_failure');
          storedToken = null;
          return null;
        default:
          throw StateError('Unexpected storage method ${call.method}');
      }
    });

    server = _SessionServer();
    api = Api();
    api.http.httpClientAdapter = server;
    expect((await api.restore())?['id'], 'account');
  });

  tearDown(() {
    api.http.close();
    messenger.setMockMethodCallHandler(storage, null);
  });

  test(
    'a revoked session stays signed out when secure storage fails',
    () async {
      failDeletion = true;
      await api.signOut();
      expect(storedToken, 'saved-session');
      expect(server.lastAuthorization, 'Bearer saved-session');

      await api.request('health');
      expect(server.lastAuthorization, isNull);
      expect(await api.restore(), isNull);

      failDeletion = false;
      expect(await api.restore(), isNull);
      expect(storedToken, isNull);
    },
  );

  test('an already revoked session still clears local storage', () async {
    server.revoked = true;
    await api.signOut();
    expect(storedToken, isNull);
  });

  test('a server failure leaves the session available to retry', () async {
    server.failLogout = true;
    await expectLater(api.signOut(), throwsA(isA<DioException>()));
    expect(storedToken, 'saved-session');
    await api.request('health');
    expect(server.lastAuthorization, 'Bearer saved-session');
  });

  test('an offline logout still clears the local session', () async {
    server.offline = true;
    await api.signOut();
    expect(storedToken, isNull);
    server.offline = false;
    await api.request('health');
    expect(server.lastAuthorization, isNull);
  });

  test(
    'a failed logout response is recovered if the server revoked the session',
    () async {
      server.failAfterRevocation = true;
      await api.signOut();
      expect(storedToken, isNull);
      await api.request('health');
      expect(server.lastAuthorization, isNull);
    },
  );

  testWidgets('profile leaves the household after confirmed revocation', (
    tester,
  ) async {
    server.failAfterRevocation = true;
    await tester.pumpWidget(EcoWattApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hồ sơ và cài đặt'));
    await tester.pumpAndSettle();
    final logout = find.text('Đăng xuất tài khoản');
    await tester.scrollUntilVisible(logout, 200);
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(storedToken, isNull);
    expect(find.text('Có lỗi xảy ra. Hãy thử lại.'), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile name updates and changing password returns to sign-in', (
    tester,
  ) async {
    await tester.pumpWidget(EcoWattApp(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hồ sơ và cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Chỉnh sửa hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Lan mới');
    await tester.tap(find.text('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    expect(server.name, 'Lan mới');
    expect(find.text('Lan mới'), findsOneWidget);

    final change = find.text('Đổi mật khẩu tài khoản');
    await tester.scrollUntilVisible(change.hitTestable(), 180);
    await tester.pumpAndSettle();
    await tester.tap(change);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'sample-password');
    await tester.enterText(fields.at(1), 'new-sample-password');
    await tester.enterText(fields.at(2), 'new-sample-password');
    final submit = find.text('Đổi mật khẩu và đăng xuất');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(server.passwordChanged, isTrue);
    expect(storedToken, isNull);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SessionServer implements HttpClientAdapter {
  bool revoked = false;
  bool failLogout = false;
  bool failAfterRevocation = false;
  bool offline = false;
  bool passwordChanged = false;
  String name = 'Lan';
  String? lastAuthorization;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastAuthorization = options.headers['Authorization'] as String?;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'offline',
      );
    }
    switch (options.path) {
      case 'auth/logout':
        if (failLogout) return ResponseBody.fromString('', 503);
        if (revoked) return ResponseBody.fromString('', 401);
        revoked = true;
        if (failAfterRevocation) return ResponseBody.fromString('', 503);
        return ResponseBody.fromString('', 204);
      case 'auth/me':
        if (revoked) return ResponseBody.fromString('', 401);
        if (options.method == 'PATCH') {
          name = (options.data as Map)['name'] as String;
        }
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'account',
            'name': name,
            'email': 'lan@example.com',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      case 'auth/change-password':
        expect(options.data, {
          'current_password': 'sample-password',
          'new_password': 'new-sample-password',
        });
        passwordChanged = true;
        revoked = true;
        return ResponseBody.fromString('', 204);
      case 'health':
        return ResponseBody.fromString('', 200);
      case 'energy/summary':
        return ResponseBody.fromString(
          '{"today":"2026-11-10","series":[],"top_devices":[],"active_devices":0}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      default:
        throw StateError('Unexpected API path ${options.path}');
    }
  }

  @override
  void close({bool force = false}) {}
}
