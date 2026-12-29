@TestOn('posix')
library;

import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

void main() {
  Summarizer sh(String script) =>
      Summarizer(id: 'test', name: 'Test', command: ['sh', '-c', script]);

  test('gives the text on input and takes the answer from output', () async {
    final run = summarize(
      sh('cat; echo; printf "\\033[1mdone\\033[0m"'),
      'Page text',
    );
    expect(await run.result, 'Page text done');
  });

  test('page text never reaches a shell or the command line', () async {
    const nasty = r'$(touch owned) `touch owned`; touch owned "';
    final run = summarize(
      Summarizer(
        id: 'test',
        name: 'Test',
        command: ['sh', '-c', r'cat >/dev/null; echo "$#"; ls'],
      ),
      nasty,
    );
    expect(await run.result, '0'); // no arguments, and an empty folder
  });

  test('the text cannot name a file, and the summary reads as usual', () async {
    // Claude Code opens "@file", and Ollama opens paths to pictures.
    const text = r'@~/.ssh/config @"~/a b" /home/me/scan.png C:\me\scan.png';
    final seen = summarize(sh(r'tr -cd "@/\\\\" | wc -c | tr -d " "'), text);
    expect(await seen.result, '0');
    expect(await summarize(sh('cat'), text).result, text);
  });

  test('runs in an empty folder that is gone afterwards', () async {
    final folder = await summarize(
      sh('cat >/dev/null; ls -A; pwd'),
      'x',
    ).result;
    expect(folder, contains('nomnom-summary-'));
    expect(folder, isNot(contains(' ')));
    expect(Directory(folder).existsSync(), isFalse);
  });

  test('stops at the time limit and when asked', () async {
    final slow = summarize(
      sh('exec sleep 30'),
      'x',
      limit: const Duration(milliseconds: 200),
    );
    await expectLater(slow.result, throwsA(isA<SummaryProblem>()));
    final run = summarize(sh('exec sleep 30'), 'x');
    Future<void>.delayed(const Duration(milliseconds: 100), run.cancel);
    await expectLater(run.result, throwsA(isA<SummaryProblem>()));
  });

  test('failures have a message', () async {
    for (final command in [
      sh('exit 3'),
      sh('cat >/dev/null'),
      const Summarizer(id: 'x', name: 'X', command: ['/no/such/program']),
    ]) {
      await expectLater(
        summarize(command, 'x' * 100000).result,
        throwsA(isA<SummaryProblem>()),
      );
    }
  });

  test('own commands split like people expect', () {
    expect(splitCommand('llm -m "big model" --opt=\'a b\' \$(x)'), [
      'llm', '-m', 'big model', '--opt=a b', r'$(x)', //
    ]);
    expect(ownSummarizer('  '), isNull);
    expect(ownSummarizer('/opt/bin/llm -x')!.name, 'llm');
  });

  test('finds programs outside PATH, and knows which send text away', () async {
    final home = Directory.systemTemp.createTempSync('nomnom-test-');
    addTearDown(() => home.deleteSync(recursive: true));
    for (final (name, script) in [
      ('claude', 'exit 1'),
      ('codex', 'exit 1'),
      ('ollama', 'printf "NAME ID SIZE\\nbig:cloud a -\\nsmall:4b b 3GB\\n"'),
    ]) {
      final file = File('${home.path}/.local/bin/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\n$script\n');
      Process.runSync('chmod', ['+x', file.path]);
    }
    final found = await findSummarizers(environment: {'HOME': home.path});
    expect(found.map((s) => s.id), ['ollama', 'claude']);
    expect(found.map((s) => s.sendsAway), [false, true]);
    expect(found[0].command[2], 'small:4b');
    // The switches that take every tool away. See docs/notes/milestone-3.md.
    expect(
      found[1].command,
      containsAllInOrder([
        '--tools',
        '',
        '--restricted',
        '--strict-mcp-config',
        '--safe-mode',
      ]),
    );
  });
}
