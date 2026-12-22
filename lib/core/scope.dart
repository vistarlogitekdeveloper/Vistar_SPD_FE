/// Which GRN lines a screen is about — the shift-free replacement for the old
/// shift picker (see `src/modules/spd/lib/scope.js` in the CRM backend).
///
/// The floor no longer works in shifts. Operational screens show **open work**
/// (everything not yet packed, from any day) unless a date range is chosen;
/// reports are always cut by date.
library;

enum ScopePreset { open, today, yesterday, last7, thisMonth, lastMonth, custom }

extension ScopePresetLabel on ScopePreset {
  String get label => switch (this) {
        ScopePreset.open => 'Open work',
        ScopePreset.today => 'Today',
        ScopePreset.yesterday => 'Yesterday',
        ScopePreset.last7 => 'Last 7 days',
        ScopePreset.thisMonth => 'This month',
        ScopePreset.lastMonth => 'Last month',
        ScopePreset.custom => 'Custom range',
      };
}

/// What the dates are matched against.
enum ScopeBasis { grn, upload, packed }

extension ScopeBasisLabel on ScopeBasis {
  String get key => switch (this) {
        ScopeBasis.grn => 'grn',
        ScopeBasis.upload => 'upload',
        ScopeBasis.packed => 'packed',
      };

  String get label => switch (this) {
        ScopeBasis.grn => 'GRN date',
        ScopeBasis.upload => 'Upload date',
        ScopeBasis.packed => 'Packing date',
      };
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class DateScope {
  const DateScope({
    this.preset = ScopePreset.open,
    this.basis = ScopeBasis.grn,
    this.from,
    this.to,
    this.pendingOnly = false,
  });

  /// Operational screens: everything with work left.
  static const open = DateScope();

  /// Reports: today's packing.
  static const todayPacked = DateScope(preset: ScopePreset.today, basis: ScopeBasis.packed);

  final ScopePreset preset;
  final ScopeBasis basis;

  /// Only for [ScopePreset.custom].
  final DateTime? from, to;

  /// With a date range, keep only lines that still have work left.
  final bool pendingOnly;

  bool get isOpen => preset == ScopePreset.open;

  /// The resolved range, inclusive, or null for open work.
  (DateTime, DateTime)? range([DateTime? now]) {
    final t = _day(now ?? DateTime.now());
    switch (preset) {
      case ScopePreset.open:
        return null;
      case ScopePreset.today:
        return (t, t);
      case ScopePreset.yesterday:
        final y = t.subtract(const Duration(days: 1));
        return (y, y);
      case ScopePreset.last7:
        return (t.subtract(const Duration(days: 6)), t);
      case ScopePreset.thisMonth:
        return (DateTime(t.year, t.month, 1), t);
      case ScopePreset.lastMonth:
        final first = DateTime(t.year, t.month - 1, 1);
        return (first, DateTime(t.year, t.month, 0));
      case ScopePreset.custom:
        final f = from ?? t;
        final e = to ?? f;
        return f.isAfter(e) ? (e, f) : (f, e);
    }
  }

  /// The API query for this scope.
  Map<String, String> get query {
    final r = range();
    if (r == null) return const {'open': '1'};
    return {
      'from': _iso(r.$1),
      'to': _iso(r.$2),
      'basis': basis.key,
      if (pendingOnly) 'open': '1',
    };
  }

  /// What the scope covers, for a header: "Open work", "Today · packing date",
  /// "01 Dec – 22 Dec 2026 · GRN date".
  String get label {
    final r = range();
    if (r == null) return 'Open work';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String d(DateTime x, {bool year = true}) =>
        '${x.day.toString().padLeft(2, '0')} ${m[x.month - 1]}${year ? ' ${x.year}' : ''}';
    final when = preset == ScopePreset.custom
        ? (r.$1 == r.$2 ? d(r.$1) : '${d(r.$1, year: r.$1.year != r.$2.year)} – ${d(r.$2)}')
        : preset.label;
    return '$when · ${basis.label}${pendingOnly ? ' · pending only' : ''}';
  }

  /// A filename-safe tag, e.g. 2026-12-22 or 2026-12-01_to_2026-12-22.
  String get fileTag {
    final r = range();
    if (r == null) return 'OPEN';
    final a = _iso(r.$1), b = _iso(r.$2);
    return a == b ? a : '${a}_to_$b';
  }

  DateScope copyWith({
    ScopePreset? preset,
    ScopeBasis? basis,
    DateTime? from,
    DateTime? to,
    bool? pendingOnly,
  }) =>
      DateScope(
        preset: preset ?? this.preset,
        basis: basis ?? this.basis,
        from: from ?? this.from,
        to: to ?? this.to,
        pendingOnly: pendingOnly ?? this.pendingOnly,
      );

  @override
  bool operator ==(Object other) =>
      other is DateScope &&
      other.preset == preset &&
      other.basis == basis &&
      other.from == from &&
      other.to == to &&
      other.pendingOnly == pendingOnly;

  @override
  int get hashCode => Object.hash(preset, basis, from, to, pendingOnly);
}
