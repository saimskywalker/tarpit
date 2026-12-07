import 'package:analyzer/dart/ast/ast.dart';

import '../domain/finding.dart';
import '../domain/rules.dart';
import 'scan.dart';
import 'suppressions.dart';

/// Checks one parsed [unit] whose text is [source], reporting it as [path].
///
/// [testFunctions] names extra functions treated like `testWidgets`. The
/// body is still the second positional argument and must be a function
/// literal.
List<Finding> checkUnit(
  CompilationUnit unit,
  String source,
  String path, {
  required bool resolved,
  Iterable<String> testFunctions = const [],
}) {
  final suppressions = Suppressions.of(unit, source);
  final lineInfo = unit.lineInfo;
  final findings = <Finding>[];

  Finding at(Rule rule, Severity severity, int offset, String message) {
    final location = lineInfo.getLocation(offset);
    return Finding(
      rule: rule,
      severity: severity,
      path: path,
      line: location.lineNumber,
      column: location.columnNumber,
      message: message,
    );
  }

  for (final hit in scanUnit(
    unit,
    resolved: resolved,
    testFunctions: testFunctions,
  )) {
    final finding = at(hit.rule, hit.severity, hit.offset, hit.message);
    if (!suppressions.covers(hit.rule.id, finding.line)) {
      findings.add(finding);
    }
  }
  for (final problem in suppressions.problems) {
    findings.add(
      at(
        badSuppression,
        badSuppression.severity,
        problem.offset,
        problem.message,
      ),
    );
  }
  return findings..sort();
}
