import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/downloads.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import '../widgets/scope_bar.dart';

/// UC-08 / FR-10 — the MIS, by date.
///
/// Cut by GRN date, upload date or packing date over any range, filtered by
/// invoice, vendor, part, status, table and member, and viewed line-wise or
/// grouped by date, invoice, part, vendor, table or member. Every view
/// exports as shown; "Transactions" exports one row per packing record.
class MisScreen extends ConsumerStatefulWidget {
  const MisScreen({super.key});

  @override
  ConsumerState<MisScreen> createState() => _MisScreenState();
}

const _views = <String, String>{
  'line': 'Line-wise (part per invoice)',
  'date': 'Date-wise',
  'inv': 'Invoice-wise',
  'part': 'Part-wise',
  'vendor': 'Vendor-wise',
  'table': 'Table-wise',
  'member': 'Member-wise',
};

const _statuses = ['Pending', 'Allocated', 'In Progress', 'Exception', 'Completed'];

class _MisScreenState extends ConsumerState<MisScreen> {
  final _q = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _q.text = ref.read(misFilterProvider).q;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _setFilter(MisFilter f) => ref.read(misFilterProvider.notifier).set(f);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(misProvider);
    final facets = ref.watch(misFacetsProvider).value;
    final f = ref.watch(misFilterProvider);
    final scope = ref.watch(misScopeProvider);

    Widget drop(String label, String value, List<(String, String)> items, MisFilter Function(String) apply) =>
        Field(
          label: label,
          bottom: 0,
          child: SpdDropdown<String>(
            dense: true,
            value: items.any((i) => i.$1 == value) ? value : '',
            items: [
              for (final (v, t) in items) DropdownMenuItem(value: v, child: Text(t, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => _setFilter(apply(v ?? '')),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeader(
        crumb: 'Reports',
        accent: 'MIS',
        title: 'MIS report',
        blurb: 'Pick the dates and what they are matched against: GRN date (when the stores received it), '
            'upload date (when the GRN was imported) or packing date (when the floor packed it). '
            'Packed figures follow the dates; Pending is always what is still left on the line today. '
            'Excel/CSV export exactly the view on screen; Transactions exports one row per packing record '
            'with GRN Date and GRN Qty alongside.',
        actions: [
          GhostButton(label: 'Excel', icon: Icons.download_rounded, onPressed: () => _export('xlsx', f.dim)),
          GhostButton(label: 'CSV', icon: Icons.download_rounded, onPressed: () => _export('csv', f.dim)),
          GhostButton(label: 'Transactions', icon: Icons.receipt_long_rounded, onPressed: () => _export('xlsx', 'txn')),
        ],
      ),
      ScopeBar(provider: misScopeProvider, allowOpen: false),
      FilterBar(
        onReset: f.isEmpty
            ? null
            : () {
                _q.clear();
                _setFilter(MisFilter(dim: f.dim));
              },
        children: [
          drop('View', f.dim, [for (final e in _views.entries) (e.key, e.value)], (v) => f.copyWith(dim: v.isEmpty ? 'line' : v)),
          Field(
            label: 'Part / description',
            bottom: 0,
            child: SizedBox(
              height: 32,
              child: TextField(
                controller: _q,
                style: body(size: 12.5),
                decoration: InputDecoration(
                  hintText: 'Part no. or text',
                  prefixIcon: Icon(Icons.search_rounded, size: 14, color: Brand.txt3),
                  prefixIconConstraints: const BoxConstraints(minWidth: 28),
                ),
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), () {
                    if (mounted) _setFilter(ref.read(misFilterProvider).copyWith(q: v.trim()));
                  });
                },
              ),
            ),
          ),
          drop('Invoice', f.invoice, [('', 'All invoices'), for (final i in facets?.invoices ?? const <String>[]) (i, i)],
              (v) => f.copyWith(invoice: v)),
          drop('Vendor', f.vendor, [('', 'All vendors'), for (final v in facets?.vendors ?? const <String>[]) (v, v)],
              (v) => f.copyWith(vendor: v)),
          drop('Status', f.status, [('', 'All statuses'), for (final s in _statuses) (s, s)], (v) => f.copyWith(status: v)),
          drop('Table', f.table, [('', 'All tables'), for (final t in facets?.tables ?? const <String>[]) (t, t)],
              (v) => f.copyWith(table: v)),
          drop('Member', f.member,
              [('', 'All members'), for (final m in facets?.members ?? const <Map<String, dynamic>>[]) ('${m['id']}', '${m['name']}')],
              (v) => f.copyWith(member: v)),
        ],
      ),
      async.when(
        skipLoadingOnReload: true,
        loading: () => const SpdLoader(),
        error: (e, _) => ErrorPanel(message: '$e', onRetry: () => ref.invalidate(misProvider)),
        data: (page) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Kpis(stats: page.stats),
          const SizedBox(height: 8),
          SectionTitle(
            _views[page.dim] ?? 'MIS',
            trailing: '${page.rows.length} row${page.rows.length == 1 ? '' : 's'} · '
                '${page.scopeLabel.isEmpty ? scope.label : page.scopeLabel}',
          ),
          _MisTable(page: page),
        ]),
      ),
    ]);
  }

  Future<void> _export(String format, String dim) async {
    final scope = ref.read(misScopeProvider);
    final f = ref.read(misFilterProvider).copyWith(dim: dim);
    try {
      final bytes = await ref.read(repositoryProvider).export(key: 'mis', format: format, query: f.query(scope));
      final what = dim == 'txn' ? 'Transactions' : (_views[dim] ?? dim).split(' ').first.replaceAll('-wise', 'wise');
      final name = 'SPD_MIS_${what}_${scope.fileTag}.$format';
      await saveBytes(
        filename: name,
        bytes: bytes,
        mime: format == 'csv' ? 'text/csv' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) Toast.ok(context, '${format.toUpperCase()} export ready', '$name is in your downloads.');
    } on ApiException catch (e) {
      if (mounted) Toast.warn(context, 'Nothing exported', e.message);
    }
  }
}

