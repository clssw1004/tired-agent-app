# 首页 Manager 切换器 — 底部抽屉 + 快捷设默认 设计

> 2026-08-10 设计。承接 `fix/home-default-manager-20260810`（92cd254）修复默认 manager 不生效之后的功能增强。

## 目标

把首页顶部 manager 切换器从 `PopupMenuButton` 升级为**底部弹出抽屉（bottom sheet）**，在同一个组件里既能切换当前 manager，也能**快捷设置默认 manager**（星标），让"设默认"不必再进设置页。四项目标经用户确认：

1. 形态：底部弹出抽屉
2. 默认交互：每行星标（实心=默认，点其他行星设默认，点当前默认星清除）
3. 设默认行为：**同时切换**到该 manager
4. 设置页现有「默认管理器」picker：**保留**

## 现状

- `server_list_screen.dart` 的 AppBar 标题是 `PopupMenuButton<String>`（`_buildSwitcher`）：manager 列表（✓ 标当前）+ 添加 + 删除；已 620+ 行，按 CLAUDE.md 300 行规范需外提。
- 设置页 `appearance_settings_screen.dart:_pickDefaultManager` 已有 `showModalBottomSheet` 的「默认管理器」picker（自动 + 全部 manager），本次保留不动。
- 默认管理器逻辑在 `AppSettingsProvider.defaultManagerId`/`setDefaultManagerId`；首页选中解析走 `_resolveSelected(auth, settings)`（92cd254 已统一），`_manual` 标志区分用户显式切换。

## 方案

### 1. 新增 `lib/screens/server/manager_switcher_sheet.dart`

独立组件（外提自 `server_list_screen.dart`，符合 300 行规范）：

```dart
/// 切换器抽屉返回的动作。
enum ManagerSwitcherAction { switchTo, setDefault, addManager, deleteManager }

/// 抽屉操作结果：action + 目标 managerId（setDefault 的 managerId 为 null 表示清除默认）。
class ManagerSwitcherResult {
  const ManagerSwitcherResult(this.action, {this.managerId});
  final ManagerSwitcherAction action;
  final String? managerId;
}

Future<ManagerSwitcherResult?> showManagerSwitcherSheet(
  BuildContext context, {
  required String? effectiveId,
});
```

`showManagerSwitcherSheet` 内 `showModalBottomSheet<ManagerSwitcherResult>`，样式照抄 `_pickDefaultManager`：
- `backgroundColor: c.surface`、`shape: RoundedRectangleBorder(borderRadius: vertical(top: 12))`、`SafeArea` 包裹
- 顶部 drag handle（`Icons.drag_handle`，textSecondary）——提供下滑关闭的可视暗示

内容（`context.watch<AuthProvider>` + `context.watch<AppSettingsProvider>` 反应式读）：

```
┌────────────────────────────────────┐
│ ⠿ drag handle                     │
│ 标题：ThemedText.title(managersTitle)│
│ ┌────────────────────────────────┐ │
│ │ ✓ Manager 1          ★        │ │  ← 当前选中 ✓ + 默认 ★
│ │   Manager 2            ☆      │ │  ← 点行切换 / 点 ☆ 设默认
│ │   Manager 3                   │ │
│ ├────────────────────────────────┤ │
│ │ ＋ 添加 Manager               │ │  ← primary
│ │ 🗑 删除当前 Manager            │ │  ← danger（effectiveId 非空时显示）
│ └────────────────────────────────┘ │
└────────────────────────────────────┘
```

每行结构（`ListTile`，`ValueKey(profile.id)`）：
- `leading`：当前选中时 `Icon(Icons.check, color: c.primary)`，否则 `SizedBox(width: 24)` 占位（避免布局抖动）
- `title`：`ThemedText.body(name, maxLines: 1, ellipsis)`
- `trailing`：星标 `IconButton`，tooltip + semantics
  - 该 manager 是默认 → `Icons.star`（filled，`c.primary`），语义「取消默认」
  - 否则 → `Icons.star_border`（outline，`c.textSecondary`），语义「设为默认」
  - `IconButton` 带 `padding`/`constraints` 保证 ≥48px 触达区（形状+颜色双编码，不靠颜色单独传达）
- `onTap`（整行）→ `Navigator.pop(ctx, ManagerSwitcherResult(switchTo, managerId: id))`
- 星标 `onPressed`：
  - 非默认行 → `Navigator.pop(ctx, ManagerSwitcherResult(setDefault, managerId: id))`
  - 当前默认行 → `Navigator.pop(ctx, ManagerSwitcherResult(setDefault))`（managerId 为 null = 清除）

操作区（`Divider` 分隔）：
- 「＋添加 Manager」→ `ManagerSwitcherResult(addManager)`，`Icons.add` + primary
- 「🗑删除当前 Manager」（`effectiveId != null` 时）→ `ManagerSwitcherResult(deleteManager)`，`Icons.delete_outline` + danger

