import 'dart:io';
import 'dart:ui' as ui;

import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/household.dart';
import 'package:ecowatt_ai/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const writePreviews = bool.fromEnvironment('WRITE_LANDING_PREVIEWS');
  setUpAll(() async {
    if (!writePreviews) return;
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets(
    'renders onboarding and the populated household dashboard',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _PreviewApi();
      addTearDown(api.http.close);
      final boundary = GlobalKey();

      Future<void> capture(Widget screen, String name) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: 'Inter',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF167D57),
                  primary: const Color(0xFF167D57),
                ),
                scaffoldBackgroundColor: const Color(0xFFE8F9F1),
                appBarTheme: const AppBarTheme(
                  backgroundColor: Colors.transparent,
                ),
                filledButtonTheme: FilledButtonThemeData(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                cardTheme: CardThemeData(
                  color: Colors.white,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: Color(0xFFD3E6DA)),
                  ),
                ),
                navigationBarTheme: const NavigationBarThemeData(
                  backgroundColor: Colors.white,
                  indicatorColor: Color(0xFFDCEFE4),
                  height: 68,
                ),
              ),
              home: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final frame = await render.toImage(pixelRatio: 2);
          final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
          frame.dispose();
          final output = File('../docs/ui/$name.png');
          await output.parent.create(recursive: true);
          await output.writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      await capture(
        OnboardingScreen(api: api, onHome: () {}, onScan: () {}),
        'onboarding',
      );
      api.configured = true;
      tester.view.physicalSize = const Size(390, 960);
      await capture(
        Household(
          api: api,
          account: const {'name': 'Gia đình An'},
          onSignedOut: () {},
        ),
        'trang-chu',
      );
    },
    skip: !writePreviews,
  );
}

class _PreviewApi extends Api {
  bool configured = false;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    return {
      'today': '2026-11-10',
      'today_kwh': '8.5',
      'today_cost_vnd': '21250',
      'rate_vnd': configured ? '2500' : null,
      'device_count': configured ? 5 : 0,
      'series': [
        for (final (index, amount) in [
          '6.7',
          '7.4',
          '8.2',
          '7.1',
          '7.8',
          '9.3',
          '8.5',
        ].indexed)
          {
            'day': DateTime(
              2026,
              11,
              4 + index,
            ).toIso8601String().split('T').first,
            'kwh': amount,
          },
      ],
      'top_devices': [
        {
          'id': 'ac',
          'name': 'Điều hòa Inverter',
          'room': 'Phòng ngủ',
          'category': 'ac',
          'kwh': '4.2',
        },
        {
          'id': 'fridge',
          'name': 'Tủ lạnh 2 cánh',
          'room': 'Nhà bếp',
          'category': 'fridge',
          'kwh': '1.8',
        },
        {
          'id': 'fan',
          'name': 'Quạt đứng',
          'room': 'Phòng khách',
          'category': 'fan',
          'kwh': '0.6',
        },
      ],
    };
  }
}
