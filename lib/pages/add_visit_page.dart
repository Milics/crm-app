import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../models/clue.dart';
import '../widgets/chinese_time_wheel_picker.dart';

/// 新增/编辑回访独立页（按原型图：沟通方式/回访结果单选/顾虑标签/天数选择）
class AddVisitPage extends StatefulWidget {
  final String clueId;
  final VisitLog? existingLog; // 若传入则为编辑模式
  const AddVisitPage({super.key, required this.clueId, this.existingLog});

  bool get isEditing => existingLog != null;

  @override
  State<AddVisitPage> createState() => _AddVisitPageState();
}

class _AddVisitPageState extends State<AddVisitPage> {
  ContactMethod _contactMethod = ContactMethod.wechat;
  VisitResult _visitResult = VisitResult.normal;
  final _contentCtrl = TextEditingController();
  final Set<String> _selectedConcerns = {};
  
  // 状态与意向（默认带过来当前线索原有的状态和意向）
  ClueStatus _status = ClueStatus.following;
  IntentLevel _intentLevel = IntentLevel.medium;
  bool _initializedFromClue = false;

  // 下次回访时间配置
  bool _enableNextVisit = true;
  DateTime _nextVisitDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _nextVisitTime = const TimeOfDay(hour: 14, minute: 30);
  bool _isCustomPicked = false;

  final List<String> _concernOptions = ['学费', '基础', '住宿', '时间', '距离', '效果'];

