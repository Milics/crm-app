import 'dart:ui';
import 'package:flutter/material.dart';

/// 底部弹出 24 小时制中文双列滚轮时间选择器（方案一）
///
/// 替代系统自带的 12 小时制表盘式 [showTimePicker]，支持：
/// - 24 小时制中文显示（`00 时` ~ `23 时`，`00 分` ~ `59 分`）
/// - 「5分钟快捷」与「1分钟精确」一键切换
/// - 常用回访时间胶囊快捷直达
/// - 手机触屏滑动 + 网页端鼠标拖拽/点击条目平滑滚动
Future<TimeOfDay?> showChineseTimeWheelPicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String title = '选择回访时间',
  String? previewDateLabel,
  List<TimeOfDay> quickTimes = const [
    TimeOfDay(hour: 9, minute: 0),
    TimeOfDay(hour: 10, minute: 30),
    TimeOfDay(hour: 14, minute: 30),
    TimeOfDay(hour: 17, minute: 30),
    TimeOfDay(hour: 19, minute: 30),
  ],
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ChineseTimeWheelSheet(
      initialTime: initialTime,
      title: title,
      previewDateLabel: previewDateLabel,
      quickTimes: quickTimes,
    ),
  );
}

class _ChineseTimeWheelSheet extends StatefulWidget {
  final TimeOfDay initialTime;
  final String title;
  final String? previewDateLabel;
  final List<TimeOfDay> quickTimes;

  const _ChineseTimeWheelSheet({
    required this.initialTime,
    required this.title,
    this.previewDateLabel,
    required this.quickTimes,
  });

  @override
  State<_ChineseTimeWheelSheet> createState() => _ChineseTimeWheelSheetState();
}

class _ChineseTimeWheelSheetState extends State<_ChineseTimeWheelSheet> {
  static const double _itemExtent = 44.0;
  static const Color _primaryBlue = Color(0xFF1976D2);

  late int _selectedHour;
  late int _selectedMinute;
  late bool _fiveMinuteStep;

  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;

  List<int> get _minuteOptions => _fiveMinuteStep
      ? List.generate(12, (i) => i * 5)
      : List.generate(60, (i) => i);

