import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tired_agent_app/generated/l10n/app_localizations_en.dart';
import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/models/manager_profile.dart';
import 'package:tired_agent_app/protocol/http_sse_transport.dart';
import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/providers/app_settings_provider.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/screens/server/server_list_screen.dart';
import 'package:tired_agent_app/services/auth_service.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';

final _agentA = AgentInfo(
  id: 'a1',
  name: 'agent-a',
  baseUrl: 'http://a',
  state: AgentState.online,
);
final _agentB = AgentInfo(
  id: 'a2',
  name: 'agent-b',
  baseUrl: 'http://b',
  state: AgentState.offline,
);

/// Scriptable [HttpSseTransport]：只重写首页用到的调用，`connect()` 走
/// fake `listAgents`，不触发真实网络。
class FakeHttpSseTransport extends HttpSseTransport {
  FakeHttpSseTransport({List<AgentInfo>? agents})
    : agents = agents ?? [],
      super();

  List<AgentInfo> agents;

  @override
  Future<List<AgentInfo>> listAgents(ServerRef ref) async => List.of(agents);

  @override
  Future<LoginResponse> login(ServerRef ref, String token) async {
    return const LoginResponse(
      sessionToken: 'tok',
      refreshToken: 'rt',
      sessionExpiresIn: 3600,
      refreshExpiresIn: 3600,
    );
  }

  @override
  Future<LoginResponse> refreshSession(
    ServerRef ref,
    String refreshToken,
  ) async {
    return const LoginResponse(
      sessionToken: 'tok2',
      refreshToken: 'rt2',
      sessionExpiresIn: 3600,
      refreshExpiresIn: 3600,
    );
  }

  @override
  void dispose() {}
}

/// 可注入的 [AuthService]：`connections` / `connectionFor` 来自可变的
/// conns 列表，模拟 boot() 完成后 connections 后到。
class FakeAuthService extends AuthService {
  FakeAuthService(this._conns);

  List<ManagerConnection> _conns;

  set conns(List<ManagerConnection> value) => _conns = value;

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

/// 构造已注入 fake transport 的 [ManagerConnection]，token 新鲜。
ManagerConnection _conn({
  required String id,
  required String name,
  required FakeHttpSseTransport fake,
}) {
  final profile = ManagerProfile(
    id: id,
    name: name,
    baseUrl: 'http://$id',
    refreshToken: 'rt',
    sessionToken: 'tok',
    sessionExpiresAtMs: DateTime.now().millisecondsSinceEpoch + 600000,
  );
  final conn = ManagerConnection(profile: profile, transport: fake);
  conn.status = ConnectionStatus.connected;
  conn.agents = List.of(fake.agents);
  return conn;
}

/// 把 conn 的 notify 转发给 auth（复刻生产 `_listenToAll`），视图才会重建。
void _wireListeners(AuthProvider auth, List<ManagerConnection> conns) {
  for (final c in conns) {
    c.addListener(auth.notifyListeners);
  }
}

/// 构造已 `load()` 完成的 [AppSettingsProvider]。
Future<AppSettingsProvider> _loadedSettings(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final settings = AppSettingsProvider();
  await settings.load();
  return settings;
}

/// 桩 GoRouter：首页为 [ServerListScreen]，其余 push 记录到 [pushed]。
GoRouter _stubRouter(List<String> pushed) => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, _) => const ServerListScreen()),
    GoRoute(
      path: '/add-manager',
      builder: (context, state) {
        pushed.add('add-manager');
        return const Scaffold(body: Text('STUB_ADD_MANAGER'));
      },
    ),
    GoRoute(
      path: '/profile/:profileId',
      builder: (context, state) {
        pushed.add('/profile/${state.pathParameters['profileId']}');
        return const Scaffold(body: Text('STUB_DETAIL'));
      },
    ),
    GoRoute(
      path: '/profile/:profileId/add-agent',
      builder: (context, state) {
        pushed.add('add-agent:${state.pathParameters['profileId']}');
        return const Scaffold(body: Text('STUB_ADD_AGENT'));
      },
    ),
    GoRoute(
      path: '/profile/:profileId/agent/:agentId',
      builder: (context, state) {
        pushed.add(
          '/profile/${state.pathParameters['profileId']}/agent/${state.pathParameters['agentId']}',
        );
        return const Scaffold(body: Text('STUB_AGENT'));
      },
    ),
    GoRoute(
      path: '/profile/:profileId/logs',
      builder: (context, state) {
        pushed.add('logs:${state.pathParameters['profileId']}');
        return const Scaffold(body: Text('STUB_LOGS'));
      },
    ),
  ],
);

Widget _harness({
  required AuthProvider auth,
  required AppSettingsProvider settings,
  required List<String> pushed,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: settings),
    ],
    child: MaterialApp.router(
      theme: ThemeData(extensions: const [AppColors.dark]),
      routerConfig: _stubRouter(pushed),
    ),
  );
}

