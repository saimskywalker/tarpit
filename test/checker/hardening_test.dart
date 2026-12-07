// Broken or hostile input: the checker must report it cleanly, never crash,
// and never put private paths or workflow commands into a report.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tarpit/checker.dart';

import '../support/sdk.dart';

class _Run {
  _Run(this.code, this.out, this.err);
  final int code;
  final String out;
  final String err;
}

const _stalls = '''
void main() {
  testWidgets('stalls', (tester) async {
    await Future<void>.delayed(const Duration(seconds: 1));
  });
}
''';

/// Whether this process can read files whatever their permissions (root).
bool _ignoresPermissions(Directory dir) {
  final probe = File(p.join(dir.path, 'probe'))..writeAsStringSync('x');
  Process.runSync('chmod', ['000', probe.path]);
  try {
    probe.readAsStringSync();
    return true;
  } on FileSystemException {
    return false;
  } finally {
    Process.runSync('chmod', ['644', probe.path]);
    probe.deleteSync();
  }
}

void main() {
  late Directory root;
  late Directory project;

  setUp(() {
    root = Directory.systemTemp.createTempSync('tarpit_hardening_');
    project = Directory(p.join(root.path, 'project'));
    Directory(p.join(project.path, 'test')).createSync(recursive: true);
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<_Run> run(List<String> args, {String? cwd}) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runCli(
      args,
      out: out,
      err: err,
      workingDirectory: cwd ?? project.path,
      sdkPath: dartSdk(),
    );
    return _Run(code, out.toString(), err.toString());
  }

  group('files that cannot be read', () {
    test(
      'a test file that is not UTF-8 is a usage error, not a crash',
      () async {
        File(p.join(project.path, 'test', 'latin1_test.dart')).writeAsBytesSync(
          [...utf8.encode('void main() {}\n// caf'), 0xe9, 10],
        );
        final r = await run([]);
        expect(r.code, exitUsage);
        expect(
          r.err,
          contains(
            'tarpit: ${p.join('test', 'latin1_test.dart')} is not valid UTF-8',
          ),
        );
        expect(r.err, isNot(contains(root.path)));
      },
    );

    test('an unreadable test file is a usage error, not a crash', () async {
      final file = File(p.join(project.path, 'test', 'locked_test.dart'))
        ..writeAsStringSync(_stalls);
      Process.runSync('chmod', ['000', file.path]);
      addTearDown(() => Process.runSync('chmod', ['644', file.path]));
      if (_ignoresPermissions(root)) return;
      final r = await run([]);
      expect(r.code, exitUsage);
      expect(
        r.err,
        contains('tarpit: cannot read ${p.join('test', 'locked_test.dart')}'),
      );
      expect(r.err, isNot(contains(root.path)));
    }, skip: Platform.isWindows);

    test('an unreadable directory is a usage error, not a crash', () async {
      final dir = Directory(p.join(project.path, 'test', 'locked'))
        ..createSync();
      Process.runSync('chmod', ['000', dir.path]);
      addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
      if (_ignoresPermissions(root)) return;
      final r = await run([]);
      expect(r.code, exitUsage);
      expect(
        r.err,
        contains('tarpit: cannot list ${p.join('test', 'locked')}'),
      );
      expect(r.err, isNot(contains(root.path)));
    }, skip: Platform.isWindows);
  });

  group('paths in reports', () {
    late Directory elsewhere;

    setUp(() {
      File(
        p.join(project.path, 'test', 'stalls_test.dart'),
      ).writeAsStringSync(_stalls);
      elsewhere = Directory(p.join(root.path, 'elsewhere'))..createSync();
    });

    final shown = p.join('..', 'project', 'test', 'stalls_test.dart');

    for (final format in ['text', 'json', 'sarif']) {
      test('a file outside the working directory is shown relative to it '
          'in $format', () async {
        for (final input in [
          p.join('..', 'project', 'test'),
          p.join(project.path, 'test'),
        ]) {
          final r = await run(['-f', format, input], cwd: elsewhere.path);
          expect(r.code, exitFindings, reason: r.err);
          expect(r.out, isNot(contains(root.path)));
          expect(r.out, isNot(contains(root.resolveSymbolicLinksSync())));
          expect(
            r.out,
            contains(format == 'sarif' ? shown.replaceAll(r'\', '/') : shown),
          );
        }
      });
    }
  });

  group('workflow commands', () {
    test(
      'a file name cannot start a GitHub Actions command in text output',
      () async {
        const name = '::warning title=pwned::stalls_test.dart';
        Directory(p.join(project.path, 'test')).deleteSync();
        File(p.join(project.path, name)).writeAsStringSync(_stalls);
        final r = await run([]);
        expect(r.code, exitFindings, reason: r.err);
        expect(r.out, contains('pwned'));
        for (final line in const LineSplitter().convert(r.out)) {
          expect(line.trimLeft(), isNot(startsWith('::')));
        }
      },
      skip: Platform.isWindows,
    );
  });
}
