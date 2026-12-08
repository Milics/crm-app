import '../models/clue.dart';

/// 单行 OCR 带坐标识别结果
class OcrPositionedLine {
  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  const OcrPositionedLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width / 2;

  /// 从 ocr.space TextOverlay.Lines 单条 JSON 安全解析
  factory OcrPositionedLine.fromOcrSpaceJson(Map<String, dynamic> json) {
    final rawText = (json['LineText']?.toString() ?? '').trim();
    final minTop = (json['MinTop'] as num?)?.toDouble() ?? 0.0;
    final maxHeight = (json['MaxHeight'] as num?)?.toDouble() ?? 24.0;

    final words = (json['Words'] as List<dynamic>?) ?? const [];
    double minLeft = double.infinity;
    double maxRight = 0.0;
    double wordTop = minTop;

    for (final w in words) {
      if (w is Map) {
        final l = (w['Left'] as num?)?.toDouble() ?? 0.0;
        final width = (w['Width'] as num?)?.toDouble() ?? 0.0;
        final t = (w['Top'] as num?)?.toDouble() ?? minTop;
        if (l < minLeft) minLeft = l;
        if (l + width > maxRight) maxRight = l + width;
        if (t < wordTop) wordTop = t;
      }
    }

    if (minLeft == double.infinity) minLeft = 0.0;
    final computedWidth = (maxRight > minLeft) ? (maxRight - minLeft) : 0.0;

    return OcrPositionedLine(
      text: rawText,
      left: minLeft,
      top: minTop > 0 ? minTop : wordTop,
      width: computedWidth,
      height: maxHeight > 0 ? maxHeight : 24.0,
    );
  }
}

/// 微信聊天截图智能坐标还原器：保留聊天时间戳并精准区分左右对话气泡
class ChatLayoutParser {
  static final RegExp _pureTimeRegex = RegExp(
    r'^(\d{1,2}:\d{2})$',
  );

  static final RegExp _wechatTimestampRegex = RegExp(
    r'^('
    r'\d{1,2}:\d{2}'
    r'|(昨天|今天|前天|星期[一二三四五六日天]|周[一二三四五六日天])\s*(上午|下午|早上|中午|晚上|凌晨)?\s*\d{1,2}:\d{2}'
    r'|(\d{4}年)?\d{1,2}月\d{1,2}日(\s*(上午|下午|早上|中午|晚上|凌晨)?\s*\d{1,2}:\d{2})?'
    r'|\d{4}[-/]\d{1,2}[-/]\d{1,2}(\s+\d{1,2}:\d{2})?'
    r'|(上午|下午|早上|中午|晚上|凌晨)\s*\d{1,2}:\d{2}'
    r')$',
  );

  static final RegExp _statusBarNoiseRegex = RegExp(
    r'^(\d{1,2}:\d{2}|[45]G|LTE|Wi-?Fi|HD|\d{1,3}%|[<>·•]+)$',
    caseSensitive: false,
  );

