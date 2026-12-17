import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'device_form.dart';
import 'ecowatt_ui.dart';

double? number(Object? value) => value == null ? null : double.parse('$value');

String kwh(Object? value) =>
    number(value)?.toStringAsFixed(2).replaceAll('.', ',') ?? '—';

String dong(Object? value) {
  final amount = number(value);
  if (amount == null) return '—';
  final digits = amount.round().toString();
  return "${digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')} đ";
}

String shortDate(Object? value) {
  final day = DateTime.parse(value as String);
  return '${day.day}/${day.month}';
}

const _homeGreen = Color(0xFF167D57);
const _homeInk = Color(0xFF162A22);
const _homeMuted = Color(0xFF536D61);
const _homeMint = Color(0xFFE1F3E9);
const _homeLine = Color(0xFFD1E5DA);
const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

class EnergyDashboard extends StatelessWidget {
  const EnergyDashboard({
    super.key,
    required this.name,
    required this.report,
    required this.onDevices,
    required this.onUsage,
    required this.onRefresh,
    this.onHistory,
  });

  final String name;
  final Map<String, dynamic> report;
  final VoidCallback onDevices;
  final ValueChanged<Map<String, dynamic>> onUsage;
  final Future<void> Function() onRefresh;
  final VoidCallback? onHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateTime.parse(report['today'] as String);
    final days = (report['series'] as List).cast<Map<String, dynamic>>();
    final leaders = (report['top_devices'] as List)
        .cast<Map<String, dynamic>>();
    final today = number(report['today_kwh']);
    final yesterday = days.length < 2
        ? null
        : number(days[days.length - 2]['kwh']);
    final delta = today != null && yesterday != null ? today - yesterday : null;
    final recorded = days
        .map((entry) => number(entry['kwh']))
        .whereType<double>()
        .toList();
    final mean = recorded.isEmpty
        ? null
        : recorded.reduce((a, b) => a + b) / recorded.length;
    final weekday = date.weekday == DateTime.sunday
        ? 'Chủ nhật'
        : 'Thứ ${date.weekday + 1}';
    final cost = report['today_cost_vnd'];
    final configured = report['rate_vnd'] != null;

    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Inter'),
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chào bạn, $name',
                          style: const TextStyle(
                            color: _homeInk,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.wb_sunny_outlined,
                              size: 14,
                              color: _homeGreen,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '$weekday, ${date.day} tháng ${date.month}',
                                style: const TextStyle(
                                  color: _homeMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF136F4D), Color(0xFF1E9368)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF136F4D).withValues(alpha: 0.24),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: _HeroPill(label: '● HÔM NAY'),
                        ),
                        if (delta != null)
                          Flexible(
                            child: _HeroPill(
                              label:
                                  '${delta >= 0 ? '+' : '−'}${kwh(delta.abs())} kWh',
                              tint: delta > 0
                                  ? Colors.amber.withValues(alpha: 0.25)
                                  : Colors.white.withValues(alpha: 0.20),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      today == null ? 'Chưa ghi sử dụng' : '${kwh(today)} kWh',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Điện năng ước tính hôm nay',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                    if (delta != null && yesterday! > 0) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${delta > 0
                            ? 'Tăng'
                            : delta < 0
                            ? 'Giảm'
                            : 'Chênh lệch'} ${kwh(delta.abs() / yesterday * 100)}% so với hôm qua',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.80),
                          fontSize: 11,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _HomeMetric(
                              label: 'CHI PHÍ THAM KHẢO',
                              value: dong(cost),
                              caption: configured
                                  ? 'Theo đơn giá bạn nhập'
                                  : 'Chưa đặt đơn giá',
                              onDark: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(left: 12),
                                child: _HomeMetric(
                                  label: 'ĐANG THEO DÕI',
                                  value: '${report['device_count']} thiết bị',
                                  caption: 'Trong hồ sơ gia đình',
                                  onDark: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              EnergyCard(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(child: _HomeTitle('Xu hướng 7 ngày qua')),
                      if (mean != null) ...[
                        const SizedBox(width: 6),
                        Flexible(child: _Pill(label: 'TB: ${kwh(mean)} kWh')),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Đơn vị: kWh',
                    style: TextStyle(color: _homeMuted, fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                  if (mean == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ghi thời lượng thiết bị để xem xu hướng theo ngày.',
                          ),
                          TextButton.icon(
                            onPressed: onDevices,
                            icon: const Icon(Icons.edit_note, size: 18),
                            label: const Text('Ghi sử dụng'),
                          ),
                        ],
                      ),
                    )
                  else
                    WeeklyBars(days: days),
                  if (onHistory != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: onHistory,
                        icon: const Icon(
                          Icons.calendar_month_outlined,
                          size: 18,
                        ),
                        label: const Text('Xem lịch sử điện năng'),
                      ),
                    ),
                ],
              ),
              Row(
                children: [
                  const Expanded(child: _HomeTitle('Thiết bị tiêu thụ nhiều')),
                  TextButton(
                    onPressed: onDevices,
                    child: const Text('Xem tất cả'),
                  ),
                ],
              ),
              if (leaders.isEmpty)
                Card(
                  child: ListTile(
                    title: const Text('Chưa có thiết bị nào được ghi hôm nay'),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: _homeGreen,
                    ),
                    onTap: onDevices,
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < leaders.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: _homeLine),
                        _LeadingDevice(
                          entry: leaders[i],
                          total: today,
                          onTap: () => onUsage(leaders[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _homeMint,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _homeLine),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: _homeGreen),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Số liệu dựa trên công suất định mức và thời lượng bạn ghi. Chi phí dùng đơn giá tham khảo trong cài đặt.',
                        style: TextStyle(
                          color: _homeMuted,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTitle extends StatelessWidget {
  const _HomeTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: _homeInk,
      fontSize: 15,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _HomeMetric extends StatelessWidget {
  const _HomeMetric({
    required this.label,
    required this.value,
    required this.caption,
    this.onDark = false,
  });

  final String label;
  final String value;
  final String caption;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final labelColor = onDark
        ? Colors.white.withValues(alpha: 0.78)
        : _homeMuted;
    final valueColor = onDark ? Colors.white : _homeInk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: labelColor,
            fontSize: 10,
            letterSpacing: .25,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(caption, style: TextStyle(color: labelColor, fontSize: 10)),
      ],
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label, this.tint});
  final String label;
  final Color? tint;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tint ?? Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _LeadingDevice extends StatelessWidget {
  const _LeadingDevice({
    required this.entry,
    required this.total,
    required this.onTap,
  });

  final Map<String, dynamic> entry;
  final double? total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final energy = number(entry['kwh'])!;
    final share = total != null && total! > 0
        ? (energy / total! * 100).round()
        : null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: _homeMint,
              foregroundColor: _homeGreen,
              child: Icon(
                deviceTypes[entry['category']]?.$2 ?? Icons.devices_outlined,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry['name'] as String,
                    style: const TextStyle(
                      color: _homeInk,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${entry['room']}${entry['archived'] == true ? ' · Đã lưu trữ' : ''}',
                    style: const TextStyle(color: _homeMuted, fontSize: 11),
                  ),
                  if (share != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (share.clamp(0, 100)) / 100,
                        minHeight: 5,
                        backgroundColor: _homeMint,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          _homeGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${kwh(energy)} kWh',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: _homeInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (share != null)
                    Text(
                      'Chiếm $share%',
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: _homeMuted, fontSize: 10),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WeeklyBars extends StatelessWidget {
  const WeeklyBars({super.key, required this.days, this.showDates = false});
  final List<Map<String, dynamic>> days;
  final bool showDates;

  @override
  Widget build(BuildContext context) {
    final values = days.map((entry) => number(entry['kwh'])).toList();
    final known = values.whereType<double>().toList();
    final largest = known.fold<double>(0, math.max);
    final mean = known.isEmpty
        ? null
        : known.reduce((a, b) => a + b) / known.length;
    final step = _axisStep(largest);
    final ceiling = step * 2;
    const plotHeight = 117.0;
    const axisStyle = TextStyle(color: _homeMuted, fontSize: 9);
    return Semantics(
      label: 'Biểu đồ điện năng theo ngày, đơn vị kWh',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            height: plotHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_axisLabel(ceiling), style: axisStyle),
                Text(_axisLabel(step), style: axisStyle),
                const Text('0', style: axisStyle),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: plotHeight,
                  child: CustomPaint(
                    painter: _WeeklyGuides(
                      mean == null ? null : mean / ceiling,
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < days.length; i++)
                      Expanded(
                        child: Tooltip(
                          message:
                              '${shortDate(days[i]['day'])}: ${values[i] == null ? 'chưa ghi' : '${kwh(values[i])} kWh'}',
                          child: Column(
                            children: [
                              SizedBox(
                                height: plotHeight,
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: values[i] == null
                                      ? const Text('—', style: axisStyle)
                                      : Container(
                                          width: 18,
                                          height: math.max(
                                            2,
                                            plotHeight * values[i]! / ceiling,
                                          ),
                                          decoration: BoxDecoration(
                                            color: i == days.length - 1
                                                ? _homeGreen
                                                : const Color(0xFFCEE5D9),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                                  top: Radius.circular(3),
                                                ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                showDates
                                    ? shortDate(days[i]['day'])
                                    : i == days.length - 1
                                    ? 'H.nay'
                                    : _weekdays[DateTime.parse(
                                            days[i]['day'] as String,
                                          ).weekday -
                                          1],
                                style: axisStyle.copyWith(
                                  color: i == days.length - 1
                                      ? _homeGreen
                                      : _homeMuted,
                                  fontWeight: i == days.length - 1
                                      ? FontWeight.w800
                                      : FontWeight.w400,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _axisStep(double largest) {
    if (largest == 0) return 1;
    final half = largest / 2;
    final magnitude = math
        .pow(10, (math.log(half) / math.ln10).floor())
        .toDouble();
    final scaled = half / magnitude;
    final nice = [1, 2, 2.5, 5, 10].firstWhere((step) => step >= scaled);
    return nice * magnitude;
  }

  String _axisLabel(double value) => value
      .toStringAsPrecision(2)
      .replaceFirst(RegExp(r'\.0+$'), '')
      .replaceAll('.', ',');
}

class _WeeklyGuides extends CustomPainter {
  const _WeeklyGuides(this.mean);
  final double? mean;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = _homeLine;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (mean == null || mean == 0) return;
    final y = size.height * (1 - mean!);
    final dash = Paint()..color = const Color(0xFF78A993);
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, size.width), y),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyGuides oldDelegate) =>
      mean != oldDelegate.mean;
}

class ForecastScreen extends StatefulWidget {
  const ForecastScreen({super.key, required this.api});
  final Api api;

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  int days = 7;
  late Future<Map<String, dynamic>> forecast = load();

  Future<Map<String, dynamic>> load() async =>
      await widget.api.request('forecasts?days=$days') as Map<String, dynamic>;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      SegmentedButton<int>(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? Colors.white : ecoMint,
          ),
          foregroundColor: const WidgetStatePropertyAll(ecoGreen),
          side: const WidgetStatePropertyAll(BorderSide(color: ecoLine)),
        ),
        segments: const [
          ButtonSegment(value: 7, label: Text('7 ngày tới')),
          ButtonSegment(value: 30, label: Text('30 ngày tới')),
        ],
        selected: {days},
        showSelectedIcon: false,
        onSelectionChanged: (value) => setState(() {
          days = value.single;
          forecast = load();
        }),
      ),
      const SizedBox(height: 12),
      FutureBuilder(
        future: forecast,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            );
          }
          if (snapshot.hasError) {
            return TextButton(
              onPressed: () => setState(() {
                forecast = load();
              }),
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            );
          }
          final data = snapshot.data!;
          final theme = Theme.of(context);
          final observed = data['recorded_days'] as int;
          final modelObserved = data['model_recorded_days'] as int?;
          final ready = data['total_kwh'] != null;
          final categories = (data['categories'] as List? ?? const [])
              .cast<Map<String, dynamic>>();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF19587B), Color(0xFF28749E)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF19587B).withValues(alpha: 0.22),
                      blurRadius: 16,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'ƯỚC TÍNH TIÊU THỤ $days NGÀY TỚI',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.trending_up,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ready ? '${kwh(data['total_kwh'])} kWh' : 'Chưa đủ dữ liệu',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _HomeMetric(
                              label: 'CHI PHÍ THAM KHẢO',
                              value: dong(data['cost_vnd']),
                              caption: ready
                                  ? 'Ước tính kỳ $days ngày'
                                  : 'Cần thêm dữ liệu',
                              onDark: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _HeroPill(
                      label: ready
                          ? 'Dựa trên ${modelObserved ?? observed} ngày có bản ghi'
                          : 'Cần thêm dữ liệu',
                    ),
                  ],
                ),
              ),
              EnergyCard(
                children: [
                  Text(
                    'Xu hướng tiêu thụ',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'kWh mỗi ngày · Chạm vào đường để xem giá trị',
                    style: TextStyle(color: ecoMuted, fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                  _ForecastChart(
                    history: (data['history'] as List)
                        .cast<Map<String, dynamic>>(),
                    projected: (data['projected'] as List)
                        .cast<Map<String, dynamic>>(),
                  ),
                ],
              ),
              EnergyCard(
                children: [
                  Text(
                    'Dự báo theo nhóm thiết bị',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (categories.isEmpty)
                    Text(
                      ready
                          ? 'Chưa có dữ liệu theo nhóm.'
                          : 'Cần ít nhất 3 ngày có bản ghi để ước tính theo nhóm.',
                    ),
                  for (final category in categories)
                    _ForecastCategoryRow(
                      data: category,
                      total: number(data['total_kwh']) ?? 0,
                      observed: observed,
                    ),
                  if (categories.isNotEmpty)
                    const Text(
                      'Ước tính dựa trên điện năng đã ghi. Số ngày có dữ liệu có thể khác nhau giữa các nhóm.',
                      style: TextStyle(color: ecoMuted, fontSize: 11),
                    ),
                ],
              ),
              EnergyCard(
                children: [
                  Text(
                    'Dữ liệu dùng để dự báo',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (modelObserved != null) ...[
                    const Text(
                      'Mô hình học máy dùng nhật ký trong 28 ngày gần nhất.',
                      style: TextStyle(color: ecoMuted, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    'Tuần gần nhất · $observed/7 ngày có bản ghi',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: observed / 7,
                      minHeight: 5,
                      backgroundColor: ecoMint,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${7 - observed} ngày chưa ghi · Cần ít nhất 3 ngày',
                    style: const TextStyle(color: ecoMuted, fontSize: 11),
                  ),
                ],
              ),
              EcoPanel(
                tint: ecoMint,
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const EcoIcon(
                    Icons.info_outline,
                    color: ecoBlue,
                    size: 30,
                  ),
                  title: Text(
                    ready
                        ? 'Đủ dữ liệu để ước tính'
                        : 'Chưa đủ dữ liệu để dự báo',
                  ),
                  subtitle: const Text(
                    'Dự báo dùng trung bình các ngày đã ghi và giả định thói quen sử dụng giữ nguyên.',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _ForecastCategoryRow extends StatelessWidget {
  const _ForecastCategoryRow({
    required this.data,
    required this.total,
    required this.observed,
  });

  final Map<String, dynamic> data;
  final double total;
  final int observed;

  @override
  Widget build(BuildContext context) {
    final type = deviceTypes[data['category']] ?? deviceTypes['other']!;
    final amount = number(data['total_kwh'])!;
    final share = total > 0 ? (amount / total).clamp(0.0, 1.0).toDouble() : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(type.$2, size: 18, color: ecoGreen),
              Text(
                type.$1,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text('${kwh(amount)} kWh'),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: share, backgroundColor: ecoMint),
          Text(
            '${data['recorded_days']}/$observed ngày có bản ghi cho nhóm',
            style: const TextStyle(color: ecoMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ForecastChart extends StatelessWidget {
  const _ForecastChart({required this.history, required this.projected});

  final List<Map<String, dynamic>> history;
  final List<Map<String, dynamic>> projected;

  @override
  Widget build(BuildContext context) {
    final past = <List<FlSpot>>[];
    var segment = <FlSpot>[];
    for (var index = 0; index < history.length; index++) {
      final value = number(history[index]['kwh']);
      if (value == null) {
        if (segment.isNotEmpty) past.add(segment);
        segment = [];
      } else {
        segment.add(FlSpot(index.toDouble(), value));
      }
    }
    if (segment.isNotEmpty) past.add(segment);
    if (past.isEmpty) return const Text('Chưa có dữ liệu để vẽ biểu đồ.');

    final future = [
      for (var index = 0; index < projected.length; index++)
        FlSpot(index.toDouble(), number(projected[index]['kwh'])!),
    ];
    final peak = [
      ...past.expand((points) => points),
      ...future,
    ].map((point) => point.y).reduce(math.max);
    final target = math.max(.1, peak * 1.08 / 3);
    final magnitude = math.pow(10, (math.log(target) / math.ln10).floor());
    final step =
        ([
                  1,
                  2,
                  2.5,
                  3,
                  5,
                  10,
                ].firstWhere((factor) => factor * magnitude >= target) *
                magnitude)
            .toDouble();

    return Semantics(
      label: 'Biểu đồ lịch sử và dự báo, đơn vị kWh mỗi ngày',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final historical = _ForecastPlot(
            days: history,
            segments: past,
            step: step,
          );
          if (future.isEmpty) return historical;
          final stacked =
              constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(210);
          final prediction = _ForecastPlot(
            days: projected,
            segments: [future],
            step: step,
            projected: true,
            showScale: stacked,
          );
          return stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [historical, const SizedBox(height: 8), prediction],
                )
              : Row(
                  children: [
                    Expanded(child: historical),
                    const SizedBox(width: 8),
                    Expanded(child: prediction),
                  ],
                );
        },
      ),
    );
  }
}

class _ForecastPlot extends StatelessWidget {
  const _ForecastPlot({
    required this.days,
    required this.segments,
    required this.step,
    this.projected = false,
    this.showScale = true,
  });

  final List<Map<String, dynamic>> days;
  final List<List<FlSpot>> segments;
  final double step;
  final bool projected;
  final bool showScale;

  @override
  Widget build(BuildContext context) {
    final color = projected ? ecoBlue : ecoGreen;
    final labels = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: ecoMuted, fontSize: 10);
    final last = math.max(1, days.length - 1).toDouble();
    final axisWidth = MediaQuery.textScalerOf(context).scale(28);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: projected ? const Color(0xFFF0F6FD) : const Color(0xFFF2F8F4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 9, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                projected ? 'Dự báo' : 'Lịch sử',
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 118,
              child: LineChart(
                LineChartData(
                  minX: -.17,
                  maxX: last + .17,
                  minY: 0,
                  maxY: step * 3,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) =>
                        const FlLine(color: Color(0xFFD8E5E0), strokeWidth: 1),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    bottomTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: showScale,
                        reservedSize: axisWidth,
                        interval: step,
                        getTitlesWidget: (_, meta) => SideTitleWidget(
                          meta: meta,
                          space: 4,
                          child: Text(
                            meta.formattedValue.replaceAll('.', ','),
                            style: labels,
                          ),
                        ),
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      tooltipPadding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      getTooltipColor: (_) => ecoInk,
                      getTooltipItems: (spots) => [
                        for (final spot in spots)
                          LineTooltipItem(
                            '${shortDate(days[spot.x.toInt()]['day'])}\n${kwh(spot.y)} kWh',
                            const TextStyle(color: Colors.white, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    for (final points in segments)
                      LineChartBarData(
                        spots: points,
                        color: color,
                        barWidth: 2.5,
                        isStrokeCapRound: true,
                        dashArray: projected ? [6, 5] : null,
                        belowBarData: BarAreaData(
                          show: !projected,
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x2D167D57), Color(0x03167D57)],
                          ),
                        ),
                        dotData: FlDotData(
                          show: !projected,
                          getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                            radius: 2.7,
                            color: color,
                            strokeWidth: 1.2,
                            strokeColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                duration: Duration.zero,
              ),
            ),
            const SizedBox(height: 7),
            Padding(
              padding: EdgeInsets.only(left: showScale ? axisWidth : 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(shortDate(days.first['day']), style: labels),
                  if (days.length > 1)
                    Text(shortDate(days.last['day']), style: labels),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EnergyCard extends StatelessWidget {
  const EnergyCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: _homeInk.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _homeLine),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFDCEFE4),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    ),
  );
}
