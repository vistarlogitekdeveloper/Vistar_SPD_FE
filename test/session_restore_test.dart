import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spd_frontend/app.dart';
import 'package:spd_frontend/core/api.dart';
import 'package:spd_frontend/data/providers.dart';
import 'package:spd_frontend/ui/shell.dart';
import 'package:spd_frontend/ui/splash_screen.dart';

/// Answers GET /auth/me with the steps of [script], the last one for ever: an
/// int is that HTTP status, 'drop' a dropped connection, 'page' the sign-in
/// page of a Wi-Fi network instead of an answer, 'blocked' a proxy's own 403, a
/// Completer an answer that waits for it. Everything else gets an empty answer.
class _Server implements HttpClientAdapter {
  _Server(this.script);
  List<Object> script;

  /// The tokens /auth/me was asked with, in order.
  final asked = <String>[];

  static const _user = {
    'id': 'tm.anita', 'name': 'Anita Varma', 'emp_code': 'E-001',
    'role': 'Member', 'table_no': 'T-01', 'active': true,
  };

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (o.path != '/auth/me') return _json(200, {});
    asked.add('${o.headers['Authorization']}'.replaceFirst('Bearer ', ''));
    var step = script.first;
    if (script.length > 1) script = script.sublist(1);
    if (step is Completer<Object>) step = await step.future;
    if (step == 'drop') {
      throw DioException.connectionError(requestOptions: o, reason: 'XMLHttpRequest onError');
    }
    if (step == 'page' || step == 'blocked') {
      return ResponseBody.fromString('<html>Plant Wi-Fi</html>', step == 'page' ? 200 : 403, headers: {
        Headers.contentTypeHeader: ['text/html'],
      });
    }
    return step == 200 ? _json(200, {'user': _user}) : _json(step as int, {'error': 'server says $step'});
  }

  ResponseBody _json(int status, Object data) =>
      ResponseBody.fromString(jsonEncode(data), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

final _login = find.text('Sign in to SPD');
final _home = find.byType(AppShell);
final _unreachable = find.text('Cannot reach the server');

void main() {
  late SharedPreferences prefs;
  String? saved() => prefs.getString('spd.auth.token');

  /// The real app, past its 2.2 second splash.
  Future<ProviderContainer> open(WidgetTester t, _Server server, {String? token = 'kept', String at = '/'}) async {
    t.view.physicalSize = const Size(1440, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    t.platformDispatcher.defaultRouteNameTestValue = at;
    addTearDown(t.platformDispatcher.clearDefaultRouteNameTestValue);
    SharedPreferences.setMockInitialValues({'spd.auth.token': ?token});
    prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(ApiClient(baseUrl: 'http://127.0.0.1:1/api', adapter: server)),
      ],
      child: const SpdApp(),
    ));
    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)), listen: false);
    await t.pump(const Duration(milliseconds: 2300));
    await settle(t);
    return c;
  }

  for (final down in ['drop', 500, 503, 429, 'page', 'blocked']) {
    testWidgets('no answer at start ($down): the session is kept, and it says so', (t) async {
      final c = await open(t, _Server([down]));
      expect(saved(), 'kept');
      expect(_unreachable, findsOneWidget);
      expect(_login, findsNothing);
      expect(_home, findsNothing);
      expect(c.read(sessionProvider).signedIn, isFalse);
      await close(t);
    });
  }

  for (final refusal in [401, 403]) {
    testWidgets('a refusal at start ($refusal) signs out', (t) async {
      final c = await open(t, _Server([refusal]));
      expect(saved(), isNull);
      expect(c.read(apiClientProvider).token, isNull);
      expect(_login, findsOneWidget);
      await close(t);
    });
  }

  testWidgets('it opens by itself once the server answers', (t) async {
    final server = _Server(['drop']);
    final c = await open(t, server);
    await t.pump(const Duration(seconds: 10));
    await settle(t);
    expect(_unreachable, findsOneWidget);
    expect(server.asked, ['kept', 'kept']);
    server.script = [200];
    await t.pump(const Duration(seconds: 10));
    await settle(t);
    expect(_home, findsOneWidget);
    expect(c.read(sessionProvider).signedIn, isTrue);
    expect(saved(), 'kept');
    await t.pump(const Duration(minutes: 1));
    expect(server.asked, hasLength(3), reason: 'and stops asking');
    await close(t);
  });

  testWidgets('Try again asks at once, and only once', (t) async {
    final answer = Completer<Object>();
    final server = _Server(['drop', answer]);
    await open(t, server);
    await t.tap(find.text('Try again'));
    await settle(t);
    expect(_unreachable, findsNothing);
    expect(find.byType(SplashScreen), findsOneWidget, reason: 'the loader while it asks');
    await t.pump(const Duration(seconds: 11));
    expect(server.asked, hasLength(2));
    answer.complete(200);
    await settle(t);
    expect(_home, findsOneWidget);
    await close(t);
  });

  testWidgets('a server that takes the question and never answers', (t) async {
    final server = _Server([Completer<Object>()]);
    await open(t, server);
    expect(_unreachable, findsNothing);
    expect(_login, findsNothing);
    await t.pump(const Duration(seconds: 30));
    await settle(t);
    expect(_unreachable, findsOneWidget);
    expect(saved(), 'kept');
    await close(t);
  });

  testWidgets('someone else can sign in instead', (t) async {
    final late = Completer<Object>();
    final server = _Server(['drop', late]);
    final c = await open(t, server);
    await t.pump(const Duration(seconds: 10)); // asks again, and waits
    expect(server.asked, hasLength(2));
    await t.tap(find.text('Sign in as someone else'));
    await settle(t);
    expect(_login, findsOneWidget);
    expect(saved(), isNull);
    expect(c.read(apiClientProvider).token, isNull);
    late.complete(200); // too late: given up
    await t.pump(const Duration(minutes: 1));
    expect(_login, findsOneWidget);
    expect(c.read(sessionProvider).signedIn, isFalse);
    expect(server.asked, hasLength(2));
    await close(t);
  });

  testWidgets('reloaded on a screen: checked first, not sent to the sign-in page', (t) async {
    final server = _Server(['drop']);
    await open(t, server, at: '/my/history');
    expect(_login, findsNothing);
    expect(_unreachable, findsOneWidget);
    server.script = [200];
    await t.tap(find.text('Try again'));
    await settle(t);
    expect(_home, findsOneWidget);
    await close(t);
  });

  testWidgets('reloaded on a screen with the server there: still signed in', (t) async {
    await open(t, _Server([200]), at: '/my/history');
    expect(_login, findsNothing);
    expect(_home, findsOneWidget);
    await close(t);
  });

  testWidgets('without a saved session: the sign-in page, and nothing asked', (t) async {
    final server = _Server([200]);
    await open(t, server, token: null, at: '/my/history');
    expect(_login, findsOneWidget);
    expect(server.asked, isEmpty);
    await close(t);
  });
}

/// Not pumpAndSettle: a loader never settles.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Ends the app once its fonts have loaded: one that loads later asks for a
/// frame after the test, which fails it.
Future<void> close(WidgetTester t) async {
  await t.runAsync(GoogleFonts.pendingFonts);
  await t.pump();
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump();
}
