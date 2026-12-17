import 'package:ecowatt_ai/api.dart';
import 'package:ecowatt_ai/energy_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('forecast charts both series and changes the API horizon', (
    tester,
  ) async {
    final api = _ForecastApi();
    addTearDown(api.http.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ForecastScreen(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.paths, ['forecasts?days=7']);
    final charts = find.byType(LineChart);
    expect(charts, findsNWidgets(2));
    final history = tester.widget<LineChart>(charts.first).data;
    expect(
      history.lineBarsData.expand((line) => line.spots).map((spot) => spot.x),
      [0, 2, 4, 5, 6],
    );
    expect(history.maxY, tester.widget<LineChart>(charts.last).data.maxY);
    expect(find.text('7/11'), findsOneWidget);
    expect(find.text('9/11'), findsOneWidget);
    expect(find.text('7,00 kWh'), findsOneWidget);
    expect(find.text('Dựa trên 25 ngày có bản ghi'), findsOneWidget);
    await tester.tap(find.text('30 ngày tới'));
    await tester.pumpAndSettle();
    expect(api.paths.last, 'forecasts?days=30');
    expect(find.text('30,00 kWh'), findsOneWidget);
    expect(find.text('Dựa trên 3 ngày có bản ghi'), findsOneWidget);
    expect(tester.widget<LineChart>(charts.first).data.maxX, history.maxX);
    expect(find.text('8/12'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Điều hòa'), 200);
    expect(find.text('15,00 kWh'), findsOneWidget);
    expect(find.text('2/3 ngày có bản ghi cho nhóm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _ForecastApi extends Api {
  final paths = <String>[];

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    paths.add(path);
    final horizon = int.parse(path.split('=').last);
    return {
      'total_kwh': '$horizon',
      'cost_vnd': null,
      'recorded_days': horizon == 7 ? 5 : 3,
      if (horizon == 7) 'model_recorded_days': 25,
      'categories': [
        {'category': 'ac', 'recorded_days': 2, 'total_kwh': '${horizon / 2}'},
      ],
      'history': [
        for (var day = 1; day <= 7; day++)
          {
            'day': '2026-11-0$day',
            'kwh': (day.isOdd && day < 7) || (horizon == 7 && day >= 6)
                ? '1'
                : null,
          },
      ],
      'projected': [
        for (var day = 1; day <= horizon; day++)
          {
            'day': DateTime(
              2026,
              11,
              day + 8,
            ).toIso8601String().split('T').first,
            'kwh': '1',
          },
      ],
    };
  }
}
