/// 安全解析日期字符串，容忍 null、'None'、空字符串和非法格式，返回 null 而非抛异常
DateTime? _safeParseDatetime(dynamic value) {
  if (value == null) return null;
  final str = value.toString().trim();
  if (str.isEmpty || str == 'null' || str == 'None') return null;
  try {
    return DateTime.parse(str);
  } catch (_) {
    return null;
  }
}

/// 线索状态枚举
enum ClueStatus {
  following,  // 待跟进
  contacted,  // 联系中
  invited,   // 已邀约
  attended,  // 已试听
  enrolled,   // 已报名
  paused,    // 暂搁置
}

/// 意向等级枚举
enum IntentLevel {
  high,   // 高意向
  medium, // 中意向
  low,    // 低意向
  none,   // 未标记
}

/// 沟通方式枚举
enum ContactMethod {
  wechat, // 微信聊天
  phone,  // 电话
  face,   // 当面沟通
}

/// 回访结果枚举
enum VisitResult {
  normal,       // 沟通正常
  followUp,     // 继续跟进
  unreachable,  // 暂时联系不上
  noIntent,     // 明确无意向
  intentUp,     // 意向提升
  trialBooked,  // 约约试听
}

/// 线索数据模型
class Clue {
  final String id;
  String wxNick;
  String wxId;
  String phone;
  String grade;
  String school;
  String subject;
  String source;
  String classType;
  ClueStatus status;
  IntentLevel intentLevel;
  DateTime? nextVisitTime;
  final DateTime createTime;
  List<VisitLog> visitLogs;
  List<ChatRecord> chatRecords;
  List<String> tags;
  List<String> deletedVisitLogIds; // 回访记录删除墓碑集合，确保多端同步永不复活
  List<String> deletedChatRecordIds; // 沟通记录删除墓碑集合，确保多端同步永不复活
  String remark;
  String ownerName; // 归属老师姓名
  String? aiAnalysisReport; // 最新保存的 AI 大模型深度分析报告
  DateTime? aiAnalysisTime; // 最新分析生成时间
  double? enrollAmount; // 报名预交金额（元）
  DateTime? enrollTime; // 报名时间（支持自定义与修改）

  /// 有效报名时间（若未指定 enrollTime 则兼容回退到 createTime）
  DateTime get effectiveEnrollTime => enrollTime ?? createTime;

  Clue({
    required this.id,
    required this.wxNick,
    this.wxId = '',
    this.phone = '',
    this.grade = '',
    this.school = '',
    this.subject = '',
    this.source = '',
    this.classType = '',
    this.status = ClueStatus.following,
    this.intentLevel = IntentLevel.none,
    this.nextVisitTime,
    required this.createTime,
    List<VisitLog>? visitLogs,
    List<ChatRecord>? chatRecords,
    List<String>? tags,
    List<String>? deletedVisitLogIds,
    List<String>? deletedChatRecordIds,
    this.remark = '',
    this.ownerName = '',
    this.aiAnalysisReport,
    this.aiAnalysisTime,
    this.enrollAmount,
    this.enrollTime,
  })  : visitLogs = visitLogs ?? [],
        chatRecords = chatRecords ?? [],
        tags = tags ?? [],
        deletedVisitLogIds = deletedVisitLogIds ?? [],
        deletedChatRecordIds = deletedChatRecordIds ?? [];

