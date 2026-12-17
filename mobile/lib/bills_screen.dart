import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'energy_screen.dart';
import 'image_ocr.dart';
import 'usage_screen.dart';

const _status = {
  'paid': 'Đã thanh toán',
  'unpaid': 'Chưa thanh toán',
  'overdue': 'Quá hạn',
  'due_soon': 'Sắp đến hạn',
};

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, required this.api});
  final Api api;

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  late Future<List<Map<String, dynamic>>> bills = load();
  final saving = <String>{};

  Future<List<Map<String, dynamic>>> load() async =>
      (await widget.api.request('bills') as List).cast<Map<String, dynamic>>();

  Future<void> edit([Map<String, dynamic>? bill]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _BillForm(api: widget.api, bill: bill),
      ),
    );
    if (saved == true && mounted) reloadBills();
  }

  Future<void> remove(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa hóa đơn đã nhập?'),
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
    if (!mounted || confirmed != true || saving.contains(id)) return;
    setState(() => saving.add(id));
    try {
      await widget.api.request('bills/$id', method: 'DELETE');
      if (mounted) reloadBills();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => saving.remove(id));
    }
  }

  void reloadBills() => setState(() {
    bills = load();
  });

  Future<void> update(Map<String, dynamic> bill, bool paid) async {
    final id = bill['id'] as String;
    setState(() => saving.add(id));
    try {
      final updated =
          await widget.api.request(
                'bills/$id/payment',
                method: 'PATCH',
                data: {'paid': paid},
              )
              as Map<String, dynamic>;
      if (mounted) setState(() => bill.addAll(updated));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => saving.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hóa đơn điện')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: edit,
      backgroundColor: ecoGreen,
      foregroundColor: Colors.white,
      shape: const StadiumBorder(),
      icon: const Icon(Icons.add),
      label: const Text('Nhập hóa đơn'),
    ),
    body: FutureBuilder(
      future: bills,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: reloadBills,
              child: Text('${errorMessage(snapshot.error)} Thử lại'),
            ),
          );
        }
        final rows = snapshot.data!;
        final alerts = rows
            .where((bill) => ['overdue', 'due_soon'].contains(bill['status']))
            .length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          children: [
            EcoPanel(
              tint: ecoMint,
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const EcoIcon(Icons.receipt_long_outlined),
                title: const Text(
                  'Hóa đơn do bạn nhập',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  alerts == 0
                      ? 'Theo dõi kỳ điện và hạn thanh toán.'
                      : '$alerts hóa đơn sắp đến hạn hoặc đã quá hạn.',
                ),
              ),
            ),
            if (rows.isEmpty) const Text('Chưa có hóa đơn.'),
            for (final bill in rows)
              EnergyCard(
                children: [
                  Text(
                    'Kỳ ${(bill['period'] as String).substring(0, 7)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 5),
                  EcoBadge(
                    _status[bill['status']]!,
                    tint: ['overdue', 'due_soon'].contains(bill['status'])
                        ? const Color(0xFFF8EDDC)
                        : ecoMint,
                    foreground: ['overdue', 'due_soon'].contains(bill['status'])
                        ? const Color(0xFF80540E)
                        : ecoGreen,
                  ),
                  const SizedBox(height: 7),
                  Text('${dong(bill['amount_vnd'])} · ${kwh(bill['kwh'])} kWh'),
                  Text('Hạn thanh toán ${bill['due_on']}'),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Đã thanh toán'),
                    value: bill['paid'] as bool,
                    onChanged: saving.contains(bill['id'])
                        ? null
                        : (value) => update(bill, value!),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: saving.contains(bill['id'])
                            ? null
                            : () => edit(bill),
                        child: const Text('Sửa hóa đơn'),
                      ),
                      TextButton(
                        onPressed: saving.contains(bill['id'])
                            ? null
                            : () => remove(bill['id'] as String),
                        child: const Text('Xóa hóa đơn'),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}

class _BillForm extends StatefulWidget {
  const _BillForm({required this.api, this.bill});
  final Api api;
  final Map<String, dynamic>? bill;

  @override
  State<_BillForm> createState() => _BillFormState();
}

class _BillFormState extends State<_BillForm> {
  late final energy = TextEditingController(
    text: widget.bill?['kwh']?.toString(),
  );
  late final amount = TextEditingController(
    text: widget.bill?['amount_vnd']?.toString(),
  );
  final form = GlobalKey<FormState>();
  final today = vietnamToday();
  late DateTime period = widget.bill == null
      ? DateTime(today.year, today.month)
      : DateTime.parse(widget.bill!['period'] as String);
  late DateTime due = widget.bill == null
      ? today
      : DateTime.parse(widget.bill!['due_on'] as String);
  bool saving = false;
  bool scanning = false;
  bool periodConfirmed = true;
  bool dueConfirmed = true;
  String? scannedPath;

  Future<void> scanBill() async {
    if (saving || scanning) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp hóa đơn'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn ảnh hóa đơn'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => scanning = true);
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 3200,
      );
      if (image == null || !mounted) return;
      final text = (await readImageText(image.path)).trim();
      if (!mounted) return;
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Chưa đọc được chữ trên hóa đơn. Hãy chọn ảnh rõ hơn.',
            ),
          ),
        );
        return;
      }
      final draft =
          await widget.api.request(
                'ai/parse-bill',
                method: 'POST',
                data: {'text': text},
              )
              as Map;
      if (!mounted) return;
      final periodValue = DateTime.tryParse('${draft['period']}');
      final dueValue = DateTime.tryParse('${draft['due_on']}');
      setState(() {
        scannedPath = image.path;
        periodConfirmed = periodValue != null;
        dueConfirmed = dueValue != null;
        if (periodValue != null) period = periodValue;
        if (dueValue != null) due = dueValue;
        if (due.isBefore(period)) {
          dueConfirmed = false;
          due = period;
        }
        energy.text = draft['kwh']?.toString() ?? '';
        amount.text = draft['amount_vnd']?.toString() ?? '';
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  void dispose() {
    energy.dispose();
    amount.dispose();
    super.dispose();
  }

  Future<void> pickDate(bool pickingDue) async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: pickingDue ? due : period,
      firstDate: pickingDue ? period : DateTime(2000),
      lastDate: pickingDue
          ? DateTime(
              due.year > today.year + 2 ? due.year : today.year + 2,
              12,
              31,
            )
          : today,
      helpText: pickingDue
          ? 'Chọn hạn thanh toán'
          : 'Chọn một ngày trong tháng hóa đơn',
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (pickingDue) {
        due = chosen;
        dueConfirmed = true;
      } else {
        period = DateTime(chosen.year, chosen.month);
        periodConfirmed = true;
        if (due.isBefore(period)) {
          due = period;
          if (scannedPath != null) dueConfirmed = false;
        }
      }
    });
  }

  Future<void> save() async {
    if (saving || scanning || !form.currentState!.validate()) return;
    if (!periodConfirmed || !dueConfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chọn kỳ hóa đơn và hạn thanh toán trước khi lưu.'),
        ),
      );
      return;
    }
    setState(() => saving = true);
    try {
      final id = widget.bill?['id'];
      await widget.api.request(
        id == null ? 'bills' : 'bills/$id',
        method: id == null ? 'POST' : 'PUT',
        data: {
          'period': dateKey(period),
          'due_on': dateKey(due),
          'kwh': energy.text.trim().replaceAll(',', '.'),
          'amount_vnd': int.parse(amount.text.trim()),
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.bill == null ? 'Nhập hóa đơn điện' : 'Sửa hóa đơn điện',
      ),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.bill == null) ...[
            OutlinedButton.icon(
              onPressed: saving || scanning ? null : scanBill,
              icon: const Icon(Icons.document_scanner_outlined),
              label: Text(
                scanning ? 'Đang đọc hóa đơn…' : 'Đọc ảnh hóa đơn bằng OCR',
              ),
            ),
            const Text(
              'Ảnh được đọc trên điện thoại. Backend nhận phần chữ để gợi ý thông tin.',
              style: TextStyle(fontSize: 11, color: ecoMuted),
            ),
          ],
          if (scannedPath != null) ...[
            const SizedBox(height: 8),
            Image.file(
              File(scannedPath!),
              height: 140,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text('Không xem lại được ảnh.'),
            ),
            const Text(
              'Kiểm tra với ảnh gốc và điền các mục còn thiếu trước khi lưu.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
          OutlinedButton.icon(
            onPressed: saving || scanning ? null : () => pickDate(false),
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(
              periodConfirmed
                  ? 'Kỳ tháng ${period.month}/${period.year}'
                  : 'Chọn kỳ hóa đơn',
            ),
          ),
          OutlinedButton.icon(
            onPressed: saving || scanning ? null : () => pickDate(true),
            icon: const Icon(Icons.event_outlined),
            label: Text(
              dueConfirmed
                  ? 'Hạn thanh toán ${due.day}/${due.month}/${due.year}'
                  : 'Chọn hạn thanh toán',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: energy,
            enabled: !saving && !scanning,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Điện năng trên hóa đơn',
              suffixText: 'kWh',
            ),
            validator: (value) =>
                RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(value!.trim())
                ? null
                : 'Nhập kWh với tối đa hai chữ số thập phân.',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: amount,
            enabled: !saving && !scanning,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Số tiền trên hóa đơn',
              suffixText: 'đ',
            ),
            validator: (value) => RegExp(r'^\d+$').hasMatch(value!.trim())
                ? null
                : 'Nhập số tiền bằng số nguyên.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: saving || scanning ? null : save,
            child: const Text('Lưu hóa đơn'),
          ),
        ],
      ),
    ),
  );
}
