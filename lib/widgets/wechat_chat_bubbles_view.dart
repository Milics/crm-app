import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/clue.dart';

/// 高仿微信对话气泡列表组件（支持居中时间线、左侧学员气泡、右侧顾问气泡、长按复制及编辑纠偏）
class WeChatChatBubblesView extends StatelessWidget {
  final List<ChatBubbleItem> messages;
  final bool compact; // 是否为卡片缩略预览模式
  final bool editable; // 是否支持点击气泡纠偏/改字/删改
  final ValueChanged<List<ChatBubbleItem>>? onChanged;
  final String studentTitle;

  const WeChatChatBubblesView({
    super.key,
    required this.messages,
    this.compact = false,
    this.editable = false,
    this.onChanged,
    this.studentTitle = '学员',
  });

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFEDEDED),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          '暂无结构化对话气泡',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      );
    }

    final displayList = compact ? messages.take(5).toList() : messages;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 8 : 14,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFEDEDED),
        borderRadius: BorderRadius.circular(compact ? 8 : 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < displayList.length; i++)
            _buildRow(context, displayList[i], i),
          if (compact && messages.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '··· 共 ${messages.length} 条记录，点击查看完整对话',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  color: Colors.grey[600],
                ),
              ),
            ),
          if (editable && !compact) ...[
            const SizedBox(height: 10),
            Center(
              child: OutlinedButton.icon(
                onPressed: () => _openEditBubbleDialog(
                  context,
                  index: -1,
                  initial: const ChatBubbleItem(
                    sender: ChatBubbleSender.student,
                    text: '',
                  ),
                ),
                icon: const Icon(Icons.add_comment_outlined, size: 15),
                label: const Text('补充一条气泡 / 时间节点',
                    style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1976D2),
                  side: const BorderSide(color: Color(0xFFBBDEFB)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, ChatBubbleItem item, int index) {
    if (item.sender == ChatBubbleSender.time) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 4 : 7),
        child: Center(
          child: InkWell(
            onTap: editable
                ? () => _openEditBubbleDialog(
                      context,
                      index: index,
                      initial: item,
                    )
                : null,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 8,
                vertical: compact ? 2 : 3,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                item.text,
                style: TextStyle(
                  fontSize: compact ? 9 : 11,
                  color: const Color(0xFF666666),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final isAdvisor = item.sender == ChatBubbleSender.advisor;
    final bubbleColor = isAdvisor ? const Color(0xFF95EC69) : Colors.white;
    final avatarBg =
        isAdvisor ? const Color(0xFF1976D2) : const Color(0xFF26A69A);
    final avatarChar = isAdvisor ? '顾' : '学';

    final avatar = Container(
      width: compact ? 18 : 32,
      height: compact ? 18 : 32,
      decoration: BoxDecoration(
        color: avatarBg,
        borderRadius: BorderRadius.circular(compact ? 4 : 6),
      ),
      alignment: Alignment.center,
      child: Text(
        avatarChar,
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 9 : 13,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    final bubble = Flexible(
      child: GestureDetector(
        onTap: editable
            ? () => _openEditBubbleDialog(context, index: index, initial: item)
            : null,
        onLongPress: compact
            ? null
            : () {
                Clipboard.setData(ClipboardData(text: item.text));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制该条聊天内容'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 11,
            vertical: compact ? 4 : 8,
          ),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isAdvisor ? 10 : 3),
              topRight: Radius.circular(isAdvisor ? 3 : 10),
              bottomLeft: const Radius.circular(10),
              bottomRight: const Radius.circular(10),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  item.text,
                  maxLines: compact ? 2 : null,
                  overflow: compact ? TextOverflow.ellipsis : null,
                  style: TextStyle(
                    fontSize: compact ? 10 : 13.5,
                    color: const Color(0xFF1F2329),
                    height: 1.38,
                  ),
                ),
              ),
              if (editable && !compact) ...[
                const SizedBox(width: 5),
                Icon(
                  Icons.edit,
                  size: 11,
                  color: Colors.black.withValues(alpha: 0.35),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 3 : 5),
      child: Row(
        mainAxisAlignment:
            isAdvisor ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: isAdvisor
            ? [
                SizedBox(width: compact ? 18 : 38),
                bubble,
                SizedBox(width: compact ? 5 : 8),
                avatar,
              ]
            : [
                avatar,
                SizedBox(width: compact ? 5 : 8),
                bubble,
                SizedBox(width: compact ? 18 : 38),
              ],
      ),
    );
  }

  Future<void> _openEditBubbleDialog(
    BuildContext context, {
    required int index,
    required ChatBubbleItem initial,
  }) async {
    final textCtrl = TextEditingController(text: initial.text);
    ChatBubbleSender currentSender = initial.sender;
    final isNew = index < 0;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isNew ? '添加气泡记录' : '调整气泡身份与内容'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('归属角色 / 类型：',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ChatBubbleSender.values.map((s) {
                    final selected = currentSender == s;
                    return ChoiceChip(
                      label: Text(
                        s == ChatBubbleSender.student
                            ? '$studentTitle (左侧)'
                            : (s == ChatBubbleSender.advisor
                                ? '我/顾问 (右侧)'
                                : '居中时间戳'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: selected,
                      onSelected: (_) =>
                          setDialogState(() => currentSender = s),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: currentSender == ChatBubbleSender.time
                        ? '时间文字（如：昨天 19:30）'
                        : '聊天内容',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (!isNew)
              TextButton(
                onPressed: () {
                  final next = List<ChatBubbleItem>.from(messages);
                  next.removeAt(index);
                  onChanged?.call(next);
                  Navigator.pop(ctx);
                },
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('删除此条'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () {
                final val = textCtrl.text.trim();
                if (val.isEmpty) return;
                final next = List<ChatBubbleItem>.from(messages);
                final updated =
                    ChatBubbleItem(sender: currentSender, text: val);
                if (isNew) {
                  next.add(updated);
                } else {
                  next[index] = updated;
                }
                onChanged?.call(next);
                Navigator.pop(ctx);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }
}