  Clue copyWith({
    String? id,
    String? wxNick,
    String? wxId,
    String? phone,
    String? grade,
    String? school,
    String? subject,
    String? source,
    String? classType,
    ClueStatus? status,
    IntentLevel? intentLevel,
    DateTime? nextVisitTime,
    DateTime? createTime,
    List<VisitLog>? visitLogs,
    List<ChatRecord>? chatRecords,
    List<String>? tags,
    List<String>? deletedVisitLogIds,
    List<String>? deletedChatRecordIds,
    String? remark,
    String? ownerName,
    String? aiAnalysisReport,
    DateTime? aiAnalysisTime,
    double? enrollAmount,
    DateTime? enrollTime,
  }) {
    return Clue(
      id: id ?? this.id,
      wxNick: wxNick ?? this.wxNick,
      wxId: wxId ?? this.wxId,
      phone: phone ?? this.phone,
      grade: grade ?? this.grade,
      school: school ?? this.school,
      subject: subject ?? this.subject,
      source: source ?? this.source,
      classType: classType ?? this.classType,
      status: status ?? this.status,
      intentLevel: intentLevel ?? this.intentLevel,
      nextVisitTime: nextVisitTime ?? this.nextVisitTime,
      createTime: createTime ?? this.createTime,
      visitLogs: visitLogs ?? List.from(this.visitLogs),
      chatRecords: chatRecords ?? List.from(this.chatRecords),
      tags: tags ?? List.from(this.tags),
      deletedVisitLogIds:
          deletedVisitLogIds ?? List.from(this.deletedVisitLogIds),
      deletedChatRecordIds:
          deletedChatRecordIds ?? List.from(this.deletedChatRecordIds),
      remark: remark ?? this.remark,
      ownerName: ownerName ?? this.ownerName,
      aiAnalysisReport: aiAnalysisReport ?? this.aiAnalysisReport,
      aiAnalysisTime: aiAnalysisTime ?? this.aiAnalysisTime,
      enrollAmount: enrollAmount ?? this.enrollAmount,
      enrollTime: enrollTime ?? this.enrollTime,
    );
  }

  Map<String, dynamic> toJson({bool includeImageData = true}) => {
        'id': id,
        'wxNick': wxNick,
        'wxId': wxId,
        'phone': phone,
        'grade': grade,
        'school': school,
        'subject': subject,
        'source': source,
        'classType': classType,
        'status': status.name,
        'intentLevel': intentLevel.name,
        'nextVisitTime': nextVisitTime?.toIso8601String(),
        'createTime': createTime.toIso8601String(),
        'visitLogs': visitLogs.map((v) => v.toJson()).toList(),
        'chatRecords': chatRecords
            .map((c) => c.toJson(includeImageData: includeImageData))
            .toList(),
        'tags': tags,
        'deletedVisitLogIds': deletedVisitLogIds,
        'deletedChatRecordIds': deletedChatRecordIds,
        'remark': remark,
        'ownerName': ownerName,
        'aiAnalysisReport': aiAnalysisReport,
        'aiAnalysisTime': aiAnalysisTime?.toIso8601String(),
        'enrollAmount': enrollAmount,
        'enrollTime': enrollTime?.toIso8601String(),
      };

