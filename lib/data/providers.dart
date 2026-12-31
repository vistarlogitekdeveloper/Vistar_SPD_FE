import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/scope.dart';
import '../core/telemetry.dart';
import '../models/models.dart';
import 'repository.dart';

/// Overridden in `main()` with the instance loaded before the first frame, so
/// anything that has to be known *at* first paint — the theme — can be read
/// synchronously rather than flashing a default and correcting itself.
///
/// Nullable on purpose. Local storage can be unavailable: a private window, a
/// locked profile, a platform whose plugin did not register. Remembering a
/// theme is a convenience, and a console that shows a white screen on a table
/// tablet because it could not read one would be a poor trade.
final sharedPrefsProvider = Provider<SharedPreferences?>((ref) => null);

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
final repositoryProvider = Provider<SpdRepository>((ref) => SpdRepository(ref.watch(apiClientProvider)));

/* ------------------------------------------------------- UI value state --- */

/// A plain mutable value in the provider graph — the date scope, the filter
/// on a screen, the light/dark flag.
///
/// Riverpod 3 retired `StateProvider`, and a `Notifier`'s own `state` is
/// `@protected`, so this exposes [set] and [update] as the supported way to
/// write one from a widget.
class UiValue<T> extends Notifier<T> {
  UiValue(this._initial);

  final T _initial;

  @override
  T build() => _initial;

  void set(T value) => state = value;

  void update(T Function(T current) fn) => state = fn(state);
}

NotifierProvider<UiValue<T>, T> uiValue<T>(T initial) =>
    NotifierProvider<UiValue<T>, T>(() => UiValue<T>(initial));

/* ------------------------------------------------------------- session --- */

class Session {
  const Session({this.user, this.token, this.loading = false, this.error, this.unconfirmed = false});

  final SpdUser? user;
  final String? token;
  final bool loading;
  final String? error;

  /// A session is kept on this device and the server has not said yet whether
  /// it still honours it.
  final bool unconfirmed;

  bool get signedIn => user != null && token != null;

  Session copyWith({SpdUser? user, String? token, bool? loading, String? error, bool clearError = false}) =>
      Session(
        user: user ?? this.user,
        token: token ?? this.token,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        unconfirmed: unconfirmed,
      );
}

class SessionNotifier extends Notifier<Session> {
  /* Where a kept session lives.

     The session used to be in memory and nowhere else, which is fine on a
     desktop and wrong on a phone: a backgrounded browser tab is evicted, so
     coming back to the app was a cold load and another sign-in, mid-shift,
     every time it was minimised.

     Only the token is kept. The user record is re-read from /auth/me on
     restore rather than stored, so a name, role or table changed by an
     Administrator takes effect on the next start instead of being frozen
     into a device's local storage. The token is the server's own
     twelve-hour JWT, so a kept session cannot outlive that. */
  static const _tokenKey = 'spd.auth.token';

  @override
  Session build() => Session(unconfirmed: _kept != null);

  String? get _kept {
    final token = ref.read(sharedPrefsProvider)?.getString(_tokenKey);
    return token == null || token.isEmpty ? null : token;
  }

  Future<bool> signIn({
    required String userId,
    String? password,
    String? pin,
    String? tableNo,
    bool remember = true,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final repo = ref.read(repositoryProvider);
      final res = await repo.login(
        userId: userId, password: password, pin: pin, tableNo: tableNo);
      ref.read(apiClientProvider).setToken(res.token);
      await _store(remember ? res.token : null);
      // Usage analytics, before the state change so the screen it leads to is
      // already theirs: a pseudonym of the user id and the role only, never
      // the employee code or name. Fire and forget.
      Telemetry.signedIn(userId: res.user.id, role: res.user.role);
      state = Session(user: res.user, token: res.token);
      return true;
    } on ApiException catch (e) {
      state = Session(error: e.message);
      return false;
    }
  }

