import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../services/avatar_service.dart';
import '../theme/app_theme.dart';

/// 默认头像资源
class AvatarPresets {
  static const defaultId = 'assets/img/user.png';
}

IconData _presetIcon(String name) {
  switch (name) {
    case 'face':
      return Icons.face_rounded;
    case 'eco':
      return Icons.eco_rounded;
    case 'school':
      return Icons.school_rounded;
    case 'auto_awesome':
      return Icons.auto_awesome_rounded;
    case 'favorite':
      return Icons.favorite_rounded;
    case 'waves':
      return Icons.waves_rounded;
    case 'pets':
      return Icons.pets_rounded;
    case 'local_cafe':
      return Icons.local_cafe_rounded;
    case 'person':
    default:
      return Icons.person_rounded;
  }
}

Color? _parseHexColor(String raw) {
  var hex = raw.trim();
  if (hex.startsWith('#')) hex = hex.substring(1);
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  final v = int.tryParse(hex, radix: 16);
  if (v == null) return null;
  return Color(v);
}

/// 统一用户头像展示（服务器 URL / 资源图 / 旧版预设 / 偶发本地文件）
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.avatar,
    this.size = 52,
    this.fallbackLetter,
  });

  final String avatar;
  final double size;
  final String? fallbackLetter;

  @override
  Widget build(BuildContext context) {
    final a = avatar.trim().isEmpty ? AvatarPresets.defaultId : avatar.trim();

    // 服务器相对路径 → 拼 API（经 /api/user/avatar，不依赖静态目录）
    if (AvatarService.isRemote(a)) {
      String url = a;
      try {
        url = context.read<ApiService>().resolveAvatarUrl(a);
      } catch (_) {
        if (!a.startsWith('http://') && !a.startsWith('https://')) {
          url = a;
        }
      }
      return ClipOval(
        child: Image.network(
          url,
          key: ValueKey(url),
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => _letterFallback(context),
        ),
      );
    }

    if (AvatarService.isLocalFile(a)) {
      return FutureBuilder<File?>(
        future: AvatarService.resolveFile(a),
        builder: (context, snap) {
          final file = snap.data;
          if (file != null) {
            return ClipOval(
              child: Image.file(
                file,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _letterFallback(context),
              ),
            );
          }
          return _letterFallback(context);
        },
      );
    }

    if (a.startsWith('preset:')) {
      final parts = a.split(':');
      final color = parts.length >= 2
          ? (_parseHexColor(parts[1]) ?? AppColors.primaryOf(context))
          : AppColors.primaryOf(context);
      final iconName = parts.length >= 3 ? parts[2] : 'person';
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color,
              Color.lerp(color, Colors.black, 0.22)!,
            ],
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          _presetIcon(iconName),
          size: size * 0.48,
          color: Colors.white,
        ),
      );
    }

    final asset = a.startsWith('assets/') ? a : AvatarPresets.defaultId;
    return ClipOval(
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _letterFallback(context),
      ),
    );
  }

  Widget _letterFallback(BuildContext context) {
    final letter = (fallbackLetter ?? 'M').trim();
    final ch = letter.isNotEmpty ? letter.substring(0, 1) : 'M';
    return Container(
      width: size,
      height: size,
      color: AppColors.chip(context),
      alignment: Alignment.center,
      child: Text(
        ch,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: size * 0.38,
          color: AppColors.primaryOf(context),
        ),
      ),
    );
  }
}
