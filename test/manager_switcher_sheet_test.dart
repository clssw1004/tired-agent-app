import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tired_agent_app/generated/l10n/app_localizations_en.dart';
import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/models/manager_profile.dart';
import 'package:tired_agent_app/providers/app_settings_provider.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/screens/server/manager_switcher_sheet.dart';
import 'package:tired_agent_app/services/auth_service.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';

/// 极简可注入 [AuthService]：只读 connections / connectionFor（抽屉不加载 agent）。
class FakeAuthService extends AuthService {
  FakeAuthService(this._conns);

  final List<ManagerConnection> _conns;

  @override
  List<ManagerConnection> get connections => List.unmodifiable(_conns);

  @override
  ManagerConnection? connectionFor(String profileId) {
    for (final c in _conns) {
      if (c.profile.id == profileId) return c;
    }
    return null;
  }
}

/// 极简 connection：抽屉只用 profile.id / profile.name，无需 transport。
ManagerConnection _conn(String id, String name) {
  return ManagerConnection(
    profile: ManagerProfile(id: id, name: name, baseUrl: 'http://$id'),
  );
}

/// 已 `load()` 完成的 settings（默认 manager 由 prefs 指定）。
Future<AppSettingsProvider> _settings(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final s = AppSettingsProvider();
  await s.load();
  return s;
}

/// 宿主：按钮触发 [showManagerSwitcherSheet]，结果回调到 [onResult]。
class _SheetHost extends StatelessWidget {
  const _SheetHost({
    required this.auth,
    required this.settings,
    required this.effectiveId,
    required this.onResult,
  });

  final AuthProvider auth;
  final AppSettingsProvider settings;
  final String? effectiveId;
  final ValueChanged<ManagerSwitcherResult?> onResult;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            final r = await showManagerSwitcherSheet(
              context,
              effectiveId: effectiveId,
            );
            onResult(r);
          },
          child: const Text('open'),
        ),
      ),
    );
  }
}

Widget _harness({
  required AuthProvider auth,
  required AppSettingsProvider settings,
  required String? effectiveId,
  required ValueChanged<ManagerSwitcherResult?> onResult,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: settings),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [AppColors.dark]),
      home: _SheetHost(
        auth: auth,
        settings: settings,
        effectiveId: effectiveId,
        onResult: onResult,
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    AppStrings.init(AppLocalizationsEn('en'));
  });

  testWidgets('渲染：行名 / 当前 ✓ / 默认 ★ / 非默认 ☆', (tester) async {
    final auth = AuthProvider(
      authService: FakeAuthService([_conn('m1', 'M1'), _conn('m2', 'M2')]),
    );
    final settings = await _settings({'default_manager_id': 'm1'});
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: 'm1',
        onResult: (_) {},
      ),
    );

    await _open(tester);

    expect(find.text('M1'), findsOneWidget);
    expect(find.text('M2'), findsOneWidget);
    expect(find.text('Managers'), findsOneWidget); // 抽屉标题
    expect(find.byIcon(Icons.check), findsOneWidget); // M1 当前
    expect(find.byIcon(Icons.star), findsOneWidget); // M1 默认（实心）
    expect(find.byIcon(Icons.star_border), findsOneWidget); // M2 非默认（空心）
    expect(find.text('Add Manager'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget); // effectiveId 非空 → 显示删除

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('点行 → 返回 switchTo(id)', (tester) async {
    final auth = AuthProvider(
      authService: FakeAuthService([_conn('m1', 'M1'), _conn('m2', 'M2')]),
    );
    final settings = await _settings({});
    ManagerSwitcherResult? result;
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: 'm1',
        onResult: (r) => result = r,
      ),
    );

    await _open(tester);
    await tester.tap(find.text('M2'));
    await tester.pumpAndSettle();

    expect(result?.action, ManagerSwitcherAction.switchTo);
    expect(result?.managerId, 'm2');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('点非默认星 → 返回 setDefault(id)', (tester) async {
    final auth = AuthProvider(
      authService: FakeAuthService([_conn('m1', 'M1'), _conn('m2', 'M2')]),
    );
    final settings = await _settings({'default_manager_id': 'm1'});
    ManagerSwitcherResult? result;
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: 'm1',
        onResult: (r) => result = r,
      ),
    );

    await _open(tester);
    await tester.tap(find.byIcon(Icons.star_border)); // M2 的星
    await tester.pumpAndSettle();

    expect(result?.action, ManagerSwitcherAction.setDefault);
    expect(result?.managerId, 'm2');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('点当前默认星 → 返回 setDefault(null) 清除', (tester) async {
    final auth = AuthProvider(
      authService: FakeAuthService([_conn('m1', 'M1'), _conn('m2', 'M2')]),
    );
    final settings = await _settings({'default_manager_id': 'm1'});
    ManagerSwitcherResult? result;
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: 'm1',
        onResult: (r) => result = r,
      ),
    );

    await _open(tester);
    await tester.tap(find.byIcon(Icons.star)); // M1 的实心星
    await tester.pumpAndSettle();

    expect(result?.action, ManagerSwitcherAction.setDefault);
    expect(result?.managerId, isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('添加 / 删除入口返回对应 action', (tester) async {
    final auth = AuthProvider(
      authService: FakeAuthService([_conn('m1', 'M1')]),
    );
    final settings = await _settings({});
    ManagerSwitcherResult? result;
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: 'm1',
        onResult: (r) => result = r,
      ),
    );

    await _open(tester);
    await tester.tap(find.text('Add Manager'));
    await tester.pumpAndSettle();
    expect(result?.action, ManagerSwitcherAction.addManager);

    await _open(tester);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(result?.action, ManagerSwitcherAction.deleteManager);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('空列表：仅添加入口，无删除', (tester) async {
    final auth = AuthProvider(authService: FakeAuthService([]));
    final settings = await _settings({});
    await tester.pumpWidget(
      _harness(
        auth: auth,
        settings: settings,
        effectiveId: null,
        onResult: (_) {},
      ),
    );

    await _open(tester);

    expect(find.text('Add Manager'), findsOneWidget);
    expect(find.text('Remove'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
