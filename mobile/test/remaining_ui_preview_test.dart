import 'dart:io';
import 'dart:ui' as ui;

import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/bills_screen.dart';
import 'package:ecowatt_ai/device_form.dart';
import 'package:ecowatt_ai/ecowatt_ui.dart';
import 'package:ecowatt_ai/household.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const previews = bool.fromEnvironment('WRITE_REMAINING_UI_PREVIEWS');
  setUpAll(() async {
    if (!previews) return;
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets('renders remaining screens and checks compact layouts', (
    tester,
  ) async {
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(picker, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = _PreviewApi();
    addTearDown(api.http.close);
    final boundary = GlobalKey();

    Widget household(int page) => Household(
      key: ValueKey(page),
      initialPage: page,
      api: api,
      account: const {'name': 'Nguyễn Văn An', 'email': 'an@example.com'},
      onSignedOut: () {},
      onOpenOnboarding: () {},
    );

    Future<void> mount(Widget screen) async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: 'Inter',
              colorScheme: ColorScheme.fromSeed(
                seedColor: ecoGreen,
                primary: ecoGreen,
              ),
              scaffoldBackgroundColor: const Color(0xFFE8F9F1),
              appBarTheme: const AppBarTheme(
                backgroundColor: Colors.transparent,
              ),
              cardTheme: CardThemeData(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: ecoLine),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: ecoLine),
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
    }

    Future<void> capture(String name) async {
      if (!previews) return;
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

    Future<void> scrollTo(String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await mount(household(1));
    expect(find.text('Điều hòa Daikin Inverter'), findsOneWidget);
    await capture('thiet-bi');
    await mount(DeviceForm(api: api, device: api.devices.first));
    await capture('chinh-sua-thiet-bi');
    await scrollTo('Ước tính tiêu thụ');
    await capture('thoi-gian-su-dung');
    await mount(household(2));
    await capture('quet-nhan');
    await mount(household(3));
    await capture('du-bao');
    await tester.tap(find.text('30 ngày tới'));
    await tester.pumpAndSettle();
    await capture('du-bao-30-ngay');
    await mount(household(4));
    await capture('tiet-kiem');
    await mount(household(5));
    await capture('ho-so');
    await scrollTo('HỖ TRỢ VÀ TÀI KHOẢN');
    await capture('cai-dat');
    await mount(BillsScreen(api: api));
    await capture('hoa-don');

    tester.view.physicalSize = const Size(320, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    for (final page in [1, 2, 4, 5, 3]) {
      await mount(household(page));
    }
    await tester.tap(find.text('30 ngày tới'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await mount(DeviceForm(api: api, device: api.devices.first));
    await scrollTo('Ước tính tiêu thụ');
  });
}

class _PreviewApi extends Api {
  final devices = [
    {
      'id': 'ac',
      'name': 'Điều hòa Daikin Inverter',
      'room': 'Phòng ngủ',
      'category': 'ac',
      'watts': '1200',
      'minutes': 360,
      'daily_kwh': '7.2',
      'inverter': true,
    },
    {
      'id': 'fridge',
      'name': 'Tủ lạnh Panasonic 255L',
      'room': 'Nhà bếp',
      'category': 'fridge',
      'watts': '150',
      'minutes': 720,
      'daily_kwh': '1.8',
      'inverter': false,
    },
    {
      'id': 'fan',
      'name': 'Quạt đứng Senko',
      'room': 'Phòng khách',
      'category': 'fan',
      'watts': '75',
      'minutes': 480,
      'daily_kwh': '0.6',
      'inverter': false,
    },
    {
      'id': 'tv',
      'name': 'Tivi Sony 55 inch',
      'room': 'Phòng khách',
      'category': 'tv',
      'watts': '100',
      'minutes': 180,
      'daily_kwh': '0.3',
      'inverter': false,
    },
    {
      'id': 'cooker',
      'name': 'Nồi cơm điện Cuckoo',
      'room': 'Nhà bếp',
      'category': 'cooker',
      'watts': '650',
      'minutes': null,
      'daily_kwh': null,
      'inverter': false,
    },
  ];

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    if (path == 'devices') return devices;
    if (path == 'settings/rate' || path == 'energy/summary') {
      return {'rate_vnd': '2500'};
    }
    if (path.startsWith('forecasts')) {
      final horizon = int.parse(path.split('=').last);
      return {
        'total_kwh': '${8.34 * horizon}',
        'cost_vnd': '${20850 * horizon}',
        'recorded_days': 5,
        'categories': [
          {'category': 'ac', 'recorded_days': 5, 'total_kwh': '${6 * horizon}'},
          {
            'category': 'fridge',
            'recorded_days': 5,
            'total_kwh': '${2.34 * horizon}',
          },
        ],
        'history': [
          for (final (i, value) in [
            null,
            '6.8',
            '7.4',
            '9.2',
            null,
            '7.3',
            '8.1',
          ].indexed)
            {
              'day': DateTime(
                2026,
                11,
                3 + i,
              ).toIso8601String().split('T').first,
              'kwh': value,
            },
        ],
        'projected': [
          for (var offset = 0; offset < horizon; offset++)
            {
              'day': DateTime(
                2026,
                11,
                11 + offset,
              ).toIso8601String().split('T').first,
              'kwh': '8.34',
            },
        ],
      };
    }
    if (path == 'recommendations') {
      return [
        {
          'device_id': 'ac',
          'device_name': 'Điều hòa Daikin',
          'room': 'Phòng ngủ',
          'mean_minutes': 360,
          'recorded_days': 5,
          'daily_saving_kwh': '0.60',
          'daily_saving_vnd': '1500',
          'applied': false,
        },
        {
          'device_id': 'fan',
          'device_name': 'Quạt đứng Senko',
          'room': 'Phòng khách',
          'mean_minutes': 480,
          'recorded_days': 6,
          'daily_saving_kwh': '0.0375',
          'daily_saving_vnd': '94',
          'applied': true,
        },
      ];
    }
    if (path == 'bills') {
      return [
        {
          'id': 'bill-1',
          'period': '2026-11-01',
          'due_on': '2026-11-15',
          'status': 'due_soon',
          'paid': false,
          'amount_vnd': 301250,
          'kwh': '120.50',
        },
      ];
    }
    throw StateError(path);
  }
}