  static bool isTimestampText(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty || cleaned.length > 26) return false;
    return _wechatTimestampRegex.hasMatch(cleaned);
  }

  /// 基于 OCR 坐标行列表还原结构化气泡与居中时间线
  static List<ChatBubbleItem> parsePositionedLines(
    List<OcrPositionedLine> lines, {
    required double imageWidth,
    required double imageHeight,
  }) {
    if (lines.isEmpty || imageWidth <= 0 || imageHeight <= 0) return [];

    // 1. 过滤顶部系统状态栏与底部输入框噪音，并按从上到下排序
    final filtered = lines.where((l) {
      final t = l.text.trim();
      if (t.isEmpty) return false;
      // 顶部状态栏或标题栏返回箭头
      if (l.top < imageHeight * 0.045 && _statusBarNoiseRegex.hasMatch(t)) {
        return false;
      }
      // 顶部导航栏返回数字提示如 < 28
      if (l.top < imageHeight * 0.06 && RegExp(r'^[<＜]?\s*\d{1,3}$').hasMatch(t)) {
        return false;
      }
      // 底部微信语音/输入框工具栏噪音
      if (l.top > imageHeight * 0.90 &&
          (t.contains('按住说话') ||
              t.contains('发消息') ||
              t == '发送' ||
              t == '+')) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final dy = a.top.compareTo(b.top);
        return dy != 0 ? dy : a.left.compareTo(b.left);
      });

    if (filtered.isEmpty) return [];

    // 2. 分离时间戳行与普通对话行，并将竖直紧邻且属于同一气泡的多行聚合成块
    final List<ChatBubbleItem> result = [];
    final List<OcrPositionedLine> currentGroup = [];

    void flushGroup() {
      if (currentGroup.isEmpty) return;
      double minLeft = double.infinity;
      double maxRight = 0.0;
      final texts = <String>[];
      for (final item in currentGroup) {
        if (item.left < minLeft) minLeft = item.left;
        if (item.right > maxRight) maxRight = item.right;
        texts.add(item.text.trim());
      }
      final joined = texts.join('\n').trim();
      if (joined.isNotEmpty) {
        final leftMargin = minLeft;
        final rightMargin = (imageWidth - maxRight).clamp(0.0, imageWidth);
        // 靠左头像旁白边距更小 -> 学员（左）；靠右头像旁右边距更小 -> 顾问（右）
        final sender = (rightMargin < leftMargin)
            ? ChatBubbleSender.advisor
            : ChatBubbleSender.student;
        result.add(ChatBubbleItem(sender: sender, text: joined));
      }
      currentGroup.clear();
    }

    for (final line in filtered) {
      final text = line.text.trim();
      final isCentered = line.centerX >= imageWidth * 0.25 &&
          line.centerX <= imageWidth * 0.75 &&
          line.width <= imageWidth * 0.58;

      if (isCentered && isTimestampText(text)) {
        flushGroup();
        result.add(ChatBubbleItem(
          sender: ChatBubbleSender.time,
          text: text.replaceAll(RegExp(r'\s+'), ' '),
        ));
        continue;
      }

      if (currentGroup.isEmpty) {
        currentGroup.add(line);
        continue;
      }

      final prev = currentGroup.last;
      final gap = line.top - prev.bottom;
      final avgH = (prev.height + line.height) / 2;
      final sameSideOrWrapped =
          (line.left - currentGroup.first.left).abs() <= imageWidth * 0.12 ||
              (line.right - currentGroup.first.right).abs() <= imageWidth * 0.12;

      // 同一气泡内部的换行通常垂直间距紧凑且左右边缘有对齐特征
      if (gap <= avgH * 1.35 && sameSideOrWrapped) {
        currentGroup.add(line);
      } else {
        flushGroup();
        currentGroup.add(line);
      }
    }
    flushGroup();

    return result;
  }

  /// 纯文本降级解析（无坐标或手动粘贴文本时，保留时间行并尽量识别前缀）
  static List<ChatBubbleItem> parsePlainTextFallback(String rawText) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];

    final List<ChatBubbleItem> items = [];
    for (final line in lines) {
      if (_pureTimeRegex.hasMatch(line) || isTimestampText(line)) {
        items.add(ChatBubbleItem(sender: ChatBubbleSender.time, text: line));
      } else if (line.startsWith('我:') ||
          line.startsWith('我：') ||
          line.startsWith('顾问:') ||
          line.startsWith('顾问：')) {
        final content =
            line.replaceFirst(RegExp(r'^(我|顾问)[:：]\s*'), '').trim();
        if (content.isNotEmpty) {
          items.add(ChatBubbleItem(
              sender: ChatBubbleSender.advisor, text: content));
        }
      } else if (line.startsWith('学员:') ||
          line.startsWith('学员：') ||
          line.startsWith('对方:') ||
          line.startsWith('对方：')) {
        final content =
            line.replaceFirst(RegExp(r'^(学员|对方)[:：]\s*'), '').trim();
        if (content.isNotEmpty) {
          items.add(ChatBubbleItem(
              sender: ChatBubbleSender.student, text: content));
        }
      } else {
        items.add(ChatBubbleItem(sender: ChatBubbleSender.student, text: line));
      }
    }
    return items;
  }
}
