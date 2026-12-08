import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/app_provider.dart';
import '../models/clue.dart';
import 'add_visit_page.dart';
import 'upload_chat_page.dart';
import 'ai_analysis_page.dart';
import 'enroll_page.dart';
import 'edit_clue_page.dart';
import 'materials_page.dart';
import '../services/launcher_service.dart';
import '../services/ocr_service.dart';
import '../services/smart_script_engine.dart';
import '../widgets/wechat_chat_bubbles_view.dart';

/// 线索详情页（包含信息区、推荐话术、4按钮操作区及时间轴）
class ClueDetailPage extends StatelessWidget {
  final String clueId;
  const ClueDetailPage({super.key, required this.clueId});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final clue = provider.getClueById(clueId);
        if (clue == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('线索详情')),
            body: const Center(child: Text('线索不存在')),
          );
        }

        // 🛡️ 智能按需加载：优先读本地永久缓存，仅对尚未缓存且未尝试拉取的原图触发一次静默加载
        final needsImageFetch = !provider.hasAttemptedDetailFetch(clueId) &&
            clue.chatRecords.any((cr) =>
                !cr.imageStripped &&
                !cr.imagePath.trim().startsWith('assets/') &&
                cr.imagePath.trim().isNotEmpty &&
                (cr.imageData == null || cr.imageData!.isEmpty));
        if (needsImageFetch) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            provider.ensureClueDetailsLoaded(clueId);
          });
        }

        return PopScope(
          canPop: true,
          child: Scaffold(
            backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            title: Text(clue.status == ClueStatus.enrolled ? '报名详情' : '线索详情'),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: '编辑信息',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditCluePage(clue: clue)),
                ),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // 顶部信息卡片（蓝色背景）
                  _HeaderCard(clue: clue),

                  const SizedBox(height: 12),

                  // 推荐沟通话术卡片（智能跟进工具）
                  _RecommendScriptCard(clue: clue),

                  const SizedBox(height: 12),

                  // 4个操作按钮横排
                  _ActionButtons(clue: clue),

                  const SizedBox(height: 12),

                  // 沟通截图档案区域 (仅当存在有效图片或沟通文本时展示)
                  if (clue.chatRecords.any((cr) => cr.isValid)) ...[
                    _ChatRecordsSection(clue: clue),
                    const SizedBox(height: 12),
                  ],

                  // 时间轴区域
                  _TimelineSection(clue: clue),

                  const SizedBox(height: 56),
                ],
              ),
            ),
          ),
        ),
      );
    },
    );
  }
}

/// 顶部信息卡片（支持折叠收起，默认仅保留就读学校与年级届别，极致压缩卡片高度）
class _HeaderCard extends StatefulWidget {
  final Clue clue;
  const _HeaderCard({required this.clue});

  @override
  State<_HeaderCard> createState() => _HeaderCardState();
}

