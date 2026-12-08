import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

const String _webImgCacheBucket = 'crm-chat-images-v1';

@JS('URL.createObjectURL')
external String _createObjectUrl(JSObject blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(String url);

/// Web 端利用原生 HTML5 Canvas 极速缩放并编码为高压缩比 JPEG（比 PNG 小 5~10 倍）
Future<Uint8List> platformCompressToJpeg(
  Uint8List rawBytes, {
  int maxWidth = 960,
  double quality = 0.72,
}) async {
  try {
    if (rawBytes.lengthInBytes < 65 * 1024) return rawBytes;

    final blobCtor = globalContext['Blob'] as JSFunction?;
    final document = globalContext['document'] as JSObject?;
    if (blobCtor == null || document == null) return rawBytes;

    final blobParts = JSArray<JSAny>.withLength(1);
    blobParts[0] = rawBytes.toJS;
    final blob = blobCtor.callAsConstructor<JSObject>(blobParts);
    final objectUrl = _createObjectUrl(blob);

    final completer = Completer<Uint8List>();
    final img = document.callMethod<JSObject>('createElement'.toJS, 'img'.toJS);

    void cleanup() {
      try {
        _revokeObjectUrl(objectUrl);
      } catch (_) {}
    }

    img['onload'] = (() {
      try {
        final origW = (img['naturalWidth'] as JSNumber?)?.toDartInt ?? 0;
        final origH = (img['naturalHeight'] as JSNumber?)?.toDartInt ?? 0;
        if (origW <= 0 || origH <= 0) {
          cleanup();
          if (!completer.isCompleted) completer.complete(rawBytes);
          return;
        }
        final targetW = origW > maxWidth ? maxWidth : origW;
        final targetH = (origH * (targetW / origW)).round();

        final canvas =
            document.callMethod<JSObject>('createElement'.toJS, 'canvas'.toJS);
        canvas['width'] = targetW.toJS;
        canvas['height'] = targetH.toJS;

        final ctx = canvas.callMethod<JSObject?>('getContext'.toJS, '2d'.toJS);
        if (ctx == null) {
          cleanup();
          if (!completer.isCompleted) completer.complete(rawBytes);
          return;
        }
        ctx.callMethodVarArgs<JSAny?>(
            'drawImage'.toJS, [img, 0.toJS, 0.toJS, targetW.toJS, targetH.toJS]);

        final dataUrl = canvas
            .callMethod<JSString>(
                'toDataURL'.toJS, 'image/jpeg'.toJS, quality.toJS)
            .toDart;
        cleanup();

        final commaIdx = dataUrl.indexOf(',');
        if (commaIdx != -1) {
          final compressed = base64Decode(dataUrl.substring(commaIdx + 1));
          // 若压缩后反而变大（极少情况），保留较小者
          final result =
              compressed.lengthInBytes < rawBytes.lengthInBytes ? compressed : rawBytes;
          if (!completer.isCompleted) completer.complete(result);
          return;
        }
      } catch (_) {
        cleanup();
      }
      if (!completer.isCompleted) completer.complete(rawBytes);
    }).toJS;

    img['onerror'] = (() {
      cleanup();
      if (!completer.isCompleted) completer.complete(rawBytes);
    }).toJS;

    img['src'] = objectUrl.toJS;

    return await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        cleanup();
        return rawBytes;
      },
    );
  } catch (_) {
    return rawBytes;
  }
}

String _cacheRequestUrl(String recordId) =>
    'https://crm-local-cache.internal/chat-img/$recordId';

/// Web 端利用 Browser CacheStorage（几百 MB 独立配额）永久缓存老截图
Future<String?> platformReadCachedImage(String recordId) async {
  try {
    final caches = globalContext['caches'] as JSObject?;
    if (caches == null) return null;
    final cache = await caches
        .callMethod<JSPromise<JSObject>>('open'.toJS, _webImgCacheBucket.toJS)
        .toDart;
    final matched = await cache
        .callMethod<JSPromise<JSAny?>>(
            'match'.toJS, _cacheRequestUrl(recordId).toJS)
        .toDart;
    if (matched == null) return null;
    final resp = matched as JSObject;
    final text =
        (await resp.callMethod<JSPromise<JSString>>('text'.toJS).toDart).toDart;
    return text.trim().isNotEmpty ? text : null;
  } catch (_) {
    return null;
  }
}

Future<void> platformWriteCachedImage(String recordId, String base64Data) async {
  try {
    final caches = globalContext['caches'] as JSObject?;
    final responseCtor = globalContext['Response'] as JSFunction?;
    if (caches == null || responseCtor == null) return;

    final cache = await caches
        .callMethod<JSPromise<JSObject>>('open'.toJS, _webImgCacheBucket.toJS)
        .toDart;
    final resp = responseCtor.callAsConstructor<JSObject>(base64Data.toJS);
    await cache
        .callMethod<JSPromise<JSAny?>>(
            'put'.toJS, _cacheRequestUrl(recordId).toJS, resp)
        .toDart;
  } catch (_) {}
}

Future<void> platformRemoveCachedImage(String recordId) async {
  try {
    final caches = globalContext['caches'] as JSObject?;
    if (caches == null) return;
    final cache = await caches
        .callMethod<JSPromise<JSObject>>('open'.toJS, _webImgCacheBucket.toJS)
        .toDart;
    await cache
        .callMethod<JSPromise<JSAny?>>(
            'delete'.toJS, _cacheRequestUrl(recordId).toJS)
        .toDart;
  } catch (_) {}
}
