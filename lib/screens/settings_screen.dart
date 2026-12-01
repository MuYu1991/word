import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/secondary_scaffold.dart';
import '../widgets/uni_buttons.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _api;
  bool _checking = false;
  String? _health;

  @override
  void initState() {
    super.initState();
    _api = TextEditingController(text: context.read<ApiService>().base);
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    return SecondaryScaffold(
      header: const AppNavBar(title: '设置', subtitle: '同步与偏好'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/logo.png',
                width: 64,
                height: 64,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _card(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'API 地址',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text(context),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _api,
                  decoration: const InputDecoration(
                    hintText: ApiService.defaultBase,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        label: '保存',
                        onTap: () async {
                          await context.read<ApiService>().setBase(_api.text);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已保存 API 地址')),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: _checking ? '检测中…' : '检测',
                        ghost: true,
                        enabled: !_checking,
                        onTap: () async {
                          setState(() {
                            _checking = true;
                            _health = null;
                          });
                          final ok =
                              await context.read<ApiService>().healthCheck();
                          setState(() {
                            _checking = false;
                            _health = ok ? '连接正常' : '连接失败';
                          });
                        },
                      ),
                    ),
                  ],
                ),
                if (_health != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _health!,
                    style: TextStyle(
                      color: _health == '连接正常'
                          ? AppColors.ok
                          : AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            context,
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('同步远端数据'),
                  subtitle: Text(
                    store.syncing
                        ? '同步中…'
                        : (store.lastError ??
                            '从服务器拉取词库与抽记记录（与 UniApp 共用 API）'),
                  ),
                  trailing: const Icon(Icons.cloud_download_outlined),
                  onTap: store.syncing
                      ? null
                      : () async {
                          await store.syncFromRemote();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                store.lastError == null
                                    ? '同步完成'
                                    : '同步失败: ${store.lastError}',
                              ),
                            ),
                          );
                        },
                ),
                Divider(color: AppColors.border(context)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('上传到服务器'),
                  trailing: const Icon(Icons.cloud_upload_outlined),
                  onTap: () async {
                    try {
                      await store.saveToRemote();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('上传成功')),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('上传失败: $e')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '本地缓存与 UniApp 不共享；抽记/排行通过同一 API 合并同步。\n键名：word_categories_v1 / word_daily_stats_v1',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.text3(context),
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: child,
    );
  }
}