class _HeaderCardState extends State<_HeaderCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final clue = widget.clue;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, 14, 16, _expanded ? 16 : 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1976D2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头像 + 昵称行
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
                child: Text(
                  clue.wxNick.isNotEmpty ? clue.wxNick[0] : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            clue.wxNick,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (clue.wxNick.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(
                                  ClipboardData(text: clue.wxNick));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('已复制昵称: ${clue.wxNick}'),
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(
                                Icons.copy_rounded,
                                size: 16,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      clue.status.label,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              // 意向等级标志 — 白色半透明风格，与蓝色背景协调
              if (clue.intentLevel != IntentLevel.none)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    clue.intentLevel.label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // 核心常驻行：就读学校 + 年级届别
          Row(
            children: [
              Expanded(
                child: _InfoChip(
                  label: '就读学校',
                  value: clue.school.isEmpty ? '未填写' : clue.school,
                  enableCopy: false,
                ),
              ),
              Container(width: 1, height: 30, color: Colors.white24),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _InfoChip(
                    label: '年级/届别',
                    value: clue.grade.isEmpty ? '未填写' : clue.grade,
                    enableCopy: false,
                  ),
                ),
              ),
            ],
          ),

          // 折叠内容区域（微信号/手机号/科目/班型/来源/顾问/标签）——纯垂直向下延展动画，彻底避免左右水平拉伸/左侧划入
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: double.infinity,
                child: _expanded
                    ? Column(
                        children: [
                          const SizedBox(height: 12),
                          // 微信号 + 手机号
                          Row(
                            children: [
                              Expanded(
                                child: _InfoChip(
                                  label: '微信号',
                                  value: clue.wxId.isEmpty ? '未填写' : clue.wxId,
                                  actionIcon: Icons.open_in_new,
                                  customTap: clue.wxId.isNotEmpty
                                      ? () => LauncherService.copyAndOpenWechat(
                                          context, clue.wxId)
                                      : null,
                                ),
                              ),
                              Container(
                                  width: 1, height: 30, color: Colors.white24),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: _InfoChip(
                                    label: '手机号',
                                    value:
                                        clue.phone.isEmpty ? '未填写' : clue.phone,
                                    actionIcon: Icons.phone_in_talk,
                                    customTap: clue.phone.isNotEmpty
                                        ? () => _showPhoneActionSheet(
                                            context, clue.phone)
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // 报考科目 + 意向班型
                          Row(
                            children: [
                              Expanded(
                                child: _InfoChip(
                                  label: '报考科目',
                                  value: clue.subject.isEmpty
                                      ? '未填写'
                                      : clue.subject,
                                  enableCopy: false,
                                ),
                              ),
                              Container(
                                  width: 1, height: 30, color: Colors.white24),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: _InfoChip(
                                    label: clue.status == ClueStatus.enrolled
                                        ? '已报班型'
                                        : '意向班型',
                                    value: clue.classType.isEmpty
                                        ? '未填写'
                                        : (clue.enrollAmount != null
                                            ? '${clue.classType} (¥${clue.enrollAmount! % 1 == 0 ? clue.enrollAmount!.toInt() : clue.enrollAmount})'
                                            : clue.classType),
                                    enableCopy: false,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // 线索来源 + 归属顾问
                          Row(
                            children: [
                              Expanded(
                                child: _InfoChip(
                                  label: '线索来源',
                                  value: clue.source.isEmpty
                                      ? '未填写'
                                      : clue.source,
                                  enableCopy: false,
                                ),
                              ),
                              Container(
                                  width: 1, height: 30, color: Colors.white24),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: _InfoChip(
                                    label: '归属顾问',
                                    value: clue.ownerName.isEmpty
                                        ? '待分配'
                                        : clue.ownerName,
                                    actionIcon: context
                                            .read<AppProvider>()
                                            .canViewAllClues
                                        ? Icons.swap_horiz
                                        : null,
                                    customTap: context
                                            .read<AppProvider>()
                                            .canViewAllClues
                                        ? () =>
                                            _showReassignDialog(context, clue)
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (clue.status == ClueStatus.enrolled) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _InfoChip(
                                    label: '报名时间',
                                    value: DateFormat('yyyy-MM-dd HH:mm')
                                        .format(clue.effectiveEnrollTime),
                                    enableCopy: false,
                                    actionIcon: Icons.edit_calendar_outlined,
                                    customTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              EnrollPage(clue: clue)),
                                    ),
                                  ),
                                ),
                                Container(
                                    width: 1,
                                    height: 30,
                                    color: Colors.white24),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 12),
                                    child: _InfoChip(
                                      label: '报名备注',
                                      value: clue.remark.isEmpty
                                          ? '无特殊备注'
                                          : clue.remark,
                                      enableCopy: true,
                                      actionIcon: Icons.edit_outlined,
                                      customTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                EnrollPage(clue: clue)),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (clue.tags.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: clue.tags.map((t) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      t,
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 11.5),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),

          const SizedBox(height: 6),

          // 展开/收起切换按钮
          Center(
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _expanded ? '收起资料' : '展开完整档案 (微信/电话/班型等)',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: Colors.white.withValues(alpha: 0.8),
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showReassignDialog(BuildContext context, Clue clue) {
    final provider = context.read<AppProvider>();
    final advisors = provider.users.where((u) => u.isActive).toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('指派/转派归属顾问'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: advisors.length,
            itemBuilder: (c, idx) {
              final user = advisors[idx];
              final isCurrent = clue.ownerName == user.name;
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: isCurrent ? Colors.blue : Colors.grey[200],
                  child: Text(user.name.isNotEmpty ? user.name[0] : '?',
                      style: TextStyle(
                          color: isCurrent ? Colors.white : Colors.black87)),
                ),
                title: Text(user.name,
                    style: TextStyle(
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.normal)),
                subtitle: Text('${user.role.label} · ${user.phone}'),
                trailing: isCurrent
                    ? const Icon(Icons.check, color: Colors.blue)
                    : null,
                onTap: () {
                  provider.reassignClueOwner(clue.id, user.name);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已将该线索指派给「${user.name}」老师')),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  void _showPhoneActionSheet(BuildContext context, String phone) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '联系学员: $phone',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE8F5E9),
                child: Icon(Icons.phone, color: Color(0xFF2E7D32)),
              ),
              title: const Text('立即拨打电话',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('调用系统拨号盘直拨'),
              onTap: () {
                Navigator.pop(ctx);
                LauncherService.makePhoneCall(context, phone);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE3F2FD),
                child: Icon(Icons.copy, color: Color(0xFF1976D2)),
              ),
              title: const Text('仅复制手机号'),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: phone));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已复制手机号: $phone')),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label;
  final String value;
  final bool enableCopy;
  final VoidCallback? customTap;
  final IconData? actionIcon;

  const _InfoChip({
    required this.label,
    required this.value,
    this.enableCopy = true,
    this.customTap,
    this.actionIcon,
  });

  @override
  Widget build(BuildContext context) {
    final canClick = customTap != null ||
        (enableCopy && value.isNotEmpty && value != '未填写');

    return InkWell(
      onTap: canClick
          ? () {
              if (customTap != null) {
                customTap!();
              } else {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('已复制$label: $value'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            }
          : null,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (canClick) ...[
                  const SizedBox(width: 4),
                  Icon(
                    actionIcon ?? Icons.copy_rounded,
                    size: 14,
                    color: Colors.white70,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 智能口头化实战沟通话术卡片组件 (支持破冰开口/打消顾虑/促成逼单场景胶囊切换)
class _RecommendScriptCard extends StatefulWidget {
  final Clue clue;
  const _RecommendScriptCard({required this.clue});

  @override
  State<_RecommendScriptCard> createState() => _RecommendScriptCardState();
}

class _RecommendScriptCardState extends State<_RecommendScriptCard> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final scenarios = SmartScriptEngine.generate(widget.clue);
    final currentScenario = (scenarios.isNotEmpty && _selectedIndex < scenarios.length)
        ? scenarios[_selectedIndex]
        : scenarios.first;
    final bool hasAi = widget.clue.aiAnalysisReport != null &&
        widget.clue.aiAnalysisReport!.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3F2FD)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部：场景标签 + AI 定制标志 + 物料库入口
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1976D2).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasAi ? Icons.psychology_outlined : Icons.auto_awesome,
                      size: 15,
                      color: const Color(0xFF1976D2),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      hasAi ? 'AI 深度定制话术' : '专属推荐沟通话术',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF1976D2),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MaterialsPage()),
                  );
                },
                child: const Row(
                  children: [
                    Text(
                      '物料库',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                    Icon(Icons.chevron_right, size: 16, color: Colors.grey),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 场景胶囊切换
          if (scenarios.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(
                  scenarios.length,
                  (idx) {
                    final sc = scenarios[idx];
                    final isSel = _selectedIndex == idx;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(sc.label),
                        selected: isSel,
                        onSelected: (_) {
                          setState(() {
                            _selectedIndex = idx;
                          });
                        },
                        selectedColor: const Color(0xFFE3F2FD),
                        backgroundColor: const Color(0xFFF5F5F5),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          color: isSel ? const Color(0xFF1976D2) : Colors.grey.shade700,
                        ),
                        side: BorderSide(
                          color: isSel ? const Color(0xFF1976D2) : const Color(0xFFE0E0E0),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (currentScenario.tip.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F7FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFD0E3F7)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_outline_rounded,
                        size: 14, color: Color(0xFF1976D2)),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        currentScenario.tip,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF0D47A1),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
          ],

          // 话术内容框
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFEEEEEE)),
            ),
            child: Text(
              currentScenario.content,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF2C3E50),
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 底部操作区
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!hasAi)
                InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AiAnalysisPage(clue: widget.clue),
                      ),
                    );
                  },
                  child: const Row(
                    children: [
                      Icon(Icons.auto_awesome, size: 13, color: Color(0xFF7B1FA2)),
                      SizedBox(width: 4),
                      Text(
                        '获取 AI 深度策略 >',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF7B1FA2),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox.shrink(),
              ElevatedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: currentScenario.content));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '已复制【${currentScenario.shortLabel}】话术到剪贴板，可直接粘贴发给学生！'),
                      backgroundColor: const Color(0xFF1976D2),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 14, color: Colors.white),
                label: Text(
                  '复制【${currentScenario.shortLabel}】话术',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1976D2),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


/// 4个操作按钮横排
class _ActionButtons extends StatelessWidget {
  final Clue clue;
  const _ActionButtons({required this.clue});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          _ActionBtn(
            icon: Icons.add_comment_outlined,
            label: '新增回访',
            color: const Color(0xFF1976D2),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AddVisitPage(clueId: clue.id)),
            ),
          ),
          _ActionBtn(
            icon: Icons.photo_library_outlined,
            label: '上传聊天截图',
            color: const Color(0xFF00897B),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => UploadChatPage(clueId: clue.id)),
            ),
          ),
          _ActionBtn(
            icon: Icons.auto_awesome,
            label: 'AI分析',
            color: const Color(0xFF7B1FA2),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AiAnalysisPage(clue: clue)),
            ),
          ),
          _ActionBtn(
            icon: clue.status == ClueStatus.enrolled
                ? Icons.assignment_turned_in_outlined
                : Icons.how_to_reg_outlined,
            label: clue.status == ClueStatus.enrolled ? '报名详情' : '转为报名',
            color: clue.status == ClueStatus.enrolled
                ? const Color(0xFF2E7D32)
                : const Color(0xFFE65100),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => EnrollPage(clue: clue)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 时间轴区域
class _TimelineSection extends StatelessWidget {
  final Clue clue;
  const _TimelineSection({required this.clue});

  @override
  Widget build(BuildContext context) {
    // 除了顶部的“线索创建”固定置顶外，其余回访记录始终按时间倒序排列（最新的记录在最上方）
    // 🛡️ 防御性语义去重：同一内容且时间相差在60秒以内的重复记录仅保留一条
    final rawLogs = List<VisitLog>.from(clue.visitLogs)
      ..sort((a, b) => b.createTime.compareTo(a.createTime));
    final logs = <VisitLog>[];
    for (final l in rawLogs) {
      final isDup = logs.any((ex) {
        final sameContent = ex.visitContent.trim() == l.visitContent.trim();
        final timeDiff = ex.createTime.difference(l.createTime).inSeconds.abs();
        return sameContent && timeDiff <= 60;
      });
      if (!isDup) {
        logs.add(l);
      }
    }
    final isEnrolled = clue.status == ClueStatus.enrolled;
    final totalCount = logs.length + 1 + (isEnrolled ? 1 : 0);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart, color: Color(0xFF1976D2), size: 20),
              const SizedBox(width: 6),
              const Text(
                '时间轴',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2C3E50),
                ),
              ),
              const Spacer(),
              Text(
                '共 $totalCount 条记录',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 线索创建节点（始终在顶部，支持点击编辑基础信息）
          _TimelineItem(
            date: DateFormat('yyyy.MM.dd').format(clue.createTime),
            title: '线索创建',
            subtitle:
                '来源：${clue.source.isEmpty ? "未知" : clue.source} · 归属顾问：${clue.ownerName.isEmpty ? "待分配" : clue.ownerName}',
            color: const Color(0xFF1976D2),
            dotFilled: true,
            isLast: !isEnrolled && logs.isEmpty,
            onEdit: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => EditCluePage(clue: clue)),
            ),
          ),

          // 报名成功节点（支持点击直接进入报名详情修改报名时间与信息）
          if (isEnrolled)
            _TimelineItem(
              date: DateFormat('yyyy.MM.dd HH:mm')
                  .format(clue.effectiveEnrollTime),
              title: '成功报名',
              subtitle:
                  '已报班型：${clue.classType.isEmpty ? "未指定" : clue.classType}'
                  '${clue.enrollAmount != null ? " · 预交金额：¥${clue.enrollAmount! % 1 == 0 ? clue.enrollAmount!.toInt() : clue.enrollAmount}" : ""}'
                  '${clue.remark.isNotEmpty ? " · 备注：${clue.remark}" : ""}',
              color: const Color(0xFF2E7D32),
              dotFilled: true,
              isLast: logs.isEmpty,
              onEdit: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EnrollPage(clue: clue)),
              ),
            ),

          // 回访记录（支持修改内容、次回访时间与删除写错记录）
          ...logs.asMap().entries.map((e) {
            final log = e.value;
            final isLast = e.key == logs.length - 1;
            final isAiLog =
                (log.aiReport != null && log.aiReport!.isNotEmpty) ||
                    log.visitContent.contains('【AI') ||
                    log.visitContent.contains('AI大模型') ||
                    log.visitContent.contains('AI智能跟进策略');
            return _TimelineItem(
              date: DateFormat('yyyy.MM.dd HH:mm').format(log.createTime),
              title: log.visitResult.label,
              subtitle: log.visitContent,
              color: isAiLog
                  ? const Color(0xFF7B1FA2)
                  : _getResultColor(log.visitResult),
              dotFilled: false,
              isLast: isLast,
              isAiLog: isAiLog,
              tags: log.concerns,
              nextVisitTime: log.nextVisitTime,
              isEdited: log.updatedTime != null,
              onEdit: () => _editVisitLog(context, log),
              onDelete: () => _deleteVisitLog(context, log),
              onTap: isAiLog
                  ? () {
                      final report =
                          (log.aiReport != null && log.aiReport!.isNotEmpty)
                              ? log.aiReport
                              : clue.aiAnalysisReport;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AiAnalysisPage(
                            clue: clue,
                            initialReport: report,
                            reportSubtitle:
                                '${DateFormat('yyyy.MM.dd HH:mm').format(log.createTime)} 诊断存档',
                          ),
                        ),
                      );
                    }
                  : () => _editVisitLog(context, log),
            );
          }),

          if (clue.visitLogs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 28, bottom: 12),
              child: Text(
                '暂无回访记录，点击上方新增回访',
                style: TextStyle(color: Colors.grey[400], fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  void _editVisitLog(BuildContext context, VisitLog log) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddVisitPage(clueId: clue.id, existingLog: log),
      ),
    );
  }

  Future<void> _deleteVisitLog(BuildContext context, VisitLog log) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除跟进记录'),
        content: const Text('确定要删除该条跟进记录吗？删除后将从时间轴中移除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final success =
          await context.read<AppProvider>().deleteVisitLog(clue.id, log.id);
      if (context.mounted && success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('已删除该条跟进记录'), backgroundColor: Colors.orange),
        );
      }
    }
  }

  Color _getResultColor(VisitResult result) {
    switch (result) {
      case VisitResult.intentUp:
      case VisitResult.trialBooked:
        return const Color(0xFF2E7D32);
      case VisitResult.unreachable:
      case VisitResult.noIntent:
        return const Color(0xFFC62828);
      case VisitResult.followUp:
        return const Color(0xFFEF6C00);
      default:
        return const Color(0xFF1976D2);
    }
  }
}

