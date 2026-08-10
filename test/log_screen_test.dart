import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:tired_agent_app/generated/l10n/app_localizations_en.dart';
import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/models/manager_profile.dart';
import 'package:tired_agent_app/protocol/http_sse_transport.dart';
import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/screens/logs/log_screen.dart';
import 'package:tired_agent_app/services/auth_service.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';

/// fake transport：只重写 [fetchLogs]，记录最近一次收到的 level 参数。
class FakeHttpSseTransport extends HttpSseTransport {
  String? lastLevel;
  int calls = 0;

  @override
  Future<FetchLogsResult> fetchLogs(
    ServerRef ref, {
    String? agentId,
    int limit = 200,
    int? offset,
    String? level,
    String? q,
    int? since,
  }) async {
    lastLevel = level;
    calls++;
    return const FetchLogsResult(entries: []);
  }

  @override
  void dispose() {}
}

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

Widget _harness({required AuthProvider auth}) {
  return ChangeNotifierProvider.value(
    value: auth,
    child: MaterialApp(
      theme: ThemeData(extensions: const [AppColors.dark]),
      home: const LogScreen(profileId: 'p1', title: 'logs'),
    ),
  );
}

/// 打开级别筛选菜单并点选某项。
Future<void> _selectLevel(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.filter_alt_outlined));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is PopupMenuItem),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    AppStrings.init(AppLocalizationsEn('en'));
  });

  testWidgets('初始加载不传 level（全部）', (tester) async {
    final fake = FakeHttpSseTransport();
    final conn = _conn(fake: fake);
    final auth = AuthProvider(authService: FakeAuthService([conn]));

    await tester.pumpWidget(_harness(auth: auth));
    await tester.pumpAndSettle();

    expect(fake.calls, greaterThan(0));
    expect(fake.lastLevel, isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('选级别后传给 fetchLogs', (tester) async {
    final fake = FakeHttpSseTransport();
    final conn = _conn(fake: fake);
    final auth = AuthProvider(authService: FakeAuthService([conn]));

    await tester.pumpWidget(_harness(auth: auth));
    await tester.pumpAndSettle();

    await _selectLevel(tester, AppStrings.of.logsFilterError);
    expect(fake.lastLevel, LogLevel.error.name);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('选其它级别后选「全部」恢复 null（回归）', (tester) async {
    final fake = FakeHttpSseTransport();
    final conn = _conn(fake: fake);
    final auth = AuthProvider(authService: FakeAuthService([conn]));

    await tester.pumpWidget(_harness(auth: auth));
    await tester.pumpAndSettle();

    // 先选「Error」→ level 变为 error。
    await _selectLevel(tester, AppStrings.of.logsFilterError);
    expect(fake.lastLevel, LogLevel.error.name);

    // 再选「全部」→ 应恢复 null（回归：PopupMenuItem value 为 null 时不回调）。
    await _selectLevel(tester, AppStrings.of.logsFilterAll);
    expect(fake.lastLevel, isNull);

    await tester.pumpWidget(const SizedBox());
  });
}
