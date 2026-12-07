# Security policy

## Supported versions

Fixes land on the latest minor release only.

| Version | Supported |
|---|---|
| 0.1.x | Yes |
| Older | No |

## What tarpit reads, writes and sends

- **The checker** reads the Dart files you give it, or the `*_test.dart`
  files under the directories you give it (default `test/`). It skips
  hidden folders, `build/` and symbolic links while searching a directory.
  To resolve types, the Dart analyzer also reads the project's
  `.dart_tool/package_config.json`, `analysis_options.yaml`, and the
  libraries those tests import. It writes nothing except the `--output`
  file; the analyzer's cache stays in memory.
- **Reports** show paths relative to the working directory, also for files
  outside it, so they carry no home directory or user name. No line of the
  text report starts with `::`, so file names cannot inject GitHub Actions
  workflow commands into a CI log.
- **The watchdog** runs inside your test process. It does no file I/O; a
  stall is reported only as the failing test's error.
- **Nothing is sent anywhere.** tarpit makes no network requests and has no
  telemetry. `test/architecture_test.dart` fails if code that opens a
  connection is added, or if file I/O appears outside the checker's
  `infrastructure/` and `cli/` folders.

## Reporting a vulnerability

The `tarpit` command reads and analyzes Dart test files, often in CI, and
the watchdog runs inside your test process. A crafted source file that makes
the checker hang, crash in an exploitable way, read outside the given paths,
or write somewhere other than `--output` is a security problem.

Please report privately: open this repository's **Security** tab and choose
**Report a vulnerability**. This creates a private advisory that only you and
the maintainer can see.

Do **not** open a public issue, pull request or discussion for a
vulnerability.

Useful things to include:

- the package version, `flutter --version` and the host OS
- the exact command you ran
- a minimal file that reproduces it (invented code, never a real project's)
- what an attacker could achieve, and any fix you have in mind

## What to expect

You will usually get a first reply within a week. Once the issue is
confirmed, a fix is prepared in the private advisory, released, and the
advisory is published with credit to you unless you prefer otherwise.
