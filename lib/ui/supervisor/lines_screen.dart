import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../models/models.dart';
import '../widgets/common.dart';
import '../widgets/scope_bar.dart';
import '../widgets/line_detail.dart';
import 'allocation_screen.dart' show AllocationLog, SeatingPanel, TableStatusBoard, showAllocateDialog;
import 'labels_screen.dart' show showLabelDialog;

/// FR-2 — the imported GRN grouped by invoice, with live packed and pending
/// quantities and the two actions a Supervisor takes from here: print a label
/// and allocate a table.
class LinesScreen extends ConsumerStatefulWidget {
  const LinesScreen({super.key});

  @override
  ConsumerState<LinesScreen> createState() => _LinesScreenState();
}

class _LinesScreenState extends ConsumerState<LinesScreen> {
  late final TextEditingController _q =
      TextEditingController(text: ref.read(linesFilterProvider).q);

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _setFilter(LinesFilter f) => ref.read(linesFilterProvider.notifier).set(f);

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(linesFilterProvider);
    final async = ref.watch(linesProvider);
    /* The same two roles the part-master endpoints let write. Management
       reads the floor and does not change it. */
    final role = ref.watch(sessionProvider).user?.roleKey;
    final canSetMoq = role == 'admin' || role == 'supervisor';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeader(
        crumb: 'GRN',
        accent: 'Lines',
        title: 'Invoice / part lines',
        blurb: 'Imported GRN data grouped by invoice with live packed and pending quantities. '
            'Select lines for label printing or table allocation — the manual invoice-wise '
            'preparation step is gone.',
        actions: [
          GhostButton(label: 'Print labels', icon: Icons.sell_outlined, onPressed: () => context.go('/labels')),
        ],
      ),

      /* The floor, above the lines it is working on. These two were a Table
         Allocation screen of their own, which also listed unallocated lines —
         the same work this screen already offered, in a second place that could
         disagree with it. The list went; these did not, because nothing else
         seats a member or shows how a table is doing. Allocating stays a row
         action below, and the log at the foot is how it is undone. */
      const SeatingPanel(),
      const SizedBox(height: 8),
      const TableStatusBoard(),
      const SizedBox(height: 8),

