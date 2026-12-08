import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/models/app_user.dart';
import 'package:crm_app/models/clue.dart';
import 'package:crm_app/pages/clue_detail_page.dart';
import 'package:crm_app/pages/upload_chat_page.dart';
import 'package:crm_app/providers/app_provider.dart';
import 'package:crm_app/services/crm_sync_service.dart';
import 'package:crm_app/services/image_cache_service.dart';
import 'package:crm_app/utils/chat_layout_parser.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    CrmSyncService.disableSyncForTesting = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('聊天记录极速气泡提取、时间保留与老图缓存瘦身测试', () {
    test('1. ChatLayoutParser 准确过滤噪音、保留居中时间并还原左右发言气泡', () {
      const w = 800.0;
      const h = 1600.0;

      final lines = <OcrPositionedLine>[
        // 顶部状态栏噪音（应被过滤）
        const OcrPositionedLine(
            text: '15:42', left: 30, top: 20, width: 70, height: 22),
        const OcrPositionedLine(
            text: '5G', left: 710, top: 20, width: 40, height: 22),
        // 居中聊天时间 1
        const OcrPositionedLine(
            text: '昨天 20:15', left: 320, top: 150, width: 160, height: 24),
        // 学员多行长气泡（靠左）
        const OcrPositionedLine(
            text: '老师您好，请问专升本高数零基础',
            left: 120,
            top: 220,
            width: 500,
            height: 30),
        const OcrPositionedLine(
            text: '现在开始备考还来得及吗？', left: 120, top: 256, width: 320, height: 30),
        // 顾问多行气泡（靠右，注意第2行较短但仍属于右侧气泡）
        const OcrPositionedLine(
            text: '完全来得及的同学，我们专门有零基础衔接班',
            left: 170,
            top: 340,
            width: 510,
            height: 30),
        const OcrPositionedLine(
            text: '可以先试听体验一下', left: 170, top: 376, width: 260, height: 30),
        // 居中聊天时间 2
        const OcrPositionedLine(
            text: '10:30', left: 355, top: 470, width: 90, height: 24),
        // 学员短回复（靠左）
        const OcrPositionedLine(
            text: '好的，发我一下课表吧', left: 120, top: 530, width: 280, height: 30),
        // 底部微信输入框噪音（应被过滤）
        const OcrPositionedLine(
            text: '按住说话', left: 320, top: 1520, width: 160, height: 30),
      ];

      final bubbles = ChatLayoutParser.parsePositionedLines(
        lines,
        imageWidth: w,
        imageHeight: h,
      );

      expect(bubbles.length, 5);
      expect(bubbles[0].sender, ChatBubbleSender.time);
      expect(bubbles[0].text, '昨天 20:15');

      expect(bubbles[1].sender, ChatBubbleSender.student);
      expect(bubbles[1].text, '老师您好，请问专升本高数零基础\n现在开始备考还来得及吗？');

      expect(bubbles[2].sender, ChatBubbleSender.advisor);
      expect(bubbles[2].text, '完全来得及的同学，我们专门有零基础衔接班\n可以先试听体验一下');

      expect(bubbles[3].sender, ChatBubbleSender.time);
      expect(bubbles[3].text, '10:30');

      expect(bubbles[4].sender, ChatBubbleSender.student);
      expect(bubbles[4].text, '好的，发我一下课表吧');
    });

    test('2. ChatRecord 结构化气泡与 imageStripped 序列化兼容及瘦身防复活校验', () async {
      final record = ChatRecord(
        id: 'chat_test_1',
        clueId: 'clue_1',
        imagePath: 'cloud_chat_chat_test_1.jpg',
        imageData: 'ZmFrZV9iYXNlNjRfaW1hZ2U=',
        ocrText: '老图原始备注',
        createTime: DateTime(2026, 12, 8, 10, 0),
      );

      final provider = AppProvider();
      provider.setCurrentUserForTesting(AppUser(
        id: 'usr_super_admin',
        username: 'admin',
        password: 'admin123',
        name: '超级管理员',
        role: UserRole.superAdmin,
      ));
      final clue = Clue(
        id: 'clue_1',
        wxNick: '林同学',
        ownerName: '超级管理员',
        createTime: DateTime.now(),
        chatRecords: [record],
      );
      provider.addClue(clue);

      // 确认转化前在待瘦身清单内，且写入本地图片缓存
      expect(
          provider.legacyImageChatRecords
              .any((e) => e.record.id == 'chat_test_1'),
          isTrue);
      await ImageCacheService().cacheImage('chat_test_1', 'ZmFrZV9iYXNlNjRfaW1hZ2U=');
      expect(await ImageCacheService().getCachedImage('chat_test_1'),
          'ZmFrZV9iYXNlNjRfaW1hZ2U=');

      // 执行转换为极速对话并释放原图
      final bubbles = [
        const ChatBubbleItem(sender: ChatBubbleSender.time, text: '14:20'),
        const ChatBubbleItem(
            sender: ChatBubbleSender.student, text: '全程非协议班多少钱？'),
        const ChatBubbleItem(
            sender: ChatBubbleSender.advisor, text: '我把最新学费表发给您看看'),
      ];
      final ok = await provider.convertChatRecordToMessages(
        'clue_1',
        'chat_test_1',
        bubbles,
        stripOriginalImage: true,
      );
      expect(ok, isTrue);

      final updated = provider.getClueById('clue_1')!.chatRecords.first;
      expect(updated.hasMessages, isTrue);
      expect(updated.messages.length, 3);
      expect(updated.imageStripped, isTrue);
      expect(updated.hasImage, isFalse);
      expect(updated.imageData, isNull);
      expect(
          provider.legacyImageChatRecords
              .any((e) => e.record.id == 'chat_test_1'),
          isFalse);
      expect(await ImageCacheService().getCachedImage('chat_test_1'), isNull);

      // 验证 JSON 往返保留 messages 与 imageStripped
      final restored = ChatRecord.fromJson(updated.toJson());
      expect(restored.messages.length, 3);
      expect(restored.messages[0].sender, ChatBubbleSender.time);
      expect(restored.messages[0].text, '14:20');
      expect(restored.imageStripped, isTrue);
      expect(restored.imageData, isNull);
    });

    testWidgets('3. ClueDetailPage 与 UploadChatPage 极速气泡展示与可选原图开关渲染测试',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = AppProvider();
      provider.setCurrentUserForTesting(AppUser(
        id: 'usr_super_admin',
        username: 'admin',
        password: 'admin123',
        name: '超级管理员',
        role: UserRole.superAdmin,
      ));
      final clue = Clue(
        id: 'clue_ui_bubble_1',
        wxNick: '王同学',
        ownerName: '超级管理员',
        createTime: DateTime.now(),
        chatRecords: [
          ChatRecord(
            id: 'cr_bubble_1',
            clueId: 'clue_ui_bubble_1',
            imagePath: '',
            imageStripped: true,
            messages: const [
              ChatBubbleItem(sender: ChatBubbleSender.time, text: '昨天 18:45'),
              ChatBubbleItem(
                  sender: ChatBubbleSender.student, text: '老师我想报周六的试听'),
              ChatBubbleItem(
                  sender: ChatBubbleSender.advisor, text: '好的，已经为您登记好名额啦'),
            ],
            createTime: DateTime.now(),
          ),
        ],
      );
      provider.addClue(clue);

      // 验证 ClueDetailPage 卡片直接秒渲染极速对话气泡与时间戳
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: ClueDetailPage(clueId: 'clue_ui_bubble_1'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final bubbleCard = find.textContaining('极速对话 · 3条');
      await tester.ensureVisible(bubbleCard);
      await tester.pump(const Duration(milliseconds: 200));

      expect(bubbleCard, findsOneWidget);
      expect(find.text('昨天 18:45'), findsOneWidget);
      expect(find.text('老师我想报周六的试听'), findsOneWidget);

      // 点击气泡卡片弹出完整对话弹窗，验证操作按钮
      await tester.tap(bubbleCard);
      await tester.pumpAndSettle();
      expect(find.text('生成长图'), findsOneWidget);
      expect(find.text('复制对话'), findsOneWidget);

      // 验证 UploadChatPage 标题与引导正常渲染
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: UploadChatPage(clueId: 'clue_ui_bubble_1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('上传聊天记录'), findsOneWidget);
      expect(find.textContaining('时间 + 左右对话气泡'), findsOneWidget);
    });
  });
}
