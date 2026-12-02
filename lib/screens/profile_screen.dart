import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../services/avatar_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/secondary_scaffold.dart';
import '../widgets/uni_buttons.dart';
import '../widgets/user_avatar.dart';
import 'password_screen.dart';

/// 用户信息编辑
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _username;
  late final TextEditingController _nickname;
  late String _avatar;
  int _avatarRev = 0;
  bool _saving = false;
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    final store = context.read<WordStore>();
    _username = TextEditingController(text: store.username);
    _nickname = TextEditingController(text: store.nickname);
    _avatar = store.avatarKey;
  }

  @override
  void dispose() {
    _username.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    if (_saving || _uploadingAvatar) return;
    final store = context.read<WordStore>();
    setState(() => _uploadingAvatar = true);
    try {
      // 直接打开系统相册，不做中间弹窗
      final picked = await AvatarService.pickFromGallery(userId: store.userId);
      if (picked == null || !mounted) return;
      setState(() {
        _avatar = picked;
        _avatarRev++;
      });
      await store.updateProfile(avatar: picked);
    } catch (_) {
      // 取消或打开失败不弹「未打开」提示
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _uploadingAvatar) return;
    final username = _username.text.trim();
    final nickname = _nickname.text.trim();
    if (username.isEmpty) {
      _toast('请输入账号');
      return;
    }
    if (nickname.isEmpty) {
      _toast('请输入昵称');
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<WordStore>().updateProfile(
            username: username,
            nickname: nickname,
            avatar: _avatar,
          );
      if (!mounted) return;
      _toast('资料已保存');
    } catch (e) {
      if (!mounted) return;
      _toast(_cleanError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _cleanError(Object e) {
    var msg = '$e';
    if (msg.startsWith('Exception: ')) {
      msg = msg.substring('Exception: '.length);
    }
    return msg.isEmpty ? '保存失败' : msg;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final busy = _saving || _uploadingAvatar;
    return SecondaryScaffold(
      header: const AppNavBar(title: '个人资料', subtitle: '修改头像、账号与昵称'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          Center(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: busy ? null : _pickAvatar,
                customBorder: const CircleBorder(),
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: UserAvatar(
                        key: ValueKey('$_avatar#$_avatarRev'),
                        avatar: _avatar,
                        size: 80,
                        fallbackLetter: _nickname.text,
                      ),
                    ),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.primaryOf(context),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.surface(context),
                          width: 2,
                        ),
                      ),
                      child: _uploadingAvatar
                          ? const Padding(
                              padding: EdgeInsets.all(6),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.photo_camera_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _uploadingAvatar ? '正在上传头像…' : '点击头像从相册上传',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.text3(context),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'ID ${store.userId}',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.text3(context),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '账号',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _username,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: '登录账号'),
          ),
          const SizedBox(height: 14),
          Text(
            '昵称',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nickname,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(hintText: '显示名称'),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: _saving ? '保存中…' : '保存资料',
            enabled: !busy,
            onTap: _save,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: '修改密码',
            ghost: true,
            enabled: !busy,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PasswordScreen()),
              );
            },
          ),
        ],
      ),
    );
  }
}
