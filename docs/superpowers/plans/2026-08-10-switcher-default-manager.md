# 首页 Manager 切换器 — 底部抽屉 + 快捷设默认 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把首页顶部 manager 切换器从 PopupMenuButton 改为底部抽屉（bottom sheet），同一组件内可切换当前 manager + 星标快捷设默认 manager。

**Architecture:** 新增独立的 `manager_switcher_sheet.dart`（`showManagerSwitcherSheet` + `ManagerSwitcherResult` 结果类型），返回操作意图；`server_list_screen.dart` 的 AppBar 标题改为 `InkWell` 触发抽屉，副作用集中在 `_handleSwitcherResult` 处理（复用现有 `_switchTo`/`_showAddManager`/`_deleteCurrentManager`）。`defaultManagerId` 由 `AppSettingsProvider` 反应式读取。

**Tech Stack:** Flutter / go_router / provider / shared_preferences

## Global Constraints

- 分支：`fix/home-default-manager-20260810`（当前分支，承接 92cd254 的默认 manager 修复）
- 主题：**零新配色**，全走语义 token（`context.appColors` 的 `surface/primary/textSecondary/danger` + `AppSpacing` + `ThemedText`），三套主题 neon/geek/material 自动适配
- 图标：Material 族（`check`/`star`/`star_border`/`add`/`delete_outline`/`arrow_drop_down`），不用 emoji
- 无障碍：星标 `IconButton` ≥48px 触达区 + tooltip + semantics；✓/★ 形状+颜色双编码
- 文件命名 snake_case；测试与被测文件同名 `_test.dart`
- 改 `.arb` 后必须本机跑 `flutter gen-l10n`（`lib/generated/` 已 gitignore，不入库）
- 现有测试基线：197 全绿；analyze 仅 3 条 pre-existing `terminal_keys.dart` 警告
- 设默认同时切换走 `_switchTo` → `_manual=true`（92cd254 语义：显式选择不被后续默认变更覆盖）

---

### Task 1: i18n 文案 + gen-l10n

**Files:**
- Modify: `lib/l10n/app_zh.arb`
- Modify: `lib/l10n/app_en.arb`

**Interfaces:**
- Produces: `AppStrings.of.switcherSetDefault`（设为默认）/`AppStrings.of.switcherClearDefault`（取消默认），供 Task 2 的星标 tooltip/semantics 使用。

- [ ] **Step 1: 在两个 ARB 各加 2 条 key**

在 `lib/l10n/app_zh.arb`（`defaultManagerAuto` 附近）加：
```json
  "switcherSetDefault": "设为默认",
  "switcherClearDefault": "取消默认",
```
在 `lib/l10n/app_en.arb` 加：
```json
  "switcherSetDefault": "Set as default",
  "switcherClearDefault": "Clear default",
```

- [ ] **Step 2: 重新生成 l10n**

Run: `flutter gen-l10n`
Expected: 无报错，`lib/generated/l10n/app_localizations.dart` 出现 `String get switcherSetDefault;` / `String get switcherClearDefault;`

- [ ] **Step 3: 验证**

Run: `grep -n "switcherSetDefault" lib/generated/l10n/app_localizations.dart lib/generated/l10n/app_localizations_en.dart lib/generated/l10n/app_localizations_zh.dart`
Expected: 三处各命中

- [ ] **Step 4: Commit**

```bash
git add lib/l10n/app_zh.arb lib/l10n/app_en.arb
git commit -m "feat: 切换器抽屉 i18n — 设为默认/取消默认文案（zh/en）"
```

---

### Task 2: 新增 manager_switcher_sheet.dart（组件 + 测试）

**Files:**
- Create: `lib/screens/server/manager_switcher_sheet.dart`
- Create: `test/manager_switcher_sheet_test.dart`

**Interfaces:**
- Consumes: `AuthProvider.connections`、`AppSettingsProvider.defaultManagerId`、`AppStrings.of.managersTitle/managersAdd/managersRemove/switcherSetDefault/switcherClearDefault`
- Produces（Task 3 依赖）:
  - `enum ManagerSwitcherAction { switchTo, setDefault, addManager, deleteManager }`
  - `class ManagerSwitcherResult { const ManagerSwitcherResult(this.action, {this.managerId}); final ManagerSwitcherAction action; final String? managerId; }`
  - `Future<ManagerSwitcherResult?> showManagerSwitcherSheet(BuildContext context, {required String? effectiveId})`

- [ ] **Step 1: 写测试文件 `test/manager_switcher_sheet_test.dart`**

```dart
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
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/manager_switcher_sheet_test.dart`
Expected: FAIL — import 失败（`manager_switcher_sheet.dart` 不存在）

- [ ] **Step 3: 实现 `lib/screens/server/manager_switcher_sheet.dart`**

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/providers/app_settings_provider.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';
import 'package:tired_agent_app/widgets/common/themed_text.dart';

/// 切换器抽屉返回的动作。
enum ManagerSwitcherAction { switchTo, setDefault, addManager, deleteManager }

