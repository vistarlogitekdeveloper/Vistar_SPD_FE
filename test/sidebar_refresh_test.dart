import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:spd_frontend/core/api.dart';
import 'package:spd_frontend/core/theme.dart';
import 'package:spd_frontend/data/providers.dart';
import 'package:spd_frontend/models/models.dart';
import 'package:spd_frontend/ui/shell.dart';

/// What an open screen asks the server for, minute after minute.
///
/// The sidebar shows two numbers. It used to load the whole dashboard for
/// them, every line of it, once a minute on every supervisor screen, and once
/// at sign-in on every table tablet. So this counts the requests themselves.
class _Server extends ApiClient {
  _Server() : super(baseUrl: 'http://spd.test/api');

  final asked = <String>[];
  Map<String, dynamic> counts = {'lines': 1234, 'excOpen': 5, 'refreshSeconds': 60};

  int times(String path) => asked.where((p) => p == path).length;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    asked.add(path);
    if (path == '/dashboard/counts') {
      final c = counts;
      if (c.isEmpty) throw ApiException('Something went wrong', statusCode: 500);
      return c;
    }
    return <String, dynamic>{};
  }
}

class _SignedIn extends SessionNotifier {
  _SignedIn(this.role);
  final String role;

  @override
  Session build() => Session(
        token: 't',
        user: SpdUser({'id': 'u1', 'name': 'A Person', 'role': role, 'table_no': role == 'Member' ? 'T-01' : null}),
      );
}

void main() {
  late _Server server;

  Future<void> open(WidgetTester tester, {String role = 'Supervisor', String view = 'supervisor'}) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = _Server();
    final router = GoRouter(initialLocation: '/review', routes: [
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [GoRoute(path: '/review', builder: (_, _) => const Text('A page'))],
      ),
    ]);
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(server),
        sessionProvider.overrideWith(() => _SignedIn(role)),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    container.read(viewRoleProvider.notifier).set(view);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: buildTheme(light: false), routerConfig: router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> minutes(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(seconds: 60));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void life(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  testWidgets('a supervisor screen asks for the counts, never for the dashboard', (tester) async {
    await open(tester);
    expect(find.text('1234'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    await minutes(tester, 3);
    expect(server.times('/dashboard/counts'), 4, reason: 'once at first, then once a minute');
    expect(server.times('/dashboard'), 0);
  });

  testWidgets('the numbers follow the floor', (tester) async {
    await open(tester);
    server.counts = {'lines': 1233, 'excOpen': 0, 'refreshSeconds': 60};
    await minutes(tester, 1);
    expect(find.text('1233'), findsOneWidget);
    expect(find.text('5'), findsNothing, reason: 'nothing open: no badge');
  });

  testWidgets('a missed answer keeps the last numbers', (tester) async {
    await open(tester);
    server.counts = const {};
    await minutes(tester, 1);
    expect(find.text('1234'), findsOneWidget);
  });

  testWidgets('a table tablet does not load the dashboard at sign-in', (tester) async {
    await open(tester, role: 'Member', view: 'member');
    await minutes(tester, 1);
    expect(server.times('/dashboard'), 0);
    expect(server.times('/dashboard/counts'), 0);
    expect(server.times('/my/queue'), greaterThan(1), reason: 'their own queue still refreshes');
  });

  testWidgets('a hidden tab asks for nothing, and catches up once when it returns', (tester) async {
    await open(tester);
    final before = server.times('/dashboard/counts');
    life(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
    await minutes(tester, 5);
    expect(server.times('/dashboard/counts'), before);
    life(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(server.times('/dashboard/counts'), before + 1);
    await minutes(tester, 1);
    expect(server.times('/dashboard/counts'), before + 2, reason: 'and the clock goes on');
  });

  testWidgets('a tab in view keeps refreshing while another window is in use', (tester) async {
    await open(tester);
    final before = server.times('/dashboard/counts');
    life(tester, [AppLifecycleState.inactive]);
    await minutes(tester, 2);
    expect(server.times('/dashboard/counts'), before + 2);
    life(tester, [AppLifecycleState.resumed]);
  });
}