  /// Bring back a kept session, if there is one and the server still honours
  /// it. Returns the role to land on, or null.
  ///
  /// Never throws. Null with [Session.unconfirmed] still set means the server
  /// did not say: the session is kept, to be asked about again. Null without it
  /// means there is none, and the way on is the sign-in screen.
  Future<String?> restore() async {
    final token = _kept;
    if (token == null) return null;

    final api = ref.read(apiClientProvider);
    api.setToken(token);
    try {
      // The client waits 90 s for an answer, for the sake of a GRN import. The
      // splash must not.
      final user = await ref.read(repositoryProvider).me().timeout(const Duration(seconds: 30));
      // Given up for someone else's sign-in while it was asked.
      if (api.token != token) return null;
      state = Session(user: user, token: token);
      return user.roleKey;
    } on ApiException catch (e) {
      /* Only a refusal ends it: expired, revoked, or the account was switched
         off while the tablet sat on a bench. Clear it rather than leaving a
         token that will fail again on every screen the member opens. */
      if (e.refusesSession && api.token == token) await forget();
      return null;
    } catch (_) {
      /* Too slow, or a page that is not the API's. Like a dropped connection
         or a deploy, it says nothing about the session, and discarding that
         would log out a whole floor over one bad minute of wifi. */
      return null;
    }
  }

  /// Drops the session on this device without asking the server: it refused it,
  /// or cannot be reached and someone else wants to sign in.
  Future<void> forget() async {
    ref.read(apiClientProvider).setToken(null);
    await _store(null);
    state = const Session();
  }

  Future<void> signOut() async {
    // Not awaited: sign-out never waits for analytics.
    Telemetry.signedOut();
    await ref.read(repositoryProvider).logout();
    await forget();
  }