      ScopeBar(provider: workScopeProvider),
      FilterBar(
        onReset: () {
          _q.clear();
          _setFilter(const LinesFilter());
        },
        children: [
          Field(
            label: 'Search',
            bottom: 0,
            child: TextField(
              controller: _q,
              style: body(size: 12.5),
              decoration: const InputDecoration(hintText: 'Part, description…'),
              onChanged: (v) => _setFilter(f.copyWith(q: v)),
            ),
          ),
          Field(
            label: 'Invoice',
            bottom: 0,
            child: SpdDropdown<String>(
              dense: true,
              value: f.invoice.isEmpty ? '' : f.invoice,
              items: [
                const DropdownMenuItem(value: '', child: Text('All invoices')),
                for (final i in async.value?.invoices ?? const <String>[])
                  DropdownMenuItem(value: i, child: Text(i)),
              ],
              onChanged: (v) => _setFilter(f.copyWith(invoice: v ?? '')),
            ),
          ),
          Field(
            label: 'Vendor',
            bottom: 0,
            child: SpdDropdown<String>(
              dense: true,
              value: f.vendor.isEmpty ? '' : f.vendor,
              items: [
                const DropdownMenuItem(value: '', child: Text('All vendors')),
                for (final v in async.value?.vendors ?? const <String>[])
                  DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => _setFilter(f.copyWith(vendor: v ?? '')),
            ),
          ),
          Field(
            label: 'Status',
            bottom: 0,
            child: SpdDropdown<String>(
              dense: true,
              value: f.status,
              items: const [
                DropdownMenuItem(value: '', child: Text('All statuses')),
                DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                DropdownMenuItem(value: 'Allocated', child: Text('Allocated')),
                DropdownMenuItem(value: 'In Progress', child: Text('In Progress')),
                DropdownMenuItem(value: 'Completed', child: Text('Completed')),
                DropdownMenuItem(value: 'Exception', child: Text('Exception')),
              ],
              onChanged: (v) => _setFilter(f.copyWith(status: v ?? '')),
            ),
          ),
        ],
      ),

      async.when(
        skipLoadingOnReload: true,
        loading: () => const SpdLoader(size: 48),
        error: (e, _) => ErrorPanel(message: '$e', onRetry: () => invalidateAll(ref)),
        data: (page) {
          // The prototype repeats the invoice only on the first line of a group
          // and shows a ditto mark below it, so the eye reads the grouping.
          var lastInvoice = '';
          final grn = page.lines.fold<num>(0, (n, l) => n + l.grnQty);
          final pend = page.lines.fold<num>(0, (n, l) => n + l.pending);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SectionTitle('Lines',
                trailing: '${page.lines.length} lines · GRN ${nf(grn)} · pending ${nf(pend)} · click a row for detail'),
            SpdTable(
            columns: const [
              SpdCol('Invoice', width: 92),
              SpdCol('GRN Date', width: 90),
              SpdCol('Part No.', width: 108),
              SpdCol('Description', width: 170),
              SpdCol('Vendor', width: 130),
              SpdCol('GRN Qty', right: true, width: 76),
              SpdCol('MOQ', right: true, width: 66),
              SpdCol('Pch', right: true, width: 52),
              SpdCol('Packed', right: true, width: 64),
              SpdCol('Pending', right: true, width: 64),
              SpdCol('Status', width: 92),
              SpdCol('W/off', right: true, width: 52),
              SpdCol('', right: true, width: 196),
            ],
            rows: [
              for (final l in page.lines)
                () {
                  final first = l.invoiceNo != lastInvoice;
                  lastInvoice = l.invoiceNo;
                  return SpdRow(
                    [
                      first
                          ? strongCell(l.invoiceNo)
                          // The prototype prints U+3003 DITTO MARK here. That
                          // codepoint is CJK, so Manrope does not carry it and
                          // the glyph only appears because the engine fetches a
                          // fallback font at runtime — which a shop-floor
                          // tablet on a closed LAN cannot do, leaving a tofu
                          // box in the invoice column. U+201D is the mark the
                          // ditto derives from, it reads the same, and Manrope
                          // has it.
                          : Text('”', style: body(size: 15, color: Brand.txt3)),
                      monoCell(fmtD(l.grnDate)),
                      strongCell(l.partNo),
                      cell(l.partDesc),
                      cell(l.vendor),
                      monoCell('${nf(l.grnQty)} ${l.uom}'),
                      /* FR-3.5 — how many pouches the MOQ makes of this line,
                         which until now was visible nowhere on this screen.

                         The split was working and looked as though it was not:
                         a shift of 1,532 lines becomes 109,345 pouches, and the
                         table showed 1,532 rows either way. Worse, the lines
                         whose part is missing from the master sort to the top,
                         so the first rows anybody reads are the ones that did
                         not split.

                         A dash rather than 1 when the part has no MOQ: "not in
                         the master" and "one pouch" are different facts, and
                         only the first is something to go and fix. */
                      /* The MOQ beside the pouch count it produces, so the
                         arithmetic on the row is legible: this many pieces,
                         that many to a pouch, so this many pouches. A dash in
                         both columns means the part is not in the master —
                         which is the one state worth going and fixing. */
                      /* A dash that can be answered. 264 lines of the current
                         shift carry a part the master has never heard of, and
                         the only cure used to be editing the spreadsheet and
                         re-uploading four thousand rows to change one. */
                      l.moq == null
                          ? (canSetMoq
                              ? _SetMoqCell(line: l)
                              : _dash())
                          : monoCell(nf(l.moq)),
                      l.moq == null
                          ? _dash()
                          : monoCell(nf(l.labelCount),
                              color: l.labelCount > 1 ? Brand.info : null),
                      monoCell(nf(l.packed)),
                      monoCell(nf(l.pending), color: l.pending > 0 ? Brand.warn : Brand.ok),
                      StatusPill(l.status),
                      /* BR-01 — what was written off, beside the status it
                         produced. A line reading Completed with nothing
                         packed is not a mystery once this column says 96
                         were written off; without it the two facts live on
                         different screens and the status looks wrong.

                         A dash, not a zero: most lines have no write-off at
                         all, and a column of noughts would bury the handful
                         that do. */
                      l.hasWriteOff
                          ? monoCell(nf(l.adjusted), color: Brand.warn)
                          : Text('—',
                              style: mono(size: 12, color: Brand.txt3),
                              textAlign: TextAlign.right),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconTile(
                          icon: Icons.sell_outlined,
                          tooltip: 'Print labels for this line',
                          size: 26,
                          onTap: () => showLabelDialog(context, ref, l.id),
                        ),
                        const SizedBox(width: 4),

                        /* BR-01 — the remainder nobody will pack. Pending is
                           computed, so there is nothing here to type over; what
                           this opens is a write-off carrying its reason. Icons
                           rather than labels, because the row already carries
                           two actions and gained a third: at full width the
                           labelled versions overflowed the column by 110px. */
                        if (l.pending > 0) ...[
                          IconTile(
                            icon: Icons.exposure_outlined,
                            tooltip: 'Adjust the outstanding quantity',
                            size: 26,
                            onTap: () => showAdjustQtyDialog(context, ref, l),
                          ),
                          const SizedBox(width: 4),
                        ],

                        /* FR-4.1 — a line can be on several tables, so the ones
                           it is already on are shown *and* another can be added
                           from here. The pill used to be the end of it, which
                           meant a line allocated once could never gain a second
                           bench from this screen — and until BR-04 was
                           generalised, not from anywhere. */
                        if (l.allocationCount > 0) ...[
                          Pill(
                            // Three tables' numbers do not fit the column, and
                            // the count is what a Supervisor is scanning for.
                            l.tables.length <= 2 ? l.tables.join('+') : '${l.tables.length} tables',
                            tone: PillTone.info,
                          ),
                          const SizedBox(width: 6),
                          IconTile(
                            icon: Icons.add_rounded,
                            tooltip: 'Allocate to another table',
                            size: 26,
                            onTap: () => showAllocateDialog(context, ref, l),
                          ),
                        ] else
                          GradButton(
                            label: 'Allocate',
                            icon: Icons.table_chart_outlined,
                            small: true,
                            onPressed: () => showAllocateDialog(context, ref, l),
                          ),
                      ]),
                    ],
                    onTap: () => showLineDetail(context, ref, l.id),
                  );
                }(),
            ],
            emptyMessage: 'No line matches the filter.',
          ),
          ]);
        },
      ),

      const SizedBox(height: 8),
      const AllocationLog(),
    ]);
  }
}

