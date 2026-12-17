import 'package:flutter/material.dart';

import 'api.dart';
import 'ecowatt_ui.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.api,
    required this.account,
  });

  final Api api;
  final Map<String, dynamic> account;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.account['name'] as String,
  );
  late String? region = widget.account['region'] as String?;
  bool saving = false;

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final updated =
          await widget.api.request(
                'auth/me',
                method: 'PATCH',
                data: {'name': name.text.trim(), 'region': region},
              )
              as Map<String, dynamic>;
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EcoPanel(
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Email đăng nhập · ${widget.account['email']}'),
                const SizedBox(height: 12),
                TextFormField(
                  controller: name,
                  enabled: !saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Tên hiển thị'),
                  validator: (value) {
                    final length = (value ?? '').trim().runes.length;
                    return length < 1 || length > 80
                        ? 'Nhập tên từ 1 đến 80 ký tự.'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                const Text('Vùng điện lực'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in regionLabels.entries)
                      ChoiceChip(
                        label: Text(option.value),
                        selected: region == option.key,
                        onSelected: saving
                            ? null
                            : (selected) => setState(
                                () => region = selected ? option.key : null,
                              ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: saving ? null : save,
                  child: const Text('Lưu hồ sơ'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.api});

  final Api api;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  bool saving = false;
  bool hidden = true;

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.api.changePassword(current.text, next.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage(error))));
      setState(() => saving = false);
    }
  }

  String? validLength(String? value) {
    final length = (value ?? '').trim().runes.length;
    return length < 8 || length > 128
        ? 'Mật khẩu cần từ 8 đến 128 ký tự.'
        : null;
  }

  Widget passwordField(
    String label,
    String? Function(String?) validate, {
    TextEditingController? controller,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      enabled: !saving,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label),
      validator: validate,
    ),
  );

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EcoPanel(
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Sau khi đổi mật khẩu, bạn sẽ cần đăng nhập lại trên mọi thiết bị.',
                  ),
                  const SizedBox(height: 12),
                  passwordField(
                    'Mật khẩu hiện tại',
                    validLength,
                    controller: current,
                  ),
                  passwordField('Mật khẩu mới', (value) {
                    final error = validLength(value);
                    if (error != null) return error;
                    return value!.trim() == current.text.trim()
                        ? 'Mật khẩu mới cần khác mật khẩu hiện tại.'
                        : null;
                  }, controller: next),
                  passwordField(
                    'Nhập lại mật khẩu mới',
                    (value) => value != next.text
                        ? 'Hai mật khẩu mới chưa khớp.'
                        : null,
                  ),
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => setState(() => hidden = !hidden),
                    child: Text(hidden ? 'Hiện mật khẩu' : 'Ẩn mật khẩu'),
                  ),
                  FilledButton(
                    onPressed: saving ? null : save,
                    child: const Text('Đổi mật khẩu và đăng xuất'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
