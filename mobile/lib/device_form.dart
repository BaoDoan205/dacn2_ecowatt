import 'package:flutter/material.dart';
import 'api.dart';
import 'ecowatt_ui.dart';

const deviceTypes = {
  'ac': ('Điều hòa', Icons.ac_unit),
  'fridge': ('Tủ lạnh', Icons.kitchen_outlined),
  'fan': ('Quạt điện', Icons.air),
  'tv': ('Tivi', Icons.tv),
  'heater': ('Bình nóng', Icons.water_drop_outlined),
  'washer': ('Máy giặt', Icons.local_laundry_service_outlined),
  'cooker': ('Nồi cơm', Icons.rice_bowl_outlined),
  'other': ('Khác', Icons.more_horiz),
};

const _preferredPeriods = {
  'overnight': 'Ban đêm',
  'evening': 'Buổi tối',
  'daytime': 'Ban ngày',
};

class DeviceForm extends StatefulWidget {
  const DeviceForm({
    super.key,
    required this.api,
    this.device,
    this.ocrWatts,
    this.suggestedCategory,
  });
  final Api api;
  final Map<String, dynamic>? device;
  final String? ocrWatts;
  final String? suggestedCategory;

  @override
  State<DeviceForm> createState() => _DeviceFormState();
}

class _DeviceFormState extends State<DeviceForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.device?['name'] as String?,
  );
  late final room = TextEditingController(
    text: widget.device?['room'] as String?,
  );
  late final watts = TextEditingController(
    text: (widget.device?['watts'] as String?) ?? widget.ocrWatts,
  );
  late String powerSource =
      (widget.device?['power_source'] as String?) ??
      (widget.ocrWatts == null ? 'manual' : 'ocr_confirmed');
  late String category =
      widget.device?['category'] as String? ??
      widget.suggestedCategory ??
      'other';
  late bool inverter = widget.device?['inverter'] as bool? ?? false;
  late int? minutes = widget.device?['minutes'] as int?;
  bool busy = false;
  late String? preferredPeriod = widget.device?['preferred_period'] as String?;
  late final Future<double?> rate = loadRate();

  Future<double?> loadRate() async {
    try {
      final response = await widget.api.request('settings/rate') as Map;
      final value = response['rate_vnd'];
      return value == null ? null : double.tryParse('$value');
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    name.dispose();
    room.dispose();
    watts.dispose();
    super.dispose();
  }

  String get power => watts.text.trim().replaceAll(',', '.');
  bool get validPower {
    final value = double.tryParse(power);
    return value != null &&
        value > 0 &&
        value <= 100000 &&
        RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(power);
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    final id = widget.device?['id'];
    await write(
      id == null ? 'devices' : 'devices/$id',
      id == null ? 'POST' : 'PUT',
      {
        'name': name.text.trim(),
        'room': room.text.trim(),
        'watts': power,
        'category': category,
        'inverter': inverter,
        'minutes': minutes,
        'power_source': powerSource,
        'preferred_period': preferredPeriod,
      },
    );
  }

  Future<void> remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa thiết bị?'),
        content: Text(
          '${name.text} sẽ được lưu trữ. Nhật ký sử dụng vẫn có trong lịch sử.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await write('devices/${widget.device!['id']}', 'DELETE');
    }
  }

  Future<void> write(
    String path,
    String method, [
    Map<String, dynamic>? data,
  ]) async {
    setState(() => busy = true);
    try {
      await widget.api.request(path, method: method, data: data);
      if (!mounted) return;
      setState(() => busy = false);
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.device != null;
    final estimate = validPower && minutes != null
        ? double.parse(power) * minutes! / 60000
        : null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                editing ? 'Chỉnh sửa thiết bị' : 'Thêm thiết bị',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (editing)
                Text(
                  '${widget.device!['name']} · ${widget.device!['room']}',
                  style: const TextStyle(color: ecoMuted, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          actions: [
            if (editing)
              IconButton(
                tooltip: 'Xóa thiết bị',
                onPressed: busy ? null : remove,
                icon: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
          ],
        ),
        body: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                section(context, 'Thông tin cơ bản', Icons.info_outline, [
                  TextFormField(
                    controller: name,
                    enabled: !busy,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Tên thiết bị',
                      counterText: '',
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Nhập tên thiết bị.' : null,
                  ),
                  const SizedBox(height: 12),
                  const Text('Danh mục thiết bị'),
                  const SizedBox(height: 6),
                  categoryGrid(),
                  const SizedBox(height: 8),
                  const Text('Vị trí / Không gian sinh hoạt'),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final label in [
                        'Phòng ngủ',
                        'Phòng khách',
                        'Nhà bếp',
                        'Phòng tắm',
                        'Ban công',
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: room.text == label,
                          onSelected: busy
                              ? null
                              : (_) => setState(() => room.text = label),
                        ),
                    ],
                  ),
                  TextFormField(
                    controller: room,
                    enabled: !busy,
                    maxLength: 60,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Tên phòng',
                      counterText: '',
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Nhập hoặc chọn phòng.' : null,
                  ),
                ]),
                section(context, 'Công suất & Công nghệ', Icons.bolt, [
                  TextFormField(
                    controller: watts,
                    enabled: !busy,
                    onChanged: (_) => setState(() => powerSource = 'manual'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Công suất định mức',
                      suffixText: 'W',
                    ),
                    validator: (_) => validPower
                        ? null
                        : 'Nhập công suất trên 0 đến 100.000 W.',
                  ),
                  if (powerSource == 'ocr_confirmed')
                    const Text(
                      'Công suất từ nhãn OCR đã chọn. Hãy đối chiếu trước khi lưu.',
                    ),
                  if (category == 'ac') ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Mức công suất minh họa',
                      style: TextStyle(fontSize: 11, color: ecoMuted),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final value in ['800', '1000', '1200', '1500'])
                          ChoiceChip(
                            label: Text('$value W'),
                            selected: power == value,
                            onSelected: busy
                                ? null
                                : (_) => setState(() {
                                    watts.text = value;
                                    powerSource = 'manual';
                                  }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 5),
                  Material(
                    color: ecoMint,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      title: const Text(
                        'Công nghệ biến tần Inverter',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: const Text(
                        'Thông tin trên nhãn thiết bị',
                        style: TextStyle(fontSize: 11, color: ecoMuted),
                      ),
                      value: inverter,
                      onChanged: busy
                          ? null
                          : (value) => setState(() => inverter = value),
                    ),
                  ),
                ]),
                section(context, 'Thói quen sử dụng', Icons.schedule, [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Đặt thời lượng trung bình'),
                    value: minutes != null,
                    onChanged: busy
                        ? null
                        : (value) =>
                              setState(() => minutes = value ? 60 : null),
                  ),
                  if (minutes != null) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: EcoBadge(
                        '${minutes! ~/ 60} giờ ${minutes! % 60} phút/ngày',
                      ),
                    ),
                    Slider(
                      value: minutes!.toDouble(),
                      max: 1440,
                      divisions: 48,
                      label: '${minutes!} phút',
                      onChanged: busy
                          ? null
                          : (value) => setState(() => minutes = value.round()),
                    ),
                    Row(
                      children: [
                        IconButton.outlined(
                          tooltip: 'Giảm 30 phút',
                          onPressed: busy || minutes == 0
                              ? null
                              : () => step(-30),
                          icon: const Icon(Icons.remove),
                        ),
                        const Expanded(
                          child: Text(
                            'Bước nhảy 30 phút',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                        IconButton.outlined(
                          tooltip: 'Tăng 30 phút',
                          onPressed: busy || minutes == 1440
                              ? null
                              : () => step(30),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 18),
                  const Text(
                    'Khung giờ thường sử dụng',
                    style: TextStyle(fontSize: 11, color: ecoMuted),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final period in _preferredPeriods.entries)
                        ChoiceChip(
                          label: Text(period.value),
                          selected: preferredPeriod == period.key,
                          onSelected: busy
                              ? null
                              : (selected) => setState(
                                  () => preferredPeriod = selected
                                      ? period.key
                                      : null,
                                ),
                        ),
                    ],
                  ),
                ]),
                section(context, 'Ước tính tiêu thụ', Icons.query_stats, [
                  if (estimate == null)
                    const Text('Nhập công suất và thời lượng để xem ước tính.')
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _EstimateTile(
                            label: 'Điện tiêu thụ dự kiến',
                            value: '${estimate.toStringAsFixed(2)} kWh/ngày',
                            detail:
                                '${(estimate * 30).toStringAsFixed(2)} kWh / 30 ngày',
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: FutureBuilder(
                            future: rate,
                            builder: (context, snapshot) {
                              final cost = snapshot.data == null
                                  ? null
                                  : estimate * snapshot.data!;
                              return _EstimateTile(
                                label: 'Chi phí tham khảo',
                                value: cost == null
                                    ? '—'
                                    : '${cost.toStringAsFixed(0)} đ/ngày',
                                detail:
                                    snapshot.connectionState !=
                                        ConnectionState.done
                                    ? 'Đang tải đơn giá…'
                                    : cost == null
                                    ? 'Chưa có đơn giá'
                                    : '${(cost * 30).toStringAsFixed(0)} đ / 30 ngày',
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tính theo công suất định mức và thời lượng. Inverter được lưu như thông tin thiết bị.',
                    style: TextStyle(fontSize: 11, color: ecoMuted),
                  ),
                ], tint: ecoMint),
              ],
            ),
          ),
        ),
        bottomNavigationBar: ColoredBox(
          color: Colors.white,
          child: SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                OutlinedButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : save,
                    icon: const Icon(Icons.check),
                    label: Text(
                      busy
                          ? 'Đang lưu…'
                          : editing
                          ? 'Lưu thay đổi'
                          : 'Lưu thiết bị',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void step(int amount) =>
      setState(() => minutes = (minutes! + amount).clamp(0, 1440).toInt());

  Widget categoryGrid() => LayoutBuilder(
    builder: (context, constraints) {
      final columns = MediaQuery.textScalerOf(context).scale(12) > 16 ? 2 : 4;
      final width = (constraints.maxWidth - (columns - 1) * 6) / columns;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final entry in deviceTypes.entries)
            SizedBox(
              width: width,
              child: Semantics(
                selected: category == entry.key,
                child: OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => setState(() => category = entry.key),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 9,
                    ),
                    minimumSize: const Size(0, 64),
                    foregroundColor: ecoInk,
                    backgroundColor: category == entry.key
                        ? ecoMint
                        : Colors.white,
                    side: BorderSide(
                      color: category == entry.key ? ecoGreen : ecoLine,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(entry.value.$2, color: ecoGreen, size: 19),
                      const SizedBox(height: 4),
                      Text(
                        entry.value.$1,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget section(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children, {
    Color tint = Colors.white,
  }) => EcoPanel(
    tint: tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const Divider(height: 22),
        ...children,
      ],
    ),
  );
}

class _EstimateTile extends StatelessWidget {
  const _EstimateTile({
    required this.label,
    required this.value,
    required this.detail,
  });
  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) => EcoPanel(
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: ecoMuted)),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            color: ecoInk,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(detail, style: const TextStyle(fontSize: 10, color: ecoMuted)),
      ],
    ),
  );
}