/// 抽屉操作结果：action + 目标 managerId。
///
/// [managerId] 仅 [switchTo] / [setDefault] 使用；[setDefault] 的 managerId
/// 为 null 表示「清除默认」（恢复自动跟随第一个）。
class ManagerSwitcherResult {
  const ManagerSwitcherResult(this.action, {this.managerId});

  final ManagerSwitcherAction action;
  final String? managerId;
}

/// 打开首页 manager 切换器底部抽屉。
///
/// [effectiveId] 为当前展示的 manager（用于标 ✓）；默认 manager 由
/// `AppSettingsProvider.defaultManagerId` 反应式读取（用于标星）。
/// 返回用户在抽屉里的操作结果；点外部 / 下滑关闭返回 null。
Future<ManagerSwitcherResult?> showManagerSwitcherSheet(
  BuildContext context, {
  required String? effectiveId,
}) {
  final c = context.appColors;
  return showModalBottomSheet<ManagerSwitcherResult>(
    context: context,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (_) => ManagerSwitcherSheet(effectiveId: effectiveId),
  );
}

/// 切换器抽屉内容：manager 列表（✓ 当前 + ★ 默认）+ 添加 / 删除。
class ManagerSwitcherSheet extends StatelessWidget {
  const ManagerSwitcherSheet({super.key, required this.effectiveId});

