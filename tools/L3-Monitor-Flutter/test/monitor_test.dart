import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Relative imports, so the repository's own CI can also run this file.
import '../lib/main.dart';
import '../lib/monitor.dart';

const owner = '123-4';

Map<String, dynamic> feature(String id, {String impl = 'not_implemented', String test = 'not_tested', bool proof = false}) => {
      'id': id,
      'name': 'Feature $id',
      'group': 'Platform',
      'implementation': impl,
      'test_status': test,
      'tests': <String>[],
      if (proof) 'test_evidence': {'stream_complete': true, 'run_id': '1'},
    };

void main() {
  late Directory dir;
  File git(String p) => File('${dir.path}/.git/$p');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('l3monitor');
    Directory('${dir.path}/.git').createSync();
    Directory('${dir.path}/scripts').createSync();
    git('HEAD').writeAsStringSync('ref: refs/heads/main\n');
    File('${dir.path}/features.json').writeAsStringSync(jsonEncode({
      'features': [
        feature('a'),
        feature('b', impl: 'partial', test: 'partial'),
        feature('c', impl: 'local', test: 'passed', proof: true),
        feature('d', impl: 'local', test: 'passed'), // passed, but no GitHub proof
      ]
    }));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Monitor make({bool enabled = false, String script = ''}) =>
      Monitor(dir.path, enabled: enabled, claudeScript: script, autoStart: false);
  void lock() => git('codex-loop.lock/owner')
    ..createSync(recursive: true)
    ..writeAsStringSync('$owner\n');
  List<String> ids(Monitor m, int g) => m.lists[g].map((f) => f.id).toList();

  test('L3 monitor: only GitHub-proven features are Finished', () {
    final m = make()..local();
    m.drawBoard();
    expect(ids(m, 0), ['a', 'b', 'd']);
    expect(ids(m, 3), ['c']);
  });

  test('L3 monitor: stage reports count only for the current owner', () {
    lock();
    git('l3-stage').writeAsStringSync('$owner|testing|a');
    final m = make()..local();
    m.drawBoard();
    expect(ids(m, 2), ['a']);
    git('l3-stage').writeAsStringSync('9-9|testing|a');
    m.local();
    m.drawBoard();
    expect(ids(m, 2), isEmpty);
  });

  test('L3 monitor: next feature develops while another is tested', () {
    lock();
    git('l3-stage').writeAsStringSync('$owner|testing|a');
    git('l3-next').writeAsStringSync('$owner|b');
    final m = make()..local();
    m.drawBoard();
    expect(ids(m, 1), ['b']);
    expect(ids(m, 2), ['a']);
  });

  test('L3 monitor: drag order, pause, pace and agent are saved', () {
    final m = make()..local();
    m.drawBoard();
    m.dropOrder(m.lists[0][2], 0);
    expect(ids(m, 0), ['d', 'a', 'b']);
    expect(git('l3-priority').readAsStringSync(), 'd\na\nb\n');
    m.togglePause();
    expect(m.paused, isTrue);
    m.togglePause();
    expect(git('l3-paused').existsSync(), isFalse);
    m.changePace(-1);
    expect(git('l3-pace').readAsStringSync(), '1');
    m.setAgent('claude');
    expect(make().agent, 'claude');
  });

  test('L3 monitor: usage trend matches the C# version', () {
    final m = make();
    expect(m.compareText(12, 10, 5), startsWith('Slowing'));
    expect(m.compareText(20, 10, 5), startsWith('Speeding'));
    expect(m.compareText(15, 10, 5), startsWith('Steady'));
  });

  group('L3 monitor starts', () {
    void loopScript() => File('${dir.path}/scripts/codex-loop.sh').writeAsStringSync(
        'mkdir .git/codex-loop.lock; echo $owner > .git/codex-loop.lock/owner; echo "OWNER $owner"\n');

    test('Codex through the ready file', () async {
      loopScript();
      await make(enabled: true, script: 'touch .git/claude-ran').startCycle();
      expect(git('l3-ready-$owner').readAsStringSync(), 'OWNER $owner');
      expect(git('l3-claude-cycle.sh').existsSync(), isFalse);
    });

    test('Claude directly, with nothing left for Codex to claim', () async {
      loopScript();
      final m = make(enabled: true, script: 'echo "\$1" > .git/claude-ran\n')..setAgent('claude');
      await m.startCycle();
      for (var i = 0; i < 50 && !git('claude-ran').existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(git('claude-ran').readAsStringSync().trim(), owner);
      expect(git('l3-ready-$owner').existsSync(), isFalse);
    });

    test('nothing for 15 minutes after Claude fails', () async {
      loopScript();
      final m = make(enabled: true, script: 'true')..setAgent('claude');
      git('l3-claude-status').writeAsStringSync('failed ${DateTime.now().millisecondsSinceEpoch ~/ 1000}');
      await m.startCycle();
      expect(git('codex-loop.lock/owner').existsSync(), isFalse);
      m.local();
      expect(m.stateText, contains('Claude stopped'));
    });
  });

  for (final dark in [true, false]) {
    testWidgets('L3 monitor: screen fits and buttons work, dark=$dark', (tester) async {
      for (final size in const [Size(1110, 760), Size(880, 625)]) {
        await tester.binding.setSurfaceSize(size);
        final m = make()..local();
        m.drawBoard();
        await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: monitorTheme(dark),
          home: MonitorPage(monitor: m, dark: dark, onToggleTheme: () {}),
        ));
        expect(find.text('1 of 4 finished'), findsOneWidget);
        await tester.tap(find.textContaining('Agent: '));
        await tester.pump();
        await tester.tap(find.text('Usage & speed'));
        await tester.pump();
        expect(find.textContaining('Slow down'), findsOneWidget);
        await tester.tap(find.text('Pause development'));
        await tester.pump();
        expect(find.text('Continue development'), findsOneWidget);
        await tester.tap(find.text('Continue development'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        m.dispose();
      }
      await tester.binding.setSurfaceSize(null);
    });
  }
}
