// dart format off
// tarpit:allow-file isolate-hop,blocking-sleep the harness runs its isolates in fake time
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the code was fixed', (tester) async {
    // tarpit:allow real-io the file is a pipe that answers at once
    File('x').existsSync();
    await tester.pump(); // tarpit:allow fake-delay the harness pumps for us
  });

  testWidgets('the code moved away from the comment', (tester) async {
    // tarpit:allow real-io the file is a pipe that answers at once
    final file = File('x');
    await file.exists(); // expect: real-io error
  });

  testWidgets('one of two rules is still needed', (tester) async {
    // tarpit:allow real-io,fake-delay the file is a pipe that answers at once
    await File('x').exists();
  });

  testWidgets('safe uses', (tester) async {
    await File('x').exists(); // tarpit:allow real-io the file is a pipe that answers at once
    // tarpit:allow fake-delay the harness pumps for us
    await Future<void>.delayed(Duration.zero);
    sleep(Duration.zero); // covered by the comment for the whole file
  });
}

// Findings on comment lines cannot carry an inline expectation:
// expect-at 2: unused-suppression info
// expect-at 9: unused-suppression info
// expect-at 11: unused-suppression info
// expect-at 15: unused-suppression info
// expect-at 21: unused-suppression info
