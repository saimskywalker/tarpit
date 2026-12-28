# tarpit in GitHub Actions

A complete setup: find code that can stall on every pull request, show it in
code scanning, and fail a test that stalls anyway within seconds.

## The workflow

Save this as `.github/workflows/tarpit.yml`:

```yaml
name: tarpit

on:
  push:
    branches: [main]
  pull_request:

permissions: {}

jobs:
  tarpit:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    permissions:
      contents: read
      security-events: write # upload the findings to code scanning
      actions: read # needed for that in a private repository
    steps:
      - uses: actions/checkout@v7
        with:
          persist-credentials: false
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - name: Find code that can stall
        run: dart run tarpit --format sarif --output tarpit.sarif || test $? -eq 1
      - uses: github/codeql-action/upload-sarif@v4
        with:
          sarif_file: tarpit.sarif
          category: tarpit
      - name: Fail on findings
        run: dart run tarpit
      - run: flutter test
```

- **`flutter pub get` comes first.** The checker uses resolved types. Without
  them it only reports what it recognises by name, as info, and prints a
  note.
- **`|| test $? -eq 1`** lets the job go on to the upload when there are
  findings (exit code 1), but still stops on a usage error (exit code 2).
- **`Fail on findings`** runs the checker again as text, so the log shows
  each finding with its fix and the job fails.
- **Code scanning** is free for public repositories. A private one needs
  GitHub Code Security. Without it, leave out the `Find code that can stall`
  and `upload-sarif` steps and the two extra permissions.

If the app is not in the root of the repository, set `working-directory` on
the `run` steps and put the folder in front of `sarif_file`. Paths in the
report are relative to that folder, so code scanning may not link them to
the right file; the text output is not affected.

## Choosing what fails the job

| Option | The job fails on |
|---|---|
| `--fail-on error` | Patterns that stall every time |
| `--fail-on warning` (default) | Those, and patterns that stall in the common case |
| `--fail-on info` | Every finding, also ones tarpit is not sure about and `tarpit:allow` comments that silence nothing |

Start with the default. Once the suite has no findings, a strict one is:

```yaml
      - run: dart run tarpit --fail-on info
```

## Turning on the watchdog for the whole suite

The checker cannot see every stall, for example a plugin the test does not
fake. The watchdog fails such a test after `stallAfter`, instead of letting
the job wait for the ten-minute test timeout. Create
`test/flutter_test_config.dart`:

```dart
import 'dart:async';

import 'package:tarpit/tarpit.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TarpitBinding.ensureInitialized(stallAfter: const Duration(seconds: 20));
  await testMain();
}
```

`flutter test` picks the file up by its name. The
[README](../README.md#watch-the-whole-suite) covers suites that have their
own binding.