void main() {
  setUp(() {
    AppStrings.init(AppLocalizationsEn('en'));
  });

  testWidgets('默认 manager 优先于第一个（冷启动已加载）', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);
    final settings = await _loadedSettings({'default_manager_id': 'm2'});
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    // 选中默认 M2（而非第一个 M1）：AppBar 标题 + 只显示 M2 的 agent。
    expect(find.text('M2'), findsOneWidget);
    expect(find.text('agent-b'), findsOneWidget);
    expect(find.text('agent-a'), findsNothing);
    expect(find.text('M1'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('连接后到仍选中默认 manager（冷启动时序）', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final service = FakeAuthService([]); // initState 时 connections 为空
    final auth = AuthProvider(authService: service);
    final settings = await _loadedSettings({'default_manager_id': 'm2'});
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    // 尚无 connection → 欢迎页，无 manager。
    expect(find.text('M2'), findsNothing);
    expect(find.text('M1'), findsNothing);

    // 模拟 boot() 完成后 connections 出现。
    service.conns = [conn1, conn2];
    _wireListeners(auth, [conn1, conn2]);
    auth.notifyListeners();
    await tester.pumpAndSettle();

    // 应选中默认 M2，而非第一个 M1。
    expect(find.text('M2'), findsOneWidget);
    expect(find.text('agent-b'), findsOneWidget);
    expect(find.text('agent-a'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('运行时改默认 manager 后自动切换（未手动选择）', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);
    final settings = await _loadedSettings({}); // 默认 null → 跟随第一个
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    expect(find.text('M1'), findsOneWidget);
    expect(find.text('agent-a'), findsOneWidget);

    // 运行时把默认改为 M2 → 首页自动切到 M2。
    await settings.setDefaultManagerId('m2');
    await tester.pumpAndSettle();

    expect(find.text('M2'), findsOneWidget);
    expect(find.text('agent-b'), findsOneWidget);
    expect(find.text('agent-a'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('手动切换后不被默认 manager 覆盖', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final fake3 = FakeHttpSseTransport(agents: []);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final conn3 = _conn(id: 'm3', name: 'M3', fake: fake3);
    final auth = AuthProvider(
      authService: FakeAuthService([conn1, conn2, conn3]),
    );
    _wireListeners(auth, [conn1, conn2, conn3]);
    final settings = await _loadedSettings({'default_manager_id': 'm2'});
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    expect(find.text('M2'), findsOneWidget); // 默认 M2

    // 切换器手动选 M3。
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M3').last);
    await tester.pumpAndSettle();

    expect(find.text('M3'), findsOneWidget);

    // 再改默认 M2 → 手动选择不被覆盖。
    await settings.setDefaultManagerId('m2');
    await tester.pumpAndSettle();
    expect(find.text('M3'), findsOneWidget);
    expect(find.text('M2'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('defaultManagerId 为 null 时跟随第一个', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);
    final settings = await _loadedSettings({});
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    expect(find.text('M1'), findsOneWidget);
    expect(find.text('agent-a'), findsOneWidget);
    expect(find.text('M2'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('设置未加载完成前不固化选中', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);

    // 构造 settings 但不 load()：isLoaded=false。
    SharedPreferences.setMockInitialValues({'default_manager_id': 'm2'});
    final settings = AppSettingsProvider();
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();

    // 设置未就绪 → 不固化到第一个 M1。
    expect(find.text('M1'), findsNothing);
    expect(find.text('M2'), findsNothing);

    // 设置加载完成 → 选中默认 M2。
    await settings.load();
    await tester.pumpAndSettle();

    expect(find.text('M2'), findsOneWidget);
    expect(find.text('agent-b'), findsOneWidget);
    expect(find.text('M1'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('抽屉切换 manager', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);
    final settings = await _loadedSettings({}); // 默认 null → 跟随第一个 M1
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();
    expect(find.text('M1'), findsOneWidget);

    // 打开抽屉 → 点 M2 行切换。
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M2').last);
    await tester.pumpAndSettle();

    expect(find.text('M2'), findsOneWidget); // AppBar 标题已切换
    expect(find.text('agent-b'), findsOneWidget);
    expect(find.text('agent-a'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('抽屉里星标设默认并切换', (tester) async {
    final fake1 = FakeHttpSseTransport(agents: [_agentA]);
    final fake2 = FakeHttpSseTransport(agents: [_agentB]);
    final conn1 = _conn(id: 'm1', name: 'M1', fake: fake1);
    final conn2 = _conn(id: 'm2', name: 'M2', fake: fake2);
    final auth = AuthProvider(authService: FakeAuthService([conn1, conn2]));
    _wireListeners(auth, [conn1, conn2]);
    final settings = await _loadedSettings({});
    final pushed = <String>[];

    await tester.pumpWidget(
      _harness(auth: auth, settings: settings, pushed: pushed),
    );
    await tester.pumpAndSettle();
    expect(find.text('M1'), findsOneWidget);

    // 打开抽屉 → 点 M2 行的空心星标。
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    final m2Tile = find.widgetWithText(ListTile, 'M2');
    await tester.tap(
      find.descendant(of: m2Tile, matching: find.byIcon(Icons.star_border)),
    );
    await tester.pumpAndSettle();

    expect(settings.defaultManagerId, 'm2'); // 默认已设
    expect(find.text('M2'), findsOneWidget); // 已切到 M2
    expect(find.text('agent-b'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
