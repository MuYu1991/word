import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/center_toast.dart';
import '../widgets/secondary_scaffold.dart';
import '../widgets/uni_buttons.dart';

/// 修改登录密码
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _old = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscureOld = true;
  bool _obscureNext = true;
  bool _obscureConfirm = true;
  bool _saving = false;

  @override
  void dispose() {
    _old.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final oldPwd = _old.text;
    final newPwd = _next.text;
    final confirm = _confirm.text;
    if (oldPwd.isEmpty || newPwd.isEmpty || confirm.isEmpty) {
      _toast('请填写完整');
      return;
    }
    if (newPwd.length < 4) {
      _toast('新密码至少 4 位');
      return;
    }
    if (newPwd != confirm) {
      _toast('两次新密码不一致');
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<WordStore>().changePassword(
            oldPassword: oldPwd,
            newPassword: newPwd,
          );
      if (!mounted) return;
      _toast('密码已修改');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      var msg = '$e';
      if (msg.startsWith('Exception: ')) {
        msg = msg.substring('Exception: '.length);
      }
      _toast(msg.isEmpty ? '修改失败' : msg);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) {
    showCenterToast(context, message: msg);
  }

  InputDecoration _dec({
    required String hint,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      hintText: hint,
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          color: AppColors.text3(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryScaffold(
      header: const AppNavBar(title: '修改密码', subtitle: '需验证原密码'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          Text(
            '原密码',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _old,
            obscureText: _obscureOld,
            textInputAction: TextInputAction.next,
            decoration: _dec(
              hint: '当前密码',
              obscure: _obscureOld,
              onToggle: () => setState(() => _obscureOld = !_obscureOld),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '新密码',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _next,
            obscureText: _obscureNext,
            textInputAction: TextInputAction.next,
            decoration: _dec(
              hint: '至少 4 位',
              obscure: _obscureNext,
              onToggle: () => setState(() => _obscureNext = !_obscureNext),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '确认新密码',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirm,
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: _dec(
              hint: '再输入一次',
              obscure: _obscureConfirm,
              onToggle: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            label: _saving ? '提交中…' : '确认修改',
            enabled: !_saving,
            onTap: _save,
          ),
        ],
      ),
    );
  }
}
