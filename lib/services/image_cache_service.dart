import 'dart:typed_data';
import 'image_cache_stub.dart'
    if (dart.library.js_interop) 'image_cache_web.dart';

/// 聊天图片压缩与本地永久缓存服务（彻底解决老图片重复拉取转圈、新原图体积过大的问题）
class ImageCacheService {
  static final ImageCacheService _instance = ImageCacheService._internal();
  factory ImageCacheService() => _instance;
  ImageCacheService._internal();

  // 内存热缓存，页面往返零延迟
  final Map<String, String> _memoryCache = {};

  /// 将图片压缩为轻量 JPEG 字节流（Web 端走硬件 Canvas JPEG，移动端保持轻量 JPEG）
  Future<Uint8List> compressToJpeg(
    Uint8List rawBytes, {
    int maxWidth = 960,
    double quality = 0.72,
  }) async {
    return platformCompressToJpeg(
      rawBytes,
      maxWidth: maxWidth,
      quality: quality,
    );
  }

  /// 读取本地永久缓存的图片 Base64（优先内存，其次浏览器 CacheStorage / 本地缓存）
  Future<String?> getCachedImage(String recordId) async {
    if (recordId.trim().isEmpty) return null;
    final mem = _memoryCache[recordId];
    if (mem != null && mem.isNotEmpty) return mem;

    final persisted = await platformReadCachedImage(recordId);
    if (persisted != null && persisted.isNotEmpty) {
      _memoryCache[recordId] = persisted;
      return persisted;
    }
    return null;
  }

  /// 将图片 Base64 写入本地永久缓存
  Future<void> cacheImage(String recordId, String base64Data) async {
    if (recordId.trim().isEmpty || base64Data.trim().isEmpty) return;
    _memoryCache[recordId] = base64Data;
    await platformWriteCachedImage(recordId, base64Data);
  }

  /// 当用户主动释放某条历史图片原图后，同步移除本地缓存
  Future<void> removeCachedImage(String recordId) async {
    _memoryCache.remove(recordId);
    await platformRemoveCachedImage(recordId);
  }
}