/// The totals for the whole selection, in one compact strip.
class _Kpis extends StatelessWidget {
  const _Kpis({required this.stats});

  final ShiftStats stats;

  @override
  Widget build(BuildContext context) => ResponsiveGrid(columns: 8, children: [
        KpiCard(icon: Icons.inventory_outlined, value: nf(stats.grn), caption: 'GRN qty'),
        KpiCard(
          icon: Icons.check_rounded,
          value: nf(stats.packed),
          caption: 'Packed qty',
          gradient: true,
          extra: DeltaChip('${stats.completionPct}%'),
        ),
        KpiCard(icon: Icons.schedule_rounded, value: nf(stats.pending), caption: 'Pending qty'),
        KpiCard(
          icon: Icons.format_list_bulleted_rounded,
          value: '${stats.linesPacked} / ${stats.lines}',
          caption: 'Lines done',
        ),
        KpiCard(icon: Icons.receipt_outlined, value: '${stats.invoices}', caption: 'Invoices'),
        KpiCard(icon: Icons.inventory_2_outlined, value: nf(stats.pouches), caption: 'Pouches'),
        KpiCard(icon: Icons.all_inbox_rounded, value: nf(stats.boxes), caption: 'Boxes'),
        KpiCard(
          icon: Icons.remove_circle_outline_rounded,
          value: nf(stats.adjusted),
          caption: 'Written off · ${stats.exceptions} exc.',
        ),
      ]);
}

/// The table changes shape with the view.
class _MisTable extends StatelessWidget {
  const _MisTable({required this.page});

  final MisPage page;

  static const _empty = 'Nothing in this date range matches the filters.';

