import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';

/// The date filter every screen shares: preset chips, what the dates are
/// matched against, a custom range, and "pending only".
///
/// It replaces the shift picker. [provider] is the scope it edits —
/// [workScopeProvider] for the floor screens, [misScopeProvider] for reports.
class ScopeBar extends ConsumerWidget {
  const ScopeBar({
    super.key,
    required this.provider,
    this.allowOpen = true,
    this.trailing = const [],
  });

  final NotifierProvider<UiValue<DateScope>, DateScope> provider;

  /// Reports have no "open work" preset: a report is always for dates.
  final bool allowOpen;

  /// Extra controls on the same line (export buttons, counts).
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(provider);
    void set(DateScope s) {
      ref.read(provider.notifier).set(s);
    }

    Future<void> pickRange() async {
      final r = scope.range() ?? (DateTime.now(), DateTime.now());
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: DateTime(now.year, now.month, now.day),
        initialDateRange: DateTimeRange(start: r.$1, end: r.$2),
        helpText: 'Choose dates',
      );
      if (picked != null) {
        set(scope.copyWith(preset: ScopePreset.custom, from: picked.start, to: picked.end));
      }
    }

    final presets = [
      if (allowOpen) ScopePreset.open,
      ScopePreset.today,
      ScopePreset.yesterday,
      ScopePreset.last7,
      ScopePreset.thisMonth,
      ScopePreset.lastMonth,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        gradient: Brand.cardFill,
        border: Border.all(color: Brand.line),
        borderRadius: BorderRadius.circular(Brand.r),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.date_range_rounded, size: 15, color: Brand.txt3),
          const SizedBox(width: 2),
          for (final p in presets)
            _Chip(
              label: p.label,
              on: scope.preset == p,
              onTap: () => set(scope.copyWith(preset: p)),
            ),
          _Chip(
            label: scope.preset == ScopePreset.custom ? scope.label.split(' · ').first : 'Custom…',
            icon: Icons.edit_calendar_rounded,
            on: scope.preset == ScopePreset.custom,
            onTap: pickRange,
          ),
          if (!scope.isOpen) ...[
            _Divider(),
            Text('BY', style: eyebrow(size: 9.5, tracking: 0.5)),
            for (final b in ScopeBasis.values)
              _Chip(label: b.label, on: scope.basis == b, onTap: () => set(scope.copyWith(basis: b))),
            _Divider(),
            _Chip(
              label: 'Pending only',
              icon: scope.pendingOnly ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              on: scope.pendingOnly,
              onTap: () => set(scope.copyWith(pendingOnly: !scope.pendingOnly)),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text('Everything with quantity left to pack, from any day',
                  style: body(size: 11, color: Brand.txt3)),
            ),
          ...trailing,
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 16,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        color: Brand.line2,
      );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap, this.icon});

  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              gradient: on ? Brand.navOnFill : null,
              color: on ? null : Brand.field,
              border: Border.all(color: on ? Brand.pink.withValues(alpha: 0.45) : Brand.fieldLine),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[
                Icon(icon, size: 12, color: on ? Brand.txt : Brand.txt3),
                const SizedBox(width: 4),
              ],
              Text(label,
                  style: body(size: 11.5, weight: on ? FontWeight.w800 : FontWeight.w600,
                      color: on ? Brand.txt : Brand.txt2)),
            ]),
          ),
        ),
      );
}
