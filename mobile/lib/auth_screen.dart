import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'ecowatt_ui.dart';
import 'scan_screen.dart';

const _green = Color(0xFF167D57);
const _ink = Color(0xFF152A23);
const _muted = Color(0xFF51675E);
const _line = Color(0xFFCEDCD4);
const _mint = Color(0xFFDDEFE5);
const _paper = Color(0xFFF4F8F5);

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.api, required this.onSignedIn});

  final Api api;
  final void Function(Map<String, dynamic>, bool) onSignedIn;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final loginForm = GlobalKey<FormState>();
  final registrationForm = GlobalKey<FormState>();
  final email = TextEditingController();
  final name = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool register = false;
  bool hidePassword = true;
  bool remember = true;
  bool agreed = false;
  bool showAgreementError = false;
  bool busy = false;
  String? region;
  String? error;

  @override
  void dispose() {
    for (final controller in [email, name, password, confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  void selectMode(bool value) {
    if (busy || register == value) return;
    FocusScope.of(context).unfocus();
    setState(() {
      register = value;
      error = null;
      hidePassword = true;
      showAgreementError = false;
      password.clear();
      confirmation.clear();
    });
  }

  Future<void> submit() async {
    if (busy) return;
    final creating = register;
    final form = creating ? registrationForm : loginForm;
    final valid = form.currentState!.validate();
    setState(() => showAgreementError = creating && !agreed);
    if (!valid || showAgreementError) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    final address = email.text.trim();
    final secret = password.text;
    var created = false;
    try {
      if (creating) {
        await widget.api.request(
          'auth/register',
          method: 'POST',
          data: {
            'email': address,
            'name': name.text.trim(),
            'password': secret,
            if (region != null) 'region': region,
          },
        );
        created = true;
      }
      final account = await widget.api.signIn(
        address,
        secret,
        remember: creating || remember,
      );
      TextInput.finishAutofillContext(shouldSave: creating || remember);
      if (mounted) widget.onSignedIn(account, created);
    } catch (failure) {
      if (mounted) {
        setState(() {
          if (created) register = false;
          error = created
              ? 'Tài khoản đã tạo. Hãy đăng nhập.'
              : errorMessage(failure);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> information(String title, String detail) => showDialog<void>(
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

  void terms() => information(
    'Điều khoản sử dụng bản thử',
    'EcoWatt AI ước tính điện năng từ công suất và thời lượng bạn nhập. '
        'Hãy đối chiếu số tiền phải trả với hóa đơn của đơn vị điện lực.',
  );

  void privacy() => information(
    'Chính sách dữ liệu bản thử',
    'Tài khoản, thiết bị và nhật ký được lưu trên máy chủ EcoWatt AI. '
        'Ảnh đọc nhãn được xử lý trên điện thoại. Mật khẩu được băm trước khi lưu.',
  );

  void guestScan() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Dùng thử quét nhãn')),
          body: ScanScreen(
            onConfirm: (_, _) async {
              Navigator.pop(context);
              if (mounted) {
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(
                    content: Text('Đăng nhập để lưu thiết bị đã quét.'),
                  ),
                );
              }
              return false;
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter'),
      ),
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: register ? _paper : Colors.white,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: LayoutBuilder(
                  builder: (context, viewport) => SingleChildScrollView(
                    key: ValueKey(register),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: viewport.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _BrandHeader(register: register),
                                const SizedBox(height: 18),
                                _AuthTabs(
                                  register: register,
                                  enabled: !busy,
                                  onSelect: selectMode,
                                ),
                                SizedBox(height: register ? 14 : 23),
                                if (register)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: const Color(0xFFE0E9E3),
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x0A152A23),
                                          blurRadius: 12,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: fields(context, registrationForm),
                                    ),
                                  )
                                else
                                  fields(context, loginForm),
                                SizedBox(height: register ? 14 : 26),
                                _SocialDivider(
                                  label: register
                                      ? 'HOẶC ĐĂNG KÝ VỚI'
                                      : 'HOẶC TIẾP TỤC VỚI',
                                ),
                                SizedBox(height: register ? 10 : 18),
                                Row(
                                  children: [
                                    Expanded(
                                      child: social(
                                        'Google',
                                        const _GoogleMark(),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: social(
                                        'Apple ID',
                                        const Icon(
                                          Icons.apple,
                                          size: 19,
                                          color: _ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (register) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      const Text(
                                        'Đã có tài khoản?',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _muted,
                                        ),
                                      ),
                                      _AuthLink(
                                        label: 'Đăng nhập ngay ›',
                                        onTap: busy
                                            ? null
                                            : () => selectMode(false),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 18, color: _line),
                                  const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.shield_outlined,
                                        size: 14,
                                        color: _green,
                                      ),
                                      SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          'Mật khẩu được bảo vệ',
                                          style: TextStyle(
                                            color: _green,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Dữ liệu điện năng được quản lý theo từng tài khoản.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ] else ...[
                                  const SizedBox(height: 24),
                                  FilledButton.tonalIcon(
                                    onPressed: busy ? null : guestScan,
                                    icon: const Icon(
                                      Icons.document_scanner_outlined,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Dùng thử không cần tài khoản (Quét nhãn)',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFE4F5EC),
                                      foregroundColor: _green,
                                      minimumSize: const Size(0, 46),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      textStyle: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                ],
                              ],
                            ),
                            if (!register) ...[
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Divider(height: 14, color: _line),
                                  Center(child: policyLinks()),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget fields(
    BuildContext context,
    GlobalKey<FormState> key,
  ) => AutofillGroup(
    child: Form(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (register) ...[
            field(
              label: 'Họ và tên',
              hint: 'Nguyễn Văn An',
              icon: Icons.person_outline,
              controller: name,
              maxLength: 80,
              autofill: AutofillHints.name,
              validator: (value) =>
                  value.trim().isEmpty ? 'Nhập họ và tên.' : null,
            ),
            const SizedBox(height: 10),
          ],
          field(
            label: 'Số điện thoại hoặc Email',
            hint: 'ten@example.com',
            icon: Icons.mail_outline,
            controller: email,
            autofill: AutofillHints.email,
            keyboard: TextInputType.emailAddress,
            validator: (value) =>
                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
                ? null
                : 'Nhập email hợp lệ. Đăng nhập bằng số điện thoại đang được chuẩn bị.',
          ),
          if (register) ...[
            const SizedBox(height: 10),
            const _FieldLabel('Vùng điện lực'),
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final option in regionLabels.entries)
                  ChoiceChip(
                    label: Text(option.value),
                    selected: region == option.key,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: region == option.key ? _green : _muted,
                    ),
                    selectedColor: _mint,
                    side: BorderSide(
                      color: region == option.key ? _green : _line,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    onSelected: busy
                        ? null
                        : (selected) => setState(
                            () => region = selected ? option.key : null,
                          ),
                  ),
              ],
            ),
            const Text(
              'Tùy chọn, có thể đổi trong Hồ sơ.',
              style: TextStyle(fontSize: 11, color: _muted),
            ),
          ],
          const SizedBox(height: 10),
          field(
            label: 'Mật khẩu',
            hint: 'Nhập mật khẩu',
            icon: Icons.lock_outline,
            controller: password,
            obscure: hidePassword,
            autofill: register
                ? AutofillHints.newPassword
                : AutofillHints.password,
            onChanged: register ? (_) => setState(() {}) : null,
            suffix: IconButton(
              tooltip: hidePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
              icon: Icon(
                hidePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 19,
              ),
              onPressed: () => setState(() => hidePassword = !hidePassword),
            ),
            validator: (value) =>
                value.length < 8 ? 'Mật khẩu cần ít nhất 8 ký tự.' : null,
          ),
          if (register) ...[
            const SizedBox(height: 8),
            _PasswordMeter(password: password.text),
            const SizedBox(height: 10),
            field(
              label: 'Xác nhận mật khẩu',
              hint: 'Nhập lại mật khẩu',
              icon: Icons.lock_reset_outlined,
              controller: confirmation,
              obscure: hidePassword,
              onChanged: (_) => setState(() {}),
              suffix:
                  confirmation.text.isNotEmpty &&
                      confirmation.text == password.text
                  ? const Icon(Icons.check_circle, color: _green, size: 19)
                  : null,
              verified:
                  confirmation.text.isNotEmpty &&
                  confirmation.text == password.text,
              validator: (value) =>
                  value != password.text ? 'Hai mật khẩu chưa khớp.' : null,
            ),
            Row(
              children: [
                Checkbox(
                  value: agreed,
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          agreed = value ?? false;
                          if (agreed) showAgreementError = false;
                        }),
                  semanticLabel:
                      'Tôi đồng ý với điều khoản và chính sách dữ liệu',
                  activeColor: _green,
                ),
                Expanded(child: policyLinks(registration: true)),
              ],
            ),
            if (showAgreementError)
              const Text(
                'Vui lòng xác nhận điều khoản và chính sách dữ liệu.',
                style: TextStyle(fontSize: 12, color: Color(0xFF9C302D)),
              ),
          ] else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: remember,
                      activeColor: _green,
                      onChanged: busy
                          ? null
                          : (value) =>
                                setState(() => remember = value ?? false),
                    ),
                    const Flexible(
                      child: Text(
                        'Ghi nhớ đăng nhập',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                _AuthLink(
                  label: 'Quên mật khẩu?',
                  onTap: busy
                      ? null
                      : () => information(
                          'Quên mật khẩu',
                          'Tính năng đặt lại mật khẩu đang được chuẩn bị cho bản sau.',
                        ),
                ),
              ],
            ),
          if (error != null) ...[
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          const SizedBox(height: 5),
          FilledButton.icon(
            key: const Key('submit-auth'),
            onPressed: busy ? null : submit,
            icon: Icon(
              register ? Icons.arrow_forward_rounded : Icons.login_rounded,
              size: 19,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              minimumSize: const Size.fromHeight(49),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
              ),
            ),
            label: Text(
              busy
                  ? 'Đang xử lý…'
                  : register
                  ? 'Đăng ký tài khoản EcoWatt'
                  : 'Đăng nhập vào EcoWatt',
            ),
          ),
        ],
      ),
    ),
  );

  Widget field({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    required String? Function(String) validator,
    String? autofill,
    TextInputType? keyboard,
    bool obscure = false,
    bool verified = false,
    Widget? suffix,
    int? maxLength,
    ValueChanged<String>? onChanged,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: verified ? _green : _line),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel(label, requiredField: register),
        const SizedBox(height: 5),
        TextFormField(
          key: ValueKey(label),
          controller: controller,
          enabled: !busy,
          maxLength: maxLength,
          obscureText: obscure,
          keyboardType: keyboard,
          autofillHints: autofill == null ? null : [autofill],
          onChanged: onChanged,
          validator: (value) => validator(value ?? ''),
          style: const TextStyle(
            fontFamily: 'Inter',
            color: _ink,
            fontSize: 14,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFF62776D)),
            filled: true,
            fillColor: Colors.white,
            counterText: '',
            errorMaxLines: 3,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 13,
            ),
            prefixIcon: Icon(icon, size: 18, color: _muted),
            suffixIcon: suffix,
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: _green, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }

  Widget social(String provider, Widget icon) => OutlinedButton.icon(
    onPressed: busy
        ? null
        : () => information(
            provider,
            'Tùy chọn $provider đang chờ kết nối. Bạn có thể dùng email.',
          ),
    icon: icon,
    label: Text(provider, maxLines: 1),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 46),
      foregroundColor: _ink,
      backgroundColor: Colors.white,
      side: const BorderSide(color: _line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    ),
  );

  Widget policyLinks({bool registration = false}) => Wrap(
    alignment: registration ? WrapAlignment.start : WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 4,
    children: [
      Text(
        registration ? 'Tôi đồng ý với' : 'Khi tiếp tục, bạn đồng ý với',
        style: const TextStyle(fontSize: 11, color: _muted),
      ),
      _AuthLink(label: 'Điều khoản sử dụng', onTap: terms, compact: true),
      const Text('và', style: TextStyle(fontSize: 11, color: _muted)),
      _AuthLink(label: 'Chính sách dữ liệu', onTap: privacy, compact: true),
    ],
  );
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.register});

  final bool register;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          const Icon(Icons.circle, size: 7, color: _green),
          const SizedBox(width: 5),
          const Expanded(
            child: Text(
              'HỆ THỐNG QUẢN LÝ ĐIỆN GIA ĐÌNH',
              style: TextStyle(
                fontSize: 10,
                letterSpacing: .45,
                color: _muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: register ? _mint : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'ĐIỆN GIA ĐÌNH',
              style: TextStyle(
                fontSize: 10,
                color: _green,
                letterSpacing: .3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 17),
      const BrandMark(size: 54),
      const SizedBox(height: 8),
      const Text(
        'Ecowatt AI',
        style: TextStyle(
          fontSize: 24,
          height: 1.13,
          color: _ink,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 5),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: const Text(
          'Quản lý & tối ưu điện năng gia đình thông minh',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _muted, height: 1.45),
        ),
      ),
    ],
  );
}

