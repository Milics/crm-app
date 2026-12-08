import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/clue.dart';
import '../utils/chat_layout_parser.dart';
import '../utils/clue_text_parser.dart';
import 'crm_sync_service.dart';
import 'image_cache_service.dart';

/// 截图智能 OCR 文字识别与专升本信息提取服务（支持多通道智能故障转移及微信气泡还原）
class OcrService {
  static final OcrService _instance = OcrService._internal();
  factory OcrService() => _instance;
  OcrService._internal();

  // 高可用备用 Key 池，自动故障转移防 429 限频
  static const List<String> _keyPool = [
    'K88825838588957',
    'K82885994288957',
    'K81546959888957',
    'helloworld',
  ];

  /// 解析学员截图图片（微信名片、首屏聊天截图等）
  Future<ClueParsedResult> recognizeImage(Uint8List imageBytes) async {
    final res = await _executeOcr(imageBytes, withLayout: false);
    return ClueTextParser.parse(res.rawText);
  }

  /// 提取微信聊天截图中的时间戳与左右对话气泡（保留对话时间、区分学员与顾问）
  Future<List<ChatBubbleItem>> recognizeChatBubbles(Uint8List imageBytes) async {
    double imgWidth = 800;
    double imgHeight = 1600;
    try {
      final codec = await ui.instantiateImageCodec(imageBytes);
      final frame = await codec.getNextFrame();
      imgWidth = frame.image.width.toDouble();
      imgHeight = frame.image.height.toDouble();
      frame.image.dispose();
    } catch (_) {}

    // 免费 OCR 限制单图 <= 1MB，超过时压缩为清晰 JPEG，并同步按比例记录真实尺寸
    Uint8List ocrBytes = imageBytes;
    if (ocrBytes.lengthInBytes > 900 * 1024) {
      ocrBytes = await ImageCacheService().compressToJpeg(
        imageBytes,
        maxWidth: 960,
        quality: 0.78,
      );
      try {
        final codec = await ui.instantiateImageCodec(ocrBytes);
        final frame = await codec.getNextFrame();
        imgWidth = frame.image.width.toDouble();
        imgHeight = frame.image.height.toDouble();
        frame.image.dispose();
      } catch (_) {}
    }

    final res = await _executeOcr(ocrBytes, withLayout: true);
    if (res.lines.isNotEmpty) {
      final bubbles = ChatLayoutParser.parsePositionedLines(
        res.lines,
        imageWidth: imgWidth,
        imageHeight: imgHeight,
      );
      if (bubbles.isNotEmpty) return bubbles;
    }

    if (res.rawText.trim().isNotEmpty) {
      return ChatLayoutParser.parsePlainTextFallback(res.rawText);
    }
    return const [];
  }

  Future<({String rawText, List<OcrPositionedLine> lines})> _executeOcr(
    Uint8List imageBytes, {
    required bool withLayout,
  }) async {
    final base64Str = base64Encode(imageBytes);
    String rawText = '';
    List<OcrPositionedLine> lines = [];

    // 1. 优先尝试云端同步中枢统一 OCR
    try {
      final sync = CrmSyncService();
      final url = '${sync.serverUrl}/api/ocr/recognize';
      final resp = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'base64Image': base64Str,
              if (withLayout) 'withLayout': true,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode == 200) {
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        if (data['success'] == true &&
            data['rawText'] != null &&
            data['rawText'].toString().trim().isNotEmpty) {
          rawText = data['rawText'].toString();
          if (withLayout && data['lines'] is List) {
            lines = (data['lines'] as List)
                .whereType<Map>()
                .map((e) => OcrPositionedLine.fromOcrSpaceJson(
                    Map<String, dynamic>.from(e)))
                .where((l) => l.text.isNotEmpty)
                .toList();
          }
        }
      }
    } catch (e) {
      debugPrint('ℹ️ 云端代理未就绪或超时，自动切换本地多通道池: $e');
    }

    // 2. 客户端高可用 Key 池自动故障转移（避免单个 Key 429 报错）
    if (rawText.trim().isEmpty || (withLayout && lines.isEmpty)) {
      for (final key in _keyPool) {
        try {
          final directResp = await http
              .post(
                Uri.parse('https://api.ocr.space/parse/image'),
                headers: {
                  'apikey': key,
                  'Content-Type': 'application/x-www-form-urlencoded',
                },
                body: {
                  'language': 'chs',
                  'isOverlayRequired': withLayout ? 'true' : 'false',
                  'OCREngine': '2',
                  'base64Image': 'data:image/jpeg;base64,$base64Str',
                },
              )
              .timeout(const Duration(seconds: 20));

          if (directResp.statusCode == 200) {
            final data = jsonDecode(utf8.decode(directResp.bodyBytes));
            if (data['ParsedResults'] != null &&
                (data['ParsedResults'] as List).isNotEmpty) {
              final first = data['ParsedResults'][0];
              final text = first['ParsedText']?.toString() ?? '';
              if (text.trim().isNotEmpty) {
                rawText = text;
                if (withLayout &&
                    first['TextOverlay'] is Map &&
                    first['TextOverlay']['Lines'] is List) {
                  lines = (first['TextOverlay']['Lines'] as List)
                      .whereType<Map>()
                      .map((e) => OcrPositionedLine.fromOcrSpaceJson(
                          Map<String, dynamic>.from(e)))
                      .where((l) => l.text.isNotEmpty)
                      .toList();
                }
                debugPrint('✅ OCR 成功解析 (使用 Key 通道 $key)');
                break;
              }
            }
          } else if (directResp.statusCode == 429) {
            debugPrint('⚠️ 通道 $key 限频(429)，自动尝试下一个通道...');
            continue;
          }
        } catch (e) {
          debugPrint('⚠️ 通道 $key 请求异常: $e');
        }
      }
    }

    return (rawText: rawText, lines: lines);
  }
}
