import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/models/app_user.dart';
import 'package:crm_app/providers/app_provider.dart';
import 'package:crm_app/services/crm_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    CrmSyncService.disableSyncForTesting = true;
    SharedPreferences.setMockInitialValues({});
  });

  group('修改密码持久化与防跨端反洗覆盖测试', () {
    test('1. AppUser updatedAt 序列化、反序列化与 copyWith 保持正确', () {
      final t = DateTime(2026, 12, 2, 0, 45);
      final u1 = AppUser(
        id: 'usr_super_admin',
        username: 'admin',
        password: 'MyNewPassword123',
        name: '超级管理员',
        role: UserRole.superAdmin,
        updatedAt: t,
      );

      final json = u1.toJson();
      expect(json['updatedAt'], t.toIso8601String());

      final u2 = AppUser.fromJson(json);
      expect(u2.password, 'MyNewPassword123');
      expect(u2.updatedAt, t);

      final u3 = AppUser(
        id: 'usr_super_admin',
        username: 'admin',
        password: 'admin123',
        name: '超级管理员',
        role: UserRole.superAdmin,
        createdBy: '系统初始化',
      );
      expect(u3.updatedAt, isNull);
      expect(u3.toJson().containsKey('updatedAt'), isFalse);
    });

    test('2. 修改密码后立即写入本地持久化与 updatedAt，旧密码失效、新密码登录成功', () async {
      final provider = AppProvider();
      // 等待初始加载完成
      await Future.delayed(const Duration(milliseconds: 50));

      // 使用默认账号 admin / admin123 登录
      final login1 = await provider.loginAuth('admin', 'admin123');
      expect(login1['success'], isTrue);

      // 修改密码为 NewPass2026
      final changeRes =
          await provider.changePasswordWithSync('usr_super_admin', 'NewPass2026');
      expect(changeRes['success'], isTrue);
      expect(provider.currentUserObj?.password, 'NewPass2026');
      expect(provider.currentUserObj?.updatedAt, isNotNull);

      // 验证本地 SharedPreferences 已经写入新密码和 updatedAt
      final prefs = await SharedPreferences.getInstance();
      final savedStr = prefs.getString('crm_users');
      expect(savedStr, isNotNull);
      final savedList = jsonDecode(savedStr!) as List<dynamic>;
      final savedAdmin = savedList.firstWhere((e) => e['id'] == 'usr_super_admin');
      expect(savedAdmin['password'], 'NewPass2026');
      expect(savedAdmin['updatedAt'], isNotNull);

      // 退出登录后重新登录：旧密码必须失败，新密码必须成功
      await provider.logout();
      final failLogin = await provider.loginAuth('admin', 'admin123');
      expect(failLogin['success'], isFalse);

      final okLogin = await provider.loginAuth('admin', 'NewPass2026');
      expect(okLogin['success'], isTrue);
    });

    test('3. 全新设备重启重建 AppProvider（基于已有本地缓存）不丢失已改密码', () async {
      final t = DateTime(2026, 12, 2, 1, 0);
      final preUsers = [
        AppUser(
          id: 'usr_super_admin',
          username: 'admin',
          password: 'CustomSafePwd999',
          name: '超级管理员',
          role: UserRole.superAdmin,
          createdBy: '系统初始化',
          updatedAt: t,
        ).toJson(),
      ];
      SharedPreferences.setMockInitialValues({
        'crm_users': jsonEncode(preUsers),
      });

      final provider = AppProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      final failLogin = await provider.loginAuth('admin', 'admin123');
      expect(failLogin['success'], isFalse);

      final okLogin = await provider.loginAuth('admin', 'CustomSafePwd999');
      expect(okLogin['success'], isTrue);
    });
  });
}
