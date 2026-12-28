/// The static checker behind the `tarpit` command, for use from Dart code.
///
/// This library does not import Flutter.
library;

export 'src/checker/analysis/check_unit.dart' show checkUnit;
export 'src/checker/cli/cli.dart'
    show exitClean, exitFindings, exitUsage, runCli;
export 'src/checker/domain/check_result.dart' show CheckResult;
export 'src/checker/domain/finding.dart' show Finding;
export 'src/checker/domain/rules.dart'
    show
        Rule,
        Severity,
        allRules,
        assetString,
        badSuppression,
        blockingSleep,
        endlessSettle,
        engineAsync,
        fakeDelay,
        isolateHop,
        realIo,
        ruleById,
        unusedSuppression;
export 'src/checker/infrastructure/checker.dart'
    show Checker, CheckerInputException;
export 'src/checker/reporting/reports.dart'
    show jsonReport, rulesReport, sarifReport, textReport;
export 'src/version.dart' show packageVersion;
