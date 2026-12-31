import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Flutter gives the files of a web build the same names every time, so a
/// browser that is told to keep one keeps the OLD one after a release: icons
/// go missing, and new code can meet an old drawing engine. These tests read
/// the two files that decide it.
void main() {
  /// Path pattern -> its Cache-Control, from Cloudflare's `_headers` format.
  Map<String, String> rules() {
    final out = <String, String>{};
    String? path;
    for (final line in File('web/_headers').readAsLinesSync()) {
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      if (!line.startsWith(' ')) {
        path = line.trim();
      } else if (line.toLowerCase().contains('cache-control:')) {
        out[path!] = line.split(':').sublist(1).join(':').trim();
      }
    }
    return out;
  }

  test('no file is kept without asking', () {
    for (final MapEntry(key: path, value: rule) in rules().entries) {
      expect(rule, isNot(contains('immutable')), reason: path);
      final age = RegExp(r'max-age=(\d+)').firstMatch(rule)?.group(1) ?? '0';
      expect(int.parse(age), 0, reason: '$path is kept for $age seconds');
    }
  });

  test('assets and the drawing engine are asked for again every time', () {
    for (final path in ['/assets/*', '/canvaskit/*']) {
      expect(rules()[path], 'no-cache', reason: path);
    }
  });

  test('a browser that still holds pinned copies replaces them', () {
    final start = File('web/flutter_bootstrap.js').readAsStringSync();
    expect(start, contains("cache: 'no-cache'"));
    expect(
      start.indexOf("cache: 'no-cache'"),
      lessThan(start.indexOf('_flutter.loader.load')),
      reason: 'it has to be in place before Flutter loads anything',
    );
  });

  test('both halves of the drawing engine are replaced together', () {
    // canvaskit.wasm is fetched, canvaskit.js is imported. An import does not
    // go through `fetch`, so without its own step a browser could pair the new
    // engine with the old script.
    final start = File('web/flutter_bootstrap.js').readAsStringSync();
    final step = start.indexOf('canvaskit/chromium/canvaskit.js');
    expect(step, greaterThan(start.indexOf("cache: 'no-cache'")));
    expect(step, lessThan(start.indexOf('_flutter.loader.load')));
  });
}
