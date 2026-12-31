import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:spd_frontend/core/theme.dart';

/// Runs before the tests of every file: loads the fonts first.
///
/// They load in the background on first use, and tell the framework when they
/// are done. With a recent Flutter that message can arrive as the first test of
/// a file ends, which then fails for a reason that has nothing to do with it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  buildTheme(light: false);
  for (final weight in FontWeight.values) {
    display(weight: weight);
    body(weight: weight);
    mono(weight: weight);
    GoogleFonts.fredoka(fontWeight: weight);
  }
  await GoogleFonts.pendingFonts();
  // The message itself follows a moment after the last font.
  await Future<void>.delayed(const Duration(milliseconds: 20));
  await testMain();
}
