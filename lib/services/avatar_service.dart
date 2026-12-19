import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api_service.dart';

/// 头像：相册选取后上传到服务器，库里存 `/upload/avatars/{id}.jpg?t=…`（安卓/iOS 共用）
class AvatarService {
  AvatarService._();

  static final _picker = ImagePicker();

  static bool _isServerAvatarPath(String a) {
    return a.startsWith('/upload/avatars/') ||
        a.startsWith('upload/avatars/') ||
        a.startsWith('/avatars/') || // 旧路径
        a.startsWith('avatars/');
  }

  static bool isRemote(String avatar) {
    final a = avatar.trim();
    return a.startsWith('http://') ||
        a.startsWith('https://') ||
        _isServerAvatarPath(a);
  }

  static bool isLocalFile(String avatar) {
    final a = avatar.trim();
    return a.startsWith('file:') ||
        a.startsWith('/') && !_isServerAvatarPath(a) ||
        RegExp(r'^[A-Za-z]:[\\/]').hasMatch(a);
  }

  static String _friendlyPickerError(Object e) {
    if (e is PlatformException) {
      final code = e.code;
      final msg = (e.message ?? '').toLowerCase();
      if (code == 'channel-error' ||
          msg.contains('unable to establish connection') ||
          msg.contains('pigeon')) {
        return '相册组件未就绪，请完全退出 App 后重新安装/冷启动再试';
      }
      if (code == 'photo_access_denied' || code == 'permission_denied') {
        return '没有相册权限，请在系统设置中允许访问照片';
      }
      if (code == 'invalid_image') {
        return '所选图片无效，请换一张试试';
      }
      if ((e.message ?? '').trim().isNotEmpty) {
        return e.message!.trim();
      }
    }
    var s = '$e';
    if (s.startsWith('Exception: ')) s = s.substring('Exception: '.length);
    return s.isEmpty ? '选择图片失败' : s;
  }

  /// 选图并上传服务器，返回库字段 avatar（相对路径 `/upload/avatars/…`）
  static Future<String?> pickAndUpload({
    required int userId,
    required ApiService api,
  }) async {
    late final XFile? x;
    try {
      x = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 88,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      throw Exception(_friendlyPickerError(e));
    } catch (e) {
      throw Exception(_friendlyPickerError(e));
    }
    if (x == null) return null;

    final bytes = await x.readAsBytes();
    if (bytes.isEmpty) throw Exception('图片读取失败');

    final mime = (x.mimeType ?? '').toLowerCase().contains('png')
        ? 'image/png'
        : 'image/jpeg';

    final res = await api.uploadAvatar(
      userId: userId,
      bytes: bytes,
      mime: mime,
    );
    final user = res['user'];
    if (user is Map && user['avatar'] != null) {
      final av = '${user['avatar']}'.trim();
      if (av.isNotEmpty) return av;
    }
    final avatar = '${res['avatar'] ?? ''}'.trim();
    if (avatar.isEmpty) {
      throw Exception(res['error']?.toString().trim().isNotEmpty == true
          ? '${res['error']}'
          : '上传头像失败');
    }
    return avatar;
  }

  /// 兼容旧版本机 file: 路径（仅本机可显示）
  static Future<File?> resolveFile(String avatar) async {
    final a = avatar.trim();
    if (a.startsWith('file:')) {
      final rel = a.substring(5).replaceAll('\\', '/');
      if (rel.isEmpty) return null;
      // 旧逻辑：相对应用文档目录；现已改为服务器，仅尽量兼容
      return null;
    }
    if (a.startsWith('/') && !_isServerAvatarPath(a)) {
      final file = File(a);
      return await file.exists() ? file : null;
    }
    if (RegExp(r'^[A-Za-z]:[\\/]').hasMatch(a)) {
      final file = File(a);
      return await file.exists() ? file : null;
    }
    return null;
  }
}
