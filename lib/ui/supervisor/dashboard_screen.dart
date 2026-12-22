import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../data/repository.dart';
import '../widgets/common.dart';
import '../widgets/line_detail.dart';
import '../widgets/scope_bar.dart';

/// UC-09 / FR-11 — the real-time dashboard: headline reconciliation, table- and
/// member-wise productivity, and the colour-coded invoice/part status.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dashboardProvider);
    final role = ref.watch(viewRoleProvider);

    return async.when(
      skipLoadingOnReload: true,
      loading: () => const SpdLoader(),
      error: (e, _) => ErrorPanel(message: '$e', onRetry: () => invalidateAll(ref)),
      data: (d) => _Body(data: d, role: role),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.data, required this.role});

  final DashboardPage data;
  final String role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = data.stats;
    final maxTableQty = data.tables.fold<num>(1, (m, t) => t.packed > m ? t.packed : m);
    final maxMemberQty = data.members.fold<num>(1, (m, x) => x.qty > m ? x.qty : m);

    final occupied = data.tables.where((t) => t.status == 'Occupied').length;
    final wide = MediaQuery.sizeOf(context).width > 1100;

    final tablesPanel = Panel(
      title: 'Tables',
      trailingText: '$occupied / ${data.tables.length} occupied',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (data.tables.isEmpty) Text('No tables set up.', style: body(size: 12, color: Brand.txt3)),
        for (final t in data.tables)
          BarRow(
            label: Text.rich(
              TextSpan(children: [
                TextSpan(text: t.tableNo, style: body(size: 11.5, weight: FontWeight.w700)),
                TextSpan(
                  text: t.memberName == null ? ' · unstaffed' : ' · ${t.memberName!.split(' ').first}',
                  style: body(size: 11.5, weight: FontWeight.w600, color: t.memberName == null ? Brand.txt3 : Brand.txt2),
                ),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            value: '${nf(t.packed)} qty · ${t.lines} lines · ${t.status}',
            percent: pct(t.packed, maxTableQty),
          ),
      ]),
    );

    final membersPanel = Panel(
      title: 'Members',
      trailingText: 'packed in this view',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (data.members.isEmpty) Text('No submissions yet.', style: body(size: 12, color: Brand.txt3)),
        for (final m in data.members)
          BarRow(
            leading: Avatar(m.name, size: 16),
            label: Text(m.name, style: body(size: 11.5, weight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            value: '${nf(m.qty)} qty · ${m.lines} lines · ${m.pouches} pch · ${m.boxes} box',
            percent: pct(m.qty, maxMemberQty),
          ),
      ]),
    );

    final grnPanel = Panel(
      title: 'GRNs still to complete',
      trailingText: '${data.pendingGrns.length} open · oldest first',
      child: SpdTable(
        maxHeight: 300,
        emptyMessage: 'Every GRN uploaded is fully packed.',
        columns: const [
          SpdCol('GRN', width: 96),
          SpdCol('GRN Date', width: 90),
          SpdCol('Lines left', right: true, width: 64),
          SpdCol('Pending', right: true, width: 64),
        ],
        rows: [
          for (final g in data.pendingGrns)
            SpdRow([
              Tooltip(message: '${g['file_name']}', child: monoCell('${g['batch_id']}')),
              monoCell(fmtD(g['grn_date'])),
              monoCell('${g['lines_pending']}/${g['lines']}'),
              monoCell(nf(g['pending_qty']), color: Brand.warn),
            ]),
        ],
      ),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeader(
        crumb: 'Overview',
        accent: 'Live',
        title: 'Dashboard',
        blurbWidget: BlurbText([
          ('Auto-refresh every ${data.refreshSeconds}s while ', false),
          ('Floor live', true),
          (' is on in the top bar. Last updated ', false),
          (fmtTs(data.generatedAt.toIso8601String()), true),
          ('. Pending is always what is left on each line today, whatever dates are picked.', false),
        ]),
        actions: [
          Text('Updated ${fmtTs(data.generatedAt.toIso8601String())}', style: body(size: 11, color: Brand.txt3)),
          GhostButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: () => invalidateAll(ref)),
          if (role == 'supervisor')
            GradButton(label: 'Review', icon: Icons.visibility_outlined, small: true, onPressed: () => context.go('/review')),
        ],
      ),
      ScopeBar(provider: workScopeProvider),

      // FR-11.1 — the headline reconciliation, one compact strip.
      ResponsiveGrid(columns: 8, children: [
        KpiCard(icon: Icons.storage_rounded, value: nf(st.grn), caption: 'GRN qty'),
        KpiCard(
          icon: Icons.check_rounded,
          value: nf(st.packed),
          caption: 'Packed qty',
          gradient: true,
          extra: DeltaChip('${st.completionPct}%'),
        ),
        KpiCard(icon: Icons.schedule_rounded, value: nf(st.pending), caption: 'Pending qty'),
        KpiCard(icon: Icons.format_list_bulleted_rounded, value: '${st.linesPacked} / ${st.lines}', caption: 'Lines packed'),
        KpiCard(icon: Icons.inventory_2_outlined, value: nf(st.pouches), caption: 'Pouches'),
        KpiCard(icon: Icons.all_inbox_rounded, value: nf(st.boxes), caption: 'Boxes'),
        KpiCard(icon: Icons.receipt_long_outlined, value: '${st.txns}', caption: 'Txns · ${data.hourlyCount} hourly today'),
        KpiCard(
          icon: Icons.warning_amber_rounded,
          value: '${st.excOpen}',
          caption: 'Open exceptions',
          extra: st.excOpen > 0 ? const DeltaChip('review', tone: PillTone.bad) : null,
        ),
      ]),
      const SizedBox(height: 8),

      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: tablesPanel),
          const SizedBox(width: 8),
          Expanded(flex: 3, child: membersPanel),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: grnPanel),
        ])
      else ...[
        ResponsiveGrid(columns: 2, children: [tablesPanel, membersPanel]),
        const SizedBox(height: 8),
        grnPanel,
      ],
      const SizedBox(height: 8),

      // FR-11.3 — invoice/part status, colour-coded, with the drill-down.
      SectionTitle('Invoice / part status', trailing: '${data.lines.length} lines · click a row for detail'),
      SpdTable(
        columns: const [
          SpdCol('GRN Date', width: 90),
          SpdCol('Invoice', width: 96),
          SpdCol('Part No.', width: 112),
          SpdCol('Description', width: 180),
          SpdCol('Vendor', width: 140),
          SpdCol('GRN Qty', right: true, width: 72),
          SpdCol('Packed', right: true, width: 68),
          SpdCol('Pending', right: true, width: 68),
          SpdCol('Table(s)', width: 72),
          SpdCol('Status', width: 96),
        ],
        rows: [
          for (final l in data.lines)
            SpdRow(
              [
                monoCell(fmtD(l.grnDate)),
                monoCell(l.invoiceNo),
                strongCell(l.partNo),
                cell(l.partDesc),
                cell(l.vendor),
                monoCell(nf(l.grnQty)),
                monoCell(nf(l.packed), color: Brand.txt, weight: FontWeight.w700),
                monoCell(nf(l.pending), color: l.pending > 0 ? Brand.warn : Brand.ok),
                monoCell(l.tablesLabel),
                StatusPill(l.status),
              ],
              onTap: () => showLineDetail(context, ref, l.id),
            ),
        ],
        emptyMessage: 'No GRN lines in this view.',
      ),
    ]);
  }
}
