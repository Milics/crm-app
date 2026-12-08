import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/clue.dart';
import '../providers/app_provider.dart';
import '../services/image_cache_service.dart';
import '../services/ocr_service.dart';
import '../utils/platform_init.dart';
import '../widgets/wechat_chat_bubbles_view.dart';
import 'ai_analysis_page.dart';

class _DraftChatUploadItem {
  final String id;
  final String jpegBase64;
  List<ChatBubbleItem> bubbles;
  bool isExtracting;
  bool extractFailed = false;

  _DraftChatUploadItem({
    required this.id,
    required this.jpegBase64,
    List<ChatBubbleItem>? bubbles,
    this.isExtracting = true,
  }) : bubbles = bubbles ?? [];
}

/// 上传聊天记录页面（自动提取时间与左右对话气泡 + 可选开关保留高压缩 JPEG 原图）
class UploadChatPage extends StatefulWidget {
  final String clueId;
  const UploadChatPage({super.key, required this.clueId});

  @override
  State<UploadChatPage> createState() => _UploadChatPageState();
}

class _UploadChatPageState extends State<UploadChatPage> {
  final List<_DraftChatUploadItem> _draftItems = [];
  final TextEditingController _notesCtrl = TextEditingController();
  bool _isProcessing = false;

  /// 是否同时附带高压缩 JPEG 原图（默认关闭：仅上传 <1KB 极速对话气泡；转账/证件可开启）
  bool _keepCompressedOriginal = false;

  final List<String> _presetTags = [
    '基础薄弱',
    '价格敏感',
    '对比竞品',
    '家长决策',
    '担心考不上',
    '询问上课时间',
    '跨专业升本',
    '意向强烈',
  ];

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImages(ImageSource source) async {
    try {
      ensurePlatformPluginsInitialized();
      setState(() => _isProcessing = true);
      final picker = ImagePicker();

      List<XFile> pickedList = [];

      if (source == ImageSource.gallery) {
        if (kIsWeb) {
          pickedList = await picker.pickMultiImage();
          if (pickedList.isEmpty) {
            final single = await picker.pickImage(source: ImageSource.gallery);
            if (single != null) pickedList = [single];
          }
        } else {
          pickedList = await picker.pickMultiImage(
            maxWidth: 1200,
            maxHeight: 2400,
            imageQuality: 75,
          );
        }
      } else {
        final single = kIsWeb
            ? await picker.pickImage(source: ImageSource.camera)
            : await picker.pickImage(
                source: ImageSource.camera,
                maxWidth: 1200,
                maxHeight: 2400,
                imageQuality: 75,
              );
        if (single != null) {
          pickedList = [single];
        }
      }

      int addedCount = 0;
      final imgCache = ImageCacheService();
      final newlyAdded = <_DraftChatUploadItem>[];

      for (final item in pickedList) {
        final rawBytes = await item.readAsBytes();
        if (rawBytes.length > 200) {
          // 统一高压缩为轻量 JPEG（不再编码为巨型 PNG）
          final compressed = await imgCache.compressToJpeg(
            rawBytes,
            maxWidth: 960,
            quality: 0.72,
          );
          final draft = _DraftChatUploadItem(
            id: 'draft_${DateTime.now().millisecondsSinceEpoch}_$addedCount',
            jpegBase64: base64Encode(compressed),
            isExtracting: true,
          );
          _draftItems.add(draft);
          newlyAdded.add(draft);
          addedCount++;
        }
      }

      if (pickedList.isNotEmpty && addedCount == 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ 图片读取失败，请重新从相册选择原图'),
            backgroundColor: Colors.red,
          ),
        );
      }

      if (mounted) {
        setState(() => _isProcessing = false);
      }

