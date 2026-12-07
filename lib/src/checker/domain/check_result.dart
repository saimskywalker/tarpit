import 'finding.dart';
import 'rules.dart';

/// The outcome of a run.
class CheckResult {
  /// Creates a result.
  const CheckResult({
    required this.findings,
    required this.files,
    required this.untyped,
  });

  /// All findings that were not suppressed, sorted by location.
  final List<Finding> findings;

  /// The files that were checked, as displayed in findings.
  final List<String> files;

  /// Files checked without type information (imports did not resolve).
  final List<String> untyped;

  /// Number of findings with [severity].
  int count(Severity severity) =>
      findings.where((f) => f.severity == severity).length;

  /// Whether any finding is at least as serious as [threshold].
  bool failsAt(Severity threshold) =>
      findings.any((f) => f.severity.atLeast(threshold));
}