  @override
  Widget build(BuildContext context) {
    final rows = page.rows;
    final packedBasis = page.basis == 'packed';

    if (page.dim == 'line') {
      return SpdTable(
        columns: const [
          SpdCol('GRN Date', width: 90),
          SpdCol('Uploaded', width: 90),
          SpdCol('Invoice', width: 96),
          SpdCol('Vendor', width: 130),
          SpdCol('Part No.', width: 110),
          SpdCol('Description', width: 170),
          SpdCol('GRN Qty', right: true, width: 70),
          SpdCol('Packed', right: true, width: 66),
          SpdCol('Pending', right: true, width: 66),
          SpdCol('Pch', right: true, width: 44),
          SpdCol('Box', right: true, width: 40),
          SpdCol('Last packed', width: 96),
          SpdCol('Tables', width: 70),
          SpdCol('Written off', width: 150),
          SpdCol('Status', width: 94),
        ],
        rows: [
          for (final r in rows)
            SpdRow([
              monoCell(fmtD(r.grnDate)),
              monoCell(fmtD(r.uploadedOn)),
              monoCell(r.invoiceNo),
              cell(r.vendor),
              strongCell(r.partNo),
              cell(r.partDesc),
              monoCell('${nf(r.grnQty)} ${r.uom}'.trim()),
              monoCell(
                packedBasis && r.packed != r.packedTotal ? '${nf(r.packed)}/${nf(r.packedTotal)}' : nf(r.packed),
                color: Brand.txt,
                weight: FontWeight.w700,
              ),
              monoCell(nf(r.pending), color: r.pending > 0 ? Brand.warn : null),
              monoCell('${r.pouches}'),
              monoCell('${r.boxes}'),
              monoCell(r.lastPacked == null ? '' : fmtDateTime(r.lastPacked)),
              monoCell(r.tables.join(', ')),
              /* BR-01: the reason sits next to the status it explains. Blank,
                 not a dash, for the lines nobody adjusted. */
              r.adjustmentReason.isEmpty
                  ? const SizedBox.shrink()
                  : Tooltip(
                      message: r.adjustmentReason,
                      child: cell('${nf(r.adjusted)} · ${r.adjustmentReason}'),
                    ),
              StatusPill(r.status),
            ]),
        ],
        emptyMessage: _empty,
      );
    }

    // Table, member and packing-date views are built from packing records.
    final byWork = page.dim == 'table' || page.dim == 'member' || (page.dim == 'date' && packedBasis);
    if (byWork) {
      final first = switch (page.dim) { 'table' => 'Table', 'member' => 'Member', _ => 'Packing date' };
      return SpdTable(
        columns: [
          SpdCol(first, width: page.dim == 'member' ? 150 : 100),
          if (page.dim != 'date') SpdCol(page.dim == 'member' ? 'Table' : 'Member', width: page.dim == 'member' ? 70 : 140),
          const SpdCol('Invoices', right: true, width: 66),
          const SpdCol('Lines', right: true, width: 56),
          const SpdCol('GRN Qty (lines)', right: true, width: 100),
          const SpdCol('Packed', right: true, width: 80),
          const SpdCol('Pouches', right: true, width: 66),
          const SpdCol('Boxes', right: true, width: 56),
          const SpdCol('Txns', right: true, width: 50),
          const SpdCol('Minutes', right: true, width: 64),
          const SpdCol('Qty / hr', right: true, width: 64),
        ],
        rows: [
          for (final r in rows)
            SpdRow([
              switch (page.dim) {
                'member' => personCell(r.label),
                'date' => strongCell(fmtD(r.key)),
                _ => strongCell(r.key),
              },
              if (page.dim != 'date') page.dim == 'member' ? monoCell(r.tableNo ?? '') : cell(r.memberName ?? ''),
              monoCell('${r.invoices}'),
              monoCell('${r.lines}'),
              monoCell(nf(r.grnQty)),
              monoCell(nf(r.qty), color: Brand.txt, weight: FontWeight.w700),
              monoCell(nf(r.pouches)),
              monoCell(nf(r.boxes)),
              monoCell('${r.txns}'),
              monoCell('${r.minutes}'),
              monoCell(r.perHour == null ? '' : nf(r.perHour)),
            ]),
        ],
        emptyMessage: _empty,
      );
    }

    // Date (GRN/upload basis), invoice, part and vendor views: grouped lines.
    final first = switch (page.dim) {
      'date' => page.basis == 'upload' ? 'Upload date' : 'GRN date',
      'inv' => 'Invoice',
      'part' => 'Part No.',
      _ => 'Vendor',
    };
    String range(String v) {
      if (v.isEmpty) return '';
      final p = v.split('..');
      return p.length == 2 ? '${fmtD(p[0])} – ${fmtD(p[1])}' : fmtD(v);
    }

    return SpdTable(
      columns: [
        SpdCol(first, width: page.dim == 'vendor' ? 170 : 110),
        if (page.dim == 'part') const SpdCol('Description', width: 170),
        if (page.dim == 'inv') const SpdCol('Vendor', width: 150),
        if (page.dim != 'date') const SpdCol('GRN Date', width: 130),
        if (page.dim != 'inv') const SpdCol('Invoices', right: true, width: 64),
        if (page.dim != 'part') const SpdCol('Parts', right: true, width: 52),
        const SpdCol('Lines done', right: true, width: 76),
        const SpdCol('GRN Qty', right: true, width: 76),
        const SpdCol('Packed', right: true, width: 76),
        const SpdCol('Pending', right: true, width: 72),
        const SpdCol('%', right: true, width: 44),
        const SpdCol('Pouches', right: true, width: 62),
        const SpdCol('Boxes', right: true, width: 52),
        const SpdCol('Txns', right: true, width: 48),
        const SpdCol('Written off', right: true, width: 76),
      ],
      rows: [
        for (final r in rows)
          SpdRow([
            page.dim == 'date' ? strongCell(fmtD(r.key)) : (page.dim == 'vendor' ? cell(r.key) : strongCell(r.key)),
            if (page.dim == 'part') cell(r.partDesc),
            if (page.dim == 'inv') cell(r.vendor),
            if (page.dim != 'date') monoCell(range(r.grnDate)),
            if (page.dim != 'inv') monoCell('${r.invoices}'),
            if (page.dim != 'part') monoCell('${r.parts}'),
            monoCell('${r.linesDone}/${r.lines}'),
            monoCell(nf(r.grnQty)),
            monoCell(nf(r.packed), color: Brand.txt, weight: FontWeight.w700),
            monoCell(nf(r.pending), color: r.pending > 0 ? Brand.warn : null),
            monoCell('${pct(r.packed, r.grnQty)}'),
            monoCell(nf(r.pouches)),
            monoCell(nf(r.boxes)),
            monoCell('${r.txns}'),
            monoCell(r.adjusted == 0 ? '' : nf(r.adjusted)),
          ]),
      ],
      emptyMessage: _empty,
    );
  }
}
