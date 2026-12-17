import 'dart:io';
import 'dart:ui' as ui;

import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const writePreviews = bool.fromEnvironment('WRITE_AUTH_PREVIEWS');
  setUpAll(() async {
    if (!writePreviews) return;
    final fonts = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  testWidgets(
    'renders both auth reference previews with illustrative values',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final api = Api();
      addTearDown(api.http.close);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF167D57),
              ),
            ),
            home: AuthScreen(api: api, onSignedIn: (_, _) {}),
          ),
        ),
      );

      Future<void> capture(String name) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final frame = await render.toImage(pixelRatio: 2);
          final png = await frame.toByteData(format: ui.ImageByteFormat.png);
          frame.dispose();
          final target = File('../docs/ui/$name.png');
          await target.parent.create(recursive: true);
          await target.writeAsBytes(png!.buffer.asUint8List());
        });
      }

      await tester.enterText(
        find.byKey(const ValueKey('Số điện thoại hoặc Email')),
        'an@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('Mật khẩu')),
        'Example-Pass75',
      );
      await capture('dang-nhap');

      tester.view.physicalSize = const Size(390, 1160);
      await tester.tap(find.text('Đăng ký'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('Họ và tên')),
        'Nguyễn Văn An',
      );
      await tester.tap(find.text('Miền Bắc'));
      await tester.enterText(
        find.byKey(const ValueKey('Mật khẩu')),
        'Example-Pass75',
      );
      await tester.enterText(
        find.byKey(const ValueKey('Xác nhận mật khẩu')),
        'Example-Pass75',
      );
      await tester.tap(find.byType(Checkbox));
      await capture('dang-ky');
    },
    skip: !writePreviews,
  );
}
