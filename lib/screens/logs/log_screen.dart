import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tired_agent_app/protocol/types.dart';
import 'package:tired_agent_app/providers/auth_provider.dart';
import 'package:tired_agent_app/services/log_api_service.dart';
import 'package:tired_agent_app/theme.dart';
import 'package:tired_agent_app/utils/app_strings.dart';
import 'package:tired_agent_app/widgets/common/themed_text.dart';

import 'log_level_badge.dart';

/// Log viewer for a manager ([agentId] null → `/api/v1/manager/logs`) or a
/// specific agent ([agentId] set → proxied through the manager). Newest
/// first with incremental paging, a level filter and a debounced keyword
/// search.
class LogScreen extends StatefulWidget {
  final String profileId;
  final String? agentId;
  final String? title;

  const LogScreen({
    super.key,
    required this.profileId,
    this.agentId,
    this.title,
  });

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  static const _pageSize = 200;
  static const _loadMoreThreshold = 400.0; // px remaining before list end

  /// 「全部级别」的哨兵值：PopupMenuItem 的 value 为 null 时被
  /// [PopupMenuButton] 当作取消处理，`onSelected` 不会回调。
  static const _kLevelAll = '__all__';

  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _debounce;

  List<LogEntry> _entries = [];
  int? _nextOffset;
  bool _initialLoading = true;
  bool _loadingMore = false;
  bool _truncated = false;
  String? _error;
  String _level = _kLevelAll; // __all__ = all levels
  String _query = '';
  int _requestSeq = 0; // guards against stale responses across reloads

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    // First-frame refresh: _load calls setState, which is illegal in initState.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── Data access ──────────────────────────────────────────────────

  LogApiService? get _api {
    final auth = context.read<AuthProvider>();
    final conn = auth.connectionFor(widget.profileId);
    if (conn == null || conn.profile.sessionToken == null) return null;
    return LogApiService(conn: conn);
  }

  String? get _agentName {
    final auth = context.read<AuthProvider>();
    final conn = auth.connectionFor(widget.profileId);
    return conn?.agents.where((a) => a.id == widget.agentId).firstOrNull?.name;
  }

  String get _effectiveTitle {
    if (widget.title != null && widget.title!.isNotEmpty) return widget.title!;
    final name = _agentName;
    if (name != null && name.isNotEmpty) return name;
    return widget.agentId == null
        ? AppStrings.of.logsManagerTitle
        : AppStrings.of.logsAgentTitle;
  }

  bool get _hasActiveFilters => _level != _kLevelAll || _query.isNotEmpty;

  // ── Loading ──────────────────────────────────────────────────────