  final String? effectiveId;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final settings = context.watch<AppSettingsProvider>();
    final c = context.appColors;
    final defaultId = settings.defaultManagerId;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: AppSpacing.two),
          Icon(Icons.drag_handle, size: 20, color: c.textSecondary),
          const SizedBox(height: AppSpacing.two),
          ThemedText.title(AppStrings.of.managersTitle, color: c.text),
          const SizedBox(height: AppSpacing.two),
          if (auth.connections.isNotEmpty) ...[
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: auth.connections.length,
                itemBuilder: (context, index) => _buildManagerRow(
                  context,
                  auth.connections[index],
                  defaultId,
                ),
              ),
            ),
            Divider(height: 1, color: c.border),
          ],
          _buildAddRow(context),
          if (effectiveId != null) _buildDeleteRow(context),
          const SizedBox(height: AppSpacing.two),
        ],
      ),
    );
  }

  Widget _buildManagerRow(
    BuildContext context,
    ManagerConnection conn,
    String? defaultId,
  ) {
    final c = context.appColors;
    final selected = conn.profile.id == effectiveId;
    final isDefault = conn.profile.id == defaultId;
    return ListTile(
      key: ValueKey(conn.profile.id),
      dense: true,
      leading: selected
          ? Icon(Icons.check, size: 18, color: c.primary)
          : const SizedBox(width: 18),
      title: ThemedText.body(
        conn.profile.name,
        color: c.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        icon: Icon(
          isDefault ? Icons.star : Icons.star_border,
          size: 20,
          color: isDefault ? c.primary : c.textSecondary,
        ),
        tooltip: isDefault
            ? AppStrings.of.switcherClearDefault
            : AppStrings.of.switcherSetDefault,
        onPressed: () {
          HapticFeedback.mediumImpact();
          Navigator.of(context).pop(
            ManagerSwitcherResult(
              ManagerSwitcherAction.setDefault,
              managerId: isDefault ? null : conn.profile.id,
            ),
          );
        },
      ),
      onTap: () {
        Navigator.of(context).pop(
          ManagerSwitcherResult(
            ManagerSwitcherAction.switchTo,
            managerId: conn.profile.id,
          ),
        );
      },
    );
  }

  Widget _buildAddRow(BuildContext context) {
    final c = context.appColors;
    return ListTile(
      dense: true,
      leading: Icon(Icons.add, size: 18, color: c.primary),
      title: ThemedText.body(AppStrings.of.managersAdd, color: c.primary),
      onTap: () => Navigator.of(
        context,
      ).pop(const ManagerSwitcherResult(ManagerSwitcherAction.addManager)),
    );
  }

  Widget _buildDeleteRow(BuildContext context) {
    final c = context.appColors;
    return ListTile(
      dense: true,
      leading: Icon(Icons.delete_outline, size: 18, color: c.danger),
      title: ThemedText.body(AppStrings.of.managersRemove, color: c.danger),
      onTap: () => Navigator.of(
        context,
      ).pop(const ManagerSwitcherResult(ManagerSwitcherAction.deleteManager)),
    );
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/manager_switcher_sheet_test.dart`
Expected: PASS（6 个用例）

- [ ] **Step 5: Commit**

```bash
git add lib/screens/server/manager_switcher_sheet.dart test/manager_switcher_sheet_test.dart
git commit -m "feat: 首页切换器底部抽屉组件 — 切换 manager + 星标快捷设默认"
```

---

### Task 3: 改造 server_list_screen.dart（AppBar 触发 + 结果分发）

**Files:**
- Modify: `lib/screens/server/server_list_screen.dart`
- Modify: `test/server_list_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 的 `showManagerSwitcherSheet` / `ManagerSwitcherResult` / `ManagerSwitcherAction`
- Produces: 首页 AppBar 标题变为抽屉入口；移除 `_kAddManagerMenu`/`_kDeleteManagerMenu`/`_onMenuSelected`；新增 `_openSwitcher`/`_handleSwitcherResult`

- [ ] **Step 1: 先改测试——更新旧「手动切换」用例 + 新增抽屉集成用例**

在 `test/server_list_screen_test.dart`：

(1) 把第 302 行附近「手动切换后不被默认 manager 覆盖」用例里的打开方式改为点下箭头：

```dart
    // 切换器手动选 M3。
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M3').last);
    await tester.pumpAndSettle();
```

(2) 在文件末尾追加两个集成用例：

```dart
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
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/server_list_screen_test.dart`
Expected: FAIL — 「手动切换」用例找不到 `PopupMenuButton`；新增用例 import 找不到 `arrow_drop_down` 抽屉交互（`_buildSwitcher` 仍是 PopupMenuButton）

- [ ] **Step 3: 改造 `lib/screens/server/server_list_screen.dart`**

(1) 加 import：
```dart
import 'package:tired_agent_app/screens/server/manager_switcher_sheet.dart';
```

(2) 删除两个菜单常量：
```dart
  static const _kAddManagerMenu = '__add_manager__';
  static const _kDeleteManagerMenu = '__delete_manager__';
```

(3) 把 `_buildSwitcher` 的 `PopupMenuButton` 整体替换为 `Tooltip + InkWell`（保留名字 + 下箭头 + tooltip 语义）：

```dart
  Widget _buildSwitcher(
    AuthProvider auth,
    String? effectiveId,
    ManagerConnection? current,
  ) {
    final c = context.appColors;
    return Tooltip(
      message: AppStrings.of.managersTitle,
      child: InkWell(
        onTap: () => _openSwitcher(auth, effectiveId),
        borderRadius: BorderRadius.circular(AppSpacing.two),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.two,
            vertical: AppSpacing.one,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ThemedText.title(
                  current?.profile.name ?? AppStrings.of.managersTitle,
                  color: c.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_drop_down, size: 20, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
```

(4) 把 `_onMenuSelected` 替换为两个方法：

```dart
  Future<void> _openSwitcher(AuthProvider auth, String? effectiveId) async {
    final result = await showManagerSwitcherSheet(
      context,
      effectiveId: effectiveId,
    );
    if (result == null || !mounted) return;
    await _handleSwitcherResult(auth, result);
  }

  Future<void> _handleSwitcherResult(
    AuthProvider auth,
    ManagerSwitcherResult result,
  ) async {
    switch (result.action) {
      case ManagerSwitcherAction.switchTo:
        _switchTo(auth, result.managerId!);
      case ManagerSwitcherAction.setDefault:
        final settings = context.read<AppSettingsProvider>();
        if (result.managerId == null) {
          await settings.setDefaultManagerId(null); // 清除默认 → 自动回落
        } else {
          await settings.setDefaultManagerId(result.managerId);
          _switchTo(auth, result.managerId); // 设默认同时切换
        }
      case ManagerSwitcherAction.addManager:
        _showAddManager(auth);
      case ManagerSwitcherAction.deleteManager:
        _deleteCurrentManager(auth);
    }
  }
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/server_list_screen_test.dart`
Expected: PASS（原有 6 个 + 新增 2 个集成用例）

- [ ] **Step 5: Commit**

```bash
git add lib/screens/server/server_list_screen.dart test/server_list_screen_test.dart
git commit -m "feat: 首页切换器改为底部抽屉 — AppBar InkWell + 结果分发（切换/设默认/添加/删除）"
```

---

### Task 4: 全量验证

**Files:** 无（只跑命令）

- [ ] **Step 1: analyze**

Run: `flutter analyze`
Expected: 0 issues（仅 3 条 pre-existing `terminal_keys.dart` 警告）

- [ ] **Step 2: 全量测试**

Run: `flutter test`
Expected: 197 基线 + 新增（sheet 6 + 集成 2）= 205 全绿

- [ ] **Step 3: format**

Run: `dart format --set-exit-if-changed lib/ test/`
Expected: 0 变更（若报变更则 `dart format lib/ test/` 后重跑）

- [ ] **Step 4: Commit 收尾**

若 format 有变更，追加提交；确认工作区干净。

---

## 自检（对照 spec）

- [x] 底部抽屉形态 → Task 2 `showModalBottomSheet`
- [x] 每行星标 → Task 2 `_buildManagerRow`（star/star_border + tooltip）
- [x] 设默认同时切换 → Task 3 `_handleSwitcherResult` setDefault 分支调 `_switchTo`
- [x] 设置页 picker 保留 → 不触碰 `appearance_settings_screen.dart`
- [x] 主题零新配色 → 全 `context.appColors` + `AppSpacing` + `ThemedText`
- [x] 无障碍（44px + tooltip + semantics）→ `IconButton` + `tooltip`
- [x] 测试 → Task 2 sheet 6 用例 + Task 3 集成 2 用例 + 更新旧切换器用例