行为：
- 行切换/星标/添加/删除**均关闭抽屉**后由 `ServerListScreen` 处理副作用（返回结果而非在 sheet 内执行，`_selectedId`/`_manual`/async 流程都归 Screen 管理）
- 列表 `ListView.builder`（manager 可多，惰性构建）
- 设默认时 `HapticFeedback.mediumImpact()`（确认反馈，不过度）

### 2. 修改 `lib/screens/server/server_list_screen.dart`

- AppBar 标题 `_buildSwitcher` 由 `PopupMenuButton` 改为 `InkWell`（保留原名字+`arrow_drop_down` 视觉 + tooltip），`onTap`：

```dart
Future<void> _openSwitcher(AuthProvider auth, String? effectiveId) async {
  final result = await showManagerSwitcherSheet(context, effectiveId: effectiveId);
  if (result == null || !mounted) return;
  await _handleSwitcherResult(auth, result);
}
```

- 新增 `_handleSwitcherResult`（副作用集中处理）：

```dart
Future<void> _handleSwitcherResult(AuthProvider auth, ManagerSwitcherResult r) async {
  switch (r.action) {
    case ManagerSwitcherAction.switchTo:
      _switchTo(auth, r.managerId!); // 现有：置 _manual=true
    case ManagerSwitcherAction.setDefault:
      final settings = context.read<AppSettingsProvider>();
      if (r.managerId == null) {
        await settings.setDefaultManagerId(null); // 清除 → 自动回落（build 内 _resolveSelected 处理）
      } else {
        await settings.setDefaultManagerId(r.managerId);
        _switchTo(auth, r.managerId); // Q3：设默认同时切换
      }
    case ManagerSwitcherAction.addManager:
      _showAddManager(auth); // 现有
    case ManagerSwitcherAction.deleteManager:
      _deleteCurrentManager(auth); // 现有
  }
}
```

- 删除旧 `_buildSwitcher` 的 `PopupMenuButton`/`_onMenuSelected` 与 `_kAddManagerMenu`/`_kDeleteManagerMenu` 常量（逻辑并入 `_handleSwitcherResult`）。

### 3. i18n（`lib/l10n/app_zh.arb` / `app_en.arb` 各加 2 条）

```
switcherSetDefault:   设为默认 / Set as default
switcherClearDefault: 取消默认 / Clear default
```

改完跑 `flutter gen-l10n`（`lib/generated/` 已 gitignore，本地生成即可）。

## 主题风格契合（ui-ux-pro-max 校验）

- **零新配色**：全走语义 token（`c.surface`/`c.primary`/`c.textSecondary`/`c.danger` + `AppSpacing` + `ThemedText`），neon/geek/material 三套主题 + 明暗自动适配
- 图标统一 Material 族（`check`/`star`/`star_border`/`add`/`delete_outline`/`arrow_drop_down`），不用 emoji，与现有切换器一致
- 交互：`ListTile` 自带 ripple 按压反馈；星标 `IconButton` ≥48px 触达区；行间 8dp 间距
- 无障碍：星标 tooltip + semantics label；✓/★ 用形状+颜色双编码
- 下滑关闭 + drag handle（原生 escape）

## 测试

### 新增 `test/manager_switcher_sheet_test.dart`

harness 复用 `test/server_list_screen_test.dart` 的 `FakeAuthService`/`FakeHttpSseTransport`/桩 GoRouter：
1. 打开抽屉：各行名称渲染、当前行 ✓、默认行 ★、非默认 ☆ 状态正确
2. 点行 → 返回 `switchTo(id)`；`_switchTo` 后标题切换
3. 点非默认行星 → 返回 `setDefault(id)`；设默认并切到该 manager
4. 点当前默认行星 → 返回 `setDefault(null)`（清除）
5. 「＋添加」/「🗑删除」返回正确 action
6. 空 connections（无 manager）→ 仅显示添加入口

### 扩展 `test/server_list_screen_test.dart`

- 从 AppBar 打开抽屉 → 点行切 manager → 标题变化
- 抽屉里设默认 → 首页即时切到新默认
- 已有 6 个默认 manager 用例继续全绿

## 验证

1. `flutter analyze` → 0 issues（3 条 pre-existing `terminal_keys.dart` 警告除外）
2. `flutter test` → 全绿（197 基线 + 新增用例）
3. `dart format --set-exit-if-changed` 合规
4. 手动 `flutter run`：打开抽屉切换/设默认/清除默认、三套主题下星标与 ✓ 配色正常、下滑关闭、设置页默认管理器 picker 仍可用

## 风险与注意

- sheet 模态期间 `context.watch` 使默认/选中实时同步；副作用集中在 `_handleSwitcherResult`，`_manual` 语义与 92cd254 一致（设默认同时切换 → `_manual=true`，后续默认变更不自动覆盖，属"显式选择"预期）
- `showModalBottomSheet` 的 `useSafeArea`/drag handle 是 Flutter 原生能力，无额外依赖
- 不触碰设置页 `_pickDefaultManager`（保留双入口，逻辑一致都走 `setDefaultManagerId`）
