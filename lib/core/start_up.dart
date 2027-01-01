import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';

final _splashGone = Completer<void>();

/// Done when the splash has made way for a page, or has something to say.
Future<void> get splashGone => _splashGone.future;

void splashIsGone() {
  if (!_splashGone.isCompleted) _splashGone.complete();
}

/// Keeps the start picture of `web/index.html` until the first picture of the
/// app is the right one: the sign-in page or the person's own screen, in the
/// app's letters. Without it the orbit would show twice, and then text that
/// changes its letters. Call it just before `runApp`, on the web only.
///
/// After [limit] the app opens as it is, on the splash if need be.
Future<void> openWhenReady(
  WidgetsBinding binding,
  Future<void> ready, {
  Duration limit = const Duration(seconds: 5),
}) async {
  binding.deferFirstFrame();
  try {
    await _firstScreen(binding, ready).timeout(limit);
  } catch (_) {
    // Slow, or a font that cannot be read: no reason to stay shut.
  } finally {
    binding.allowFirstFrame();
  }
}

Future<void> _firstScreen(WidgetsBinding binding, Future<void> ready) async {
  await ready;
  // Building the page is what asks for its fonts.
  await binding.endOfFrame;
  await GoogleFonts.pendingFonts();
}
