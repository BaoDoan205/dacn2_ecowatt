import 'package:flutter/material.dart';
import 'account_settings.dart';
import 'api.dart';
import 'auth_screen.dart';
import 'bills_screen.dart';
import 'budget_screen.dart';
import 'device_form.dart';
import 'energy_screen.dart';
import 'energy_history_screen.dart';
import 'ecowatt_ui.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'rate_screen.dart';
import 'recommendation_screen.dart';
import 'scan_screen.dart';
import 'usage_screen.dart';

class Household extends StatefulWidget {
  const Household({
    super.key,
    required this.api,
    required this.account,
    required this.onSignedOut,
    this.initialPage = 0,
    this.onOpenOnboarding,
    this.onProfileUpdated,
  });
  final Api api;
  final Map<String, dynamic> account;
  final VoidCallback onSignedOut;
  final int initialPage;
  final VoidCallback? onOpenOnboarding;
  final ValueChanged<Map<String, dynamic>>? onProfileUpdated;

  @override
  State<Household> createState() => _HouseholdState();
}

class _HouseholdState extends State<Household> {
  late int page = widget.initialPage;
  String? room;
  final search = TextEditingController();
  bool signingOut = false;
  bool orderByPower = false;
  Map<String, dynamic>? updatedProfile;
  Map<String, dynamic> get account => updatedProfile ?? widget.account;
  late Future<List<Map<String, dynamic>>> devices = load();
  late Future<Map<String, dynamic>> summary = loadSummary();

  Future<Map<String, dynamic>> loadSummary() async =>
      await widget.api.request('energy/summary') as Map<String, dynamic>;

  void reloadSummary() => setState(() {
    summary = loadSummary();
  });

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> load() async =>
      (await widget.api.request('devices') as List)
          .cast<Map<String, dynamic>>();