/// The MOQ cell for a part the master has never heard of: the dash, and a way
/// to answer it.
///
/// Deliberately the cell itself rather than a button in the actions column.
/// The gap is noticed while reading down the MOQ column, and that is where
/// the cure should be — a row action would be three columns away from the
/// thing it fixes.
class _SetMoqCell extends ConsumerWidget {
  const _SetMoqCell({required this.line});

  final GrnLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
        alignment: Alignment.centerRight,
        child: Tooltip(
          message: 'Not in the part master — set its pack size',
          child: GhostButton(label: 'Set', onPressed: () => showSetMoqDialog(context, ref, line)),
        ),
      );
}

/// FR-3.5 — give one part its pack size.
Future<void> showSetMoqDialog(BuildContext context, WidgetRef ref, GrnLine line) async {
  final moq = TextEditingController();
  String? error;
  var saving = false;

  await showSpdModal<void>(
    context,
    title: 'Pack size for ${line.partNo}',
    subtitle: line.partDesc,
    content: (context, setModalState) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AlertBox(
        tone: AlertTone.info,
        title: 'This writes to the part master',
        message: 'The MOQ is how many pieces go in one pouch, so it decides how many labels '
            'this line prints. It is saved against ${line.partNo} exactly — other variants of '
            'the same code are not touched — and every line of this part with work left is '
            're-split straight away.',
      ),
      const SizedBox(height: 14),
      Field(
        label: 'Pieces per pouch',
        hint: '${nf(line.grnQty)} ${line.uom} received on this line',
        bottom: 0,
        child: TextField(
          controller: moq,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: mono(size: 14),
          decoration: const InputDecoration(hintText: 'e.g. 1 for one piece per pouch'),
          onChanged: (_) => setModalState(() => error = null),
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: 14),
        AlertBox(tone: AlertTone.bad, title: 'Not saved', message: error!),
      ],
    ]),
    actions: (context, setModalState) => [
      GhostButton(label: 'Cancel', onPressed: saving ? null : () => Navigator.pop(context)),
      GradButton(
        label: saving ? 'Saving…' : 'Save pack size',
        icon: Icons.check_rounded,
        small: true,
        onPressed: saving
            ? null
            : () async {
                final n = num.tryParse(moq.text.trim());
                if (n == null || n <= 0) {
                  setModalState(() => error = 'Enter how many pieces go in one pouch.');
                  return;
                }
                setModalState(() { saving = true; error = null; });
                try {
                  final n2 = await ref.read(repositoryProvider).setPartMoq(line.partNo, n);
                  if (context.mounted) Navigator.pop(context);
                  invalidateAll(ref);
                  if (context.mounted) {
                    Toast.ok(context, 'Pack size saved',
                        '${line.partNo} is ${nf(n)} per pouch — $n2 line(s) re-split.');
                  }
                } on ApiException catch (e) {
                  setModalState(() { saving = false; error = e.message; });
                }
              },
      ),
    ],
  );
}

