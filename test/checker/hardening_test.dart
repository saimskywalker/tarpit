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

  test('a SARIF artifact URI is percent-encoded and decodes to the '
      'path', () async {
    final names = {
      'a b#c%20d é_test.dart': 'a%20b%23c%2520d%20%C3%A9_test.dart',
      if (!Platform.isWindows) r'a:b\c?_test.dart': 'a:b%5Cc%3F_test.dart',
    };
    for (final MapEntry(key: name, value: encoded) in names.entries) {
      final file = File(p.join(project.path, 'test', 'x y', name))
        ..createSync(recursive: true)
        ..writeAsStringSync(_stalls);
      final r = await run(['-f', 'sarif']);
      final uri = _sarifUris(jsonDecode(r.out) as Map<String, Object?>).single;
      expect(uri, 'test/x%20y/$encoded');
      expect(Uri.parse(uri).hasScheme, isFalse);
      expect(p.fromUri(uri), p.join('test', 'x y', name));
      file.deleteSync();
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

    // The runner finds `##[command]` anywhere in a line.
    for (final format in ['text', 'json', 'sarif']) {
      test('a file name cannot hold a ##[command] in $format', () async {
        const name = 'a ##[error]pwned ###[add-mask]x_test.dart';
        final shown = p.join('test', name);
        File(p.join(project.path, shown)).writeAsStringSync(_stalls);
        final r = await run(['-f', format]);
        expect(r.code, exitFindings, reason: r.err);
        expect(r.out, contains('pwned'));
        expect(r.out, isNot(contains('##[')));
        if (format == 'text') return;
        final data = jsonDecode(r.out) as Map<String, Object?>;
        expect(
          format == 'json'
              ? (data['files']! as List).single
              : p.fromUri(_sarifUris(data).single),
          shown,
        );
      }, skip: Platform.isWindows);
    }

    test('a rule id in a comment cannot hold a ##[command]', () async {
      File(p.join(project.path, 'test', 'a_test.dart')).writeAsStringSync(
        '// tarpit:allow ##[error]pwned because\nvoid main() {}\n',
      );
      final r = await run([]);
      expect(r.out, contains('pwned'));
      expect(r.out, isNot(contains('##[')));
    });

    test('error messages cannot hold a command', () async {
      for (final args in [
        ['no\n::error::pwned'],
        ['no ##[error]pwned'],
        ['--format', '##[error]pwned'],
        ['--output', 'no/##[error]pwned'],
      ]) {
        final r = await run(args);
        expect(r.code, exitUsage);
        expect(r.err, contains('pwned'));
        expect(r.err, isNot(contains('##[')));
        for (final line in const LineSplitter().convert(r.err)) {
          expect(line.trimLeft(), isNot(startsWith('::')));
        }
      }
    });
  });

  group('Material and Cupertino as packages', () {
    for (final (package, indicator) in [
      ('material_ui', 'CircularProgressIndicator'),
      ('cupertino_ui', 'CupertinoActivityIndicator'),
    ]) {
      test('endless-settle knows the $indicator of $package', () async {
        File(p.join(root.path, package, 'lib', '$package.dart'))
          ..createSync(recursive: true)
          ..writeAsStringSync('class $indicator { const $indicator(); }\n');
        File(p.join(project.path, '.dart_tool', 'package_config.json'))
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              'configVersion': 2,
              'packages': [
                {
                  'name': package,
                  'rootUri': '../../$package',
                  'packageUri': 'lib/',
                  'languageVersion': '3.12',
                },
              ],
            }),
          );
        File(
          p.join(project.path, 'test', 'spinner_test.dart'),
        ).writeAsStringSync('''
import 'package:$package/$package.dart';

void main() {
  testWidgets('settles', (tester) async {
    await tester.pumpWidget(const $indicator());
    await tester.pumpAndSettle();
  });
}
void testWidgets(String name, Function body) {}
''');
        final r = await run([]);
        expect(r.out, isNot(contains('without type information')));
        expect(r.out, contains('warning  endless-settle'));
      });
    }
  });
}

/// The file of every result in a SARIF log.
List<String> _sarifUris(Map<String, Object?> log) => [
  for (final run in (log['runs']! as List).cast<Map<String, Object?>>())
    for (final result in (run['results']! as List).cast<Map<String, Object?>>())
      for (final location
          in (result['locations']! as List).cast<Map<String, Object?>>())
        ((location['physicalLocation']!
                    as Map<String, Object?>)['artifactLocation']!
                as Map<String, Object?>)['uri']!
            as String,
];
