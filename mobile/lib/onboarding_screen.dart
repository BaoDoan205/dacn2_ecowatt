import 'package:flutter/material.dart';

import 'api.dart';
import 'auth_screen.dart';
import 'bills_screen.dart';
import 'device_form.dart';
import 'rate_screen.dart';

const _green = Color(0xFF167D57);
const _mint = Color(0xFFDFF3E8);
const _ink = Color(0xFF192D25);
const _line = Color(0xFFCFE3D8);
const _muted = Color(0xFF526B60);

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.api,
    required this.onHome,
    required this.onScan,
  });

  final Api api;
  final VoidCallback onHome;
  final VoidCallback onScan;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool hasDevice = false;
  bool hasRate = false;
  bool changedDevice = false;
  bool changedRate = false;

  @override
  void initState() {
    super.initState();
    loadProgress();
  }

  Future<void> loadProgress() async {
    try {
      final summary = await widget.api.request('energy/summary') as Map;
      if (!mounted) return;
      setState(() {
        if (!changedDevice) hasDevice = (summary['device_count'] as int) > 0;
        if (!changedRate) hasRate = summary['rate_vnd'] != null;
      });
    } catch (_) {
      // Setup actions remain available if the summary cannot be loaded.
    }
  }

  Future<void> addDevice() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DeviceForm(api: widget.api)),
    );
    if (saved == true && mounted) {
      setState(() {
        changedDevice = true;
        hasDevice = true;
      });
    }
  }

  Future<void> configureRate() async {
    final configured = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RateScreen(api: widget.api)),
    );
    if (configured != null && mounted) {
      setState(() {
        changedRate = true;
        hasRate = configured;
      });
    }
  }

  void openBills() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => BillsScreen(api: widget.api)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final completed = 1 + (hasDevice ? 1 : 0) + (hasRate ? 1 : 0);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFEAFBF2),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                children: [
                  Row(
                    children: [
                      const Flexible(child: _BrandBadge()),
                      const Spacer(),
                      TextButton(
                        onPressed: widget.onHome,
                        child: const Text('Bỏ qua'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: i < completed ? 21 : 9,
                          height: 5,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            color: i < completed ? _green : _line,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          '$completed/3 bước sẵn sàng',
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 11, color: _muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 14,
                        color: _green,
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'TÀI KHOẢN ĐÃ SẴN SÀNG',
                          style: TextStyle(
                            fontSize: 11,
                            color: _green,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Chào mừng bạn đến với EcoWatt AI',
                    style: TextStyle(
                      fontSize: 25,
                      height: 1.17,
                      color: _ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Bắt đầu theo dõi điện năng và chi phí sinh hoạt với các bước đơn giản.',
                    style: TextStyle(fontSize: 13, color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 15),
                  const Text(
                    'Khám phá tính năng',
                    style: TextStyle(
                      fontSize: 12,
                      color: _muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const _IntroTile(
                    icon: Icons.document_scanner_outlined,
                    title: 'Quét nhãn AI & OCR',
                    description:
                        'Chụp nhãn để đọc công suất, kiểm tra kết quả rồi lưu thiết bị.',
                    sample: true,
                  ),
                  const SizedBox(height: 7),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const forecast = _IntroTile(
                        icon: Icons.show_chart,
                        title: 'Dự báo điện năng',
                        description:
                            'Ước tính nhu cầu 7 hoặc 30 ngày từ lịch sử.',
                      );
                      const savings = _IntroTile(
                        icon: Icons.eco_outlined,
                        title: 'Gợi ý tiết kiệm',
                        description:
                            'Xem mức giảm ước tính khi điều chỉnh thời lượng.',
                      );
                      if (constraints.maxWidth < 300 ||
                          MediaQuery.textScalerOf(context).scale(13) > 17) {
                        return const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [forecast, SizedBox(height: 7), savings],
                        );
                      }
                      return const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: forecast),
                          SizedBox(width: 7),
                          Expanded(child: savings),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Khởi tạo nhanh hồ sơ nhà',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _SetupTile(
                    icon: Icons.devices_outlined,
                    title: 'Thêm thiết bị đầu tiên',
                    detail: 'Nhập công suất và phòng sử dụng.',
                    done: hasDevice,
                    onTap: addDevice,
                  ),
                  _SetupTile(
                    icon: Icons.bolt_outlined,
                    title: 'Đặt đơn giá tham khảo',
                    detail: 'Dùng để ước tính chi phí điện.',
                    done: hasRate,
                    onTap: configureRate,
                  ),
                  _SetupTile(
                    icon: Icons.notifications_none,
                    title: 'Hóa đơn và hạn thanh toán',
                    detail: 'Theo dõi hạn của hóa đơn bạn nhập.',
                    onTap: openBills,
                  ),
                  const SizedBox(height: 5),
                  const _InfoNote(),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: ColoredBox(
          color: Colors.white,
          child: SafeArea(
            minimum: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 444),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: widget.onScan,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text(
                        'Bắt đầu khám phá (Quét thiết bị ngay)',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onHome,
                      child: const Text('Đi đến Trang chủ'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandBadge extends StatelessWidget {
  const _BrandBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: const Padding(
      padding: EdgeInsets.fromLTRB(6, 3, 9, 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: 18),
          SizedBox(width: 4),
          Flexible(
            child: Text(
              'EcoWatt AI',
              style: TextStyle(
                fontSize: 12,
                color: _ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _IntroTile extends StatelessWidget {
  const _IntroTile({
    required this.icon,
    required this.title,
    required this.description,
    this.sample = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool sample;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MintIcon(icon),
        const SizedBox(height: 7),
        Text(
          title,
          style: const TextStyle(
            color: _ink,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          description,
          style: const TextStyle(color: _muted, fontSize: 12, height: 1.35),
        ),
        if (sample) ...[
          const SizedBox(height: 7),
          DecoratedBox(
            decoration: BoxDecoration(
              color: _mint,
              borderRadius: BorderRadius.circular(7),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.photo_camera_outlined, size: 14, color: _green),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Nhãn minh họa',
                      style: TextStyle(fontSize: 11, color: _ink),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '1.250 W',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class _SetupTile extends StatelessWidget {
  const _SetupTile({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.done = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final bool done;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: _Panel(
      padding: EdgeInsets.zero,
      child: ListTile(
        dense: true,
        leading: _MintIcon(done ? Icons.check_circle_outline : icon),
        title: Text(
          title,
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          detail,
          style: const TextStyle(color: _muted, fontSize: 11),
        ),
        trailing: const Icon(Icons.chevron_right, size: 17, color: _green),
        onTap: onTap,
      ),
    ),
  );
}

class _MintIcon extends StatelessWidget {
  const _MintIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 33,
    height: 33,
    decoration: BoxDecoration(
      color: _mint,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(icon, size: 18, color: _green),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(12)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
      side: const BorderSide(color: _line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _InfoNote extends StatelessWidget {
  const _InfoNote();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: _mint,
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 16, color: _green),
        SizedBox(width: 7),
        Expanded(
          child: Text(
            'Số liệu điện năng là ước tính dựa trên công suất và thời lượng bạn ghi.',
            style: TextStyle(color: _muted, fontSize: 11, height: 1.4),
          ),
        ),
      ],
    ),
  );
}
