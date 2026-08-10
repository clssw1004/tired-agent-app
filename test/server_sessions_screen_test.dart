import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tired_agent_app/generated/l10n/app_localizations_en.dart';
import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/models/manager_profile.dart';
import 'package:tired_agent_app/protocol/http_sse_transport.dart';
import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/providers/pinned_session_provider.dart';
import 'package:tired_agent_app/screens/session/server_sessions_screen.dart';
import 'package:tired_agent_app/services/auth_service.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';

final _running = Session(
  id: 'run1',
  cmd: 'bash',
  args: [],
  status: SessionStatus.running,
  createdAt: 1000,
  byteOffset: 0,
  cols: 80,
  rows: 24,
  label: 's-running',
);
final _exited = Session(
  id: 'ext1',
  cmd: 'bash',
  args: [],
  status: SessionStatus.exited,
  createdAt: 500,
  exitedAt: 600,
  byteOffset: 0,
  cols: 80,
  rows: 24,
  label: 's-exited',
);

/// 只重写首页用到的 transport 调用，不触发真实网络。
class FakeHttpSseTransport extends HttpSseTransport {
  FakeHttpSseTransport({List<Session>? sessions})
    : sessions = sessions ?? [],
      super();

  List<Session> sessions;

  @override
  Future<List<Session>> listSessions(ServerRef ref, {String? agentId}) async =>
      List.of(sessions);

  @override
  void dispose() {}
}

/// 可注入的 [AuthService]：connections / connectionFor 来自固定 conns 列表。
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

/// 构造已注入 fake transport 的 [ManagerConnection]，token 新鲜。
ManagerConnection _conn({required FakeHttpSseTransport fake}) {
  final profile = ManagerProfile(
    id: 'p1',
    name: 'M1',
    baseUrl: 'http://m1',
    refreshToken: 'rt',
    sessionToken: 'tok',
    sessionExpiresAtMs: DateTime.now().millisecondsSinceEpoch + 600000,
  );
  final conn = ManagerConnection(profile: profile, transport: fake);
  conn.status = ConnectionStatus.connected;
  return conn;
}

Widget _harness({
  required AuthProvider auth,
  required PinnedSessionProvider pins,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: pins),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [AppColors.dark]),
      home: const ServerSessionsScreen(profileId: 'p1', agentId: 'ag1'),
    ),
  );
}

/// 打开状态筛选菜单并点选某项（仅匹配菜单项内的文本，避免撞上卡片状态徽标）。
Future<void> _selectFilter(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.filter_list));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      // PopupMenuItem<SessionStatus?> 是私有类型，用 is 匹配任意泛型参数。
      of: find.byWidgetPredicate((w) => w is PopupMenuItem),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpScreen(WidgetTester tester) async {
  final fake = FakeHttpSseTransport(sessions: [_running, _exited]);
  final conn = _conn(fake: fake);
  final auth = AuthProvider(authService: FakeAuthService([conn]));
  final pins = PinnedSessionProvider();
  await tester.pumpWidget(_harness(auth: auth, pins: pins));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    AppStrings.init(AppLocalizationsEn('en'));
  });

  testWidgets('初始无筛选时显示全部 session', (tester) async {
    await _pumpScreen(tester);

    expect(find.text('s-running'), findsOneWidget);
    expect(find.text('s-exited'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('选「运行中」只显示 running', (tester) async {
    await _pumpScreen(tester);

    await _selectFilter(tester, AppStrings.of.sessionsFilterRunning);

    expect(find.text('s-running'), findsOneWidget);
    expect(find.text('s-exited'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('选「已退出」只显示 exited', (tester) async {
    await _pumpScreen(tester);

    await _selectFilter(tester, AppStrings.of.sessionsFilterExited);

    expect(find.text('s-running'), findsNothing);
    expect(find.text('s-exited'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('选其它条件后选「全部」恢复显示全部', (tester) async {
    await _pumpScreen(tester);

    // 先选「运行中」→ 只剩 running。
    await _selectFilter(tester, AppStrings.of.sessionsFilterRunning);
    expect(find.text('s-exited'), findsNothing);

    // 再选「全部」→ 应恢复全部（回归：PopupMenuItem value 为 null 时不回调）。
    await _selectFilter(tester, AppStrings.of.sessionsFilterAll);

    expect(find.text('s-running'), findsOneWidget);
    expect(find.text('s-exited'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
