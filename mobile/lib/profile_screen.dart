import 'package:flutter/material.dart';

import 'ecowatt_ui.dart';
import 'energy_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.summary,
    required this.onBills,
    required this.onBudget,
    required this.onRate,
    required this.onSignOut,
    required this.onEditProfile,
    required this.onChangePassword,
    required this.onNotifications,
    this.onGuide,
  });

  final Map<String, dynamic> account;
  final Future<Map<String, dynamic>> summary;
  final VoidCallback onBills;
  final VoidCallback onBudget;
  final VoidCallback onRate;
  final VoidCallback? onSignOut;
  final VoidCallback onEditProfile;
  final VoidCallback onChangePassword;
  final VoidCallback onNotifications;
  final VoidCallback? onGuide;

  void information(BuildContext context, String title, String detail) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = account['name'] as String;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EcoPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: ecoMint,
                      foregroundColor: ecoGreen,
                      child: Text(
                        initials,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: ecoInk,
                            ),
                          ),
                          Text(
                            account['email'] as String,
                            style: const TextStyle(
                              color: ecoMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 5),
                          if (regionLabels[account['region']]
                              case final region?)
                            Text(
                              region,
                              style: const TextStyle(
                                color: ecoMuted,
                                fontSize: 12,
                              ),
                            ),
                          const EcoBadge('Tài khoản gia đình'),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Chỉnh sửa hồ sơ',
                      onPressed: onEditProfile,
                      icon: const Icon(Icons.edit_outlined, color: ecoGreen),
                    ),
                  ],
                ),
              ),
              if (onGuide != null)
                Material(
                  color: ecoMint,
                  child: _SettingRow(
                    icon: Icons.eco_outlined,
                    title: 'Hồ sơ năng lượng',
                    detail: 'Xem hướng dẫn bắt đầu',
                    onTap: onGuide,
                  ),
                ),
            ],
          ),
        ),
        const EcoSectionLabel('CẤU HÌNH ĐIỆN GIA ĐÌNH'),
        EcoPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              FutureBuilder(
                future: summary,
                builder: (context, snapshot) {
                  final rate = snapshot.data?['rate_vnd'];
                  return _SettingRow(
                    icon: Icons.bolt_outlined,
                    title: 'Đơn giá tham khảo',
                    detail: snapshot.connectionState != ConnectionState.done
                        ? 'Đang tải đơn giá…'
                        : snapshot.hasError
                        ? 'Chạm để xem và đặt đơn giá'
                        : rate == null
                        ? 'Chưa đặt đơn giá'
                        : '${dong(rate)}/kWh · Do bạn thiết lập',
                    onTap: onRate,
                  );
                },
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.receipt_long_outlined,
                title: 'Hóa đơn và hạn thanh toán',
                detail: 'Nhập kỳ điện, số tiền và ngày đến hạn',
                onTap: onBills,
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.savings_outlined,
                title: 'Hạn mức ngân sách tháng',
                detail: 'Đặt hạn mức và theo dõi chi phí đã ghi',
                onTap: onBudget,
              ),
            ],
          ),
        ),
        const EcoSectionLabel('CẢNH BÁO VÀ THÔNG BÁO'),
        EcoPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingRow(
                icon: Icons.notifications_none,
                title: 'Thông báo trong ứng dụng',
                detail: 'Hạn hóa đơn và ngân sách tháng',
                onTap: onNotifications,
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.schedule_outlined,
                title: 'Nhắc giờ cao điểm',
                detail: 'Đang chuẩn bị',
                onTap: () => information(
                  context,
                  'Nhắc giờ cao điểm',
                  'Tùy chọn này đang chờ tích hợp lịch và thông báo.',
                ),
              ),
            ],
          ),
        ),
        const EcoSectionLabel('BẢO MẬT VÀ TÙY CHỌN HỆ THỐNG'),
        EcoPanel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SettingRow(
                icon: Icons.palette_outlined,
                title: 'Giao diện hiển thị',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Wrap(
                  spacing: 6,
                  children: [
                    const ChoiceChip(label: Text('Sáng'), selected: true),
                    for (final mode in ['Tối', 'Hệ thống'])
                      ChoiceChip(
                        label: Text(mode),
                        selected: false,
                        onSelected: (_) => information(
                          context,
                          'Giao diện $mode',
                          'Bản giao diện hiện tại đang dùng chế độ Sáng. Tùy chọn này đang được chuẩn bị.',
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.fingerprint,
                title: 'Bảo mật sinh trắc học',
                detail: 'Đang chuẩn bị',
                onTap: () => information(
                  context,
                  'Bảo mật sinh trắc học',
                  'Đăng nhập bằng vân tay hoặc khuôn mặt đang chờ tích hợp.',
                ),
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.lock_reset,
                title: 'Đổi mật khẩu tài khoản',
                detail: 'Xác nhận bằng mật khẩu hiện tại',
                onTap: onChangePassword,
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.cloud_outlined,
                title: 'Đồng bộ dữ liệu EVN',
                detail: 'Hóa đơn hiện được nhập tay',
                onTap: () => information(
                  context,
                  'Đồng bộ EVN',
                  'Bạn có thể nhập hóa đơn và theo dõi hạn thanh toán trong ứng dụng.',
                ),
              ),
            ],
          ),
        ),
        const EcoSectionLabel('HỖ TRỢ VÀ TÀI KHOẢN'),
        EcoPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingRow(
                icon: Icons.document_scanner_outlined,
                title: 'Hướng dẫn quét nhãn',
                onTap: () => information(
                  context,
                  'Quét nhãn thiết bị',
                  'Mở tab Quét AI, chụp nhãn rõ chữ rồi đối chiếu giá trị W trước khi lưu.',
                ),
              ),
              const Divider(height: 1, color: ecoLine),
              _SettingRow(
                icon: Icons.logout,
                title: 'Đăng xuất tài khoản',
                onTap: onSignOut,
                danger: true,
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(10),
          child: Text(
            'EcoWatt AI · Quản lý điện năng gia đình',
            textAlign: TextAlign.center,
            style: TextStyle(color: ecoMuted, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.detail,
    this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Theme.of(context).colorScheme.error : ecoGreen;
    return ListTile(
      leading: EcoIcon(icon, color: color, size: 32),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: danger ? color : ecoInk,
          fontSize: 13,
        ),
      ),
      subtitle: detail == null
          ? null
          : Text(
              detail!,
              style: const TextStyle(color: ecoMuted, fontSize: 11),
            ),
      trailing: onTap == null
          ? null
          : const Icon(Icons.chevron_right, size: 18),
      onTap: onTap,
    );
  }
}