  Future<bool> edit([
    Map<String, dynamic>? device,
    String? ocrWatts,
    String? category,
  ]) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DeviceForm(
          api: widget.api,
          device: device,
          ocrWatts: ocrWatts,
          suggestedCategory: category,
        ),
      ),
    );
    if (updated == true && mounted) {
      setState(() {
        if (page == 1) devices = load();
        if (page == 0) summary = loadSummary();
      });
    }
    return updated == true;
  }

  void openUsage(Map<String, dynamic> device) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => UsageScreen(
          api: widget.api,
          device: device,
          onSaved: () {
            if (mounted && page == 0) reloadSummary();
          },
        ),
      ),
    );
  }

  void selectPage(int value) {
    if (value == page) return;
    setState(() {
      page = value;
      if (page == 0 || page == 5) summary = loadSummary();
      if (page == 1) devices = load();
    });
  }

  void openBills() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => BillsScreen(api: widget.api)),
    );
  }

  void openBudget() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => BudgetScreen(api: widget.api)),
    );
  }

  void openNotifications() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api)),
    );
  }

  Future<void> openRate() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RateScreen(api: widget.api)),
    );
    if (saved != null && mounted && page == 5) {
      reloadSummary();
    }
  }

  Future<void> openProfileEditor() async {
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(api: widget.api, account: account),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => updatedProfile = updated);
    widget.onProfileUpdated?.call(updated);
  }

  Future<void> openPasswordEditor() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ChangePasswordScreen(api: widget.api)),
    );
    if (!mounted || changed != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã đổi mật khẩu. Hãy đăng nhập lại.')),
    );
    widget.onSignedOut();
  }

  Future<void> signOut() async {
    if (signingOut) return;
    setState(() => signingOut = true);
    try {
      await widget.api.signOut();
      if (mounted) widget.onSignedOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
        setState(() => signingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      bottom: page == 0
          ? const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: Color(0xFFD1E5DA)),
            )
          : null,
      leading: page == 5 ? BackButton(onPressed: () => selectPage(0)) : null,
      title: Row(
        children: [
          const BrandMark(),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [
                'Ecowatt AI',
                'Thiết bị của tôi',
                'Quét thiết bị & nhãn',
                'Dự báo điện năng',
                'Gợi ý tiết kiệm',
                'Hồ sơ',
              ][page],
              style: page == 0
                  ? const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                    )
                  : null,
            ),
          ),
        ],
      ),
      actions: [
        if (page == 1)
          IconButton(
            tooltip: orderByPower
                ? 'Sắp xếp theo tên'
                : 'Sắp xếp theo công suất',
            onPressed: () => setState(() => orderByPower = !orderByPower),
            icon: Icon(orderByPower ? Icons.sort_by_alpha : Icons.swap_vert),
          ),
        if (page == 0)
          IconButton(
            tooltip: 'Thông báo',
            onPressed: openNotifications,
            icon: const Icon(Icons.notifications_none),
          ),
        if (page != 5)
          IconButton(
            tooltip: 'Hồ sơ và cài đặt',
            onPressed: () => selectPage(5),
            icon: const Icon(Icons.account_circle_outlined),
          ),
      ],
    ),
    floatingActionButton: page == 1
        ? FloatingActionButton.extended(
            onPressed: edit,
            backgroundColor: ecoGreen,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm thiết bị mới'),
          )
        : null,
    bottomNavigationBar: page == 5
        ? null
        : NavigationBar(
            selectedIndex: page,
            onDestinationSelected: selectPage,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                label: 'Trang chủ',
              ),
              NavigationDestination(
                icon: Icon(Icons.devices_outlined),
                label: 'Thiết bị',
              ),
              NavigationDestination(
                icon: Icon(Icons.document_scanner_outlined),
                label: 'Quét AI',
              ),
              NavigationDestination(
                icon: Icon(Icons.show_chart),
                label: 'Dự báo',
              ),
              NavigationDestination(
                icon: Icon(Icons.eco_outlined),
                label: 'Tiết kiệm',
              ),
            ],
          ),
    body: page == 0
        ? FutureBuilder(
            future: summary,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: reloadSummary,
                    child: Text('${errorMessage(snapshot.error)} Thử lại'),
                  ),
                );
              }
              return EnergyDashboard(
                name: account['name'] as String,
                report: snapshot.data!,
                onDevices: () => selectPage(1),
                onUsage: openUsage,
                onHistory: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => EnergyHistoryScreen(api: widget.api),
                  ),
                ),
                onRefresh: () async {
                  reloadSummary();
                  try {
                    await summary;
                  } catch (_) {
                    // The FutureBuilder exposes the error and retry action.
                  }
                },
              );
            },
          )
        : page == 2
        ? ScanScreen(
            api: widget.api,
            onConfirm: (watts, category) => edit(null, watts, category),
          )
        : page == 3
        ? ForecastScreen(api: widget.api)
        : page == 4
        ? RecommendationScreen(api: widget.api)
        : page == 5
        ? ProfileScreen(
            account: account,
            summary: summary,
            onBills: openBills,
            onBudget: openBudget,
            onRate: openRate,
            onSignOut: signingOut ? null : signOut,
            onEditProfile: openProfileEditor,
            onChangePassword: openPasswordEditor,
            onNotifications: openNotifications,
            onGuide: widget.onOpenOnboarding,
          )
        : FutureBuilder(
            future: devices,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(errorMessage(snapshot.error)),
                      TextButton(
                        onPressed: () => setState(() {
                          devices = load();
                        }),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                );
              }
              final list = snapshot.data!;
              return inventory(list);
            },
          ),
  );

  Widget inventory(List<Map<String, dynamic>> list) {
    final rooms = list.map((row) => row['room'] as String).toSet();
    final selected = rooms.contains(room) ? room : null;
    final filtered = list
        .where(
          (row) =>
              (selected == null || row['room'] == selected) &&
              (row['name'] as String).toLowerCase().contains(
                search.text.trim().toLowerCase(),
              ),
        )
        .toList();
    if (orderByPower) {
      filtered.sort(
        (a, b) => number(b['watts'])!.compareTo(number(a['watts'])!),
      );
    }
    final totalWatts = filtered.fold<double>(
      0,
      (sum, row) => sum + number(row['watts'])!,
    );
    final plans = filtered
        .map((row) => number(row['daily_kwh']))
        .whereType<double>()
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        TextField(
          key: const PageStorageKey('device-search'),
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Tìm thiết bị…',
            prefixIcon: const Icon(Icons.search, size: 19),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(search.clear),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('Tất cả (${list.length})'),
                selected: selected == null,
                onSelected: (_) => setState(() => room = null),
              ),
              for (final value in rooms)
                ChoiceChip(
                  label: Text(
                    '$value (${list.where((row) => row['room'] == value).length})',
                  ),
                  selected: selected == value,
                  onSelected: (_) => setState(() => room = value),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (filtered.isNotEmpty)
          EcoPanel(
            tint: ecoMint,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 15, color: ecoGreen),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tổng: ${totalWatts.toStringAsFixed(0)} W'
                    '${plans.isEmpty ? '' : ' · Lịch đã đặt: ${kwh(plans.reduce((a, b) => a + b))} kWh/ngày'}',
                    style: const TextStyle(
                      color: ecoInk,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final row in filtered) tile(row),
        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Chưa có thiết bị phù hợp.'),
          ),
      ],
    );
  }

  Widget tile(Map<String, dynamic> row) {
    final minutes = row['minutes'] as int?;
    final duration = minutes == null
        ? ''
        : ' · ${minutes ~/ 60} giờ ${minutes % 60} phút/ngày';
    return EcoPanel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => openUsage(row),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 11, 4, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EcoIcon(
                    deviceTypes[row['category']]?.$2 ?? Icons.devices_outlined,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            EcoBadge(row['room'] as String),
                            EcoBadge(
                              minutes == null
                                  ? 'Chưa đặt lịch'
                                  : 'Có lịch dùng',
                              tint: minutes == null
                                  ? const Color(0xFFF9EDDB)
                                  : ecoMint,
                              foreground: minutes == null
                                  ? const Color(0xFF80540E)
                                  : ecoGreen,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          row['name'] as String,
                          style: const TextStyle(
                            color: ecoInk,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '${row['watts']} W$duration',
                          style: const TextStyle(color: ecoMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Chỉnh sửa thiết bị',
                    onPressed: () => edit(row),
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: ecoGreen,
                      size: 17,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: ecoLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 3, 7, 3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ước tính tiêu thụ',
                        style: TextStyle(color: ecoMuted, fontSize: 10),
                      ),
                      Text(
                        row['daily_kwh'] == null
                            ? '—'
                            : '${kwh(row['daily_kwh'])} kWh/ngày',
                        style: const TextStyle(
                          color: ecoInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: TextButton(
                    onPressed: () => openUsage(row),
                    child: const Text('Ghi sử dụng', textAlign: TextAlign.end),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