  /// Fire-and-forget: storage that refuses to write must never stop someone
  /// signing in, so the session simply is not kept.
  Future<void> _store(String? token) async {
    final prefs = ref.read(sharedPrefsProvider);
    if (prefs == null) return;
    try {
      if (token == null) {
        await prefs.remove(_tokenKey);
      } else {
        await prefs.setString(_tokenKey, token);
      }
    } catch (_) {
      /* nothing to do: the session is simply not kept */
    }
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, Session>(SessionNotifier.new);

/// The role the shell is *drawing*. Starts as the signed-in user's own role and
/// is changed by the top bar's "View as" picker. It never changes what the
/// server will accept — only what the console shows.
final viewRoleProvider = uiValue<String>('supervisor');

/// Light / dark, as in the prototype's theme toggle — but remembered.
///
/// A supervisor who works in a bright stores office should not have to re-pick
/// light every time the tablet reloads, so the choice is written to local
/// storage and read back before the first frame.
class ThemeNotifier extends Notifier<bool> {
  static const _key = 'spd.theme.light';

  @override
  bool build() => ref.read(sharedPrefsProvider)?.getBool(_key) ?? false;

  void toggle() => set(!state);

  void set(bool light) {
    if (light == state) return;
    state = light;
    // Fire-and-forget: a storage that refuses to write must not stop someone
    // changing the theme for this session.
    unawaited(ref.read(sharedPrefsProvider)?.setBool(_key, light) ?? Future.value());
  }
}

final themeLightProvider = NotifierProvider<ThemeNotifier, bool>(ThemeNotifier.new);

/* ---------------------------------------------------------------- scope --- */

/// What the operational screens show — Lines, Labels, Allocation, Review,
/// the dashboard. Open work (everything with quantity left, from any day)
/// unless a Supervisor picks dates. Replaces the old shift picker: the floor
/// no longer works in shifts.
final workScopeProvider = uiValue<DateScope>(DateScope.open);

/// What the MIS report covers. Reports are always by date; today's packing
/// to start with.
final misScopeProvider = uiValue<DateScope>(DateScope.todayPacked);

/* ---------------------------------------------------------- live floor --- */

/// Bumped after any write, and on every live tick. Providers watch it so one
/// increment refreshes the whole console — which is what keeps the sidebar
/// counts, the tiles and the tables agreeing after a submission.
/// One line's label preview, cached per line.
///
/// WHY THIS IS A PROVIDER AND NOT A FUTURE IN build().
///
/// The labels screen used to call `repository.labelPreview(line.id)` inside
/// the tile's build, straight into a FutureBuilder. A Future built in build()
/// is a NEW Future every rebuild — and scrolling rebuilds constantly — so the
/// page fired one request per visible tile per frame, each landing to trigger
/// another rebuild. The list stuttered and then stopped moving; the server saw
/// a flood of identical reads.
///
/// A family provider is the fix rather than a cached field, because the cache
/// has to survive the widget: a tile scrolled off and back on is a new State
/// object, and would refetch all over again.
final labelPreviewProvider =
    FutureProvider.family<LabelPreview, String>((ref, lineId) {
  return ref.watch(repositoryProvider).labelPreview(lineId);
});

final dataVersionProvider = uiValue<int>(0);

/// FR-11.4 — the dashboard refreshes without a page reload. The prototype had a
/// "Floor live" toggle that simulated members packing; here it is the real
/// thing: a poll of the API at the configured interval. It stays a toggle for
/// the same reason the prototype's was — a supervisor reading a table does not
/// want the rows moving under them.
class LiveNotifier extends Notifier<bool> {
  Timer? _timer;
  bool _hidden = false;
  bool _missed = false;

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return false;
  }

  void toggle(int seconds) {
    if (state) {
      stop();
    } else {
      start(seconds);
    }
  }

  /* Started rather than toggled.

     The floor reported that a table allocated by a Supervisor did not reach
     the member until they signed out and back in. It never would have: the
     console only refetches when something it did caused a write, or when
     this ticker is running — and the ticker was off by default behind a
     pill in the top bar that nobody at a bench has reason to find.

     A member cannot cause the write they are waiting for. Somebody else
     does, at another screen, and the only honest way for their queue to
     show it is to ask again. See AppShell, which starts this for them. */
  void start(int seconds) {
    if (state) return;
    _timer?.cancel();
    state = true;
    _timer = Timer.periodic(Duration(seconds: seconds.clamp(5, 3600)), (_) {
      if (_hidden) {
        _missed = true;
      } else {
        bump();
      }
    });
  }

  /// The tab went out of sight. Nobody is reading it, so it stops asking.
  void hide() => _hidden = true;

  /// The tab is back in sight: catch up at once if a refresh was skipped.
  void show() {
    _hidden = false;
    if (!_missed) return;
    _missed = false;
    bump();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    state = false;
  }

  /// Forces every data provider to refetch.
  void bump() => ref.read(dataVersionProvider.notifier).update((v) => v + 1);
}

final liveProvider = NotifierProvider<LiveNotifier, bool>(LiveNotifier.new);

/// Call after any write so the console reflects it everywhere at once. Takes a
/// [WidgetRef] because every caller is a screen; the providers themselves reach
/// the notifier directly.
void invalidateAll(WidgetRef ref) => ref.read(dataVersionProvider.notifier).update((v) => v + 1);

/* ------------------------------------------------------- data families --- */

/// Runs [run] against the work scope, refetching on every data bump.
Future<T> _scoped<T>(Ref ref, Future<T> Function(SpdRepository repo, DateScope scope) run) {
  ref.watch(dataVersionProvider);
  return run(ref.watch(repositoryProvider), ref.watch(workScopeProvider));
}

final sidebarCountsProvider = FutureProvider<SidebarCounts>((ref) => _scoped(ref, (r, s) => r.sidebarCounts(s)));

final dashboardProvider = FutureProvider<DashboardPage>((ref) => _scoped(ref, (r, s) => r.dashboard(s)));

class LinesFilter {
  const LinesFilter({this.q = '', this.invoice = '', this.vendor = '', this.status = ''});

  final String q, invoice, vendor, status;

  LinesFilter copyWith({String? q, String? invoice, String? vendor, String? status}) => LinesFilter(
        q: q ?? this.q,
        invoice: invoice ?? this.invoice,
        vendor: vendor ?? this.vendor,
        status: status ?? this.status,
      );
}

final linesFilterProvider = uiValue<LinesFilter>(const LinesFilter());

final linesProvider = FutureProvider<LinesPage>((ref) {
  final f = ref.watch(linesFilterProvider);
  return _scoped(ref, (r, s) => r.lines(
        scope: s, q: f.q, invoice: f.invoice, vendor: f.vendor, status: f.status,
      ));
});

final grnBatchesProvider = FutureProvider<List<GrnBatch>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).grnBatches();
});