class _AuthTabs extends StatelessWidget {
  const _AuthTabs({
    required this.register,
    required this.enabled,
    required this.onSelect,
  });

  final bool register;
  final bool enabled;
  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: register ? const Color(0xFFE8F1EB) : const Color(0xFFD7EBE0),
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        for (final tab in [false, true])
          Expanded(
            child: Semantics(
              selected: tab == register,
              child: TextButton(
                onPressed: enabled ? () => onSelect(tab) : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 7,
                  ),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: tab == register
                      ? Colors.white
                      : Colors.transparent,
                  foregroundColor: tab == register ? _green : _muted,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                  textStyle: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: tab == register
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                child: Text(tab ? 'Đăng ký' : 'Đăng nhập'),
              ),
            ),
          ),
      ],
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label, {this.requiredField = false});

  final String label;
  final bool requiredField;

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      Text(
        label,
        style: const TextStyle(
          color: _ink,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (requiredField)
        const Text(
          ' *',
          style: TextStyle(
            color: Color(0xFF9C302D),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
    ],
  );
}

class _AuthLink extends StatelessWidget {
  const _AuthLink({
    required this.label,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: _green,
      minimumSize: Size(0, compact ? 25 : 44),
      tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
      padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 6),
      textStyle: TextStyle(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w700,
        fontSize: compact ? 11 : 12,
        decoration: compact ? TextDecoration.underline : null,
      ),
    ),
    child: Text(label),
  );
}

