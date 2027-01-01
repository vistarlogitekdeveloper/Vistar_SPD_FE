import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app.dart';
import '../core/start_up.dart';
import '../core/theme.dart';
import '../data/providers.dart';
import 'widgets/common.dart';

/// Where the app starts: the orbit while a kept session is checked, and what
/// to do when the server cannot be reached to check it.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    this.hold = kIsWeb ? Duration.zero : const Duration(milliseconds: 2200),
  });

  /// How long the animation plays at least. Not at all on the web: there
  /// `web/index.html` has shown it while the app was loading.
  final Duration hold;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _unreachable = false;
  bool _asking = false;
  Timer? _askAgain;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _askAgain?.cancel();
    super.dispose();
  }

  /* Where the splash goes.

     It always went to /login, because there was never a session to come
     back to. Now there may be: a kept token is checked against /auth/me
     while the orbit is spinning, so the two happen at once and a restored
     session costs nothing on top of the animation, where there is one.

     Both halves are awaited, not raced — landing on the queue a beat early
     and then having the splash yank it away would be worse than waiting. */
  Future<void> _open() => _ask(Future<void>.delayed(widget.hold));

  /// Asks once, then leaves the splash, or stays and asks again every ten
  /// seconds for as long as the server does not say.
  Future<void> _ask([Future<void>? animation]) async {
    if (_asking) return;
    _asking = true;
    _askAgain?.cancel();
    final role = await ref.read(sessionProvider.notifier).restore();
    await animation;
    _asking = false;
    splashIsGone();
    if (!mounted) return;

    if (role == null) {
      if (ref.read(sessionProvider).unconfirmed) {
        setState(() => _unreachable = true);
        _askAgain = Timer(const Duration(seconds: 10), _ask);
        return;
      }
      context.go('/login');
      return;
    }
    ref.read(viewRoleProvider.notifier).set(role);
    if (role == 'member') {
      final table = ref.read(sessionProvider).user?.tableNo;
      if (table != null) ref.read(previewTableProvider.notifier).set(table);
    }
    context.go(homeFor(role));
  }

  void _tryAgain() {
    setState(() => _unreachable = false);
    _ask();
  }

  Future<void> _someoneElse() async {
    await ref.read(sessionProvider.notifier).forget();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) =>
      _unreachable ? _Unreachable(onRetry: _tryAgain, onSomeoneElse: _someoneElse) : const _Orbit();
}

class _Unreachable extends StatelessWidget {
  const _Unreachable({required this.onRetry, required this.onSomeoneElse});

  final VoidCallback onRetry, onSomeoneElse;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.wifi_off_rounded, size: 48, color: Brand.txt3),
                  const SizedBox(height: 14),
                  Text('Cannot reach the server', style: display(size: 22), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    'You are still signed in. The app opens by itself once the server answers.',
                    style: body(size: 13.5, color: Brand.txt3),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  GradButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry),
                  const SizedBox(height: 10),
                  TextButton(onPressed: onSomeoneElse, child: const Text('Sign in as someone else')),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// `#splash` — the orbit loader, wordmark and loading bar the prototype shows
/// before the login screen fades in.
class _Orbit extends StatefulWidget {
  const _Orbit();

  @override
  State<_Orbit> createState() => _OrbitState();
}

class _OrbitState extends State<_Orbit> with TickerProviderStateMixin {
  late final AnimationController _r1 =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  late final AnimationController _r2 =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: false);
  late final AnimationController _breathe =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
  late final AnimationController _bar =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _r1.dispose();
    _r2.dispose();
    _breathe.dispose();
    _bar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        // #splash — two radial washes over the page background.
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.16),
            radius: 1.1,
            colors: [Brand.purple.withValues(alpha: Brand.isLight ? 0.14 : 0.28), Colors.transparent],
            stops: const [0, 0.62],
          ),
        ),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 200,
              height: 200,
              child: Stack(alignment: Alignment.center, children: [
                // .ring.r1
                RotationTransition(
                  turns: _r1,
                  child: CustomPaint(
                    size: const Size(200, 200),
                    painter: _RingPainter(
                      top: Brand.pink.withValues(alpha: 0.65),
                      right: Brand.orange.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                // .ring.r2 — inset 22px, spins the other way
                RotationTransition(
                  turns: Tween(begin: 1.0, end: 0.0).animate(_r2),
                  child: CustomPaint(
                    size: const Size(156, 156),
                    painter: _RingPainter(
                      bottom: Brand.violet.withValues(alpha: 0.65),
                      left: Brand.amber.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                ScaleTransition(
                  scale: Tween(begin: 0.92, end: 1.04)
                      .animate(CurvedAnimation(parent: _breathe, curve: Curves.easeInOut)),
                  child: const SMark(width: 96, height: 97),
                ),
              ]),
            ),
            const SizedBox(height: 26),
            const Wordmark(size: 36),
            const SizedBox(height: 26),
            Text('SPD · PRE-PACKING PROCESS AUTOMATION', style: eyebrow(size: 11, tracking: 3)),
            const SizedBox(height: 26),
            // .splash-bar
            SizedBox(
              width: 200,
              height: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(children: [
                  Positioned.fill(child: ColoredBox(color: Brand.track)),
                  AnimatedBuilder(
                    animation: _bar,
                    builder: (context, _) => Align(
                      alignment: Alignment(-1 + 2 * _bar.value * 1.4, 0),
                      child: Container(
                        width: 80,
                        decoration: BoxDecoration(gradient: Brand.ribbon, borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A circle with only two of its four arcs coloured, as the CSS ring borders do.
class _RingPainter extends CustomPainter {
  _RingPainter({this.top, this.right, this.bottom, this.left});

  final Color? top, right, bottom, left;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const q = math.pi / 2;
    void arc(Color? c, double start) {
      if (c == null) return;
      canvas.drawArc(rect.deflate(1), start, q, false, p..color = c);
    }

    arc(top, -q - q / 2);
    arc(right, -q / 2);
    arc(bottom, q / 2);
    arc(left, q + q / 2);
  }

  @override
  bool shouldRepaint(_RingPainter old) => false;
}
