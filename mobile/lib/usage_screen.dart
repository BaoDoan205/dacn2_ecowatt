import 'package:flutter/material.dart';

import 'api.dart';
import 'ecowatt_ui.dart';

DateTime vietnamToday() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime(now.year, now.month, now.day);
}

String dateKey(DateTime day) => day.toIso8601String().split('T').first;

class UsageScreen extends StatefulWidget {
  const UsageScreen({
    super.key,
    required this.api,
    required this.device,
    required this.onSaved,
  });

  final Api api;
  final Map<String, dynamic> device;
  final VoidCallback onSaved;

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  final form = GlobalKey<FormState>();
  final minutes = TextEditingController();
  DateTime day = vietnamToday();
  late final path = 'devices/${widget.device['id']}/usage';
  late Future<List<Map<String, dynamic>>> history = load();
  bool saving = false;

  Future<List<Map<String, dynamic>>> load() async =>
      (await widget.api.request(path) as List).cast<Map<String, dynamic>>();

  void reloadHistory() => setState(() {
    history = load();
  });

  @override
  void dispose() {
    minutes.dispose();
    super.dispose();
  }

  Future<void> selectDay(List<Map<String, dynamic>> logs) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2000),
      lastDate: vietnamToday(),
      helpText: 'Chọn ngày sử dụng',
    );
    if (selected == null || !mounted) return;
    final match = logs.where((entry) => entry['day'] == dateKey(selected));
    setState(() {
      day = selected;
      minutes.text = match.isEmpty ? '' : '${match.first['minutes']}';
    });
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.api.request(
        '$path/${dateKey(day)}',
        method: 'PUT',
        data: {'minutes': int.parse(minutes.text.trim())},
      );
      if (!mounted) return;
      widget.onSaved();
      reloadHistory();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu thời lượng sử dụng.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final archived = widget.device['archived'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(widget.device['name'] as String)),
      body: FutureBuilder(
        future: history,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: reloadHistory,
                child: Text('${errorMessage(snapshot.error)} Thử lại'),
              ),
            );
          }
          final logs = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const EcoSectionLabel('NHẬT KÝ ĐIỆN NĂNG'),
              if (!archived)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Ghi thời gian sử dụng',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          OutlinedButton.icon(
                            onPressed: saving ? null : () => selectDay(logs),
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text('${day.day}/${day.month}/${day.year}'),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: minutes,
                            enabled: !saving,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Thời lượng đã dùng',
                              suffixText: 'phút',
                            ),
                            validator: (value) {
                              final amount = int.tryParse(value?.trim() ?? '');
                              return amount == null ||
                                      amount < 0 ||
                                      amount > 1440
                                  ? 'Nhập số phút nguyên từ 0 đến 1440.'
                                  : null;
                            },
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Lưu lại cùng ngày sẽ cập nhật thời lượng của ngày đó.',
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: saving ? null : save,
                            child: Text(
                              saving ? 'Đang lưu…' : 'Lưu thời lượng',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Text(
                'Lịch sử sử dụng',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (logs.isEmpty) const Text('Chưa có ngày nào được ghi.'),
              for (final log in logs)
                Card(
                  child: ListTile(
                    leading: const EcoIcon(Icons.schedule),
                    title: Text(log['day'] as String),
                    subtitle: Text(
                      '${log['minutes']} phút · ${log['watts']} W',
                    ),
                    trailing: Text(
                      '${double.parse(log['kwh'] as String).toStringAsFixed(3)} kWh',
                    ),
                    onTap: archived || saving
                        ? null
                        : () => setState(() {
                            day = DateTime.parse(log['day'] as String);
                            minutes.text = '${log['minutes']}';
                          }),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
