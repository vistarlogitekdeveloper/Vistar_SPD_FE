import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:spd_frontend/core/api.dart';
import 'package:spd_frontend/core/scope.dart';
import 'package:spd_frontend/core/theme.dart';
import 'package:spd_frontend/data/providers.dart';
import 'package:spd_frontend/data/repository.dart';
import 'package:spd_frontend/models/models.dart';
import 'package:spd_frontend/ui/supervisor/review_screen.dart';

/// The exception dialog must close itself, and only itself.
///
/// In the app every screen sits in the ShellRoute's own navigator, while a
/// dialog opens on the root one above it. A dialog that is closed with the
/// screen's context pops the screen instead, leaving a blank page. So the
/// screen is mounted here under a nested navigator, as it is in the app.
void main() {
  for (final button in ['Save & resolve', 'Save remarks', 'Cancel']) {
    testWidgets('"$button" closes the dialog and leaves the review screen', (tester) async {
      tester.view.physicalSize = const Size(1600, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _ReviewRepo();
      await tester.pumpWidget(ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildTheme(light: true),
          home: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: SingleChildScrollView(child: ReviewScreen())),
            ),
          ),
        ),
      ));
      await _settle(tester);

      await tester.tap(find.text('Review').last);
      await _settle(tester);
      expect(find.byType(Dialog), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Recounted at the table.');
      await tester.tap(find.text(button));
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(Dialog), findsNothing, reason: 'the dialog stayed open');
      expect(find.byType(ReviewScreen), findsOneWidget, reason: 'the page was closed with the dialog');
      expect(repo.saved, button == 'Cancel' ? isEmpty : [button == 'Save & resolve']);

      // Let the toast's timer run out before the test ends.
      await tester.pump(const Duration(seconds: 10));
    });
  }
}

/// Not pumpAndSettle: the loader and the backdrop animate for ever.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _ReviewRepo extends SpdRepository {
  _ReviewRepo() : super(ApiClient(baseUrl: 'http://127.0.0.1:1/api'));

  /// The `resolve` flag of every save, in order.
  final saved = <bool>[];

  static const _line = {
    'id': 'L0001', 'invoice_no': 'INV-1', 'part_no': 'WB-3105', 'uom': 'NOS',
    'grn_date': '2026-09-09', 'grn_qty': 100, 'packed': 95, 'pending': 5, 'status': 'Exception',
  };

  @override
  Future<ReviewPage> review(DateScope scope, {bool openExceptions = false}) async => ReviewPage(
        shift: Shift(const {}),
        stats: ShiftStats(const {'grn': 100, 'packed': 95, 'pending': 5, 'lines': 1}),
        exceptions: [
          SpdException(const {
            'id': 'EX001', 'line_id': 'L0001', 'type': 'Abnormal Entry', 'detail': 'Above the threshold.',
            'part_no': 'WB-3105', 'invoice_no': 'INV-1', 'grn_qty': 100, 'status': 'Open',
          }),
        ],
        tables: const [],
        members: const [],
        canFinalise: false,
      );

  @override
  Future<LineDetail> line(String id) async =>
      LineDetail(line: GrnLine(_line), txns: const [], exceptions: const [], allocations: const []);

  @override
  Future<SpdConfig> config() async => SpdConfig.empty();

  @override
  Future<void> annotateException({required String id, required String remarks, bool resolve = false}) async {
    saved.add(resolve);
  }
}
