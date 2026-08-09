/// Shared type definitions for tired-agent.
/// Dart mirror of `@tired-agent/protocol` TypeScript types.
library;

// ─── Enums ────────────────────────────────────────────────────────────

/// Lifecycle state of a PTY session on the server.
enum SessionStatus { starting, running, exited }

/// Session lifecycle mode.
enum SessionMode { process, persistent }

// ─── Core types ───────────────────────────────────────────────────────

/// Specifications for creating a new session.
class SessionSpec {
  final String cmd;
  final List<String>? args;
  final String? cwd;
  final Map<String, String>? env;
  final int? cols;
  final int? rows;
  final String? label;
  final SessionMode? mode;
  final Map<String, dynamic>? extra;

  const SessionSpec({
    required this.cmd,
    this.args,
    this.cwd,
    this.env,
    this.cols,
    this.rows,
    this.label,
    this.mode,
    this.extra,
  });

  Map<String, dynamic> toJson() => {
    'cmd': cmd,
    if (args != null && args!.isNotEmpty) 'args': args,
    if (cwd != null) 'cwd': cwd,
    if (env != null && env!.isNotEmpty) 'env': env,
    if (cols != null) 'cols': cols,
    if (rows != null) 'rows': rows,
    if (label != null) 'label': label,
    if (mode != null) 'mode': mode!.name,
    if (extra != null && extra!.isNotEmpty) 'extra': extra,
  };
}

/// Server-side metadata for a session.
class Session {
  final String id;
  final String cmd;
  final List<String> args;
  final String? cwd;
  final Map<String, String>? env;
  final SessionStatus status;
  final int? pid;
  final int? exitCode;
  final int createdAt;
  final int? exitedAt;
  final int byteOffset;
  final int cols;
  final int rows;
  final String? label;
  final SessionMode? mode;
  final String? claudeSessionId;
  final Map<String, dynamic>? extra;

  const Session({
    required this.id,
    required this.cmd,
    required this.args,
    this.cwd,
    this.env,
    required this.status,
    this.pid,
    this.exitCode,
    required this.createdAt,
    this.exitedAt,
    required this.byteOffset,
    required this.cols,
    required this.rows,
    this.label,
    this.mode,
    this.claudeSessionId,
    this.extra,
  });

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      id: json['id'] as String,
      cmd: json['cmd'] as String,
      args: (json['args'] as List<dynamic>?)?.cast<String>() ?? [],
      cwd: json['cwd'] as String?,
      env: (json['env'] as Map<String, dynamic>?)?.cast<String, String>(),
      status: _parseSessionStatus(json['status'] as String?),
      pid: json['pid'] as int?,
      exitCode: json['exitCode'] as int?,
      createdAt: (json['createdAt'] as num).toInt(),
      exitedAt: json['exitedAt'] as int?,
      byteOffset: (json['byteOffset'] as num).toInt(),
      cols: (json['cols'] as num?)?.toInt() ?? 80,
      rows: (json['rows'] as num?)?.toInt() ?? 24,
      label: json['label'] as String?,
      mode: json['mode'] != null
          ? SessionMode.values.byName(json['mode'] as String)
          : null,
      claudeSessionId: json['claudeSessionId'] as String?,
      extra: json['extra'] as Map<String, dynamic>?,
    );
  }

  static SessionStatus _parseSessionStatus(String? s) {
    return switch (s) {
      'starting' => SessionStatus.starting,
      'running' => SessionStatus.running,
      'exited' => SessionStatus.exited,
      _ => SessionStatus.exited,
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'cmd': cmd,
    'args': args,
    if (cwd != null) 'cwd': cwd,
    if (env != null) 'env': env,
    'status': status.name,
    if (pid != null) 'pid': pid,
    if (exitCode != null) 'exitCode': exitCode,
    'createdAt': createdAt,
    if (exitedAt != null) 'exitedAt': exitedAt,
    'byteOffset': byteOffset,
    'cols': cols,
    'rows': rows,
    if (label != null) 'label': label,
    if (mode != null) 'mode': mode!.name,
    if (claudeSessionId != null) 'claudeSessionId': claudeSessionId,
    if (extra != null && extra!.isNotEmpty) 'extra': extra,
  };
}

