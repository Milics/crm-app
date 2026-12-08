import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

const String _imgCachePrefix = 'crm_chat_img_v1_';

Future<Uint8List> platformCompressToJpeg(
  Uint8List rawBytes, {
  int maxWidth = 960,
  double quality = 0.72,
}) async {
  // 移动端已由 image_picker (maxWidth/imageQuality) 压缩为原生 JPEG，直接保留不再转为巨型 PNG
  return rawBytes;
}

Future<String?> platformReadCachedImage(String recordId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_imgCachePrefix$recordId');
  } catch (_) {
    return null;
  }
}

Future<void> platformWriteCachedImage(String recordId, String base64Data) async {
  try {
    // 移动端单张超出 1.5MB 的极端超大图不放入 SharedPreferences 以防膨胀，其余永久落盘缓存
    if (base64Data.length > 1500 * 1024) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_imgCachePrefix$recordId', base64Data);
  } catch (_) {}
}

Future<void> platformRemoveCachedImage(String recordId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_imgCachePrefix$recordId');
  } catch (_) {}
}