  factory Clue.fromJson(Map<String, dynamic> json) => Clue(
        id: json['id'],
        wxNick: json['wxNick'] ?? '',
        wxId: json['wxId'] ?? '',
        phone: json['phone'] ?? '',
        grade: json['grade'] ?? '',
        school: json['school'] ?? '',
        subject: json['subject'] ?? '',
        source: json['source'] ?? '',
        classType: json['classType'] ?? '',
        status: ClueStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => ClueStatus.following,
        ),
        intentLevel: IntentLevel.values.firstWhere(
          (e) => e.name == json['intentLevel'],
          orElse: () => IntentLevel.none,
        ),
        nextVisitTime: _safeParseDatetime(json['nextVisitTime']),
        createTime: _safeParseDatetime(json['createTime']) ?? DateTime.now(),
        visitLogs: (json['visitLogs'] as List<dynamic>?)
                ?.map((v) => VisitLog.fromJson(v))
                .toList() ??
            [],
        chatRecords: (json['chatRecords'] as List<dynamic>?)
                ?.map((c) => ChatRecord.fromJson(c))
                .toList() ??
            [],
        tags: (json['tags'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        deletedVisitLogIds: (json['deletedVisitLogIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        deletedChatRecordIds: (json['deletedChatRecordIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        remark: json['remark'] ?? '',
        ownerName: json['ownerName'] ?? '',
        aiAnalysisReport: json['aiAnalysisReport'],
        aiAnalysisTime: _safeParseDatetime(json['aiAnalysisTime']),
        enrollAmount: json['enrollAmount'] != null
            ? (json['enrollAmount'] is num
                ? (json['enrollAmount'] as num).toDouble()
                : double.tryParse(json['enrollAmount'].toString()))
            : null,
        enrollTime: _safeParseDatetime(json['enrollTime']),
      );

  String get statusText {
    switch (status) {
      case ClueStatus.following:
        return '待跟进';
      case ClueStatus.contacted:
        return '联系中';
      case ClueStatus.invited:
        return '已邀约';
      case ClueStatus.attended:
        return '已试听';
      case ClueStatus.enrolled:
        return '已报名';
      case ClueStatus.paused:
        return '暂搁置';
    }
  }

  String get intentText {
    switch (intentLevel) {
      case IntentLevel.high:
        return '高意向';
      case IntentLevel.medium:
        return '中意向';
      case IntentLevel.low:
        return '低意向';
      case IntentLevel.none:
        return '未标记';
    }
  }

  /// 是否已逾期（已报名与暂搁置学员已完结当前跟进阶段，绝不判定为已逾期）
  bool get isOverdue => isOverdueAt(DateTime.now());

  /// 在指定时刻是否已逾期（方便测试与模拟时间校验）
  bool isOverdueAt(DateTime now) {
    if (status == ClueStatus.enrolled || status == ClueStatus.paused) {
      return false;
    }
    if (nextVisitTime == null) return false;
    return nextVisitTime!.isBefore(now);
  }

  /// 获取逾期时长的文案（例如："逾期2天"、"逾期5小时"、"逾期不足1小时"）
  /// 若未逾期、已报名、已暂搁置或无回访时间，返回空字符串
  String get overdueDurationText => getOverdueDurationText(DateTime.now());

  /// 计算在指定时刻的逾期时长文案
  String getOverdueDurationText(DateTime now) {
    if (status == ClueStatus.enrolled || status == ClueStatus.paused) {
      return '';
    }
    return formatOverdueDuration(nextVisitTime, now);
  }
}

/// 计算逾期时长的工具函数
/// - 逾期 >= 24小时：显示 "逾期X天"
/// - 逾期 < 24小时 且 >= 1小时：显示 "逾期X小时"
/// - 逾期 < 1小时（即不足1小时）：显示 "逾期不足1小时"
/// - 未逾期或时间为空：返回空字符串 ''
String formatOverdueDuration(DateTime? nextVisitTime, [DateTime? targetNow]) {
  if (nextVisitTime == null) return '';
  final now = targetNow ?? DateTime.now();
  if (!nextVisitTime.isBefore(now)) return '';

  final diff = now.difference(nextVisitTime);
  final hours = diff.inHours;

  if (hours >= 24) {
    final days = hours ~/ 24;
    return '逾期${days}天';
  } else if (hours >= 1) {
    return '逾期${hours}小时';
  } else {
    return '逾期不足1小时';
  }
}

/// 回访记录数据模型
class VisitLog {
  final String id;
  final String clueId;
  ContactMethod contactMethod;
  VisitResult visitResult;
  String visitContent;
  List<String> concerns;
  DateTime? nextVisitTime;
  final DateTime createTime;
  DateTime? updatedTime; // 记录最近一次修改的时间戳
  String? aiReport; // 本次回访记录关联的 AI 深度分析报告内容

  VisitLog({
    required this.id,
    required this.clueId,
    this.contactMethod = ContactMethod.wechat,
    this.visitResult = VisitResult.normal,
    required this.visitContent,
    List<String>? concerns,
    this.nextVisitTime,
    required this.createTime,
    this.updatedTime,
    this.aiReport,
  }) : concerns = concerns ?? [];

  VisitLog copyWith({
    String? id,
    String? clueId,
    ContactMethod? contactMethod,
    VisitResult? visitResult,
    String? visitContent,
    List<String>? concerns,
    DateTime? nextVisitTime,
    DateTime? createTime,
    DateTime? updatedTime,
    String? aiReport,
  }) {
    return VisitLog(
      id: id ?? this.id,
      clueId: clueId ?? this.clueId,
      contactMethod: contactMethod ?? this.contactMethod,
      visitResult: visitResult ?? this.visitResult,
      visitContent: visitContent ?? this.visitContent,
      concerns: concerns ?? List.from(this.concerns),
      nextVisitTime: nextVisitTime ?? this.nextVisitTime,
      createTime: createTime ?? this.createTime,
      updatedTime: updatedTime ?? this.updatedTime,
      aiReport: aiReport ?? this.aiReport,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'clueId': clueId,
        'contactMethod': contactMethod.name,
        'visitResult': visitResult.name,
        'visitContent': visitContent,
        'concerns': concerns,
        'nextVisitTime': nextVisitTime?.toIso8601String(),
        'createTime': createTime.toIso8601String(),
        'updatedTime': updatedTime?.toIso8601String(),
        'aiReport': aiReport,
      };

  factory VisitLog.fromJson(Map<String, dynamic> json) => VisitLog(
        id: json['id'],
        clueId: json['clueId'],
        contactMethod: ContactMethod.values.firstWhere(
          (e) => e.name == json['contactMethod'],
          orElse: () => ContactMethod.wechat,
        ),
        visitResult: VisitResult.values.firstWhere(
          (e) => e.name == json['visitResult'],
          orElse: () => VisitResult.normal,
        ),
        visitContent: json['visitContent'] ?? '',
        concerns: List<String>.from(json['concerns'] ?? []),
        nextVisitTime: _safeParseDatetime(json['nextVisitTime']),
        createTime: _safeParseDatetime(json['createTime']) ?? DateTime.now(),
        updatedTime: _safeParseDatetime(json['updatedTime']),
        aiReport: json['aiReport'] as String?,
      );
}

/// 聊天气泡发送方角色
enum ChatBubbleSender {
  student('student', '学员'),
  advisor('advisor', '顾问'),
  time('time', '时间');

  final String code;
  final String label;
  const ChatBubbleSender(this.code, this.label);

  static ChatBubbleSender fromCode(String? code) {
    return ChatBubbleSender.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ChatBubbleSender.student,
    );
  }
}

/// 结构化单条聊天气泡/时间戳节点（仅数百字节，可毫秒级同步渲染）
class ChatBubbleItem {
  final ChatBubbleSender sender;
  final String text;

  const ChatBubbleItem({
    required this.sender,
    required this.text,
  });

  ChatBubbleItem copyWith({
    ChatBubbleSender? sender,
    String? text,
  }) {
    return ChatBubbleItem(
      sender: sender ?? this.sender,
      text: text ?? this.text,
    );
  }

  Map<String, dynamic> toJson() => {
        'sender': sender.code,
        'text': text,
      };

  factory ChatBubbleItem.fromJson(Map<String, dynamic> json) => ChatBubbleItem(
        sender: ChatBubbleSender.fromCode(json['sender']?.toString()),
        text: json['text']?.toString() ?? '',
      );
}

/// 聊天截图与对话记录
class ChatRecord {
  final String id;
  final String clueId;
  final String imagePath;
  final String? imageData; // Base64 格式的图片数据（可选保留高压缩原图）
  String ocrText;
  final List<ChatBubbleItem> messages; // 结构化对话气泡（含居中时间戳与左右发言人）
  final bool imageStripped; // 用户主动提取为极速对话后释放原图的标记（防止云端合并复活大图）
  final DateTime createTime;

  ChatRecord({
    required this.id,
    required this.clueId,
    required this.imagePath,
    this.imageData,
    this.ocrText = '',
    List<ChatBubbleItem>? messages,
    this.imageStripped = false,
    required this.createTime,
  }) : messages = messages ?? const [];

  ChatRecord copyWith({
    String? id,
    String? clueId,
    String? imagePath,
    String? imageData,
    bool clearImageData = false,
    String? ocrText,
    List<ChatBubbleItem>? messages,
    bool? imageStripped,
    DateTime? createTime,
  }) {
    return ChatRecord(
      id: id ?? this.id,
      clueId: clueId ?? this.clueId,
      imagePath: imagePath ?? this.imagePath,
      imageData: clearImageData ? null : (imageData ?? this.imageData),
      ocrText: ocrText ?? this.ocrText,
      messages: messages ?? List.from(this.messages),
      imageStripped: imageStripped ?? this.imageStripped,
      createTime: createTime ?? this.createTime,
    );
  }

  Map<String, dynamic> toJson({bool includeImageData = true}) => {
        'id': id,
        'clueId': clueId,
        'imagePath': imageStripped
            ? ''
            : (imagePath.isNotEmpty
                ? imagePath
                : ((imageData != null && imageData!.trim().isNotEmpty)
                    ? 'cloud_chat_$id.jpg'
                    : '')),
        'imageData': (includeImageData && !imageStripped) ? imageData : null,
        'ocrText': ocrText,
        if (messages.isNotEmpty)
          'messages': messages.map((m) => m.toJson()).toList(),
        if (imageStripped) 'imageStripped': true,
        'createTime': createTime.toIso8601String(),
      };

  factory ChatRecord.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'] as List<dynamic>?;
    final parsedMsgs = rawMsgs != null
        ? rawMsgs
            .whereType<Map>()
            .map((e) => ChatBubbleItem.fromJson(Map<String, dynamic>.from(e)))
            .where((m) => m.text.trim().isNotEmpty)
            .toList()
        : <ChatBubbleItem>[];
    final stripped = json['imageStripped'] == true;
    return ChatRecord(
      id: json['id'],
      clueId: json['clueId'],
      imagePath: stripped ? '' : (json['imagePath'] ?? ''),
      imageData: stripped ? null : json['imageData'],
      ocrText: json['ocrText'] ?? '',
      messages: parsedMsgs,
      imageStripped: stripped,
      createTime: _safeParseDatetime(json['createTime']) ?? DateTime.now(),
    );
  }

  /// 是否包含结构化气泡对话
  bool get hasMessages => messages.isNotEmpty;

  /// 提取可读纯文本摘要（供 AI 诊断和检索使用）
  String toReadableSummary() {
    if (messages.isNotEmpty) {
      return messages
          .map((m) {
            if (m.sender == ChatBubbleSender.time) return '[${m.text}]';
            return '${m.sender.label}: ${m.text}';
          })
          .join('\n');
    }
    return ocrText;
  }

  /// 判断该聊天记录是否具备真实有效的信息（包含图片 Base64、本地图片路径、结构化气泡或 OCR 文本中的至少一项）
  bool get isValid =>
      hasImage || ocrText.trim().isNotEmpty || messages.isNotEmpty;

  /// 是否包含实际图片数据
  bool get hasImage =>
      !imageStripped &&
      ((imageData != null && imageData!.trim().isNotEmpty) ||
          imagePath.trim().isNotEmpty);
}


/// 扩展方法：枚举转中文
extension ClueStatusExt on ClueStatus {
  String get label {
    switch (this) {
      case ClueStatus.following: return '待跟进';
      case ClueStatus.contacted: return '联系中';
      case ClueStatus.invited: return '已邀约';
      case ClueStatus.attended: return '已试听';
      case ClueStatus.enrolled: return '已报名';
      case ClueStatus.paused: return '暂搁置';
    }
  }
}

extension IntentLevelExt on IntentLevel {
  String get label {
    switch (this) {
      case IntentLevel.high: return '高意向';
      case IntentLevel.medium: return '中意向';
      case IntentLevel.low: return '低意向';
      case IntentLevel.none: return '';
    }
  }
}

extension ContactMethodExt on ContactMethod {
  String get label {
    switch (this) {
      case ContactMethod.wechat: return '微信聊天';
      case ContactMethod.phone: return '电话';
      case ContactMethod.face: return '当面沟通';
    }
  }
}

extension VisitResultExt on VisitResult {
  String get label {
    switch (this) {
      case VisitResult.normal: return '沟通正常';
      case VisitResult.followUp: return '继续跟进';
      case VisitResult.unreachable: return '暂时联系不上';
      case VisitResult.noIntent: return '明确无意向';
      case VisitResult.intentUp: return '意向提升';
      case VisitResult.trialBooked: return '约约试听';
    }
  }
}
