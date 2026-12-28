# tarpit

**Find the widget-test code that hangs your CI, and make a stalled
`testWidgets` fail in seconds with a reason.**

`testWidgets` runs the test body in a `FakeAsync` zone, so one awaited file
read, `Future.delayed` or `compute()` can leave a test waiting for something
that never arrives. CI then sits until the ten-minute test timeout, and the
log does not say which line. tarpit has two parts: a **checker** that reads
your tests with the Dart analyzer and points at those lines before they run,
and a **watchdog** that fails a test which stops making progress and tells
you what state it was stuck in.

[![pub version](https://img.shields.io/pub/v/tarpit.svg)](https://pub.dev/packages/tarpit)
[![pub points](https://img.shields.io/pub/points/tarpit)](https://pub.dev/packages/tarpit/score)
[![CI](https://github.com/saimskywalker/tarpit/actions/workflows/ci.yml/badge.svg)](https://github.com/saimskywalker/tarpit/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/flutter-%E2%89%A5%203.44-02569B?logo=flutter)](https://docs.flutter.dev/get-started/install)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/saimskywalker/tarpit/blob/main/LICENSE)

![checks testWidgets](https://img.shields.io/badge/checks-testWidgets-02569B)
![output: text, JSON, SARIF](https://img.shields.io/badge/output-text%20%C2%B7%20JSON%20%C2%B7%20SARIF-informational)
![runs offline](https://img.shields.io/badge/network-none-success)

![dart run tarpit in the example project: a Future.delayed, a File.readAsString and a pumpAndSettle after a spinner, each with the reason and the fix](https://raw.githubusercontent.com/saimskywalker/tarpit/main/doc/images/terminal.png)

<sub>`dart run tarpit` on the [example](https://github.com/saimskywalker/tarpit/tree/main/example) project. The `Why:` section printed after the findings is left out here.</sub>

[Install](#install) · [What it checks](#what-it-checks) · [The watchdog](#the-watchdog) · [CI](#run-it-in-ci) · [Your data](#your-data) · [Contributing](#contributing)

## Install

Needs Flutter 3.44 or newer. CI tests it on Flutter 3.44.0 and 3.47.7.

```sh
flutter pub add --dev tarpit
flutter pub get
dart run tarpit                 # checks test/ (every *_test.dart)
dart run tarpit test/widgets    # or the directories and files you give it
```

The checker uses your project's resolved types, so it knows that
`file.readAsString()` is `dart:io` and not your own repository class. Run
`flutter pub get` first; without it, tarpit only reports what it can
recognise by name, as info.

Add it as a dev dependency rather than with `dart pub global activate`:
pub does not support global executables that need the Flutter SDK, and
`dart pub global run tarpit` fails
([#12](https://github.com/saimskywalker/tarpit/issues/12) plans a checker
package without Flutter).

| Exit code | Meaning |
|:---:|---|
| `0` | Nothing at or above `--fail-on` (default `warning`) |
| `1` | At least one finding at or above `--fail-on` |
| `2` | Bad arguments; a path that does not exist, is not a Dart file, cannot be read or is not UTF-8; or a report that cannot be written |

## What it checks

Only the bodies of `testWidgets` and `tarpitWidgets` calls whose body is a
function literal. Code inside `tester.runAsync(...)` is allowed.

**Severity:**
![error](https://img.shields.io/badge/-error-d73a4a) stalls the test every
time ·
![warning](https://img.shields.io/badge/-warning-bf8700) stalls or fails it
in the common case ·
![info](https://img.shields.io/badge/-info-0969da) can stall, depending on
something tarpit cannot see.

| Rule | Default | Reports |
|---|:---:|---|
| `fake-delay` | ![error](https://img.shields.io/badge/-error-d73a4a) | `await Future.delayed(...)`, `Future(...)` or `pumpEventQueue()` |
| `real-io` | ![error](https://img.shields.io/badge/-error-d73a4a) | An awaited `dart:io` call: files, directories, processes, sockets |
| `isolate-hop` | ![error](https://img.shields.io/badge/-error-d73a4a) | An awaited `compute`, `Isolate.run`/`spawn`, or `ReceivePort` read |
| `engine-async` | ![error](https://img.shields.io/badge/-error-d73a4a) | An awaited `toByteData`, `toImage`, `getNextFrame` or `precacheImage` |
| `blocking-sleep` | ![warning](https://img.shields.io/badge/-warning-bf8700) | `sleep(...)` from `dart:io` |
| `endless-settle` | ![warning](https://img.shields.io/badge/-warning-bf8700) | `pumpAndSettle()` right after pumping an indeterminate progress indicator |
| `asset-string` | ![info](https://img.shields.io/badge/-info-0969da) | An awaited `AssetBundle.loadString` (it uses an isolate from 50 KB up) |
| `bad-suppression` | ![warning](https://img.shields.io/badge/-warning-bf8700) | A `tarpit:allow` comment without a known rule id or a reason |
| `unused-suppression` | ![info](https://img.shields.io/badge/-info-0969da) | A `tarpit:allow` comment, or a rule in one, that silences nothing |

The same patterns inside a nested closure the test may not await, or in a
file whose imports do not resolve, are reported as info.
[doc/rules.md](https://github.com/saimskywalker/tarpit/blob/main/doc/rules.md)
has examples, fixes and what each rule deliberately leaves alone.

### Options

| Option | Meaning |
|---|---|
| `-f`, `--format text\|json\|sarif` | Output format (default `text`). |
| `--fail-on error\|warning\|info` | Lowest severity that makes the exit code 1 (default `warning`). |
| `-o`, `--output <file>` | Write the report to a file instead of stdout. |
| `--test-function <name>` | Also check this function like `testWidgets` (repeatable). The body is the second positional argument and must be a function literal. |
| `--rules` | List the rules. |
| `--version`, `-h`, `--help` | |

`--format json` prints `{"format": "tarpit-json", "formatVersion": 1, ...}`
with one object per finding (`rule`, `severity`, `path`, `line`, `column`,
`message`, `why`, `fix`). `--format sarif` prints SARIF 2.1.0.

### Suppressing a finding

When a pattern is safe in one place, say why next to it. The reason is
required:

```dart
await File('golden.txt').exists(); // tarpit:allow real-io runs only with the live binding
```

The comment works at the end of the line or alone on the line above.
`// tarpit:allow-file real-io,fake-delay <reason>` covers a whole file, for
example an integration test that runs on a device with the live binding,
where timers and I/O are real. A comment without a reason, or with an
unknown rule id, is ignored and reported as `bad-suppression`. One that no
longer silences anything is reported as `unused-suppression`; run with
`--fail-on info` to keep those out.

## The watchdog

Change one import in a test file:

```dart
import 'package:tarpit/flutter_test.dart'; // instead of package:flutter_test
```

Every `testWidgets` in that file now runs under the watchdog. A test that
stops making progress (the fake clock does not move and no frame is pumped)
for `Tarpit.stallAfter` (30 seconds by default) fails with a `TarpitStall`,
and the next test runs normally. A test that keeps pumping is never stopped,
however long it takes. From `flutter test test/stalls_test.dart` in the
example, which sets the limit to 3 seconds:

```text
══╡ EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK ╞════════════════════════════════════════════════════
The following TarpitStall was thrown running a test:
tarpit: "reads the name from a file" made no progress for 3.0s and was stopped.

  real time in the test body: 3.0s
  fake clock moved:           0.0s (it moves only when the test pumps)
  frames pumped:              0
  running tickers:            0
  frame requested, not pumped: no

The test body is awaiting a Future that nothing in the FakeAsync zone of testWidgets will complete.
Usual causes:
  - Future.delayed, Future(...) or pumpEventQueue() awaited instead of tester.pump(duration)
  - file, socket or process I/O, compute() or Isolate.run() awaited outside tester.runAsync(...)
  - engine image work (toByteData, toImage, getNextFrame) awaited outside tester.runAsync(...)
  - a Completer or stream that waits for a platform channel, plugin or service the test does not
fake

Run `dart run tarpit` on the test file to find likely lines. If the test was inside tester.runAsync,
flutter_test still waits for that real work before it moves on. If the test is just slow without
pumping, raise the limit with stallAfter: or Tarpit.stallAfter.
```

Other ways in: `tarpitWidgets(...)` from `package:tarpit/tarpit.dart` for
single tests, `stallAfter:` on either for one test, and
`watchTester(tester, description, body)` inside a custom wrapper.

### Watch the whole suite

To watch every `testWidgets` without changing imports, install the tarpit
binding in `test/flutter_test_config.dart`:

```dart
import 'dart:async';

import 'package:tarpit/tarpit.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TarpitBinding.ensureInitialized(stallAfter: const Duration(seconds: 20));
  await testMain(); // Duration.zero as stallAfter turns the watchdog off
}
```

This covers wrappers that call `testWidgets`, such as `testGoldens`. An
isolate has only one binding, so if your suite already creates its own, mix
the watchdog into it:

```dart
class AppTestBinding extends AutomatedTestWidgetsFlutterBinding
    with TarpitWatchdogBinding {}
```

A file that also imports `package:tarpit/flutter_test.dart` is still watched
once per test, with its own `stallAfter:`. The binding cannot tell when the
test body returns, so the "The test body returned" hint needs the per-file
import. Only the automated binding is covered, not the live one (`flutter
run` on a test file). `TarpitBinding` is new in 0.1.3.

### What it catches and what it cannot

Engine image work awaited outside `tester.runAsync` (`toByteData`,
`toImage`, `getNextFrame`;
[flutter/flutter#50783](https://github.com/flutter/flutter/issues/50783))
does not block the test isolate: the bytes arrive on the real event loop,
outside the fake zone, so the test stops at its next await, or never
finishes after the body returns. The watchdog fails both;
`test/runtime/watchdog_e2e_test.dart` checks this in CI on Flutter 3.44.0
and 3.47.7.

- **Inside `tester.runAsync`**, the failure is reported on time, but
  flutter_test waits for the real work before it starts the next test.
- `experimentalLeakTesting` is not passed through; use flutter_test's
  `testWidgets` for those tests.

## Run it in CI

After `flutter pub get`, in a GitHub Actions job:

```yaml
- run: dart run tarpit --format sarif --output tarpit.sarif || test $? -eq 1
- uses: github/codeql-action/upload-sarif@v4
  with:
    sarif_file: tarpit.sarif
- run: dart run tarpit
```

The first step keeps exit code 1 (findings) from stopping the upload, the
upload puts the findings in code scanning, and the last step fails the job.
[doc/github-actions.md](https://github.com/saimskywalker/tarpit/blob/main/doc/github-actions.md)
has the complete workflow, with the permissions it needs, `--fail-on` and
the watchdog.
This repository's own
[CI workflow](https://github.com/saimskywalker/tarpit/blob/main/.github/workflows/ci.yml)
runs the checker on its tests and on the example. In other CI systems, run
`dart run tarpit` and use the exit code.

## Your data

tarpit is safe to run on a private codebase and on pull requests from
people you do not know:

- **Offline.** No network requests, no telemetry, no update check.
  `test/architecture_test.dart` fails the build if code that opens a
  connection is added.
- **Reads only what it checks.** The checker reads the files you give it,
  or the `*_test.dart` files under the directories you give it, skipping
  hidden folders, `build/` and symbolic links. The Dart analyzer also reads
  the project's package configuration, `analysis_options.yaml` and the
  libraries the tests import, to resolve types. It writes only the
  `--output` file; the analyzer's cache stays in memory.
- **No private paths in reports.** Paths are relative to the directory you
  run it in, also for files outside it (`../other/test/a_test.dart`).
- **File names cannot steer CI.** Nothing tarpit prints holds a GitHub
  Actions workflow command, neither `::command::` nor `##[command]`, so a
  file name in a pull request cannot run one. JSON and SARIF escape it and
  decode to the real name.
- **The watchdog** does no file I/O. A stall is reported only as the failing
  test's error.

Report a leak privately, as
[SECURITY.md](https://github.com/saimskywalker/tarpit/blob/main/SECURITY.md)
describes.

## Use it as a library

```dart
import 'package:tarpit/checker.dart';

Future<void> main() async {
  final result = await Checker().check(['test']);
  print(textReport(result));
}
```

`package:tarpit/checker.dart` does not import Flutter. `checkUnit` runs the
rules on one parsed file with no I/O. See the
[API docs](https://pub.dev/documentation/tarpit/latest/).

## Contributing

Contributions are welcome, from a docs fix to a new rule. The most useful
are **new rules backed by a widget test that really hangs**, **false
positives** (tarpit flagged code that does not stall) and **watchdog
reports** from real suites.

[![good first issue](https://img.shields.io/github/issues/saimskywalker/tarpit/good%20first%20issue?label=good%20first%20issue&color=7057ff)](https://github.com/saimskywalker/tarpit/issues?q=is%3Aopen+label%3A%22good+first+issue%22+label%3Aaccepted)
[![help wanted](https://img.shields.io/github/issues/saimskywalker/tarpit/help%20wanted?label=help%20wanted&color=008672)](https://github.com/saimskywalker/tarpit/issues?q=is%3Aopen+label%3A%22help+wanted%22+label%3Aaccepted)
[![documentation](https://img.shields.io/github/issues/saimskywalker/tarpit/documentation?label=documentation&color=0075ca)](https://github.com/saimskywalker/tarpit/issues?q=is%3Aopen+label%3Adocumentation+label%3Aaccepted)

### Pick something

| Label | What it means |
|---|---|
| `good first issue` | Small and self-contained. The issue lists the files to touch and a "Done when" checklist. |
| `help wanted` | Bigger, or needs some FakeAsync background. Ask in the issue if anything is unclear. |
| `documentation` | Docs and examples. No Dart needed for most of them. |
| `accepted` | Ready to work on. Only issues with this label can be closed by a pull request. |

Comment on the issue before you start, so two people do not do the same
work. A new rule starts from an issue with the smallest `testWidgets` that
hangs, and the Flutter version you ran it on.

### Make the change

```bash
git clone https://github.com/<you>/tarpit && cd tarpit
flutter pub get && (cd example && flutter pub get)
(cd example && dart run tarpit)                        # see it work: 3 findings
dart format . && dart analyze --fatal-infos && flutter test   # before a PR
```

### What a pull request needs

The `PR rules` check enforces the first four:

- **`Closes #N`** pointing at an `accepted` issue.
- **A test** for every change under `lib/` or `bin/`. A bug fix comes with a
  test that fails without it.
- **At most 400 changed lines**, and no `// ignore:`, no `tarpit:allow`
  outside `test/fixtures/`, no changes to `analysis_options.yaml`.
- **At most 2 open pull requests** per person.
- **One issue per pull request**, and invented fixtures: never copy code
  from other projects.
- **AI use is fine.** Say which tool and model in the template's "AI use"
  section, write the description yourself, and make sure you understand
  every line you submit.

[CONTRIBUTING.md](https://github.com/saimskywalker/tarpit/blob/main/CONTRIBUTING.md)
walks through adding a rule, and
[AGENTS.md](https://github.com/saimskywalker/tarpit/blob/main/AGENTS.md)
is the brief to give a coding agent.

### What you can expect

A reply on new issues and pull requests within 3 days, and a review within
7 days of the checks going green. If that slips, a comment pinging the
maintainer is welcome.

Please follow the
[code of conduct](https://github.com/saimskywalker/tarpit/blob/main/CODE_OF_CONDUCT.md).
tarpit is the successor to `imaji_test_hang`.

## License

MIT © saimskywalker. See [LICENSE](https://github.com/saimskywalker/tarpit/blob/main/LICENSE).