  @override
  void initState() {
    super.initState();
    // 🛡️ 编辑模式：自动回填已有记录的沟通方式、结果、内容、关切点及下次回访时间
    if (widget.existingLog != null) {
      final log = widget.existingLog!;
      _contactMethod = log.contactMethod;
      _visitResult = log.visitResult;
      _contentCtrl.text = log.visitContent;
      _selectedConcerns.addAll(log.concerns);
      if (log.nextVisitTime != null) {
        _enableNextVisit = true;
        _nextVisitDate = log.nextVisitTime!;
        _nextVisitTime = TimeOfDay(
          hour: log.nextVisitTime!.hour,
          minute: log.nextVisitTime!.minute,
        );
        final now = DateTime.now();
        final isToday = _nextVisitDate.year == now.year &&
            _nextVisitDate.month == now.month &&
            _nextVisitDate.day == now.day;
        final isTomorrow = _nextVisitDate.year == now.year &&
            _nextVisitDate.month == now.month &&
            _nextVisitDate.day == now.day + 1;
        final d3 = now.add(const Duration(days: 3));
        final isDay3 = _nextVisitDate.year == d3.year &&
            _nextVisitDate.month == d3.month &&
            _nextVisitDate.day == d3.day;
        final d7 = now.add(const Duration(days: 7));
        final isDay7 = _nextVisitDate.year == d7.year &&
            _nextVisitDate.month == d7.month &&
            _nextVisitDate.day == d7.day;
        if (!isToday && !isTomorrow && !isDay3 && !isDay7) {
          _isCustomPicked = true;
        }
      } else {
        _enableNextVisit = false;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromClue) {
      final clue = context.read<AppProvider>().getClueById(widget.clueId);
      if (clue != null) {
        _status = clue.status;
        _intentLevel = clue.intentLevel;
      }
      _initializedFromClue = true;
    }
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  bool _isSaving = false;

  Future<void> _save() async {
    if (_isSaving) return;

    if (_contentCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写沟通内容摘要'), backgroundColor: Colors.red),
      );
      return;
    }

    // 1. 立即收起软键盘，避免键盘收缩与转场动画冲突
    FocusScope.of(context).unfocus();

    setState(() => _isSaving = true);

    // 留出 80ms 让移动端视口平稳恢复
    await Future.delayed(const Duration(milliseconds: 80));
    if (!mounted) return;

    final provider = context.read<AppProvider>();
    DateTime? finalNextVisitTime;
    if (_enableNextVisit) {
      finalNextVisitTime = DateTime(
        _nextVisitDate.year,
        _nextVisitDate.month,
        _nextVisitDate.day,
        _nextVisitTime.hour,
        _nextVisitTime.minute,
      );
    }

    bool success = false;
    if (widget.isEditing) {
      // ✏️ 编辑模式：原子更新指定记录
      final updated = widget.existingLog!.copyWith(
        contactMethod: _contactMethod,
        visitResult: _visitResult,
        visitContent: _contentCtrl.text.trim(),
        concerns: _selectedConcerns.toList(),
        nextVisitTime: finalNextVisitTime,
      );
      success = await provider.updateVisitLog(
        widget.clueId,
        updated,
        newStatus: _status,
        newIntentLevel: _intentLevel,
      );
    } else {
      // ➕ 新增模式：创建全新回访记录
      final log = VisitLog(
        id: provider.generateId(),
        clueId: widget.clueId,
        contactMethod: _contactMethod,
        visitResult: _visitResult,
        visitContent: _contentCtrl.text.trim(),
        concerns: _selectedConcerns.toList(),
        nextVisitTime: finalNextVisitTime,
        createTime: DateTime.now(),
      );
      success = await provider.addVisitLog(
        widget.clueId,
        log,
        newStatus: _status,
        newIntentLevel: _intentLevel,
      );
    }

    if (!mounted) return;

    if (success) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(widget.isEditing ? '跟进记录已修改' : '回访记录已保存'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('保存失败，请稍后重试'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _confirmDelete() async {
    if (!widget.isEditing || _isSaving) return;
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

    if (confirmed == true && mounted) {
      setState(() => _isSaving = true);
      final success = await context
          .read<AppProvider>()
          .deleteVisitLog(widget.clueId, widget.existingLog!.id);
      if (!mounted) return;
      if (success) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context, true);
        messenger.showSnackBar(
          const SnackBar(
              content: Text('已删除该条跟进记录'), backgroundColor: Colors.orange),
        );
      } else {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('删除失败，请重试'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final initial = _nextVisitDate.isBefore(now) ? now : _nextVisitDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: '选择下次回访日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked != null) {
      setState(() {
        _enableNextVisit = true;
        _isCustomPicked = true;
        _nextVisitDate = picked;
      });
    }
  }

  Future<void> _pickCustomTime() async {
    final dateStr =
        '${_nextVisitDate.year}-${_nextVisitDate.month.toString().padLeft(2, '0')}-${_nextVisitDate.day.toString().padLeft(2, '0')}';
    final picked = await showChineseTimeWheelPicker(
      context: context,
      initialTime: _nextVisitTime,
      title: '选择下次回访时间',
      previewDateLabel: '下次回访：$dateStr',
    );
    if (picked != null) {
      setState(() {
        _enableNextVisit = true;
        _nextVisitTime = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = _nextVisitDate.year == now.year &&
        _nextVisitDate.month == now.month &&
        _nextVisitDate.day == now.day;
    final isTomorrow = _nextVisitDate.year == now.year &&
        _nextVisitDate.month == now.month &&
        _nextVisitDate.day == now.day + 1;
    final day3 = now.add(const Duration(days: 3));
    final isDay3 = _nextVisitDate.year == day3.year &&
        _nextVisitDate.month == day3.month &&
        _nextVisitDate.day == day3.day;
    final day7 = now.add(const Duration(days: 7));
    final isDay7 = _nextVisitDate.year == day7.year &&
        _nextVisitDate.month == day7.month &&
        _nextVisitDate.day == day7.day;

    final isCustomDateSelected = _enableNextVisit &&
        (_isCustomPicked || (!isToday && !isTomorrow && !isDay3 && !isDay7));
    final customDateLabel = isCustomDateSelected
        ? '${_nextVisitDate.month}月${_nextVisitDate.day}日'
        : '自选日期';

    final dateLabel = isToday
        ? '今天'
        : isTomorrow
            ? '明天'
            : '${_nextVisitDate.month}月${_nextVisitDate.day}日';
    final timeLabel =
        '${_nextVisitTime.hour.toString().padLeft(2, '0')}:${_nextVisitTime.minute.toString().padLeft(2, '0')}';

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isEditing ? '编辑跟进记录' : '新增回访'),
          actions: [
            if (widget.isEditing)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                tooltip: '删除此记录',
                onPressed: _isSaving ? null : _confirmDelete,
              ),
          ],
        ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 回访时间
            _SectionCard(
              title: '本次回访信息',
              child: Column(
                children: [
                  _InfoRow(
                    label: '沟通时间',
                    child: Text(
                      _formatNow(),
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _InfoRow(
                    label: '沟通方式',
                    child: DropdownButton<ContactMethod>(
                      value: _contactMethod,
                      underline: const SizedBox(),
                      isDense: true,
                      items: ContactMethod.values
                          .map((m) => DropdownMenuItem(
                              value: m, child: Text(m.label)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _contactMethod = v!),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 回访结果单选
            _SectionCard(
              title: '回访结果',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: VisitResult.values.map((r) {
                  final isSelected = _visitResult == r;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _visitResult = r;
                        if (r == VisitResult.intentUp) {
                          _intentLevel = IntentLevel.high;
                          _status = ClueStatus.invited;
                        } else if (r == VisitResult.noIntent) {
                          _status = ClueStatus.paused;
                        } else if (r == VisitResult.trialBooked) {
                          _status = ClueStatus.invited;
                        } else {
                          if (_status == ClueStatus.following) {
                            _status = ClueStatus.contacted;
                          }
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF1976D2)
                            : Colors.grey[100],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF1976D2)
                              : Colors.grey[300]!,
                        ),
                      ),
                      child: Text(
                        r.label,
                        style: TextStyle(
                          fontSize: 13,
                          color:
                              isSelected ? Colors.white : Colors.grey[700],
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // 沟通内容摘要
            _SectionCard(
              title: '沟通内容摘要',
              child: TextField(
                controller: _contentCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: '请描述沟通情况、学生反馈等...',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 状态 & 意向（方便顾问在创建回访时直接查看并修改线索状态与意向）
            _SectionCard(
              title: '状态 & 意向',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '线索状态',
                    style: TextStyle(fontSize: 12, color: Color(0xFF757575)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ClueStatus.values.map((s) {
                      final selected = _status == s;
                      return GestureDetector(
                        onTap: () => setState(() => _status = s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF1976D2)
                                : Colors.grey[100],
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF1976D2)
                                  : Colors.grey[300]!,
                            ),
                          ),
                          child: Text(
                            s.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFF555555),
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '意向等级',
                    style: TextStyle(fontSize: 12, color: Color(0xFF757575)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...IntentLevel.values
                          .where((l) => l != IntentLevel.none)
                          .map((l) {
                        final selected = _intentLevel == l;
                        return GestureDetector(
                          onTap: () => setState(() => _intentLevel = l),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFF1976D2)
                                  : Colors.grey[100],
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF1976D2)
                                    : Colors.grey[300]!,
                              ),
                            ),
                            child: Text(
                              l.label,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFF555555),
                                fontWeight: selected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        );
                      }),
                      GestureDetector(
                        onTap: () => setState(() => _intentLevel = IntentLevel.none),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: _intentLevel == IntentLevel.none
                                ? const Color(0xFF1976D2)
                                : Colors.grey[100],
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _intentLevel == IntentLevel.none
                                  ? const Color(0xFF1976D2)
                                  : Colors.grey[300]!,
                            ),
                          ),
                          child: Text(
                            '未标记',
                            style: TextStyle(
                              fontSize: 12,
                              color: _intentLevel == IntentLevel.none
                                  ? Colors.white
                                  : const Color(0xFF555555),
                              fontWeight: _intentLevel == IntentLevel.none
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 学生核心顾虑标签
            _SectionCard(
              title: '学生核心顾虑',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _concernOptions.map((c) {
                  final isSelected = _selectedConcerns.contains(c);
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedConcerns.remove(c);
                        } else {
                          _selectedConcerns.add(c);
                        }
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF1976D2).withValues(alpha: 0.1)
                            : Colors.grey[100],
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF1976D2)
                              : Colors.grey[300]!,
                        ),
                      ),
                      child: Text(
                        c,
                        style: TextStyle(
                          fontSize: 13,
                          color: isSelected
                              ? const Color(0xFF1976D2)
                              : Colors.grey[600],
                        fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // 下次回访时间设置（日期 + 具体几点）
            _SectionCard(
              title: '下次回访提醒设置',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. 快捷日期选择
                  const Text('回访日期', style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _QuickDateChip(
                          icon: Icons.calendar_month,
                          label: customDateLabel,
                          selected: isCustomDateSelected,
                          onTap: _pickCustomDate,
                        ),
                        const SizedBox(width: 8),
                        _QuickDateChip(
                          label: '今天',
                          selected: _enableNextVisit && !isCustomDateSelected && isToday,
                          onTap: () => setState(() {
                            _enableNextVisit = true;
                            _isCustomPicked = false;
                            _nextVisitDate = now;
                          }),
                        ),
                        const SizedBox(width: 8),
                        _QuickDateChip(
                          label: '明天',
                          selected: _enableNextVisit && !isCustomDateSelected && isTomorrow,
                          onTap: () => setState(() {
                            _enableNextVisit = true;
                            _isCustomPicked = false;
                            _nextVisitDate = now.add(const Duration(days: 1));
                          }),
                        ),
                        const SizedBox(width: 8),
                        _QuickDateChip(
                          label: '3天后',
                          selected: _enableNextVisit && !isCustomDateSelected && isDay3,
                          onTap: () => setState(() {
                            _enableNextVisit = true;
                            _isCustomPicked = false;
                            _nextVisitDate = now.add(const Duration(days: 3));
                          }),
                        ),
                        const SizedBox(width: 8),
                        _QuickDateChip(
                          label: '7天后',
                          selected: _enableNextVisit && !isCustomDateSelected && isDay7,
                          onTap: () => setState(() {
                            _enableNextVisit = true;
                            _isCustomPicked = false;
                            _nextVisitDate = now.add(const Duration(days: 7));
                          }),
                        ),
                        const SizedBox(width: 8),
                        _QuickDateChip(
                          label: '不设提醒',
                          selected: !_enableNextVisit,
                          onTap: () => setState(() {
                            _enableNextVisit = false;
                            _isCustomPicked = false;
                          }),
                        ),
                      ],
                    ),
                  ),

                  if (_enableNextVisit) ...[
                    const SizedBox(height: 16),
                    // 2. 快捷时段与具体时间选择
                    const Text('回访具体时间点', style: TextStyle(fontSize: 13, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _QuickTimeChip(
                          label: '上午 10:00',
                          selected: _nextVisitTime.hour == 10 && _nextVisitTime.minute == 0,
                          onTap: () => setState(() =>
                              _nextVisitTime = const TimeOfDay(hour: 10, minute: 0)),
                        ),
                        _QuickTimeChip(
                          label: '下午 14:30',
                          selected: _nextVisitTime.hour == 14 && _nextVisitTime.minute == 30,
                          onTap: () => setState(() =>
                              _nextVisitTime = const TimeOfDay(hour: 14, minute: 30)),
                        ),
                        _QuickTimeChip(
                          label: '傍晚 17:30',
                          selected: _nextVisitTime.hour == 17 && _nextVisitTime.minute == 30,
                          onTap: () => setState(() =>
                              _nextVisitTime = const TimeOfDay(hour: 17, minute: 30)),
                        ),
                        _QuickTimeChip(
                          label: '晚上 19:30',
                          selected: _nextVisitTime.hour == 19 && _nextVisitTime.minute == 30,
                          onTap: () => setState(() =>
                              _nextVisitTime = const TimeOfDay(hour: 19, minute: 30)),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickCustomTime,
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text(
                            '自定义 ($timeLabel)',
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),
                    // 回显区域
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFE082)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active, size: 18, color: Colors.orange),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '⏰ 下次回访：${_nextVisitDate.year}-${_nextVisitDate.month.toString().padLeft(2, '0')}-${_nextVisitDate.day.toString().padLeft(2, '0')} ($dateLabel) $timeLabel',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFFE65100),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    const Text(
                      '已选择不设置下次回访时间',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 保存按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16)),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.isEditing ? '保存修改' : '保存回访记录',
                        style: const TextStyle(fontSize: 16),
                      ),
              ),
            ),
            if (widget.isEditing) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _isSaving ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.red, size: 18),
                  label: const Text('删除此条跟进记录',
                      style: TextStyle(
                          color: Colors.red,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    );
  }

  String _formatNow() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
}

class _QuickDateChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  const _QuickDateChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1976D2) : Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? const Color(0xFF1976D2) : Colors.grey[300]!,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? Colors.white : const Color(0xFF1976D2),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: selected ? Colors.white : Colors.grey[700],
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTimeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickTimeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF1976D2).withValues(alpha: 0.12)
              : Colors.grey[100],
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFF1976D2) : Colors.grey[300]!,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? const Color(0xFF1976D2) : Colors.grey[700],
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Color(0xFF333333)),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: child,
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final Widget child;
  const _InfoRow({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 70,
          child: Text(label,
              style: const TextStyle(color: Colors.grey, fontSize: 13)),
        ),
        Expanded(child: child),
        const Icon(Icons.keyboard_arrow_down, color: Colors.grey, size: 18),
      ],
    );
  }
}