/// 时间轴单条记录（左侧圆点连线，右侧内容卡片，右上角编辑与删除）
class _TimelineItem extends StatelessWidget {
  final String date;
  final String title;
  final String subtitle;
  final Color color;
  final bool dotFilled;
  final bool isLast;
  final bool isAiLog;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final List<String>? tags;
  final DateTime? nextVisitTime;
  final bool isEdited;

  const _TimelineItem({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.dotFilled,
    required this.isLast,
    this.isAiLog = false,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.tags,
    this.nextVisitTime,
    this.isEdited = false,
  });

  void _showActionSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (onEdit != null)
              ListTile(
                leading:
                    const Icon(Icons.edit_outlined, color: Color(0xFF1976D2)),
                title: const Text('编辑此记录'),
                onTap: () {
                  Navigator.pop(ctx);
                  onEdit?.call();
                },
              ),
            if (onDelete != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('删除此记录', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  onDelete?.call();
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 左侧：圆点 + 竖线
          SizedBox(
            width: 28,
            child: Column(
              children: [
                // 圆点
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: dotFilled ? color : Colors.white,
                    border: Border.all(color: color, width: 2.5),
                    shape: BoxShape.circle,
                  ),
                ),
                // 竖线
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: Colors.grey[200],
                    ),
                  ),
              ],
            ),
          ),
          // 右侧：内容卡片
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 8 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 日期行
                  Text(
                    date,
                    style: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 5),
                  // 内容卡片
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: onTap,
                      onLongPress: (onEdit != null || onDelete != null)
                          ? () => _showActionSheet(context)
                          : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isAiLog
                              ? const Color(0xFF7B1FA2).withValues(alpha: 0.08)
                              : color.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isAiLog
                                ? const Color(0xFF7B1FA2)
                                    .withValues(alpha: 0.35)
                                : color.withValues(alpha: 0.22),
                            width: isAiLog ? 1.2 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: color,
                                  ),
                                ),
                                if (isAiLog) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF7B1FA2)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.auto_awesome,
                                            size: 11, color: Color(0xFF7B1FA2)),
                                        SizedBox(width: 3),
                                        Text(
                                          'AI诊断',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF7B1FA2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (isEdited) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: Colors.grey[200],
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '已编辑',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey[600]),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                // ✏️/🗑️ 更多操作菜单
                                if (onEdit != null || onDelete != null)
                                  PopupMenuButton<String>(
                                    icon: Icon(Icons.more_horiz,
                                        size: 20, color: Colors.grey[600]),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    tooltip: '操作记录',
                                    onSelected: (val) {
                                      if (val == 'edit') onEdit?.call();
                                      if (val == 'delete') onDelete?.call();
                                    },
                                    itemBuilder: (ctx) => [
                                      if (onEdit != null)
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(Icons.edit_outlined,
                                                  size: 16,
                                                  color: Color(0xFF1976D2)),
                                              SizedBox(width: 8),
                                              Text('编辑此记录',
                                                  style: TextStyle(
                                                      fontSize: 13.5)),
                                            ],
                                          ),
                                        ),
                                      if (onDelete != null)
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline,
                                                  size: 16, color: Colors.red),
                                              SizedBox(width: 8),
                                              Text('删除此记录',
                                                  style: TextStyle(
                                                      fontSize: 13.5,
                                                      color: Colors.red)),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                subtitle,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF37474F),
                                  height: 1.55,
                                ),
                              ),
                            ],
                            // 下次回访时间标签
                            if (nextVisitTime != null) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF8E1),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                      color: const Color(0xFFFFE082),
                                      width: 0.8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.alarm,
                                        size: 12, color: Color(0xFFE65100)),
                                    const SizedBox(width: 4),
                                    Text(
                                      '下次回访：${DateFormat('yyyy-MM-dd HH:mm').format(nextVisitTime!)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFFE65100),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (nextVisitTime!.isBefore(DateTime.now())) ...[
                                      const SizedBox(width: 5),
                                      Text(
                                        '(${formatOverdueDuration(nextVisitTime!)})',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFD32F2F),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            // 关切点顾虑标签
                            if (tags != null && tags!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: tags!
                                    .map((t) => Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.blue
                                                .withValues(alpha: 0.08),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            '#$t',
                                            style: const TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF1976D2)),
                                          ),
                                        ))
                                    .toList(),
                              ),
                            ],
                            if (isAiLog) ...[
                              const SizedBox(height: 8),
                              const Row(
                                children: [
                                  Text(
                                    '点击查看完整AI分析报告',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF7B1FA2),
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(Icons.arrow_forward_ios_rounded,
                                      size: 11, color: Color(0xFF7B1FA2)),
                                ],
                              ),
                            ],
                          ],
                        ),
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
}

