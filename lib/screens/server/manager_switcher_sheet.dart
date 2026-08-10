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
