import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:spd_frontend/core/api.dart';
import 'package:spd_frontend/core/scope.dart';
import 'package:spd_frontend/data/repository.dart';

/// The contract between the repository and the running API.
///
/// Every model getter here reads a raw map with a fallback — `raw['part_no'] ??
/// ''`, `numOf(raw['grn_qty'])`. That is what keeps the console from throwing on
/// a partial response, and it is also what makes a renamed or dropped server
/// field completely silent: the cell renders empty, the quantity renders zero,
/// and nothing anywhere says why. No unit test catches it either, because every
/// fixture in the suite is written to match the getters.
///
/// So this signs in against the real server and asserts that the fields the
/// seeded shift guarantees are actually populated. A field that arrives under a
/// different name fails here rather than showing up as a blank column on the
/// floor.
///
/// Needs the API on :4100 with the demo seed. Skips itself when there is none,
/// so `flutter test` still runs anywhere.
void main() {
  late SpdRepository repo;
  String? skip;

  setUpAll(() async {
    // The test framework answers every request with a 400. This file wants the
    // real server.
    HttpOverrides.global = null;
    final api = ApiClient(baseUrl: 'http://localhost:4100/api');
    repo = SpdRepository(api);
    try {
      final res = await repo.login(userId: 'sup.rmenon', password: 'vistar@2026');
      api.setToken(res.token);
    } catch (err) {
      skip = 'the SPD API is not reachable on :4100 — contract tests skipped ($err)';
    }
  });

  /// Runs [body] against the seed's whole year, or skips when there is no server.
  ///
  /// markTestSkipped, not an early return: a test's own  argument is
  /// evaluated when the test is registered, which is before setUpAll has had a
  /// chance to discover whether the API is there. Returning quietly instead
  /// reported fifteen passes against no server at all — a green suite proving
  /// nothing, which is worse than a red one.
  void contract(String name, Future<void> Function(DateScope scope) body) {
    test(name, () async {
      if (skip != null) {
        markTestSkipped(skip!);
        return;
      }
      // The seed's GRN dates are in 2026; a whole-year range covers them all.
      await body(DateScope(
        preset: ScopePreset.custom,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 12, 31),
      ));
    });
  }

  /* ---- the scope -------------------------------------------------------- */

  contract('open work and a date range both return lines; no scope is refused', (scope) async {
    final open = await repo.lines(scope: DateScope.open);
    final dated = await repo.lines(scope: scope);
    expect(dated.lines, isNotEmpty);
    expect(open.lines.every((l) => l.pending > 0 || l.status == 'Exception' || l.status == 'In Progress'), isTrue,
        reason: 'open work should only carry lines with something left');
  });

  /* ---- GRN lines: the table every screen is built on -------------------- */

  contract('a GRN line arrives with every column the lines table shows', (scope) async {
    final page = await repo.lines(scope: scope);
    expect(page.lines, isNotEmpty);

    for (final l in page.lines) {
      expect(l.id, isNotEmpty);
      expect(l.invoiceNo, isNotEmpty, reason: '${l.id} has no invoice number');
      expect(l.partNo, isNotEmpty, reason: '${l.id} has no part number');
      expect(l.partDesc, isNotEmpty, reason: '${l.id} has no description');
      expect(l.uom, isNotEmpty, reason: '${l.id} has no UOM');
      expect(l.vendor, isNotEmpty, reason: '${l.id} has no vendor');
      expect(l.grnDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')), reason: '${l.id} date');
      expect(l.grnQty, greaterThan(0), reason: '${l.id} has no GRN quantity');
      expect(l.status, isNotEmpty, reason: '${l.id} has no status');
      // BR-01 is derived on the server; if the field were renamed this would
      // read zero and every pending figure on every screen would be wrong.
      expect(l.pending, l.grnQty - l.packed, reason: '${l.id} BR-01');
      expect(l.labelCount, greaterThan(0), reason: '${l.id} would print no labels');
    }

    expect(page.invoices, isNotEmpty, reason: 'the invoice filter would be empty');
    expect(page.vendors, isNotEmpty, reason: 'the vendor filter would be empty');
  });

  contract('a split line carries its MOQ (FR-3.5)', (scope) async {
    final page = await repo.lines(scope: scope);
    final split = page.lines.where((l) => l.moq != null).toList();
    expect(split, isNotEmpty, reason: 'the seed should demonstrate the MOQ split');
    for (final l in split) {
      expect(l.moq, greaterThan(0));
      expect(l.labelCount, (l.grnQty / l.moq!).ceil(), reason: '${l.id} label count');
    }
  });

  /* ---- the drill-down -------------------------------------------------- */

  contract('a line detail carries its transactions, times and people', (scope) async {
    final page = await repo.lines(scope: scope);
    final withTxns = page.lines.firstWhere((l) => l.txns > 0);
    final detail = await repo.line(withTxns.id);

    expect(detail.txns, isNotEmpty);
    for (final t in detail.txns) {
      expect(t.id, isNotEmpty);
      expect(t.tableNo, isNotEmpty, reason: '${t.id} has no table');
      expect(t.memberName, isNotEmpty,
          reason: '${t.id} has no member name — the drill-down would show a blank column');
      expect(t.startAt, isNotNull, reason: '${t.id} has no start time (FR-6.2)');
      expect(['Started', 'Submitted', 'Exception'], contains(t.status));
      if (!t.running) {
        expect(t.submitAt, isNotNull, reason: '${t.id} is submitted with no submit time');
        expect(t.elapsed, isNotNull, reason: '${t.id} duration cannot be computed');
      }
    }
  });

  /* ---- the dashboard --------------------------------------------------- */

  contract('the sidebar counts are the dashboard\'s own figures', (scope) async {
    for (final s in [scope, DateScope.open]) {
      final counts = await repo.sidebarCounts(s);
      final stats = (await repo.dashboard(s)).stats;
      expect(counts.lines, stats.lines);
      expect(counts.excOpen, stats.excOpen);
    }
    expect((await repo.sidebarCounts(scope)).lines, greaterThan(0));
    expect((await repo.sidebarCounts(scope)).refreshSeconds, greaterThan(0));
  });

  contract('the dashboard carries its stats, tables and members', (scope) async {
    final d = await repo.dashboard(scope);

    expect(d.stats.grn, greaterThan(0), reason: 'total GRN quantity');
    expect(d.stats.packed, greaterThanOrEqualTo(0));
    expect(d.stats.pending, d.stats.grn - d.stats.packed, reason: 'BR-01 on the dashboard');
    expect(d.batchId, isNotEmpty, reason: 'the batch id tile would be blank');

    expect(d.tables, isNotEmpty);
    for (final t in d.tables) {
      expect(t.tableNo, isNotEmpty);
      expect(t.status, isNotEmpty, reason: '${t.tableNo} has no status');
    }

    expect(d.members, isNotEmpty);
    for (final m in d.members) {
      expect(m.name, isNotEmpty, reason: 'a member row with no name');
    }
  });

  /* ---- allocations, labels, review, reports ----------------------------- */

  contract('an allocation says who made it and when', (scope) async {
    final list = await repo.allocations(scope);
    expect(list, isNotEmpty);
    for (final a in list) {
      expect(a.id, isNotEmpty);
      expect(a.tableNo, isNotEmpty);
      expect(a.partNo, isNotEmpty, reason: '${a.id} has no part number');
      expect(a.invoiceNo, isNotEmpty, reason: '${a.id} has no invoice');
      expect(a.allocatedByName, isNotEmpty, reason: '${a.id} has no "by" name');
      expect(a.allocatedAt, isNotNull, reason: '${a.id} has no timestamp');
      expect(a.grnQty, greaterThan(0));
    }
  });

  contract('a label preview carries its codes and every printed field', (scope) async {
    final page = await repo.lines(scope: scope);
    final p = await repo.labelPreview(page.lines.first.id);

    expect(p.template, isNotEmpty);
    expect(p.labels, isNotEmpty, reason: 'a line that prints no labels at all');
    for (final u in p.labels) {
      expect(u.payload, isNotEmpty);
      expect(u.qty, greaterThan(0));
      expect(u.of, greaterThanOrEqualTo(u.index));
      // A square matrix; a flattened or transposed one would still render.
      expect(u.qr, isNotEmpty, reason: 'no QR modules');
      expect(u.qr.every((row) => row.length == u.qr.length), isTrue,
          reason: 'the QR is ${u.qr.length} rows of varying width');
    }
  });

  contract('the review page carries its exceptions with their detail', (scope) async {
    final r = await repo.review(scope);
    expect(r.exceptions, isNotEmpty, reason: 'the seed has a deliberate over-pack');
    for (final e in r.exceptions) {
      expect(e.id, isNotEmpty);
      expect(e.type, isNotEmpty);
      expect(e.detail, isNotEmpty, reason: '${e.id} has no detail — the row would be blank');
      expect(e.partNo, isNotEmpty, reason: '${e.id} has no part number');
    }
  });

  contract('the MIS carries rows for every dimension (FR-10.2)', (scope) async {
    for (final dim in ['line', 'date', 'inv', 'part', 'vendor', 'table', 'member']) {
      final m = await repo.mis(scope: scope, dim: dim);
      expect(m.rows, isNotEmpty, reason: 'the $dim-wise MIS is empty');
      for (final row in m.rows) {
        expect(row.label, isNotEmpty, reason: 'a $dim row with no label');
        expect(row.grnQty, greaterThan(0), reason: 'a $dim row with no GRN quantity');
        if (dim == 'line') {
          expect(row.grnDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')), reason: 'line row GRN date');
        }
      }
    }
    // Packing-date basis: the figures follow the days the floor packed.
    final packed = await repo.mis(scope: scope.copyWith(basis: ScopeBasis.packed), dim: 'date');
    expect(packed.rows, isNotEmpty, reason: 'the packing-date MIS is empty');
    for (final row in packed.rows) {
      expect(row.qty, greaterThan(0));
    }
  });

  contract('the audit trail carries actor, action and time (NFR-3.3)', (scope) async {
    final a = await repo.audit();
    expect(a.entries, isNotEmpty);
    for (final e in a.entries) {
      expect(e.action, isNotEmpty);
      expect(e.at, isNotNull, reason: 'an audit entry with no timestamp');
    }
    expect(a.actions, isNotEmpty, reason: 'the action filter would be empty');
  });

  contract('the config carries every FR-13.2 setting', (scope) async {
    final c = await repo.config();
    expect(c.threshold, greaterThan(0));
    expect(c.hourly, greaterThan(0));
    expect(c.refresh, greaterThan(0));
    expect(c.labelTpl, isNotEmpty);
    expect(c.emails, isNotEmpty);
    expect(c.grnCols.length, greaterThanOrEqualTo(3));
    expect(c.grnColsOptional, contains('MOQ'), reason: 'FR-3.5 reads MOQ from this list');
  });

  contract('the import history carries file, uploader and counts (FR-1.6)', (scope) async {
    final list = await repo.grnBatches();
    expect(list, isNotEmpty);
    for (final b in list) {
      expect(b.id, isNotEmpty);
      expect(b.fileName, isNotEmpty, reason: '${b.id} has no file name');
      expect(b.grnFrom, isNotEmpty, reason: '${b.id} has no GRN date');
      expect(b.uploadedByName, isNotEmpty, reason: '${b.id} has no uploader');
      expect(b.uploadedAt, isNotNull);
      expect(b.rowCount, greaterThan(0));
    }
  });

  contract('the user roster carries names, codes and roles (FR-13.1)', (scope) async {
    final users = await repo.users();
    expect(users, isNotEmpty);
    for (final u in users) {
      expect(u.id, isNotEmpty);
      expect(u.name, isNotEmpty, reason: '${u.id} has no name');
      expect(u.empCode, isNotEmpty, reason: '${u.id} has no employee code');
      expect(['Supervisor', 'Member', 'Administrator', 'Management'], contains(u.role));
    }
  });

  contract('the hourly reports carry their figures (FR-8.3)', (scope) async {
    final h = await repo.hourly(from: '2026-01-01', to: '2026-12-31');
    expect(h.reports, isNotEmpty, reason: 'the seed writes hourly reports');
    for (final r in h.reports) {
      expect(r.id, isNotEmpty);
      expect(r.generatedAt, isNotNull, reason: '${r.id} has no generated time');
      // The email subject is built from this. A missing field does not show up
      // as a blank column here — it shows up as a gap inside a sentence:
      // "Hourly Status ·  · 10:58". The list query did not join it, though the
      // detail query always had.
      expect(r.shiftLabel, isNotEmpty,
          reason: '${r.id} has no shift label — the email subject would read '
              '"Hourly Status ·  · <time>"');
    }
  });

  contract('the facets feed every filter dropdown', (scope) async {
    final f = await repo.facets(scope);
    expect(f.invoices, isNotEmpty, reason: 'the invoice filter would be empty');
    expect(f.tables, isNotEmpty, reason: 'the table filter would be empty');
  });
}
