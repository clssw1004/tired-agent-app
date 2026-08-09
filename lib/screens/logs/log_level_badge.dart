import 'package:flutter/material.dart';

import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/widgets/common/themed_text.dart';

/// Map a log level to its semantic color in the current theme. Pure function
/// so tests can assert the mapping without pumping a widget tree.
Color logLevelColor(AppColors c, LogLevel? level) => switch (level) {
  // Neutral — trace is the noisiest, lowest-value tier.
  LogLevel.trace => c.textSecondary,
  LogLevel.debug => c.primary,
  LogLevel.info => c.success,
  LogLevel.warn => c.warning,
  LogLevel.error => c.danger,
  // Fatal reads heavier than error, so it borrows the secondary (magenta)
  // accent rather than reusing the danger red.
  LogLevel.fatal => c.secondary,
  null => c.textSecondary,
};

/// A small rounded chip showing a log entry's level (e.g. `[ERROR]`).
class LogLevelBadge extends StatelessWidget {
  final LogLevel? level;
  final String label;

  const LogLevelBadge({super.key, required this.level, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final color = logLevelColor(c, level);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.two,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(3),
      ),
      child: ThemedText.label(label, color: color),
    );
  }
}
