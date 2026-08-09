import 'package:flutter_test/flutter_test.dart';

import 'package:tired_agent_app/protocol/types.dart';

void main() {
  group('LogLevel', () {
    test('fromNumeric maps pino levels to enums', () {
      expect(LogLevel.fromNumeric(10), LogLevel.trace);
      expect(LogLevel.fromNumeric(20), LogLevel.debug);
      expect(LogLevel.fromNumeric(30), LogLevel.info);
      expect(LogLevel.fromNumeric(40), LogLevel.warn);
      expect(LogLevel.fromNumeric(50), LogLevel.error);
      expect(LogLevel.fromNumeric(60), LogLevel.fatal);
    });

    test('fromNumeric returns null for unknown or null input', () {
      expect(LogLevel.fromNumeric(35), isNull);
      expect(LogLevel.fromNumeric(null), isNull);
    });
  });

  group('LogEntry.fromJson', () {
    test('parses all known typed fields', () {
      final entry = LogEntry.fromJson({
        'time': 1723000000000,
        'level': 50,
        'levelLabel': 'ERROR',
        'timeStr': '2026-08-08 10:00:00.123',
        'msg': 'boom',
        'svc': 'tired-agent-agent',
        'sessionId': 's1',
        'agentId': 'a1',
        'cmd': 'claude',
        'pid': 1234,
        'exitCode': 1,
        'durationMs': 42,
        'method': 'GET',
        'url': '/sessions',
        'status': 500,
        'ip': '::1',
      });

      expect(entry.time, 1723000000000);
      expect(entry.level, 50);
      expect(entry.levelLabel, 'ERROR');
      expect(entry.timeStr, '2026-08-08 10:00:00.123');
      expect(entry.msg, 'boom');
      expect(entry.svc, 'tired-agent-agent');
      expect(entry.sessionId, 's1');
      expect(entry.agentId, 'a1');
      expect(entry.cmd, 'claude');
      expect(entry.pid, 1234);
      expect(entry.exitCode, 1);
      expect(entry.durationMs, 42);
      expect(entry.method, 'GET');
      expect(entry.url, '/sessions');
      expect(entry.status, 500);
      expect(entry.ip, '::1');
    });

    test('unknown only carries non-metadata pino fields', () {
      final entry = LogEntry.fromJson({
        'time': 1723000000000,
        'level': 30,
        'msg': 'hello',
        'hostname': 'host-1',
        'v': 1,
        'requestId': 'req-9',
        'pid': 7,
      });

      expect(entry.unknown['hostname'], 'host-1');
      expect(entry.unknown['v'], 1);
      expect(entry.unknown['requestId'], 'req-9');
      // Consumed typed keys must not leak into unknown.
      expect(entry.unknown.containsKey('time'), isFalse);
      expect(entry.unknown.containsKey('level'), isFalse);
      expect(entry.unknown.containsKey('msg'), isFalse);
      expect(entry.unknown.containsKey('pid'), isFalse);
    });

    test('non-string msg is kept in unknown and typed msg is null', () {
      final entry = LogEntry.fromJson({
        'time': 1,
        'level': 40,
        'msg': {'nested': 'object'},
      });

      expect(entry.msg, isNull);
      expect(entry.unknown['msg'], {'nested': 'object'});
    });

    test('absent numeric fields are null; object msg stays in unknown', () {
      final entry = LogEntry.fromJson({
        'time': null,
        'level': null,
        'msg': {'nested': 'object'},
      });

      expect(entry.time, isNull);
      expect(entry.level, isNull);
      expect(entry.msg, isNull);
      expect(entry.unknown['msg'], {'nested': 'object'});
    });
  });

  group('LogEntry.effectiveLevelLabel', () {
    test('prefers server-provided levelLabel', () {
      final entry = LogEntry.fromJson({'levelLabel': 'WARN', 'level': 50});
      expect(entry.effectiveLevelLabel, 'WARN');
    });

    test('derives from numeric level when levelLabel missing', () {
      final entry = LogEntry.fromJson({'level': 40});
      expect(entry.effectiveLevelLabel, 'WARN');
      expect(entry.levelEnum, LogLevel.warn);
    });

    test('falls back to INFO when both are missing', () {
      final entry = LogEntry.fromJson({});
      expect(entry.effectiveLevelLabel, 'INFO');
      expect(entry.levelEnum, isNull);
    });
  });

  group('FetchLogsResult.fromJson', () {
    test('parses entries and nextOffset', () {
      final result = FetchLogsResult.fromJson({
        'entries': [
          {'time': 2, 'level': 30, 'msg': 'second'},
          {'time': 1, 'level': 40, 'msg': 'first'},
        ],
        'nextOffset': 200,
        'truncated': false,
      });

      expect(result.entries, hasLength(2));
      expect(result.entries.first.msg, 'second');
      expect(result.entries.last.levelEnum, LogLevel.warn);
      expect(result.nextOffset, 200);
      expect(result.truncated, isFalse);
    });

    test('nextOffset null means no more; truncated defaults false', () {
      final result = FetchLogsResult.fromJson({
        'entries': <dynamic>[],
        'nextOffset': null,
      });

      expect(result.entries, isEmpty);
      expect(result.nextOffset, isNull);
      expect(result.truncated, isFalse);
    });
  });
}
