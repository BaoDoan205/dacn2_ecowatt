import 'package:flutter/material.dart';

import 'api.dart';
import 'energy_screen.dart';
import 'ecowatt_ui.dart';
import 'savings_goal_screen.dart';
import 'savings_scenario_screen.dart';

class RecommendationScreen extends StatefulWidget {
  const RecommendationScreen({super.key, required this.api});

  final Api api;

  @override
  State<RecommendationScreen> createState() => _RecommendationScreenState();
}

class _RecommendationScreenState extends State<RecommendationScreen> {
  late Future<List<Map<String, dynamic>>> items = load();
  final saving = <String>{};
  bool? appliedFilter;

  Future<List<Map<String, dynamic>>> load() async =>
      (await widget.api.request('recommendations') as List)
          .cast<Map<String, dynamic>>();

  Future<void> apply(Map<String, dynamic> entry, bool selected) async {
    final id = entry['device_id'] as String;
    setState(() => saving.add(id));
    try {
      await widget.api.request(
        'recommendations/$id/status',
        method: 'PUT',
        data: {'applied': selected},
      );
      if (mounted) setState(() => entry['applied'] = selected);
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

  void showDetails(Map<String, dynamic> entry) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              EcoBadge('${entry['device_name']} · ${entry['room']}'),
              const SizedBox(height: 10),
              const Text(
                'Điều chỉnh thời gian sử dụng',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Thiết bị có ${entry['recorded_days']} ngày đã ghi. Mức giảm dự kiến tính theo công suất đã ghi và tối đa 30 phút mỗi ngày.',
              ),
              const SizedBox(height: 10),
              impact(entry),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  apply(entry, !(entry['applied'] as bool));
                },
                child: Text(
                  entry['applied'] == true
                      ? 'Bỏ đánh dấu đã áp dụng'
                      : 'Đánh dấu đã áp dụng',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget impact(Map<String, dynamic> entry) {
    final daily = number(entry['daily_saving_vnd']);
    return EcoPanel(
      tint: ecoMint,
      padding: const EdgeInsets.all(9),
      child: Row(
        children: [
          const Icon(Icons.bolt_outlined, color: ecoGreen, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ước tính giảm',
                  style: TextStyle(color: ecoMuted, fontSize: 10),
                ),
                Text(
                  '~${kwh(entry['daily_saving_kwh'])} kWh/ngày',
                  style: const TextStyle(
                    color: ecoInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (daily != null)
                  Text(
                    '~${dong(daily)}/ngày',
                    style: const TextStyle(color: ecoMuted, fontSize: 11),
                  ),
              ],
            ),
          ),
          if (daily != null)
            Flexible(
              child: EcoBadge(
                '~${dong(daily * 30)}/30 ngày',
                tint: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(() {
              items = load();
            }),
            child: Text('${errorMessage(snapshot.error)} Thử lại'),
          ),
        );
      }
      final rows = snapshot.data!;
      final visible = rows
          .where(
            (entry) =>
                appliedFilter == null || entry['applied'] == appliedFilter,
          )
          .toList();
      final total = rows.fold<double>(
        0,
        (sum, entry) => sum + number(entry['daily_saving_kwh'])!,
      );
      final costs = rows
          .map((entry) => number(entry['daily_saving_vnd']))
          .whereType<double>()
          .toList();
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => SavingsGoalScreen(api: widget.api),
              ),
            ),
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Tiết kiệm theo mục tiêu'),
          ),
          EnergyCard(
            children: [
              EcoBadge('◆ ${rows.length} gợi ý tối ưu điện năng'),
              const SizedBox(height: 9),
              const Text(
                'Tiềm năng giảm ước tính',
                style: TextStyle(color: ecoMuted, fontSize: 12),
              ),
              Text(
                rows.isEmpty ? 'Chưa có ước tính' : '~${kwh(total)} kWh/ngày',
                style: const TextStyle(
                  color: ecoGreen,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (rows.isNotEmpty && costs.length == rows.length)
                Text(
                  'Tương đương ~${dong(costs.reduce((a, b) => a + b))}/ngày',
                  style: const TextStyle(
                    color: ecoInk,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              const Divider(height: 20, color: ecoLine),
              const Text(
                'Dựa trên thời lượng đã ghi của 7 ngày trước hôm nay.',
                style: TextStyle(color: ecoMuted, fontSize: 11),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => SavingsScenarioScreen(api: widget.api),
                  ),
                ),
                icon: const Icon(Icons.compare_arrows),
                label: const Text('So sánh kịch bản'),
              ),
            ],
          ),
          const Text(
            'Đề xuất ưu tiên',
            style: TextStyle(
              color: ecoInk,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          Wrap(
            spacing: 5,
            children: [
              for (final (status, label) in <(bool?, String)>[
                (null, 'Tất cả'),
                (false, 'Chưa áp dụng'),
                (true, 'Đã áp dụng'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: appliedFilter == status,
                  onSelected: (_) => setState(() => appliedFilter = status),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (visible.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(
                  rows.isEmpty
                      ? 'Chưa có gợi ý phù hợp'
                      : 'Chưa có gợi ý trong bộ lọc này',
                ),
                subtitle: rows.isEmpty
                    ? const Text(
                        'Cần ít nhất 3 ngày đã ghi cho một thiết bị dùng trung bình từ 60 phút/ngày.',
                      )
                    : null,
              ),
            ),
          for (final entry in visible)
            EnergyCard(
              children: [
                if (entry == rows.first)
                  const EcoBadge(
                    'Tác động cao nhất',
                    tint: Color(0xFFF8EDDC),
                    foreground: Color(0xFF80540E),
                  ),
                const SizedBox(height: 4),
                EcoBadge('${entry['device_name']} · ${entry['room']}'),
                const SizedBox(height: 7),
                const Text(
                  'Điều chỉnh thời gian sử dụng',
                  style: TextStyle(
                    color: ecoInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Thử giảm 30 phút. Thiết bị dùng trung bình ${entry['mean_minutes']} phút/ngày trên ${entry['recorded_days']} ngày đã ghi.',
                  style: const TextStyle(color: ecoMuted, fontSize: 12),
                ),
                const SizedBox(height: 9),
                impact(entry),
                const Divider(height: 1, color: ecoLine),
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          entry['applied'] == true
                              ? 'Đã áp dụng'
                              : 'Chưa áp dụng',
                        ),
                        value: entry['applied'] as bool,
                        onChanged: saving.contains(entry['device_id'])
                            ? null
                            : (value) => apply(entry, value!),
                      ),
                    ),
                    Flexible(
                      child: TextButton(
                        onPressed: saving.contains(entry['device_id'])
                            ? null
                            : () => showDetails(entry),
                        child: const Text(
                          'Xem chi tiết ›',
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      );
    },
  );
}