/// The right-aligned em dash the MOQ and Pouches columns use for a part the
/// master has never heard of.
///
/// Not a zero and not a one: "no pack size on record" and "one pouch per
/// piece" are different facts, and only the first is something to act on.
Widget _dash() => Text('—', style: mono(size: 13, color: Brand.txt3), textAlign: TextAlign.right);

/// BR-01 — writing off a remainder that will never be packed.
///
/// There is no "remaining quantity" to edit: pending is GRN minus packed, both
/// of which are records rather than settings — the GRN figure is what SAP sent
/// and a packing transaction is never rewritten (NFR-7.1). What a Supervisor
/// is actually saying when they close a line with five outstanding is *those
/// five are not coming*: damaged, short-shipped, the wrong part in the box. So
/// that is what this records, as its own entry with the reason attached, and
/// the member's 95 stays 95 on their productivity line.
///
/// The quantity defaults to the whole remainder, because closing a line out is
/// what this is for; a smaller figure writes off part of it and leaves the
/// rest outstanding.
Future<void> showAdjustQtyDialog(BuildContext context, WidgetRef ref, GrnLine line) async {
  final qty = TextEditingController(text: '${line.pending}');
  final reason = TextEditingController();

  await showSpdModal<void>(
    context,
    title: 'Adjust outstanding quantity',
    subtitle: '${line.partNo} · ${line.invoiceNo} · ${nf(line.pending)} ${line.uom} outstanding',
    content: (context, setModalState) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AlertBox(
        tone: AlertTone.warn,
        title: 'This does not change the GRN quantity',
        message: 'GRN ${nf(line.grnQty)} and packed ${nf(line.packed)} both stay as they are. '
            'What is recorded is that the balance is not coming, and why — so the line '
            'reconciles without anyone being credited with packing it.',
      ),
      const SizedBox(height: 14),
      Field(
        label: 'Quantity to write off',
        hint: 'Up to the ${nf(line.pending)} ${line.uom} still outstanding',
        child: TextField(
          controller: qty,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: mono(size: 14),
          onChanged: (_) => setModalState(() {}),
        ),
      ),
      Field(
        label: 'Reason',
        required: true,
        bottom: 0,
        child: TextField(
          controller: reason,
          style: body(size: 14),
          decoration: const InputDecoration(
            hintText: 'e.g. balance short-shipped, closed on the supplier’s debit note',
          ),
        ),
      ),
    ]),
    actions: (context, _) => [
      GhostButton(label: 'Cancel', onPressed: () => Navigator.pop(context)),
      GradButton(
        label: 'Write off',
        icon: Icons.check_rounded,
        small: true,
        onPressed: () async {
          final n = num.tryParse(qty.text.trim());
          if (n == null || n <= 0) {
            Toast.bad(context, 'Nothing to write off', 'Enter a quantity greater than zero.');
            return;
          }
          if (reason.text.trim().isEmpty) {
            Toast.bad(context, 'A reason is required', 'Say why the balance is not coming.');
            return;
          }
          try {
            await ref.read(repositoryProvider).adjustQty(line.id, qty: n, reason: reason.text.trim());
            if (context.mounted) Navigator.pop(context);
            invalidateAll(ref);
            if (context.mounted) {
              Toast.ok(context, 'Quantity adjusted',
                  '${nf(n)} ${line.uom} written off ${line.partNo} — ${nf(line.pending - n)} still outstanding.');
            }
          } on ApiException catch (e) {
            if (context.mounted) Toast.bad(context, 'Adjustment refused', e.message);
          }
        },
      ),
    ],
  );
}