class _SocialDivider extends StatelessWidget {
  const _SocialDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(child: Divider(color: _line)),
      Expanded(
        flex: 2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: .5,
              fontWeight: FontWeight.w600,
              color: _muted,
            ),
          ),
        ),
      ),
      const Expanded(child: Divider(color: _line)),
    ],
  );
}

class _PasswordMeter extends StatelessWidget {
  const _PasswordMeter({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final score = password.isEmpty
        ? 0
        : password.length < 8
        ? 1
        : 2 +
              (password.length >= 12 ? 1 : 0) +
              (RegExp(r'[a-zA-Z]').hasMatch(password) &&
                      RegExp(r'\d').hasMatch(password) &&
                      RegExp(r'[^a-zA-Z0-9\s]').hasMatch(password)
                  ? 1
                  : 0);
    final label = ['Chưa nhập', 'Quá ngắn', 'Cơ bản', 'Khá', 'Mạnh'][score];
    return Semantics(
      label: 'Độ mạnh mật khẩu: $label',
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Độ mạnh mật khẩu',
                  style: TextStyle(fontSize: 11, color: _muted),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: _green,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            spacing: 4,
            children: [
              for (var segment = 0; segment < 4; segment++)
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: segment < score ? _green : _mint,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 18,
    child: CustomPaint(painter: _GoogleMarkPainter()),
  );
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 18, size.height / 18);
    const circle = Rect.fromLTWH(2.4, 2.4, 13.2, 13.2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    const segments = [
      (14.0, 43.0, Color(0xFF4285F4)),
      (57.0, 83.0, Color(0xFF34A853)),
      (140.0, 61.0, Color(0xFFFBBC05)),
      (201.0, 110.0, Color(0xFFEA4335)),
    ];
    for (final (start, sweep, color) in segments) {
      canvas.drawArc(
        circle,
        start * math.pi / 180,
        sweep * math.pi / 180,
        false,
        stroke..color = color,
      );
    }
    canvas.drawRect(
      const Rect.fromLTWH(9, 7.8, 8, 3),
      Paint()..color = const Color(0xFF4285F4),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoogleMarkPainter oldDelegate) => false;
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.24),
      boxShadow: [
        BoxShadow(
          color: _green.withValues(alpha: 0.22),
          blurRadius: size * 0.25,
          offset: Offset(0, size * 0.08),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/images/ecowatt_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    ),
  );
}