/// A reference to a server daemon.
class ServerRef {
  final String id;
  final String name;
  final String baseUrl;
  final String token;

  const ServerRef({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.token,
  });

  factory ServerRef.fromJson(Map<String, dynamic> json) => ServerRef(
    id: json['id'] as String,
    name: json['name'] as String,
    baseUrl: json['baseUrl'] as String,
    token: json['token'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'token': token,
  };
}

/// A chunk of PTY output bytes.
class OutputChunk {
  final int offset;
  final List<int> data;

  const OutputChunk({required this.offset, required this.data});
}

// ─── Directory types ──────────────────────────────────────────────────

class DirectoryEntry {
  final String name;
  final String path;
  const DirectoryEntry({required this.name, required this.path});

  factory DirectoryEntry.fromJson(Map<String, dynamic> json) => DirectoryEntry(
    name: json['name'] as String,
    path: json['path'] as String,
  );
}

class DirectoryListing {
  final String path;
  final String? parent;
  final List<DirectoryEntry> entries;
  const DirectoryListing({
    required this.path,
    this.parent,
    required this.entries,
  });

  factory DirectoryListing.fromJson(Map<String, dynamic> json) =>
      DirectoryListing(
        path: json['path'] as String,
        parent: json['parent'] as String?,
        entries: (json['entries'] as List<dynamic>)
            .map((e) => DirectoryEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class DirectoryFavorite {
  final String id;
  final String name;
  final String path;
  const DirectoryFavorite({
    required this.id,
    required this.name,
    required this.path,
  });

  factory DirectoryFavorite.fromJson(Map<String, dynamic> json) =>
      DirectoryFavorite(
        id: json['id'] as String,
        name: json['name'] as String,
        path: json['path'] as String,
      );
}

class RecentDirectory {
  final String path;
  final int lastUsedAt;
  const RecentDirectory({required this.path, required this.lastUsedAt});

  factory RecentDirectory.fromJson(Map<String, dynamic> json) =>
      RecentDirectory(
        path: json['path'] as String,
        lastUsedAt: (json['lastUsedAt'] as num).toInt(),
      );
}

class DirectoryShortcuts {
  final List<DirectoryFavorite> favorites;
  final List<RecentDirectory> recent;
  const DirectoryShortcuts({required this.favorites, required this.recent});

  factory DirectoryShortcuts.fromJson(Map<String, dynamic> json) =>
      DirectoryShortcuts(
        favorites: (json['favorites'] as List<dynamic>)
            .map((e) => DirectoryFavorite.fromJson(e as Map<String, dynamic>))
            .toList(),
        recent: (json['recent'] as List<dynamic>)
            .map((e) => RecentDirectory.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

// ─── I/O types ────────────────────────────────────────────────────────

class FetchOutputResult {
  final List<OutputChunkJson> chunks;
  final int upTo;
  final bool? truncated;
  final int? totalBytes;

  const FetchOutputResult({
    required this.chunks,
    required this.upTo,
    this.truncated,
    this.totalBytes,
  });

  factory FetchOutputResult.fromJson(Map<String, dynamic> json) =>
      FetchOutputResult(
        chunks: (json['chunks'] as List<dynamic>)
            .map((e) => OutputChunkJson.fromJson(e as Map<String, dynamic>))
            .toList(),
        upTo: (json['upTo'] as num).toInt(),
        truncated: json['truncated'] as bool?,
        totalBytes: json['totalBytes'] as int?,
      );
}

class OutputChunkJson {
  final int offset;
  final String data; // base64-encoded

  const OutputChunkJson({required this.offset, required this.data});

  factory OutputChunkJson.fromJson(Map<String, dynamic> json) =>
      OutputChunkJson(
        offset: (json['offset'] as num).toInt(),
        data: json['data'] as String,
      );
}

class InputRequest {
  final String data; // base64-encoded
  const InputRequest({required this.data});

  Map<String, dynamic> toJson() => {'data': data};
}

class ResizeRequest {
  final int cols;
  final int rows;
  const ResizeRequest({required this.cols, required this.rows});

  Map<String, dynamic> toJson() => {'cols': cols, 'rows': rows};
}

// ─── Log types ────────────────────────────────────────────────────────

/// pino log levels. [pino] is the numeric level the server assigns to each
/// entry; [label] is the uppercase short name.
enum LogLevel {
  trace(10, 'TRACE'),
  debug(20, 'DEBUG'),
  info(30, 'INFO'),
  warn(40, 'WARN'),
  error(50, 'ERROR'),
  fatal(60, 'FATAL');

  final int pino;
  final String label;
  const LogLevel(this.pino, this.label);

  /// Map a numeric pino level (10/20/30/40/50/60) to its enum, or null for
  /// unknown values.
  static LogLevel? fromNumeric(int? n) {
    if (n == null) return null;
    for (final l in LogLevel.values) {
      if (l.pino == n) return l;
    }
    return null;
  }
}

/// One structured log entry from the server's /logs endpoint. Typed fields
/// cover the common pino metadata; anything else is kept verbatim in
/// [unknown] so the UI can render arbitrary context fields.
class LogEntry {
  final int? time; // epoch ms
  final int? level; // pino 10-60
  final String? levelLabel; // "INFO"
  final String? timeStr; // "2026-08-08 10:00:00.123"
  final String? msg;
  final String? svc;
  final String? sessionId;
  final String? agentId;
  final String? cmd;
  final int? pid;
  final int? exitCode;
  final int? durationMs;
  final String? method;
  final String? url;
  final int? status;
  final String? ip;
  final Map<String, dynamic> unknown;

  const LogEntry({
    this.time,
    this.level,
    this.levelLabel,
    this.timeStr,
    this.msg,
    this.svc,
    this.sessionId,
    this.agentId,
    this.cmd,
    this.pid,
    this.exitCode,
    this.durationMs,
    this.method,
    this.url,
    this.status,
    this.ip,
    this.unknown = const {},
  });

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    // Start from a full copy; keys we consume as typed fields are removed so
    // [unknown] only carries the pino context fields the UI may render as
    // key=value chips (hostname, requestId, v, …).
    final unknown = Map<String, dynamic>.of(json);
    const consumed = [
      'time',
      'level',
      'levelLabel',
      'timeStr',
      'svc',
      'sessionId',
      'agentId',
      'cmd',
      'pid',
      'exitCode',
      'durationMs',
      'method',
      'url',
      'status',
      'ip',
    ];
    for (final k in consumed) {
      unknown.remove(k);
    }
    final rawMsg = json['msg'];
    if (rawMsg is String) unknown.remove('msg');

    return LogEntry(
      time: (json['time'] as num?)?.toInt(),
      level: (json['level'] as num?)?.toInt(),
      levelLabel: json['levelLabel'] as String?,
      timeStr: json['timeStr'] as String?,
      msg: rawMsg is String ? rawMsg : null,
      svc: json['svc'] as String?,
      sessionId: json['sessionId'] as String?,
      agentId: json['agentId'] as String?,
      cmd: json['cmd'] as String?,
      pid: (json['pid'] as num?)?.toInt(),
      exitCode: (json['exitCode'] as num?)?.toInt(),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      method: json['method'] as String?,
      url: json['url'] as String?,
      status: (json['status'] as num?)?.toInt(),
      ip: json['ip'] as String?,
      unknown: unknown,
    );
  }

  /// The level label shown in the UI: prefer the server-provided one, then
  /// derive from the numeric level, fall back to INFO.
  String get effectiveLevelLabel {
    if (levelLabel != null && levelLabel!.isNotEmpty) return levelLabel!;
    return LogLevel.fromNumeric(level)?.label ?? 'INFO';
  }

  LogLevel? get levelEnum => LogLevel.fromNumeric(level);

  int get effectiveTime => time ?? 0;
}

/// Paginated result of GET /logs — newest first.
class FetchLogsResult {
  final List<LogEntry> entries;
  final int? nextOffset; // null = no more entries
  final bool truncated;

  const FetchLogsResult({
    required this.entries,
    this.nextOffset,
    this.truncated = false,
  });

  factory FetchLogsResult.fromJson(Map<String, dynamic> json) =>
      FetchLogsResult(
        entries: (json['entries'] as List<dynamic>? ?? const [])
            .map((e) => LogEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        nextOffset: (json['nextOffset'] as num?)?.toInt(),
        truncated: json['truncated'] as bool? ?? false,
      );
}

// ─── SSE event types ──────────────────────────────────────────────────

sealed class StreamEvent {}

class OutputEvent extends StreamEvent {
  final int offset;
  final String data; // base64
  OutputEvent({required this.offset, required this.data});
}

class StateEvent extends StreamEvent {
  final Session session;
  StateEvent({required this.session});
}

class HeartbeatEvent extends StreamEvent {
  final int ts;
  HeartbeatEvent({required this.ts});
}

StreamEvent parseStreamEvent(String eventType, Map<String, dynamic> data) {
  return switch (eventType) {
    'state' => StateEvent(session: Session.fromJson(data)),
    'heartbeat' => HeartbeatEvent(ts: (data['ts'] as num?)?.toInt() ?? 0),
    _ => OutputEvent(
      offset: (data['offset'] as num?)?.toInt() ?? 0,
      data: (data['data'] as String?) ?? '',
    ),
  };
}

// ─── Auth types ───────────────────────────────────────────────────────

class LoginResponse {
  final String sessionToken;
  final String refreshToken;
  final int sessionExpiresIn;
  final int refreshExpiresIn;

  const LoginResponse({
    required this.sessionToken,
    required this.refreshToken,
    required this.sessionExpiresIn,
    required this.refreshExpiresIn,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> json) => LoginResponse(
    sessionToken: json['sessionToken'] as String,
    refreshToken: json['refreshToken'] as String,
    sessionExpiresIn: (json['sessionExpiresIn'] as num).toInt(),
    refreshExpiresIn: (json['refreshExpiresIn'] as num).toInt(),
  );
}

/// Operating system platform information for an agent.
class PlatformInfo {
  /// OS type: 'win32' | 'linux' | 'darwin'
  final String os;

  /// CPU architecture: 'x64' | 'arm64' | 'ia32'
  final String arch;

  /// OS version, e.g. '10.0.26200', '6.1.7601'
  final String release;

  const PlatformInfo({
    required this.os,
    required this.arch,
    required this.release,
  });

  factory PlatformInfo.fromJson(Map<String, dynamic> json) => PlatformInfo(
    os: json['os'] as String? ?? '',
    arch: json['arch'] as String? ?? '',
    release: json['release'] as String? ?? '',
  );
}

/// Agent status — derived from the server's active health polling.
///
/// Mirrors the server's DB `status` column.
///
/// - [AgentState.pending] — never polled yet (freshly registered).
/// - [AgentState.online] — last health poll succeeded.
/// - [AgentState.offline] — last health poll failed / timed out.
enum AgentState { pending, online, offline }

/// A registered agent backend behind a manager.
class AgentInfo {
  final String id;
  final String name;
  final String baseUrl;

  /// Whether the agent is enabled for session routing.
  final bool enabled;

  /// When this agent was registered (epoch ms).
  final int createdAt;

  /// Health polling-derived online state ([pending] / [online] / [offline]).
  final AgentState state;

  /// OS platform info (may be empty strings if not yet reported).
  final PlatformInfo? platform;

  const AgentInfo({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.enabled = true,
    this.createdAt = 0,
    this.state = AgentState.pending,
    this.platform,
  });

  factory AgentInfo.fromJson(Map<String, dynamic> json) {
    AgentState parseStatus(String? s) {
      switch (s) {
        case 'online':
          return AgentState.online;
        case 'offline':
          return AgentState.offline;
        default:
          return AgentState.pending;
      }
    }

    return AgentInfo(
      id: json['id'] as String,
      name: json['name'] as String,
      baseUrl: json['baseUrl'] as String,
      enabled: json['enabled'] as bool? ?? true,
      createdAt: json['createdAt'] as int? ?? 0,
      state: parseStatus(json['status'] as String?),
      platform: json['platform'] != null
          ? PlatformInfo.fromJson(json['platform'] as Map<String, dynamic>)
          : null,
    );
  }
}

// ─── Error response ───────────────────────────────────────────────────

class ErrorResponse {
  final String code;
  final String message;
  const ErrorResponse({required this.code, required this.message});

  factory ErrorResponse.fromJson(Map<String, dynamic> json) => ErrorResponse(
    code: json['code'] as String? ?? 'unknown',
    message: json['message'] as String? ?? '',
  );
}
