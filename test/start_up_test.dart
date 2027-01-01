// On the web the page shows a start picture while the app loads, so the splash
// need not hold anyone up for its animation, and the first picture of the app
// waits until it is the right one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spd_frontend/core/start_up.dart';
import 'package:spd_frontend/data/providers.dart';
import 'package:spd_frontend/ui/splash_screen.dart';

void main() {
  Future<void> open(WidgetTester t, {required Duration hold}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      child: MaterialApp.router(
        routerConfig: GoRouter(initialLocation: '/splash', routes: [
          GoRoute(path: '/splash', builder: (_, _) => SplashScreen(hold: hold)),
          GoRoute(path: '/login', builder: (_, _) => const Text('the login page')),
        ]),
      ),
    ));
  }

  testWidgets('without a hold the splash makes way at once', (t) async {
    await open(t, hold: Duration.zero);
    await t.pump(const Duration(milliseconds: 1));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('the login page'), findsOneWidget);
  });

  testWidgets('on a tablet app it still plays its animation', (t) async {
    await open(t, hold: const Duration(milliseconds: 2200));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('the login page'), findsNothing);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('the login page'), findsOneWidget);
  });

  testWidgets('the first picture waits for the splash to go', (t) async {
    t.binding.resetFirstFrameSent();
    final gone = Completer<void>();
    unawaited(openWhenReady(t.binding, gone.future));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    expect(t.binding.sendFramesToEngine, isFalse);
    gone.complete();
    await t.pump();
    await t.pump();
    await t.pump();
    expect(t.binding.sendFramesToEngine, isTrue);
  });

  testWidgets('but not for ever', (t) async {
    t.binding.resetFirstFrameSent();
    unawaited(openWhenReady(t.binding, Completer<void>().future));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
    expect(t.binding.sendFramesToEngine, isFalse);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(t.binding.sendFramesToEngine, isTrue);
  });
}
