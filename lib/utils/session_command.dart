/// Session launch-command helpers (claude label → `--name` injection).
library;

/// True when [cmd] resolves to the claude CLI: `claude` / `claude.exe`,
/// with or without a path prefix. Any later tokens (inline args) are ignored —
/// only the executable is inspected.
bool isClaudeCommand(String cmd) {
  final first = cmd.trim().split(RegExp(r'\s+')).firstOrNull;
  if (first == null || first.isEmpty) return false;
  final base = first.split(RegExp(r'[/\\]')).last.toLowerCase();
  return base == 'claude' || base == 'claude.exe';
}

/// True when [args] already carries a `--name` flag (`--name x` or `--name=x`).
bool hasNameArg(List<String> args) =>
    args.contains('--name') || args.any((a) => a.startsWith('--name='));

/// Append `--name <label>` to [args] when the launch command is the claude
/// CLI and no `--name` is already present; otherwise return [args] unchanged.
///
/// Mirrors the resume path (`server_sessions_screen._requestResume`) and the
/// agent server's `extra.claudeName` parsing (`_applyArgsToRecord`), so a
/// claude session created with a label carries that label into the process
/// as its name.
List<String> injectClaudeName(String cmd, List<String> args, String label) {
  if (label.isEmpty || !isClaudeCommand(cmd) || hasNameArg(args)) return args;
  return [...args, '--name', label];
}
