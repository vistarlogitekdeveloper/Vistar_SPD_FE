import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import '../widgets/scope_bar.dart';

/// UC-07 / FR-9 — the Supervisor's review screen: packed vs pending by table
/// and member, and every flagged mismatch in one place.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reviewProvider);
    return async.when(
      skipLoadingOnReload: true,
      loading: () => const SpdLoader(),
      error: (e, _) => ErrorPanel(message: '$e', onRetry: () => invalidateAll(ref)),
      data: (d) => _Body(data: d),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.data});

  final ReviewPage data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = data.stats;
    final blocking = data.exceptions.where((e) => e.blocksFinalisation).length;
    final open = data.exceptions.where((e) => !e.resolved).length;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeader(
        crumb: 'Floor',
        accent: 'Review',
        title: 'Review & exceptions',
        blurb: 'Packed vs pending by table and member, and every flagged mismatch in one place. '
            'Each exception needs a Supervisor remark (BR-03); resolve it once it is dealt with. '
            'The floor works continuously, so there is no shift to finalise — the MIS is always '
            'available for any dates.',
      ),
      ScopeBar(provider: workScopeProvider),
      ResponsiveGrid(columns: 6, children: [
        KpiCard(icon: Icons.storage_rounded, value: nf(st.grn), caption: 'GRN qty'),
        KpiCard(icon: Icons.check_rounded, value: nf(st.packed), caption: 'Packed qty', gradient: true,
            extra: DeltaChip('${st.completionPct}%')),
        KpiCard(icon: Icons.schedule_rounded, value: nf(st.pending), caption: 'Pending qty'),
        KpiCard(icon: Icons.format_list_bulleted_rounded, value: '${st.linesPacked}/${st.lines}', caption: 'Lines fully packed'),
        KpiCard(icon: Icons.warning_amber_rounded, value: '$open', caption: 'Open exceptions',
            extra: blocking > 0 ? DeltaChip('$blocking no remark', tone: PillTone.bad) : null),
        KpiCard(icon: Icons.remove_circle_outline_rounded, value: nf(st.adjusted), caption: 'Written off'),
      ]),
      const SizedBox(height: 8),
      SectionTitle('Exceptions', trailing: '${data.exceptions.length} · $open open · $blocking need a remark'),
      SpdTable(
        columns: const [
          SpdCol('ID', width: 70),
          SpdCol('Flagged', width: 92),
          SpdCol('Type', width: 112),
          SpdCol('GRN Date', width: 90),
          SpdCol('Invoice', width: 92),
          SpdCol('Part', width: 104),
          SpdCol('GRN Qty', right: true, width: 64),
          SpdCol('Detail', width: 240),
          SpdCol('Remarks', width: 170),
          SpdCol('Status', width: 72),
          SpdCol('', right: true, width: 84),
        ],
        rows: [
          for (final e in data.exceptions)
            SpdRow([
              strongCell(e.id),
              monoCell(fmtDateTime(e.createdAt)),
              Pill(e.type, tone: e.type == 'Excess Entry' ? PillTone.bad : PillTone.amber),
              monoCell(fmtD(e.grnDate)),
              monoCell(e.invoiceNo),
              Tooltip(message: e.partDesc, child: strongCell(e.partNo)),
              monoCell(nf(e.grnQty)),
              Tooltip(message: e.detail, child: cell(e.detail, maxLines: 2)),
              e.remarks.isEmpty
                  ? Text('— required —', style: body(size: 11.5, color: Brand.bad))
                  : Tooltip(message: e.remarks, child: cell(e.remarks, maxLines: 2)),
              Pill(e.resolved ? 'Resolved' : 'Open', tone: e.resolved ? PillTone.ok : PillTone.bad),
              e.resolved
                  ? const SizedBox.shrink()
                  : GhostButton(label: 'Review', onPressed: () => _annotate(context, ref, e)),
            ]),
        ],
        emptyMessage: 'No exceptions — packed and GRN quantities reconcile.',
      ),
      const SizedBox(height: 8),
      ResponsiveGrid(columns: 2, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle('Table-wise', trailing: '${data.tables.length} tables'),
          SpdTable(
            columns: const [
              SpdCol('Table', width: 60),
              SpdCol('Member', width: 130),
              SpdCol('Status', width: 84),
              SpdCol('Lines', right: true, width: 50),
              SpdCol('Packed', right: true, width: 70),
              SpdCol('Pending', right: true, width: 70),
            ],
            rows: [
              for (final t in data.tables)
                SpdRow([
                  strongCell(t.tableNo),
                  cell(t.memberName ?? '—'),
                  StatusPill(t.status),
                  monoCell('${t.allocatedLines}'),
                  monoCell(nf(t.allocatedPacked)),
                  monoCell(nf(t.pending), color: t.pending > 0 ? Brand.warn : null),
                ]),
            ],
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle('Member-wise', trailing: '${data.members.length} members'),
          SpdTable(
            columns: const [
              SpdCol('Member', width: 140),
              SpdCol('Table', width: 56),
              SpdCol('Txns', right: true, width: 46),
              SpdCol('Qty', right: true, width: 64),
              SpdCol('Pch', right: true, width: 50),
              SpdCol('Box', right: true, width: 44),
              SpdCol('Last submit', width: 92),
            ],
            rows: [
              for (final m in data.members)
                SpdRow([
                  personCell(m.name),
                  monoCell(m.tableNo ?? '—'),
                  monoCell('${m.txns}'),
                  monoCell(nf(m.qty), color: Brand.txt, weight: FontWeight.w700),
                  monoCell('${m.pouches}'),
                  monoCell('${m.boxes}'),
                  monoCell(m.lastSubmit == null ? '—' : fmtDateTime(m.lastSubmit)),
                ]),
            ],
          ),
        ]),
      ]),
    ]);
  }

  /// FR-9.2 — remarks, with the option to close the exception.
  Future<void> _annotate(BuildContext context, WidgetRef ref, SpdException e) async {
    final remarks = TextEditingController(text: e.remarks);
    final cfg = ref.read(configProvider).value ?? SpdConfig.empty();
    final line = await ref.read(repositoryProvider).line(e.lineId);
    if (!context.mounted) return;

    // [dialog] is the dialog's own context. The screen's belongs to the shell's
    // navigator, so popping with it closed the page and left it blank.
    Future<void> save(BuildContext dialog, bool resolve) async {
      final text = remarks.text.trim();
      if (text.isEmpty) {
        Toast.bad(context, 'Remarks required',
            'An exception cannot be saved without supervisor remarks (FR-9.2).');
        return;
      }
      try {
        await ref.read(repositoryProvider).annotateException(id: e.id, remarks: text, resolve: resolve);
        if (dialog.mounted) Navigator.pop(dialog);
        invalidateAll(ref);
        if (context.mounted) {
          Toast.ok(context, resolve ? 'Exception resolved' : 'Remarks saved',
              '${e.id} ${resolve ? 'closed' : 'annotated'} — recorded in the audit trail.');
        }
      } on ApiException catch (err) {
        if (context.mounted) Toast.bad(context, 'Could not save', err.message);
      }
    }

    await showSpdModal<void>(
      context,
      title: '${e.type} · ${e.id}',
      subtitle: '${e.partNo} · ${e.invoiceNo} · flagged ${fmtTs(e.createdAt)}',
      content: (context, setModalState) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AlertBox(
          tone: e.type == 'Excess Entry' ? AlertTone.bad : AlertTone.warn,
          title: e.type,
          message: e.detail,
        ),
        const SizedBox(height: 14),
        KeyValues([
          ('GRN quantity', '${nf(line.line.grnQty)} ${line.line.uom}'),
          ('Cumulative packed', nf(line.line.packed)),
          ('Abnormal threshold', '${cfg.threshold}% of GRN qty'),
        ]),
        const SizedBox(height: 14),
        Field(
          label: 'Supervisor remarks / corrective action',
          required: true,
          bottom: 0,
          child: TextField(
            controller: remarks,
            maxLines: 3,
            style: body(size: 14),
            decoration: const InputDecoration(
              hintText: 'e.g. physical recount done — excess 20 pcs returned to stores under GD note',
            ),
          ),
        ),
      ]),
      actions: (dialog, _) => [
        GhostButton(label: 'Cancel', onPressed: () => Navigator.pop(dialog)),
        GhostButton(label: 'Save remarks', onPressed: () => save(dialog, false)),
        GradButton(label: 'Save & resolve', icon: Icons.check_rounded, small: true, onPressed: () => save(dialog, true)),
      ],
    );
  }
}