final tablesProvider = FutureProvider<List<TableStat>>((ref) => _scoped(ref, (r, s) => r.tables(s)));

final allocationsProvider = FutureProvider<List<Allocation>>((ref) => _scoped(ref, (r, s) => r.allocations(s)));

/// Who is on which table for a shift, and the roster to choose from.
typedef Seating = ({
  Map<String, dynamic> shift,
  bool seated,
  List<Map<String, dynamic>> members,
  List<Map<String, dynamic>> tables,
});

/// The seating for the shift on screen.
///
/// Separate from [tablesProvider], which is the live status board: that answers
/// "how is each table doing", this answers "who is standing at it". They move
/// on different clocks — the board every few seconds, the seating only when a
/// Supervisor rearranges the floor.
final seatingProvider =
    FutureProvider<Seating>((ref) => _scoped(ref, (r, _) => r.seating()));

/// FR-3.5 — what the Part Master screen is searching for.
final partSearchProvider = uiValue<String>('');

/// The master, filtered by [partSearchProvider].
///
/// Not shift-scoped: a part master outlives every shift, which is the whole
/// reason it exists. It watches the data version so an upload refreshes it.
final partMasterProvider =
    FutureProvider<({List<Map<String, dynamic>> parts, int total, int shown})>((ref) {
  ref.watch(dataVersionProvider);
  final q = ref.watch(partSearchProvider);
  return ref.watch(repositoryProvider).partMasterList(q: q);
});

/// Who is standing at each table this shift, by name, keyed by table number.
///
/// [seatingProvider] answers which account is seated where, which is the thing
/// a token is signed against. This answers who is actually at the bench, and
/// it is a list because benches are shared — see the repository method.
final operatorsProvider = FutureProvider<Map<String, List<String>>>(
    (ref) => _scoped(ref, (r, _) => r.operators()));

/// The table whose operators still need naming, set when a Member signs in and
/// cleared once the prompt has been answered or dismissed.
///
/// A provider rather than a call at the end of sign-in because the sign-in
/// screen is gone from the tree by the time the prompt could open: the route
/// changes on the same frame, taking its `BuildContext` with it. The shell
/// watches this instead and opens the prompt wherever the member lands.
final operatorPromptProvider = uiValue<String?>(null);

final labelLogProvider = FutureProvider<List<LabelPrint>>((ref) => _scoped(ref, (r, s) => r.labelLog(s)));

final reviewProvider = FutureProvider<ReviewPage>((ref) => _scoped(ref, (r, s) => r.review(s)));

/// Hourly reports for one day ('YYYY-MM-DD'); null is today.
final hourlyDayProvider = uiValue<String?>(null);

final hourlyProvider = FutureProvider<HourlyPage>((ref) {
  ref.watch(dataVersionProvider);
  final day = ref.watch(hourlyDayProvider);
  return ref.watch(repositoryProvider).hourly(from: day, to: day);
});

class MisFilter {
  const MisFilter({
    this.dim = 'line',
    this.invoice = '',
    this.vendor = '',
    this.q = '',
    this.status = '',
    this.table = '',
    this.member = '',
  });

  final String dim, invoice, vendor, q, status, table, member;

  bool get isEmpty =>
      invoice.isEmpty && vendor.isEmpty && q.isEmpty && status.isEmpty && table.isEmpty && member.isEmpty;

  MisFilter copyWith({
    String? dim,
    String? invoice,
    String? vendor,
    String? q,
    String? status,
    String? table,
    String? member,
  }) =>
      MisFilter(
        dim: dim ?? this.dim,
        invoice: invoice ?? this.invoice,
        vendor: vendor ?? this.vendor,
        q: q ?? this.q,
        status: status ?? this.status,
        table: table ?? this.table,
        member: member ?? this.member,
      );