  Future<void> _load({bool showSpinner = true}) async {
    final api = _api;
    if (api == null) return;
    final seq = ++_requestSeq;
    if (showSpinner && mounted) {
      setState(() {
        _initialLoading = true;
        _error = null;
      });
    }
    try {
      final result = await api.fetchLogs(
        agentId: widget.agentId,
        limit: _pageSize,
        level: _level == _kLevelAll ? null : _level,
        q: _query.isEmpty ? null : _query,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _entries = result.entries;
        // Guard against an empty-page loop: if the server returns no rows,
        // treat it as the end regardless of what nextOffset says.
        _nextOffset = result.entries.isEmpty ? null : result.nextOffset;
        _truncated = result.truncated;
        _error = null;
        _initialLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = e.toString();
        _initialLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final nextOffset = _nextOffset;
    if (nextOffset == null || _loadingMore || _initialLoading) return;
    final api = _api;
    if (api == null) return;
    _loadingMore = true;
    final seq = _requestSeq;
    try {
      final result = await api.fetchLogs(
        agentId: widget.agentId,
        limit: _pageSize,
        offset: nextOffset,
        level: _level == _kLevelAll ? null : _level,
        q: _query.isEmpty ? null : _query,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _entries = [..._entries, ...result.entries];
        _nextOffset = result.entries.isEmpty ? null : result.nextOffset;
        _truncated = _truncated || result.truncated;
      });
    } catch (_) {
      // Keep the loaded list; the next scroll attempt retries.
    } finally {
      _loadingMore = false;
    }
  }

  void _onScroll() {
    if (_scrollCtrl.position.extentAfter < _loadMoreThreshold) {
      _loadMore();
    }
  }

  Future<void> _onRefresh() => _load(showSpinner: false);

  // ── Filters ──────────────────────────────────────────────────────

  void _onLevelChanged(String level) {
    setState(() => _level = level);
    _load();
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() => _query = text.trim());
      _load();
    });
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _level = _kLevelAll;
      _query = '';
    });
    _load();
  }

  // ── Build ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: ThemedText.title(_effectiveTitle),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.filter_alt_outlined, color: c.textSecondary),
            tooltip: AppStrings.of.logsFilterAll,
            onSelected: _onLevelChanged,
            itemBuilder: (_) => _levelItems(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: _buildSearchBar(c),
        ),
      ),
      body: _buildBody(c),
    );
  }

  List<PopupMenuEntry<String>> _levelItems() {
    final entries = <(String, String)>[
      (_kLevelAll, AppStrings.of.logsFilterAll),
      (LogLevel.trace.name, AppStrings.of.logsFilterTrace),
      (LogLevel.debug.name, AppStrings.of.logsFilterDebug),
      (LogLevel.info.name, AppStrings.of.logsFilterInfo),
      (LogLevel.warn.name, AppStrings.of.logsFilterWarn),
      (LogLevel.error.name, AppStrings.of.logsFilterError),
      (LogLevel.fatal.name, AppStrings.of.logsFilterFatal),
    ];
    return [
      for (final (value, label) in entries)
        PopupMenuItem<String>(
          value: value,
          height: 44,
          child: Row(
            children: [
              if (_level == value)
                Icon(Icons.check, size: 18, color: context.appColors.primary)
              else
                const SizedBox(width: 18),
              const SizedBox(width: AppSpacing.two),
              Expanded(child: ThemedText.body(label)),
            ],
          ),
        ),
    ];
  }

  Widget _buildSearchBar(AppColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.three,
        AppSpacing.two,
        AppSpacing.three,
        AppSpacing.two,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            style: TextStyle(color: c.text, fontSize: 14),
            decoration: InputDecoration(
              hintText: AppStrings.of.logsSearchHint,
              hintStyle: TextStyle(color: c.textSecondary, fontSize: 14),
              prefixIcon: Icon(Icons.search, size: 18, color: c.textSecondary),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchCtrl,
                builder: (_, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        icon: Icon(
                          Icons.close,
                          size: 18,
                          color: c.textSecondary,
                        ),
                        onPressed: _clearFilters,
                      ),
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpacing.two),
                borderSide: BorderSide(color: c.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSpacing.two),
                borderSide: BorderSide(color: c.primary),
              ),
            ),
          ),
          const SizedBox(height: 4),
          ThemedText.small(
            AppStrings.of.logsSearchHelper,
            color: c.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppColors c) {
    final auth = context.read<AuthProvider>();
    final conn = auth.connectionFor(widget.profileId);
    if (conn == null) {
      return Center(
        child: ThemedText.small(
          widget.agentId == null
              ? AppStrings.of.logsManagerNotFound
              : AppStrings.of.logsAgentNotFound,
          color: c.textSecondary,
        ),
      );
    }
    if (conn.profile.sessionToken == null) {
      return Center(
        child: ThemedText.small(
          AppStrings.of.logsNotConnected,
          color: c.textSecondary,
        ),
      );
    }
    return Column(
      children: [
        if (_error != null) _buildErrorBanner(c),
        _buildCountRow(c),
        Expanded(child: _buildList(c)),
      ],
    );
  }

  Widget _buildErrorBanner(AppColors c) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.three,
        vertical: AppSpacing.one,
      ),
      padding: const EdgeInsets.all(AppSpacing.two),
      decoration: BoxDecoration(
        color: c.danger.withAlpha(20),
        borderRadius: BorderRadius.circular(AppSpacing.two),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: c.danger),
          const SizedBox(width: AppSpacing.two),
          Expanded(
            child: ThemedText.small(_error!, color: c.danger, maxLines: 3),
          ),
          TextButton(
            onPressed: () => _load(),
            child: Text(AppStrings.of.agentRetry),
          ),
        ],
      ),
    );
  }

  Widget _buildCountRow(AppColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.three,
        AppSpacing.two,
        AppSpacing.three,
        0,
      ),
      child: Row(
        children: [
          ThemedText.label(
            AppStrings.of.logsCount(_entries.length),
            color: c.textSecondary,
          ),
          if (_truncated) ...[
            const Spacer(),
            Icon(Icons.warning_amber_rounded, size: 14, color: c.warning),
            const SizedBox(width: 4),
            ThemedText.small(AppStrings.of.logsTruncated, color: c.warning),
          ],
        ],
      ),
    );
  }

  Widget _buildList(AppColors c) {
    if (_initialLoading && _entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: AppSpacing.two),
            ThemedText.small(AppStrings.of.logsLoading, color: c.textSecondary),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: _entries.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [_buildEmpty(c)],
            )
          : ListView.builder(
              controller: _scrollCtrl,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.two,
                AppSpacing.two,
                AppSpacing.two,
                AppSpacing.four,
              ),
              itemCount: _entries.length + 1,
              itemBuilder: (_, index) {
                if (index >= _entries.length) return _buildFooter(c);
                return _buildItem(c, _entries[index]);
              },
            ),
    );
  }

  Widget _buildEmpty(AppColors c) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.four),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.article_outlined, size: 56, color: c.textSecondary),
            const SizedBox(height: AppSpacing.three),
            ThemedText.title(AppStrings.of.logsEmpty, color: c.textSecondary),
            if (_hasActiveFilters) ...[
              const SizedBox(height: AppSpacing.two),
              TextButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text(AppStrings.of.logsClearFilters),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(AppColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.three),
      child: Center(
        child: _loadingMore
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : _nextOffset == null
            ? ThemedText.small(AppStrings.of.logsNoMore, color: c.textSecondary)
            : const SizedBox(height: 20),
      ),
    );
  }

  // ── List item ────────────────────────────────────────────────────

  Widget _buildItem(AppColors c, LogEntry e) {
    final contextChips = <String>[
      if (e.sessionId != null) 'session=${_truncate(e.sessionId!, 12)}',
      if (e.cmd != null) 'cmd=${e.cmd}',
      if (e.pid != null) 'pid=${e.pid}',
      if (e.exitCode != null) 'exit=${e.exitCode}',
      if (e.durationMs != null) 'dur=${e.durationMs}ms',
      if (e.method != null && e.url != null)
        '${e.method} ${e.url}${e.status != null ? ' ${e.status}' : ''}',
      if (e.ip != null) 'ip=${e.ip}',
    ];
    final unknownChips = [
      for (final entry in e.unknown.entries)
        '${entry.key}=${_compactValue(entry.value)}',
    ];

    return Container(
      key: ValueKey('${e.effectiveTime}-${e.msg ?? ''}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.two,
        vertical: AppSpacing.two,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border.withAlpha(60))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LogLevelBadge(level: e.levelEnum, label: e.effectiveLevelLabel),
              const SizedBox(width: AppSpacing.two),
              Expanded(
                child: ThemedText.mono(
                  e.timeStr ?? _formatTime(e),
                  color: c.textSecondary,
                  fontSize: 11,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (e.svc != null)
                ThemedText.small(
                  e.svc!,
                  color: c.purple,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          if (e.msg != null) ...[
            const SizedBox(height: 4),
            ThemedText.body(
              e.msg!,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (contextChips.isNotEmpty) ...[
            const SizedBox(height: 4),
            _buildChips(c, contextChips),
          ],
          if (unknownChips.isNotEmpty) ...[
            const SizedBox(height: 4),
            _buildChips(c, unknownChips, muted: true),
          ],
        ],
      ),
    );
  }

  Widget _buildChips(AppColors c, List<String> chips, {bool muted = false}) {
    final color = muted ? c.textSecondary : c.textCode;
    return Wrap(
      spacing: AppSpacing.one,
      runSpacing: 4,
      children: [
        for (final chip in chips)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.two,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: c.surfaceAlt.withAlpha(80),
              borderRadius: BorderRadius.circular(AppSpacing.one),
            ),
            child: ThemedText.code(chip, color: color),
          ),
      ],
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────

  static String _truncate(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max)}…';

  static String _compactValue(dynamic v) {
    if (v is String) return _truncate(v, 40);
    if (v is num || v is bool) return v.toString();
    final encoded = jsonEncode(v);
    return encoded.length <= 40 ? encoded : '${encoded.substring(0, 40)}…';
  }

  static String _formatTime(LogEntry e) {
    if (e.time == null) return '';
    return DateTime.fromMillisecondsSinceEpoch(
      e.time!,
    ).toIso8601String().replaceFirst('T', ' ');
  }
}