  @override
  void initState() {
    super.initState();
    _selectedHour = widget.initialTime.hour;
    _selectedMinute = widget.initialTime.minute;
    // 若初始分钟正好是 5 的倍数，默认启用“5分钟快捷”，否则自动进入“1分钟精确”以免丢失精度
    _fiveMinuteStep = _selectedMinute % 5 == 0;

    _hourController = FixedExtentScrollController(initialItem: _selectedHour);
    final initialMinIndex = _minuteIndexFor(_selectedMinute);
    _minuteController = FixedExtentScrollController(initialItem: initialMinIndex);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  int _minuteIndexFor(int minute) {
    if (_fiveMinuteStep) {
      final rounded = ((minute / 5).round() * 5) % 60;
      return rounded ~/ 5;
    }
    return minute.clamp(0, 59);
  }

  void _toggleMinuteStep(bool fiveStep) {
    if (_fiveMinuteStep == fiveStep) return;
    setState(() {
      _fiveMinuteStep = fiveStep;
      if (fiveStep) {
        _selectedMinute = ((_selectedMinute / 5).round() * 5) % 60;
      }
    });
    final targetIndex = _minuteIndexFor(_selectedMinute);
    // 重建列表长度变化后在下一帧跳转到对应位置，避免索引越界或错位
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _minuteController.hasClients) {
        _minuteController.jumpToItem(targetIndex);
      }
    });
  }

  void _jumpToTime(TimeOfDay target) {
    final needExact = target.minute % 5 != 0;
    setState(() {
      if (needExact && _fiveMinuteStep) {
        _fiveMinuteStep = false;
      }
      _selectedHour = target.hour;
      _selectedMinute = target.minute;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_hourController.hasClients) {
        _hourController.animateToItem(
          target.hour,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
      if (_minuteController.hasClients) {
        _minuteController.animateToItem(
          _minuteIndexFor(target.minute),
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  String _pad2(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final minuteList = _minuteOptions;
    final currentTimeText = '${_pad2(_selectedHour)}:${_pad2(_selectedMinute)}';
    final previewText = widget.previewDateLabel != null &&
            widget.previewDateLabel!.trim().isNotEmpty
        ? '⏰ ${widget.previewDateLabel} $currentTimeText'
        : '⏰ 已选时间：$currentTimeText';

    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 顶部拖拽指示条
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // 头部操作栏：取消 | 标题 | 确定
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey[600],
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('取消', style: TextStyle(fontSize: 15)),
                ),
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF222222),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(
                    TimeOfDay(hour: _selectedHour, minute: _selectedMinute),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: _primaryBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    '确定',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 16, color: Color(0xFFF0F0F0)),

            // 精度切换开关：5分钟快捷 vs 1分钟精确
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F4F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StepSegmentButton(
                    label: '5分钟快捷',
                    selected: _fiveMinuteStep,
                    onTap: () => _toggleMinuteStep(true),
                  ),
                  _StepSegmentButton(
                    label: '1分钟精确',
                    selected: !_fiveMinuteStep,
                    onTap: () => _toggleMinuteStep(false),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 24 小时制中文双列滚轮区域
            SizedBox(
              height: _itemExtent * 5,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // 中间蓝色高亮选中条
                  IgnorePointer(
                    child: Container(
                      height: _itemExtent,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _primaryBlue.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  ),
                  // 滚轮列
                  ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 小时滚轮（00 ~ 23 时）
                        SizedBox(
                          width: 112,
                          child: ListWheelScrollView.useDelegate(
                            controller: _hourController,
                            itemExtent: _itemExtent,
                            diameterRatio: 1.5,
                            perspective: 0.003,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (idx) {
                              setState(() => _selectedHour = idx);
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 24,
                              builder: (context, idx) {
                                final isSelected = idx == _selectedHour;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _hourController.animateToItem(
                                      idx,
                                      duration: const Duration(milliseconds: 200),
                                      curve: Curves.easeOutCubic,
                                    );
                                  },
                                  child: Center(
                                    child: Text(
                                      '${_pad2(idx)} 时',
                                      style: TextStyle(
                                        fontSize: isSelected ? 19 : 15,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isSelected
                                            ? _primaryBlue
                                            : Colors.grey[500],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            ':',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: _primaryBlue,
                            ),
                          ),
                        ),
                        // 分钟滚轮（00 ~ 55 分 或 00 ~ 59 分）
                        SizedBox(
                          width: 112,
                          child: ListWheelScrollView.useDelegate(
                            key: ValueKey('min_wheel_$_fiveMinuteStep'),
                            controller: _minuteController,
                            itemExtent: _itemExtent,
                            diameterRatio: 1.5,
                            perspective: 0.003,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (idx) {
                              if (idx >= 0 && idx < minuteList.length) {
                                setState(() => _selectedMinute = minuteList[idx]);
                              }
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: minuteList.length,
                              builder: (context, idx) {
                                final minVal = minuteList[idx];
                                final isSelected = minVal == _selectedMinute;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _minuteController.animateToItem(
                                      idx,
                                      duration: const Duration(milliseconds: 200),
                                      curve: Curves.easeOutCubic,
                                    );
                                  },
                                  child: Center(
                                    child: Text(
                                      '${_pad2(minVal)} 分',
                                      style: TextStyle(
                                        fontSize: isSelected ? 19 : 15,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isSelected
                                            ? _primaryBlue
                                            : Colors.grey[500],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 常用时间一键直达
            if (widget.quickTimes.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: widget.quickTimes.map((qt) {
                    final selected =
                        qt.hour == _selectedHour && qt.minute == _selectedMinute;
                    final label = '${_pad2(qt.hour)}:${_pad2(qt.minute)}';
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => _jumpToTime(qt),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFFE3F2FD)
                                : const Color(0xFFF5F7FA),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? _primaryBlue
                                  : const Color(0xFFE0E4EA),
                            ),
                          ),
                          child: Text(
                            selected ? '$label (已选)' : label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: selected
                                  ? _primaryBlue
                                  : const Color(0xFF555555),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            const SizedBox(height: 12),
            // 底部实时预览条
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Text(
                previewText,
                textAlign: TextAlign.center,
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
    );
  }
}

class _StepSegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _StepSegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? const Color(0xFF1976D2) : Colors.grey[600],
          ),
        ),
      ),
    );
  }
}