  /// The query the MIS and its exports share.
  Map<String, String> query(DateScope scope) => {
        ...scope.query,
        'dim': dim,
        if (invoice.isNotEmpty) 'invoice': invoice,
        if (vendor.isNotEmpty) 'vendor': vendor,
        if (q.isNotEmpty) 'q': q,
        if (status.isNotEmpty) 'status': status,
        if (table.isNotEmpty) 'table': table,
        if (member.isNotEmpty) 'member': member,
      };
}

final misFilterProvider = uiValue<MisFilter>(const MisFilter());

final misProvider = FutureProvider<MisPage>((ref) {
  final f = ref.watch(misFilterProvider);
  final scope = ref.watch(misScopeProvider);
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).mis(
        scope: scope, dim: f.dim, invoice: f.invoice, vendor: f.vendor, q: f.q, status: f.status,
        table: f.table, member: f.member,
      );
});

/// Filter lists (invoices, vendors, tables, members) for the work scope.
final facetsProvider = FutureProvider<Facets>((ref) => _scoped(ref, (r, s) => r.facets(s)));

/// The same lists for the MIS's own date range.
final misFacetsProvider = FutureProvider<Facets>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).facets(ref.watch(misScopeProvider));
});

class AuditFilter {
  const AuditFilter({this.action = '', this.q = ''});

  final String action, q;

  AuditFilter copyWith({String? action, String? q}) =>
      AuditFilter(action: action ?? this.action, q: q ?? this.q);
}

final auditFilterProvider = uiValue<AuditFilter>(const AuditFilter());

final auditProvider = FutureProvider<AuditPage>((ref) {
  final f = ref.watch(auditFilterProvider);
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).audit(action: f.action, q: f.q);
});

final usersProvider = FutureProvider<List<SpdUser>>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).users();
});

final configProvider = FutureProvider<SpdConfig>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).config();
});

final notificationsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) => _scoped(ref, (r, _) => r.notifications()));

/* ------------------------------------------------------- member screens --- */

/// When an Administrator previews the member screens, they do so against a
/// chosen table rather than a member's own session.
final previewTableProvider = uiValue<String>('T-01');

final myQueueProvider = FutureProvider<MemberQueue>((ref) {
  final session = ref.watch(sessionProvider);
  final asAdmin = session.user?.role != 'Member';
  final table = ref.watch(previewTableProvider);
  ref.watch(dataVersionProvider);
  return ref.watch(repositoryProvider).myQueue(table: asAdmin ? table : null);
});

/// The day My Submissions shows ('YYYY-MM-DD'); null is today.
final myHistoryDayProvider = uiValue<String?>(null);

final myHistoryProvider = FutureProvider<List<PackingTxn>>((ref) {
  ref.watch(dataVersionProvider);
  final day = ref.watch(myHistoryDayProvider);
  return ref.watch(repositoryProvider).myHistory(from: day, to: day);
});

/// The line the member has selected on the Pack screen, before Start.
final selectedPackLineProvider = uiValue<String?>(null);

/// Ticks once a second so the running packing timer counts up.
final packClockProvider = StreamProvider.autoDispose<DateTime>(
  (ref) => Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now()),
);

/* -------------------------------------------------------------- retries --- */

/// How hard the app retries a failed read before telling the user.
///
/// Riverpod's default is ten attempts with a doubling backoff, which is about
/// thirty-eight seconds. For that whole time a screen sits on its loader with
/// the error held but not shown, so a Supervisor whose server is down watches a
/// spinner and is given nothing to act on — while every screen already carries
/// an ErrorPanel with a Try again button, built for exactly this moment.
///
/// Two quick attempts absorb a genuine blip. Past that the screen says what
/// happened and hands the retry back to the person, who knows things the client
/// does not: that the server is being restarted, or the site network is out.
///
/// A 4xx is never retried. A refused permission or a rejected quantity will be
/// refused identically the second time, and repeating it only delays the
/// message NFR-4.2 wants shown.
Duration? spdRetry(int retryCount, Object error) {
  if (error is Error) return null;
  if (error is ApiException) {
    final code = error.statusCode;
    if (code != null && code >= 400 && code < 500) return null;
  }
  if (retryCount >= 2) return null;
  return Duration(milliseconds: 200 * (retryCount + 1));
}
