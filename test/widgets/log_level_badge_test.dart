import 'package:flutter_test/flutter_test.dart';

import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/screens/logs/log_level_badge.dart';
import 'package:tired_agent_app/theme.dart';

void main() {
  const c = AppColors.dark;

  test('logLevelColor maps each level to its semantic token', () {
    expect(logLevelColor(c, LogLevel.trace), c.textSecondary);
    expect(logLevelColor(c, LogLevel.debug), c.primary);
    expect(logLevelColor(c, LogLevel.info), c.success);
    expect(logLevelColor(c, LogLevel.warn), c.warning);
    expect(logLevelColor(c, LogLevel.error), c.danger);
    // Fatal intentionally reads heavier than error (secondary magenta).
    expect(logLevelColor(c, LogLevel.fatal), c.secondary);
  });

  test('logLevelColor falls back to neutral for null level', () {
    expect(logLevelColor(c, null), c.textSecondary);
  });
}
