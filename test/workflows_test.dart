@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The `run:` script of the workflow step named [step].
String _runScript(String workflow, String step) {
  final lines = File(workflow).readAsLinesSync();
  final start = lines.indexWhere((l) => l.contains('- name: $step'));
  final run = lines.indexWhere((l) => l.trim() == 'run: |', start);
  final indent = lines[run + 1].length - lines[run + 1].trimLeft().length;
  final script = <String>[];
  for (final line in lines.skip(run + 1)) {
    if (line.trim().isNotEmpty &&
        line.length - line.trimLeft().length < indent) {
      break;
    }
    script.add(line.length < indent ? '' : line.substring(indent));
  }
  return script.join('\n');
}

void main() {
  test('PR file names cannot run workflow commands in the PR rules log', () {
    final temp = Directory.systemTemp.createTempSync('tarpit_pr_rules_');
    addTearDown(() => temp.deleteSync(recursive: true));
    File(p.join(temp.path, 'files.json')).writeAsStringSync(
      jsonEncode([
        {
          'filename': 'lib/::error title=Fake::x.dart',
          // Split so this file's own diff does not trip the step it tests.
          'patch':
              '@@ -0,0 +1 @@\n+// '
              'ignore: unused_element',
        },
      ]),
    );
    final script = File(p.join(temp.path, 'step.sh'))
      ..writeAsStringSync(
        _runScript('.github/workflows/pr-rules.yml', 'No lint suppressions'),
      );

    final result = Process.runSync(
      'bash',
      ['--noprofile', '--norc', '-eo', 'pipefail', script.path],
      environment: {'RUNNER_TEMP': temp.path},
    );
    expect(result.exitCode, 1, reason: '${result.stderr}');

    final lines = const LineSplitter().convert('${result.stdout}');
    final stop = lines.indexWhere((l) => l.startsWith('::stop-commands::'));
    expect(stop, greaterThanOrEqualTo(0), reason: lines.join('\n'));
    final token = lines[stop].substring('::stop-commands::'.length);
    expect(token, hasLength(32));
    final resume = lines.indexOf('::$token::');
    expect(resume, greaterThan(stop));

    final fake = lines.indexWhere((l) => l.contains('title=Fake'));
    expect(fake, greaterThan(stop));
    expect(fake, lessThan(resume));
  });
}