      // 异步逐张提取聊天时间与左右对话气泡
      for (final draft in newlyAdded) {
        await _extractBubblesForDraft(draft);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('选择截图失败: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _extractBubblesForDraft(_DraftChatUploadItem draft) async {
    if (!mounted) return;
    setState(() {
      draft.isExtracting = true;
      draft.extractFailed = false;
    });
    try {
      final bytes = base64Decode(draft.jpegBase64);
      final bubbles = await OcrService().recognizeChatBubbles(bytes);
      if (!mounted) return;
      setState(() {
        draft.bubbles = bubbles;
        draft.isExtracting = false;
        draft.extractFailed = bubbles.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        draft.isExtracting = false;
        draft.extractFailed = true;
      });
    }
  }

  Future<void> _saveRecords({bool thenOpenAi = false}) async {
    if (_draftItems.isEmpty && _notesCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('请至少选择一张聊天截图或输入沟通要点！'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (_draftItems.any((d) => d.isExtracting)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('正在识别提取聊天内容，请稍等 1~2 秒...'),
          backgroundColor: Colors.blue,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);
    final provider = context.read<AppProvider>();
    final clue = provider.getClueById(widget.clueId);

    if (clue == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('线索不存在'), backgroundColor: Colors.red),
        );
        setState(() => _isProcessing = false);
      }
      return;
    }

    final newRecords = <ChatRecord>[];
    final extraNotes = _notesCtrl.text.trim();
    final now = DateTime.now();

    if (_draftItems.isEmpty && extraNotes.isNotEmpty) {
      final recId = 'chat_${now.millisecondsSinceEpoch}_0';
      newRecords.add(
        ChatRecord(
          id: recId,
          clueId: widget.clueId,
          imagePath: '',
          imageData: null,
          ocrText: extraNotes,
          imageStripped: true,
          createTime: now,
        ),
      );
    } else {
      for (int i = 0; i < _draftItems.length; i++) {
        final draft = _draftItems[i];
        final recId = 'chat_${now.millisecondsSinceEpoch}_$i';
        final hasBubbles = draft.bubbles.isNotEmpty;

        // 若未勾选保留原图，且成功提取出气泡或手写了备注，则丢弃原图仅存 <1KB 极速文本
        // 若既没开启原图又完全没提取出任何文字，自动兜底保留高压缩原图防数据丢失
        final shouldKeepImg =
            _keepCompressedOriginal || (!hasBubbles && extraNotes.isEmpty);

        final bubbleSummary = draft.bubbles
            .map((m) => m.sender == ChatBubbleSender.time
                ? '[${m.text}]'
                : '${m.sender.label}: ${m.text}')
            .join('\n');
        final combinedOcr = [
          if (extraNotes.isNotEmpty) extraNotes,
          if (bubbleSummary.isNotEmpty) bubbleSummary,
        ].join('\n');

        newRecords.add(
          ChatRecord(
            id: recId,
            clueId: widget.clueId,
            imagePath: shouldKeepImg ? 'cloud_chat_$recId.jpg' : '',
            imageData: shouldKeepImg ? draft.jpegBase64 : null,
            ocrText: combinedOcr,
            messages: draft.bubbles,
            imageStripped: !shouldKeepImg,
            createTime: now,
          ),
        );
      }
    }

    await provider.addChatRecords(widget.clueId, newRecords);

    if (!mounted) return;
    setState(() => _isProcessing = false);

    final lightCount = newRecords.where((r) => r.imageStripped).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lightCount > 0 && !_keepCompressedOriginal
              ? '✅ 已转化为极速对话记录（省流秒开）并同步档案！'
              : '✅ 成功保存 ${newRecords.length} 条聊天档案！',
        ),
        backgroundColor: Colors.green,
      ),
    );

    if (thenOpenAi) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => AiAnalysisPage(clue: clue, forceRefresh: true),
        ),
      );
    } else {
      Navigator.pop(context);
    }
  }

  void _showImagePreview(String base64Str) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                child: Image.memory(
                  base64Decode(base64Str),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clue = context.select<AppProvider, Clue?>(
        (p) => p.getClueById(widget.clueId));
    final studentLabel = clue?.wxNick.isNotEmpty == true ? clue!.wxNick : '学员';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('上传聊天记录'),
        backgroundColor: const Color(0xFF1976D2),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 顶部引导提示
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBDEFB)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.bolt_rounded,
                            color: Color(0xFF1976D2), size: 20),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '选择微信截图后，系统自动提取「时间 + 左右对话气泡」存为超轻文字档案（0.01秒秒开），无需慢速加载大图！',
                            style: TextStyle(
                              color: Color(0xFF1565C0),
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 截图选区
                  Row(
                    children: [
                      const Text(
                        '聊天截图列表',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '(已选 ${_draftItems.length} 张)',
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => _showPickerModal(),
                        icon: const Icon(Icons.add_photo_alternate_outlined,
                            size: 16),
                        label: const Text('选图提取', style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  if (_draftItems.isEmpty)
                    InkWell(
                      onTap: () => _showPickerModal(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        height: 132,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                const Color(0xFF1976D2).withValues(alpha: 0.3),
                            width: 1.5,
                          ),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined,
                                size: 38, color: Color(0xFF1976D2)),
                            SizedBox(height: 8),
                            Text(
                              '点击选择微信聊天截图（自动还原对话气泡）',
                              style: TextStyle(
                                  color: Color(0xFF1976D2),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '支持相册多选或直接拍照',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 0.85,
                      ),
                      itemCount: _draftItems.length + 1,
                      itemBuilder: (context, index) {
                        if (index == _draftItems.length) {
                          return InkWell(
                            onTap: () => _showPickerModal(),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: Colors.grey[300]!, width: 1.2),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_a_photo_outlined,
                                      color: Colors.grey[400], size: 26),
                                  const SizedBox(height: 4),
                                  Text('加截图',
                                      style: TextStyle(
                                          color: Colors.grey[600],
                                          fontSize: 11)),
                                ],
                              ),
                            ),
                          );
                        }

                        final item = _draftItems[index];
                        return Stack(
                          children: [
                            GestureDetector(
                              onTap: () => _showImagePreview(item.jpegBase64),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  base64Decode(item.jpegBase64),
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                ),
                              ),
                            ),
                            // 提取状态角标
                            Positioned(
                              left: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: item.isExtracting
                                      ? Colors.blue.withValues(alpha: 0.85)
                                      : (item.bubbles.isNotEmpty
                                          ? Colors.green.withValues(alpha: 0.85)
                                          : Colors.orange
                                              .withValues(alpha: 0.85)),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.isExtracting
                                      ? '提取中...'
                                      : (item.bubbles.isNotEmpty
                                          ? '${item.bubbles.length}条对话'
                                          : '未识出文字'),
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 10),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: GestureDetector(
                                onTap: () => setState(
                                    () => _draftItems.removeAt(index)),
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close,
                                      color: Colors.white, size: 13),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 14),

                    // 可选开关：是否附带高压缩 JPEG 原图
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 2),
                        title: const Text(
                          '同时附带高压缩原图',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          _keepCompressedOriginal
                              ? '已开启：将随对话一起上传高压缩 JPEG 原图（适合转账/证件凭证）'
                              : '已关闭（推荐）：默认仅存极速对话气泡（<1KB），打开详情秒加载',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _keepCompressedOriginal
                                ? Colors.orange[800]
                                : Colors.grey[600],
                          ),
                        ),
                        value: _keepCompressedOriginal,
                        activeThumbColor: const Color(0xFF1976D2),
                        onChanged: (v) =>
                            setState(() => _keepCompressedOriginal = v),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 提取出的对话气泡交互式预览与微调
                    for (int i = 0; i < _draftItems.length; i++) ...[
                      Row(
                        children: [
                          Text(
                            _draftItems.length > 1
                                ? '第 ${i + 1} 张 · 提取效果预览（点击气泡可纠偏）'
                                : '对话提取预览（点击气泡可切换左/右或改字）',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _draftItems[i].isExtracting
                                ? null
                                : () => _extractBubblesForDraft(_draftItems[i]),
                            icon: const Icon(Icons.refresh, size: 14),
                            label: const Text('重新提取',
                                style: TextStyle(fontSize: 12)),
                            style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact),
                          ),
                        ],
                      ),
                      if (_draftItems[i].isExtracting)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                              SizedBox(width: 10),
                              Text('正在智能提取时间戳与左右对话气泡...',
                                  style: TextStyle(
                                      fontSize: 12.5, color: Colors.grey)),
                            ],
                          ),
                        )
                      else
                        WeChatChatBubblesView(
                          messages: _draftItems[i].bubbles,
                          editable: true,
                          studentTitle: studentLabel,
                          onChanged: (next) =>
                              setState(() => _draftItems[i].bubbles = next),
                        ),
                      const SizedBox(height: 14),
                    ],
                  ],

                  const SizedBox(height: 8),

                  // 对话要点记录框
                  const Text(
                    '对话核心要点提炼 / 补充备注（可选）',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _presetTags.map((tag) {
                      return InkWell(
                        onTap: () {
                          final cur = _notesCtrl.text.trim();
                          if (cur.contains(tag)) return;
                          _notesCtrl.text =
                              cur.isEmpty ? '【$tag】' : '$cur 【$tag】';
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF1976D2).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: const Color(0xFF1976D2)
                                    .withValues(alpha: 0.2)),
                          ),
                          child: Text(
                            '+ $tag',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF1976D2),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 10),

                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: TextField(
                      controller: _notesCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText:
                            '可补充此段沟通中发现的核心诉求、顾虑点、意向科目或任何承诺事项...',
                        hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey),
                        contentPadding: EdgeInsets.all(12),
                        border: InputBorder.none,
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // 底部操作栏
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isProcessing
                          ? null
                          : () => _saveRecords(thenOpenAi: false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: Color(0xFF1976D2)),
                      ),
                      child: const Text('仅保存至档案',
                          style: TextStyle(
                              fontSize: 14, color: Color(0xFF1976D2))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () => _saveRecords(thenOpenAi: true),
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('保存并AI分析',
                          style: TextStyle(fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF7B1FA2),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPickerModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '选择聊天截图来源',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: Color(0xFF1976D2)),
              title: const Text('从手机相册选取 (支持多选)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImages(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined,
                  color: Color(0xFF00897B)),
              title: const Text('拍照'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImages(ImageSource.camera);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
