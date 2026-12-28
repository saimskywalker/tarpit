# Changelog

## 0.2.0

### Added

- New rule `unused-suppression` (info): a `tarpit:allow` or
  `tarpit:allow-file` comment, or one of the rules it names, that silences
  nothing. The default exit code does not change; a suite that runs with
  `--fail-on info` can fail on comments it no longer needs
  ([#1](https://github.com/saimskywalker/tarpit/issues/1)).
- [doc/github-actions.md](doc/github-actions.md): a complete GitHub Actions
  workflow with code scanning, `--fail-on` and the watchdog
  ([#3](https://github.com/saimskywalker/tarpit/issues/3)).

### Fixed

- `endless-settle` also knows the progress indicators of
  `package:material_ui` and `package:cupertino_ui`, where Flutter moved them.
  Before, a suite that had migrated got no finding.
- File paths in SARIF reports are percent-encoded, as SARIF 2.1.0 and
  RFC 3986 require. A name with a space, `#`, `%` or a non-ASCII character
  gave an invalid URI, or one that pointed at another file.

### Security

- 0.1.3 kept `::command::` out of the text report, but a GitHub Actions
  runner also obeys `##[command]`, anywhere in a line. A file name in a pull
  request could use that to fake an annotation or mask log output. The text
  report, error messages and the watchdog's failure now break up both forms;
  JSON and SARIF escape `##[` and decode to the same values.

## 0.1.3

No breaking changes: the rules, their ids, the command-line options, the
JSON and SARIF formats and the public API are the same as in 0.1.2.

### Added

- `TarpitBinding.ensureInitialized()` in `test/flutter_test_config.dart`
  puts every `testWidgets` in the suite under the watchdog without changing
  any imports, including wrappers such as `testGoldens`. Suites that already
  have their own binding can mix in `TarpitWatchdogBinding` instead. A test
  that also uses `tarpitWidgets` or `package:tarpit/flutter_test.dart` is
  watched once, with that call's `stallAfter`
  ([#21](https://github.com/saimskywalker/tarpit/pull/21)).

### Fixed

- A test file that is not valid UTF-8, a file that cannot be read and a
  directory that cannot be listed now stop the run with exit code 2 and a
  one-line message. Before, the checker crashed with a stack trace and exit
  code 255.
- The per-finding `engine-async` message said the test isolate blocks. It
  does not (fixed in the rule's description in 0.1.1); the message now says
  the test stops at its next await or never finishes.

### Security and privacy

- Files outside the working directory are shown relative to it
  (`../other/test/a_test.dart`) in text, JSON and SARIF reports. Before,
  they were shown with their absolute path, which usually contains the home
  directory and user name.
- No line of the text report starts with `::`, so a file name in a pull
  request cannot add GitHub Actions workflow commands (fake annotations,
  `::add-mask::`, `::stop-commands::`) to a CI log.
- The `PR rules` workflow printed the file names and lines of a pull
  request as they were, so a file named `::error title=Fake::x` ran as a
  workflow command. It now prints them between `::stop-commands::` and the
  resume token; `test/workflows_test.dart` runs the step on such a name.
- `test/architecture_test.dart` fails if the checker imports Flutter or the
  watchdog, if code outside `infrastructure/` and `cli/` imports `dart:io`,
  or if anything in `lib/` or `bin/` opens a network connection.

### Docs

- The checker's sources are layered (`domain`, `analysis`,
  `infrastructure`, `reporting`, `cli` under `lib/src/checker/`); AGENTS.md
  and CONTRIBUTING.md describe the layers. Imports from
  `package:tarpit/checker.dart` and `package:tarpit/tarpit.dart` are
  unchanged.
- README rewritten: badges, rule table with severity labels, CI usage,
  "Your data", and a contributing guide. The suppression examples now
  silence findings tarpit actually reports.
- The README no longer suggests `dart pub global activate tarpit`: pub does
  not support global executables that need the Flutter SDK, and
  `dart pub global run tarpit` fails. Add tarpit as a dev dependency.
- README and SECURITY.md say what tarpit reads, writes and sends.

## 0.1.2

- `--test-function <name>` (repeatable): also check bodies of custom
  `testWidgets` wrappers. The body is still the second positional argument
  and must be a function literal. Thanks @nahuel007ng
  ([#5](https://github.com/saimskywalker/tarpit/pull/5)).

## 0.1.1

- Watchdog: a test whose body returns while the rest of the test waits on
  a microtask nothing flushes now fails with a `TarpitStall` instead of
  hanging. Engine image work (`toByteData`, `toImage`, `getNextFrame`)
  awaited outside `tester.runAsync` as the body's last await did this
  ([flutter/flutter#50783](https://github.com/flutter/flutter/issues/50783)).
  The watchdog now runs until the test's tear-down, and the report says
  when the body had already returned (`TarpitStall.bodyReturned`).
- Docs: engine image calls do not block the test isolate, and the watchdog
  catches them; the README, doc/rules.md and the `engine-async` text said
  otherwise.

## 0.1.0

First release.

- `tarpit` command: checks `testWidgets` bodies with the Dart analyzer
  (resolved AST, not text matching) for code that stalls the FakeAsync zone.
  Code inside `tester.runAsync` is skipped; the same patterns inside nested
  closures, or in files whose imports do not resolve, are reported as info.
- Rules: `fake-delay`, `real-io`, `isolate-hop`, `engine-async` (errors),
  `blocking-sleep`, `endless-settle` (warnings), `asset-string` (info), and
  `bad-suppression` for malformed suppression comments.
- Suppressions with a required reason: `// tarpit:allow <rule-id> <reason>`
  for one line, `// tarpit:allow-file <rule-id> <reason>` for a file.
- Text, JSON (`tarpit-json`, `formatVersion: 1`) and SARIF 2.1.0 output;
  `--fail-on`, `--output`, `--rules`; exit codes 0 / 1 / 2.
- Watchdog (`package:tarpit/tarpit.dart`): `tarpitWidgets`, `watchTester`
  and `Tarpit.stallAfter` fail a widget test that makes no progress (no
  pump, no frame) for 30 seconds with a `TarpitStall` describing the state
  it was stuck in, then let the next test run. `package:tarpit/flutter_test.dart`
  is flutter_test with that `testWidgets`, for a one-line opt-in.
