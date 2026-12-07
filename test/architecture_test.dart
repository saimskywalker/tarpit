import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The checker's layers under lib/src/checker, in order: a folder may
/// import from itself and from folders listed before it, never from one
/// listed after it.
const _layers = ['domain', 'analysis', 'infrastructure', 'reporting', 'cli'];

/// Checker layers whose code never touches the file system or the network.
const _pure = {'domain', 'analysis', 'reporting'};

final _directive = RegExp(r"^(?:import|export)\s+'([^']+)'", multiLine: true);

/// Every Dart file under lib, relative to lib, with the URIs it imports or
/// exports. Relative URIs are resolved to paths relative to lib.
Map<String, List<String>> _imports() => {
  for (final file in Directory('lib').listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      p.posix.joinAll(p.split(p.relative(file.path, from: 'lib'))): [
        for (final m in _directive.allMatches(file.readAsStringSync()))
          _resolve(p.relative(file.path, from: 'lib'), m.group(1)!),
      ],
};

String _resolve(String from, String uri) {
  if (uri.startsWith('dart:')) return uri;
  if (uri.startsWith('package:tarpit/')) {
    return uri.substring('package:tarpit/'.length);
  }
  if (uri.startsWith('package:')) return uri;
  return p.posix.normalize(
    p.posix.join(p.posix.joinAll(p.split(p.dirname(from))), uri),
  );
}

String? _layerOf(String path) {
  final parts = p.posix.split(path);
  if (parts.length < 4 || parts[0] != 'src' || parts[1] != 'checker') {
    return null;
  }
  return parts[2];
}

bool _isChecker(String path) => path.startsWith('src/checker/');
bool _isRuntime(String path) => path.startsWith('src/runtime/');
bool _isFlutter(String uri) =>
    uri.startsWith('package:flutter/') ||
    uri.startsWith('package:flutter_test/') ||
    uri == 'dart:ui';

void main() {
  final imports = _imports();

  test('every file under lib/src/checker sits in a known layer', () {
    final stray = [
      for (final file in imports.keys)
        if (_isChecker(file) && !_layers.contains(_layerOf(file))) file,
    ];
    expect(stray, isEmpty);
  });

  test('checker layers only import from the layers before them', () {
    final violations = <String>[];
    imports.forEach((file, uris) {
      final from = _layerOf(file);
      if (from == null) return;
      for (final uri in uris) {
        final to = _layerOf(uri);
        if (to != null && _layers.indexOf(to) > _layers.indexOf(from)) {
          violations.add('$file imports $uri');
        }
      }
    });
    expect(violations, isEmpty);
  });

  test('pure checker layers do no I/O', () {
    final violations = [
      for (final MapEntry(key: file, value: uris) in imports.entries)
        if (_pure.contains(_layerOf(file)))
          for (final uri in uris)
            if (uri == 'dart:io' || uri.startsWith('package:http'))
              '$file: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('the checker does not import Flutter or the watchdog', () {
    final checker = {
      for (final MapEntry(key: file, value: uris) in imports.entries)
        if (_isChecker(file) || file == 'checker.dart') file: uris,
    };
    final violations = [
      for (final MapEntry(key: file, value: uris) in checker.entries)
        for (final uri in uris)
          if (_isFlutter(uri) || _isRuntime(uri)) '$file: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('the watchdog does not import the checker or dart:io', () {
    final violations = [
      for (final MapEntry(key: file, value: uris) in imports.entries)
        if (_isRuntime(file))
          for (final uri in uris)
            if (_isChecker(uri) || uri == 'dart:io') '$file: $uri',
    ];
    expect(violations, isEmpty);
  });

  test('nothing in lib or bin opens a network connection', () {
    final network = RegExp(
      r'\b(HttpClient|Socket|RawSocket|WebSocket|HttpServer|SecureSocket)'
      r'\s*[.(]',
    );
    final hits = [
      for (final dir in ['lib', 'bin'])
        for (final file in Directory(dir).listSync(recursive: true))
          if (file is File &&
              file.path.endsWith('.dart') &&
              network.hasMatch(file.readAsStringSync()))
            file.path,
    ];
    expect(hits, isEmpty);
  });
}
