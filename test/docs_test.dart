import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarpit/checker.dart';

import 'support/sdk.dart';

void main() {
  final readme = File('README.md').readAsStringSync();
  final rulesDoc = File('doc/rules.md').readAsStringSync();
  final changelog = File('CHANGELOG.md').readAsStringSync();

  for (final rule in allRules) {
    test('${rule.id} is documented', () {
      expect(readme, contains('`${rule.id}`'));
      expect(rulesDoc, contains('## ${rule.id}'));
      expect(changelog, contains('`${rule.id}`'));
    });
  }

  test('every tarpit command in the docs is one the CLI accepts', () async {
    final project = Directory.systemTemp.createTempSync('tarpit_docs_');
    addTearDown(() => project.deleteSync(recursive: true));
    Directory('${project.path}/test/widgets').createSync(recursive: true);
    final guide = File('doc/github-actions.md').readAsStringSync();
    final commands = {
      for (final doc in [readme, guide])
        for (final m in RegExp(
          r'(?:run: |^)dart run tarpit\b([^|#`\n]*)',
          multiLine: true,
        ).allMatches(doc))
          m[1]!.trim(),
    };
    expect(commands.length, greaterThan(3));
    for (final command in commands) {
      final err = StringBuffer();
      final code = await runCli(
        [...command.split(' ').where((word) => word.isNotEmpty)],
        out: StringBuffer(),
        err: err,
        workingDirectory: project.path,
        sdkPath: dartSdk(),
      );
      expect(code, exitClean, reason: '$command: $err');
    }
  });

  test('the CHANGELOG has an entry for the current version', () {
    expect(changelog, contains('## $packageVersion'));
  });
}
