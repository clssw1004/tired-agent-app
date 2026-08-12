import 'package:flutter_test/flutter_test.dart';

import 'package:tired_agent_app/utils/session_command.dart';

void main() {
  group('isClaudeCommand', () {
    test('recognizes bare claude', () {
      expect(isClaudeCommand('claude'), isTrue);
    });

    test('recognizes claude.exe (Windows)', () {
      expect(isClaudeCommand('claude.exe'), isTrue);
    });

    test('recognizes path-prefixed claude', () {
      expect(isClaudeCommand('/usr/local/bin/claude'), isTrue);
      expect(isClaudeCommand(r'C:\Users\me\bin\claude.exe'), isTrue);
    });

    test('is case-insensitive', () {
      expect(isClaudeCommand('CLAUDE'), isTrue);
    });

    test('ignores inline args after the executable', () {
      expect(isClaudeCommand('claude --model opus'), isTrue);
    });

    test('rejects non-claude commands', () {
      expect(isClaudeCommand('bash'), isFalse);
      expect(isClaudeCommand('powershell.exe'), isFalse);
    });

    test('rejects empty command', () {
      expect(isClaudeCommand(''), isFalse);
      expect(isClaudeCommand('   '), isFalse);
    });
  });

  group('hasNameArg', () {
    test('detects split --name', () {
      expect(hasNameArg(['--name', 'foo']), isTrue);
    });

    test('detects --name=value form', () {
      expect(hasNameArg(['--name=foo']), isTrue);
    });

    test('returns false when no --name present', () {
      expect(hasNameArg([]), isFalse);
      expect(hasNameArg(['--permission-mode', 'auto']), isFalse);
    });
  });

  group('injectClaudeName', () {
    test('injects --name <label> for claude', () {
      expect(injectClaudeName('claude', [], 'my-label'), [
        '--name',
        'my-label',
      ]);
    });

    test('appends to existing args without disturbing them', () {
      expect(
        injectClaudeName('claude', ['--permission-mode', 'auto'], 'label-x'),
        ['--permission-mode', 'auto', '--name', 'label-x'],
      );
    });

    test('does not overwrite a user-specified --name', () {
      final args = ['--name', 'user-name'];
      expect(injectClaudeName('claude', args, 'label-x'), same(args));
    });

    test('does not duplicate a --name=value flag', () {
      final args = ['--name=user-name'];
      expect(injectClaudeName('claude', args, 'label-x'), same(args));
    });

    test('injects for claude.exe too', () {
      expect(injectClaudeName(r'C:\tools\claude.exe', [], 'label-x'), [
        '--name',
        'label-x',
      ]);
    });

    test('leaves non-claude commands untouched', () {
      expect(injectClaudeName('bash', ['-i'], 'label-x'), ['-i']);
      expect(injectClaudeName('powershell.exe', [], 'label-x'), isEmpty);
    });

    test('does not inject an empty label', () {
      expect(injectClaudeName('claude', [], ''), isEmpty);
      expect(injectClaudeName('claude', ['-i'], ''), ['-i']);
    });
  });
}
