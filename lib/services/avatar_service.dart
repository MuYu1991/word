import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 本地头像：相册选取后落到应用文档目录，库里存 `file:avatars/{id}.jpg`
class AvatarService {
  AvatarService._();

  static const prefix = 'file:';
  static final _picker = ImagePicker();

  static bool isLocalFile(String avatar) =>
      avatar.trim().startsWith(prefix) ||
      avatar.trim().startsWith('/') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(avatar.trim());

  static String relativeKey(int userId) => 'file:avatars/$userId.jpg';

  static Future<Directory> _avatarsDir() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, 'avatars'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 解析本地头像文件；不存在则返回 null
  static Future<File?> resolveFile(String avatar) async {
    final a = avatar.trim();
    if (a.isEmpty) return null;

    if (a.startsWith(prefix)) {
      final rel = a.substring(prefix.length).replaceAll('\\', '/');
      if (rel.isEmpty) return null;
      final root = await getApplicationDocumentsDirectory();
      final file = File(p.join(root.path, rel));
      return await file.exists() ? file : null;
    }

    if (a.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(a)) {
      final file = File(a);
      return await file.exists() ? file : null;
    }
    return null;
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

  /// 从相册选图并保存为该用户头像，返回库字段值
  static Future<String?> pickFromGallery({required int userId}) async {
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

    final dir = await _avatarsDir();
    final dest = File(p.join(dir.path, '$userId.jpg'));
    await File(x.path).copy(dest.path);
    // 触达文件时间，便于 Image.file 刷新
    await dest.setLastModified(DateTime.now());
    return relativeKey(userId);
  }
}
