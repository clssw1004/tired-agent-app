import 'package:tired_agent_app/models/manager_connection.dart';
import 'package:tired_agent_app/protocol/types.dart';

/// Unified API service for log fetching.
///
/// Covers both the manager's own logs ([agentId] null) and a specific
/// agent's logs ([agentId] set, proxied through the manager). Auth is the
/// manager session token; [conn.ensureFreshSession] refreshes it silently
/// before every call.
class LogApiService {
  final ManagerConnection conn;

  LogApiService({required this.conn});

  /// Make sure the session token is fresh, then expose a usable [ServerRef].
  Future<ServerRef> _ensureRef() async {
    await conn.ensureFreshSession();
    return conn.managerRef;
  }

  Future<FetchLogsResult> fetchLogs({
    String? agentId,
    int limit = 200,
    int? offset,
    String? level,
    String? q,
  }) async {
    final ref = await _ensureRef();
    return conn.transport.fetchLogs(
      ref,
      agentId: agentId,
      limit: limit,
      offset: offset,
      level: level,
      q: q,
    );
  }
}
