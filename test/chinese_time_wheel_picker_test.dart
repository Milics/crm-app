import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/models/clue.dart';
import 'package:crm_app/pages/add_visit_page.dart';
import 'package:crm_app/providers/app_provider.dart';
import 'package:crm_app/services/crm_sync_service.dart';
import 'package:crm_app/widgets/chinese_time_wheel_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    CrmSyncService.disableSyncForTesting = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('24小时制中文滚轮时间选择器（方案一）测试', () {
    testWidgets('1. 新增回访页点击自定义弹出24小时中文滚轮，且快捷直达与确定生效',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = AppProvider();
      provider.initMockData();
      final clue = Clue(
        id: 'c_test_wheel_1',
        wxNick: '滚轮测试学员',
        createTime: DateTime.now(),
      );
      provider.addClue(clue);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            home: AddVisitPage(clueId: clue.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 找到并点击“自定义 (14:30)”按钮
      final customBtn = find.textContaining('自定义 (');
      expect(customBtn, findsOneWidget);
      await tester.ensureVisible(customBtn);
      await tester.tap(customBtn);
      await tester.pumpAndSettle();

      // 验证弹出的是中文滚轮选择器，而非系统英文表盘
      expect(find.text('选择下次回访时间'), findsOneWidget);
      expect(find.text('5分钟快捷'), findsOneWidget);
      expect(find.text('1分钟精确'), findsOneWidget);
      expect(find.text('14 时'), findsOneWidget);
      expect(find.text('30 分'), findsOneWidget);
      expect(find.text('Select time'), findsNothing);
      expect(find.text('AM'), findsNothing);
      expect(find.text('PM'), findsNothing);

      // 点击快捷时间胶囊 19:30 并点确定
      await tester.tap(find.text('19:30'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      // 验证回访页面已更新为 19:30
      expect(find.text('自定义 (19:30)'), findsOneWidget);
    });

    testWidgets('2. 非5分钟整倍数时间自动进入1分钟精确模式，且取消不修改结果',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      TimeOfDay? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showChineseTimeWheelPicker(
                      context: context,
                      initialTime: const TimeOfDay(hour: 16, minute: 23),
                      title: '选择时间',
                    );
                  },
                  child: const Text('打开选择器'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开选择器'));
      await tester.pumpAndSettle();

      // 初始为 16:23，确认已选中并精确保留 23 分
      expect(find.text('16 时'), findsOneWidget);
      expect(find.text('23 分'), findsOneWidget);
      expect(find.text('⏰ 已选时间：16:23'), findsOneWidget);

      // 切换到 5分钟快捷，23 分应吸附为最近的 25 分
      await tester.tap(find.text('5分钟快捷'));
      await tester.pumpAndSettle();
      expect(find.text('⏰ 已选时间：16:25'), findsOneWidget);

      // 点击取消，返回 null
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });

    testWidgets('3. 点击小时/分钟滚轮其它条目可以直接滚动选中并确定返回',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      TimeOfDay? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showChineseTimeWheelPicker(
                      context: context,
                      initialTime: const TimeOfDay(hour: 14, minute: 30),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      // 点击可见的“15 时”与“35 分”
      await tester.tap(find.text('15 时'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('35 分'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(result, const TimeOfDay(hour: 15, minute: 35));
    });
  });
}