/// 微信沟通截图档案卡片组件
class _ChatRecordsSection extends StatelessWidget {
  final Clue clue;
  const _ChatRecordsSection({required this.clue});

  Future<void> _confirmDelete(BuildContext context, ChatRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除沟通记录'),
        content: const Text('确定要删除这条沟通记录吗？删除后多端将自动同步移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      context.read<AppProvider>().deleteChatRecord(clue.id, record.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已删除该条沟通记录'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildChatImageWidget(
      BuildContext context, ChatRecord record,
      {BoxFit fit = BoxFit.cover}) {
    if (record.imageData != null && record.imageData!.trim().isNotEmpty) {
      final imgBytes = _safeBase64Decode(record.imageData!);
      if (imgBytes != null && imgBytes.isNotEmpty) {
        return Image.memory(
          imgBytes,
          fit: fit,
          errorBuilder: (context, error, stackTrace) =>
              _buildFallbackAssetOrBroken(context, record, fit),
        );
      }
    }
    return _buildFallbackAssetOrBroken(context, record, fit);
  }

  Widget _buildFallbackAssetOrBroken(
      BuildContext context, ChatRecord record, BoxFit fit) {
    if (record.imagePath.trim().startsWith('assets/')) {
      return Image.asset(
        record.imagePath.trim(),
        fit: fit,
        errorBuilder: (context, error, stackTrace) => Center(
          child: Icon(Icons.broken_image, color: Colors.grey[400]),
        ),
      );
    }
    final provider = context.watch<AppProvider>();
    final isLoading = provider.isClueImageLoading(clue.id) ||
        !provider.hasAttemptedDetailFetch(clue.id);

    if (isLoading) {
      return Container(
        color: const Color(0xFFF1F5F9),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.blue[400],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '加载中...',
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return Container(
      color: const Color(0xFFF1F5F9),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_outlined, size: 20, color: Colors.grey[400]),
          const SizedBox(height: 4),
          Text(
            '暂无云端原图\n点击可重试',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 9.5, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBubblesAsImage(
    BuildContext context,
    GlobalKey boundaryKey,
    List<ChatBubbleItem> messages,
  ) async {
    try {
      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null || !context.mounted) return;
      final pngBytes = byteData.buffer.asUint8List();

      await showDialog(
        context: context,
        builder: (imgCtx) => Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.image_outlined,
                        color: Color(0xFF00897B), size: 18),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text('已生成高清微信对话长图',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(imgCtx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 420),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SingleChildScrollView(
                        child: Image.memory(pngBytes, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '共 ${messages.length} 条气泡（约 ${(pngBytes.length / 1024).toStringAsFixed(0)} KB），可截图转发同事',
                  style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('生成图片失败: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showFullImage(BuildContext context, ChatRecord initialRecord) {
    final provider = context.read<AppProvider>();
    final studentLabel = clue.wxNick.isNotEmpty ? clue.wxNick : '学员';
    final boundaryKey = GlobalKey();

    bool showBubblesTab = initialRecord.hasMessages;
    bool isEditingBubbles = false;
    bool isExtracting = false;
    List<ChatBubbleItem>? extractedDraft;
    String? extractError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          // 实时从 Provider 获取最新 record（这样提取或重拉后弹窗立即刷新）
          final latestClue = provider.getClueById(clue.id) ?? clue;
          final record = latestClue.chatRecords
                  .where((r) => r.id == initialRecord.id)
                  .firstOrNull ??
              initialRecord;
          final hasImg = record.hasImage;
          final hasMsgs = record.hasMessages;
          final activeMessages = extractedDraft ?? record.messages;

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 460),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 顶部标题栏
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                    child: Row(
                      children: [
                        Icon(
                          hasMsgs
                              ? Icons.forum_outlined
                              : (hasImg
                                  ? Icons.image_outlined
                                  : Icons.description_outlined),
                          color: const Color(0xFF00897B),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hasMsgs
                                ? '微信对话 (${DateFormat('MM.dd HH:mm').format(record.createTime)})'
                                : (hasImg
                                    ? '沟通截图 (${DateFormat('yyyy.MM.dd HH:mm').format(record.createTime)})'
                                    : '沟通备忘 (${DateFormat('yyyy.MM.dd HH:mm').format(record.createTime)})'),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: Colors.redAccent),
                          tooltip: '删除此记录',
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _confirmDelete(context, record);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),

                  // 视图切换条（既有极速气泡又保留了原图时）
                  if (hasMsgs && hasImg && extractedDraft == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: true,
                                  label: Text('⚡ 极速对话',
                                      style: TextStyle(fontSize: 12)),
                                ),
                                ButtonSegment(
                                  value: false,
                                  label: Text('🖼 压缩原图',
                                      style: TextStyle(fontSize: 12)),
                                ),
                              ],
                              selected: {showBubblesTab},
                              onSelectionChanged: (s) => setDialogState(
                                  () => showBubblesTab = s.first),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 主体展示区（微信对话气泡 / 提取预览 / 压缩原图）
                  if ((showBubblesTab && activeMessages.isNotEmpty) ||
                      extractedDraft != null)
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (extractedDraft != null)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE3F2FD),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  '✨ 已成功提取时间与对话气泡！点击任意气泡可微调角色或文字：',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF1565C0),
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            RepaintBoundary(
                              key: boundaryKey,
                              child: WeChatChatBubblesView(
                                messages: activeMessages,
                                editable:
                                    isEditingBubbles || extractedDraft != null,
                                studentTitle: studentLabel,
                                onChanged: (next) async {
                                  if (extractedDraft != null) {
                                    setDialogState(
                                        () => extractedDraft = next);
                                  } else {
                                    await provider.convertChatRecordToMessages(
                                      clue.id,
                                      record.id,
                                      next,
                                      stripOriginalImage: record.imageStripped,
                                    );
                                    setDialogState(() {});
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (extractedDraft == null)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => setDialogState(() =>
                                        isEditingBubbles = !isEditingBubbles),
                                    icon: Icon(
                                      isEditingBubbles
                                          ? Icons.check
                                          : Icons.edit_outlined,
                                      size: 14,
                                    ),
                                    label: Text(
                                      isEditingBubbles ? '完成微调' : '微调气泡',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(
                                          text: record.toReadableSummary()));
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('已复制全部对话文字'),
                                          duration: Duration(seconds: 1),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.copy, size: 14),
                                    label: const Text('复制对话',
                                        style: TextStyle(fontSize: 12)),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => _exportBubblesAsImage(
                                        ctx, boundaryKey, activeMessages),
                                    icon: const Icon(Icons.photo_camera_outlined,
                                        size: 14),
                                    label: const Text('生成长图',
                                        style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    )
                  else if (hasImg)
                    Flexible(
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 380),
                        color: Colors.black12,
                        child: InteractiveViewer(
                          child: _buildChatImageWidget(ctx, record,
                              fit: BoxFit.contain),
                        ),
                      ),
                    ),

                  if (extractError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        extractError!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ),

                  // 备注文本区（非纯气泡模式或有额外要点时显示）
                  if (record.ocrText.isNotEmpty &&
                      !showBubblesTab &&
                      extractedDraft == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F8E9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFDCEDC8)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text('提炼要点 / 沟通备注：',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF33691E))),
                                const Spacer(),
                                InkWell(
                                  onTap: () {
                                    Clipboard.setData(
                                        ClipboardData(text: record.ocrText));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制沟通文字到剪贴板'),
                                        duration: Duration(seconds: 1),
                                      ),
                                    );
                                  },
                                  child: const Row(
                                    children: [
                                      Icon(Icons.copy,
                                          size: 13, color: Color(0xFF33691E)),
                                      SizedBox(width: 2),
                                      Text('复制',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF33691E))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 110),
                              child: SingleChildScrollView(
                                child: SelectableText(
                                  record.ocrText,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF1B5E20),
                                      height: 1.4),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 底部操作按钮区
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                    child: extractedDraft != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () async {
                                  await provider.convertChatRecordToMessages(
                                    clue.id,
                                    record.id,
                                    extractedDraft!,
                                    stripOriginalImage: true,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                            '✅ 已转为极速对话并释放原图，下次秒开加载！'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.bolt, size: 16),
                                label: const Text('转为极速对话并释放原图（推荐）'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00897B),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () async {
                                        await provider
                                            .convertChatRecordToMessages(
                                          clue.id,
                                          record.id,
                                          extractedDraft!,
                                          stripOriginalImage: false,
                                        );
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content:
                                                  Text('✅ 已生成极速对话并保留原图'),
                                              backgroundColor: Colors.green,
                                            ),
                                          );
                                        }
                                      },
                                      child: const Text('保留原图并保存',
                                          style: TextStyle(fontSize: 12.5)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextButton(
                                      onPressed: () => setDialogState(
                                          () => extractedDraft = null),
                                      child: const Text('返回原图'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 老图片无气泡时，提供一键提取转化按钮
                              if (hasImg && !hasMsgs) ...[
                                ElevatedButton.icon(
                                  onPressed: isExtracting
                                      ? null
                                      : () async {
                                          final imgB64 = record.imageData;
                                          if (imgB64 == null ||
                                              imgB64.trim().isEmpty) {
                                            await provider
                                                .ensureClueDetailsLoaded(
                                                    clue.id,
                                                    forceRetry: true);
                                            setDialogState(() {
                                              extractError =
                                                  '正在拉取原图，请拉取完后再点提取';
                                            });
                                            return;
                                          }
                                          final bytes =
                                              _safeBase64Decode(imgB64);
                                          if (bytes == null || bytes.isEmpty) {
                                            setDialogState(() {
                                              extractError =
                                                  '图片解码异常，无法提取文字';
                                            });
                                            return;
                                          }
                                          setDialogState(() {
                                            isExtracting = true;
                                            extractError = null;
                                          });
                                          try {
                                            final bubbles = await OcrService()
                                                .recognizeChatBubbles(bytes);
                                            if (bubbles.isEmpty) {
                                              setDialogState(() {
                                                isExtracting = false;
                                                extractError =
                                                    '未能从该图中识别出清晰对话，建议保留原图或手动补充备注';
                                              });
                                            } else {
                                              setDialogState(() {
                                                isExtracting = false;
                                                extractedDraft = bubbles;
                                              });
                                            }
                                          } catch (e) {
                                            setDialogState(() {
                                              isExtracting = false;
                                              extractError = '识别异常: $e';
                                            });
                                          }
                                        },
                                  icon: isExtracting
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white),
                                        )
                                      : const Icon(Icons.bolt_rounded,
                                          size: 17),
                                  label: Text(isExtracting
                                      ? '正在识别对话与时间...'
                                      : '⚡ 提取为极速对话（彻底提速瘦身）'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1976D2),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (!hasImg) ...[
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            UploadChatPage(clueId: clue.id),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                      Icons.add_photo_alternate_outlined,
                                      size: 15),
                                  label: const Text('新增对话'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF00897B),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ] else if ((record.imageData == null ||
                                      record.imageData!.isEmpty) &&
                                  !record.imagePath
                                      .trim()
                                      .startsWith('assets/')) ...[
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      provider.ensureClueDetailsLoaded(
                                          clue.id,
                                          forceRetry: true),
                                  icon: const Icon(Icons.refresh, size: 15),
                                  label: const Text('重试拉取原图'),
                                ),
                                const SizedBox(height: 8),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _confirmDelete(context, record);
                                      },
                                      icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                          color: Colors.red),
                                      label: const Text('删除记录',
                                          style: TextStyle(color: Colors.red)),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                            color: Colors.red
                                                .withValues(alpha: 0.45)),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                      ),
                                      child: const Text('关 闭'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final validRecords = clue.chatRecords.where((cr) => cr.isValid).toList();
    if (validRecords.isEmpty) {
      return const SizedBox.shrink();
    }

    final bubbleCount = validRecords.where((cr) => cr.hasMessages).length;
    final imgCount =
        validRecords.where((cr) => !cr.hasMessages && cr.hasImage).length;
    final noteCount = validRecords.length - bubbleCount - imgCount;
    final String countLabel;
    if (imgCount > 0 && bubbleCount == 0 && noteCount == 0) {
      countLabel = '$imgCount张';
    } else {
      final parts = <String>[
        if (bubbleCount > 0) '$bubbleCount段极速对话',
        if (imgCount > 0) '$imgCount张截图',
        if (noteCount > 0) '$noteCount条文字备忘',
      ];
      countLabel =
          parts.isNotEmpty ? parts.join(' + ') : '${validRecords.length}条';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.photo_library_outlined,
                  color: Color(0xFF00897B), size: 18),
              const SizedBox(width: 6),
              const Text(
                '沟通截图档案',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2C3E50),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '($countLabel)',
                style: const TextStyle(color: Colors.grey, fontSize: 12.5),
              ),
              const Spacer(),
              InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UploadChatPage(clueId: clue.id),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.add_photo_alternate_outlined,
                        size: 15, color: Color(0xFF00897B)),
                    SizedBox(width: 2),
                    Text(
                      '加截图',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF00897B),
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 130,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: validRecords.length,
              itemBuilder: (context, idx) {
                final rec = validRecords[idx];
                final hasImg = rec.hasImage;
                final hasMsgs = rec.hasMessages;

                // 1. 优先展示极速微信气泡对话卡片（0延迟秒渲染）
                if (hasMsgs) {
                  return GestureDetector(
                    onTap: () => _showFullImage(context, rec),
                    child: Container(
                      width: 172,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFF80CBC4), width: 1.2),
                        color: const Color(0xFFEDEDED),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE0F2F1),
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(9)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.bolt_rounded,
                                    size: 12, color: Color(0xFF00796B)),
                                const SizedBox(width: 2),
                                Expanded(
                                  child: Text(
                                    '极速对话 · ${rec.messages.length}条',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF00796B),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (hasImg)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 3),
                                    child: Icon(Icons.image_outlined,
                                        size: 11, color: Color(0xFF00796B)),
                                  ),
                                InkWell(
                                  onTap: () => _confirmDelete(context, rec),
                                  child: const Icon(Icons.close,
                                      size: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(9)),
                              child: SingleChildScrollView(
                                physics: const NeverScrollableScrollPhysics(),
                                child: WeChatChatBubblesView(
                                  messages: rec.messages,
                                  compact: true,
                                  studentTitle: clue.wxNick.isNotEmpty
                                      ? clue.wxNick
                                      : '学员',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // 2. 尚未转化的老截图卡片（已配备本地永久缓存加速）
                if (hasImg) {
                  return GestureDetector(
                    onTap: () => _showFullImage(context, rec),
                    child: Container(
                      width: 110,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey[200]!),
                        color: Colors.grey[50],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(9)),
                              child: SizedBox(
                                width: double.infinity,
                                child: _buildChatImageWidget(context, rec,
                                    fit: BoxFit.cover),
                              ),
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 4),
                            color: Colors.white,
                            child: Text(
                              rec.ocrText.isNotEmpty
                                  ? rec.ocrText
                                  : '点击放大查看',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: rec.ocrText.isNotEmpty
                                    ? const Color(0xFF00796B)
                                    : Colors.grey[600],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                } else {
                  // 📝 纯文字备忘便签卡片（精致贴纸设计，绝不误导为“加载失败占位图”）
                  return GestureDetector(
                    onTap: () => _showFullImage(context, rec),
                    child: Container(
                      width: 110,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: const Color(0xFFFFFDE7),
                        border: Border.all(
                          color: const Color(0xFFFFE082),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.amber.withValues(alpha: 0.08),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 顶部便签标签栏
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFF9C4),
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(9)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.edit_note,
                                    size: 14, color: Color(0xFFF57F17)),
                                const SizedBox(width: 2),
                                const Expanded(
                                  child: Text(
                                    '文字备忘',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFF57F17),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _confirmDelete(context, rec),
                                  child: const Icon(Icons.close,
                                      size: 13, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Center(
                                child: Text(
                                  rec.ocrText.isNotEmpty
                                      ? rec.ocrText
                                      : '（未录入文字）',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF424242),
                                    height: 1.3,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            color: const Color(0xFFFFF9C4).withValues(alpha: 0.6),
                            child: Text(
                              DateFormat('MM-dd HH:mm').format(rec.createTime),
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: Color(0xFF9E9D24),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 安全解码 Base64 字符串（自动兼容纯 Base64 或带有 dataURI 前缀的格式，并补齐 padding 及容错）
Uint8List? _safeBase64Decode(String raw) {
  try {
    var b64 = raw.trim();
    if (b64.contains(',')) {
      b64 = b64.split(',').last.trim();
    }
    b64 = b64.replaceAll(RegExp(r'\s+'), '');
    final pad = b64.length % 4;
    if (pad > 0) {
      b64 += '=' * (4 - pad);
    }
    return base64Decode(b64);
  } catch (e) {
    debugPrint('Base64 decode error: $e');
    return null;
  }
}
