import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/theme.dart';

/* ============================================================================
   The prototype's component set, one widget per CSS class. Names are kept close
   to the class they came from so the HTML and this file can be read side by
   side: `.sect-ttl` is [SectionTitle], `.pill` is [Pill], `.kpi` is [KpiCard].
   ========================================================================== */

/// `.wordmark` — the Vi·S·tar lockup, with the brand mark standing in for the
/// "s". Used on the splash, the login art and the login form.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final markW = size * 1.28;
    final markH = size * 1.39;

    // The prototype tucks the mark into the letters either side of it with
    // negative margins (`.wordmark.md i{margin:0 -3px 0 -4px}`). CSS allows
    // that; Flutter's Padding asserts `padding.isNonNegative` and throws.
    //
    // The equivalent is to give the mark a slot narrower than the mark itself
    // and let it draw past the edges: the layout advances by the reduced width
    // while the glyph still paints at full size, which is exactly what a
    // negative margin does.
    final pullLeft = size * 0.11;
    final pullRight = size * 0.08;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text('Vi', style: wordmark(size: size)),
        SizedBox(
          width: markW - pullLeft - pullRight,
          height: markH,
          child: OverflowBox(
            maxWidth: markW,
            maxHeight: markH,
            child: Image.asset(
              'assets/brand/vistar_s.png',
              width: markW,
              height: markH,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
        Text('tar', style: wordmark(size: size)),
      ],
    );
  }
}

/// `.smark` — the standalone brand mark, with the prototype's
/// `filter: drop-shadow(0 0 Npx rgba(224,33,138,.5))` glow.
class SMark extends StatelessWidget {
  const SMark({
    super.key,
    this.width = 34,
    this.height,
    this.opacity = 1,
    this.glow = true,
    this.glowRadius = 18,
  });

  final double width;
  final double? height;
  final double opacity;
  final bool glow;

  /// Matches the CSS blur radius; the glow is scaled from it.
  final double glowRadius;

  @override
  Widget build(BuildContext context) {
    final h = height ?? width * 1.06;
    final img = Image.asset(
      'assets/brand/vistar_s.png',
      width: width,
      height: h,
      fit: BoxFit.contain,
      // The asset is 333px wide and is drawn anywhere from 30 to 64 across.
      // The default sampling softens a downscale that steep; cubic keeps the
      // mark's edges crisp.
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    if (!glow) return Opacity(opacity: opacity, child: img);

    // A `BoxShadow` on a `DecoratedBox` draws a rectangle the size of the
    // child, which around a transparent PNG reads as a glowing box rather than
    // a glowing mark — which is exactly what it looked like. CSS
    // `drop-shadow()` follows the image's alpha, so the equivalent here is a
    // blurred, tinted copy of the mark painted behind the crisp one.
    //
    // The glow layer is given room to bleed with an `OverflowBox`, so it is not
    // clipped at the mark's own bounds while the widget still measures exactly
    // `width` × `h` — every call site sizes this thing precisely.
    final bleed = glowRadius;
    return Opacity(
      opacity: opacity,
      child: SizedBox(
        width: width,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            OverflowBox(
              maxWidth: width + bleed * 2,
              maxHeight: h + bleed * 2,
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: glowRadius / 3, sigmaY: glowRadius / 3),
                child: ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    Brand.pink.withValues(alpha: Brand.isLight ? 0.35 : 0.5),
                    BlendMode.srcATop,
                  ),
                  child: img,
                ),
              ),
            ),
            img,
          ],
        ),
      ),
    );
  }
}

/// Text painted with the brand ribbon — `.val.grad`, `.crumb em`, `.elapsed`.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, this.textAlign});

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => ShaderMask(
        shaderCallback: (b) => Brand.ribbon.createShader(b),
        blendMode: BlendMode.srcIn,
        child: Text(text, style: style.copyWith(color: Colors.white), textAlign: textAlign),
      );
}

/// `.sect-ttl .acc` — the little ribbon bar before a section title.
class RibbonAccent extends StatelessWidget {
  const RibbonAccent({super.key, this.width = 5, this.height = 16});

  final double width, height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(gradient: Brand.ribbon, borderRadius: BorderRadius.circular(6)),
      );
}

/// `.sect-ttl` — accent, title, optional right-hand caption.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.trailingWidget});

  final String title;
  final String? trailing;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          const RibbonAccent(),
          const SizedBox(width: 7),
          Flexible(child: Text(title, style: body(size: 13, weight: FontWeight.w800))),
          const SizedBox(width: 10),
          const Spacer(),
          if (trailingWidget != null) Flexible(flex: 6, child: trailingWidget!),
          if (trailingWidget == null && trailing != null)
            Flexible(
              child: Text(trailing!,
                  style: body(size: 11.5, weight: FontWeight.w600, color: Brand.txt3),
                  maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right),
            ),
        ]),
      );
}

/// `.card` — gradient fill, hairline border, and the faint corner brand mark.
class SpdCard extends StatelessWidget {
  const SpdCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.cornerMark = false,
    this.onTap,
    this.borderColor,
    this.fill,
  });

  final Widget child;
  final EdgeInsets padding;
  final bool cornerMark;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Gradient? fill;

  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(Brand.r),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: fill ?? Brand.cardFill,
          borderRadius: BorderRadius.circular(Brand.r),
          border: Border.all(color: borderColor ?? Brand.line),
        ),
        child: Stack(children: [
          // .card .corner-s { right:-26px; bottom:-30px; width:120px }
          if (cornerMark)
            Positioned(
              right: -14,
              bottom: -16,
              width: 64,
              height: 64,
              child: IgnorePointer(
                child: Opacity(
                  opacity: Brand.cornerMarkOpacity,
                  child: Image.asset(
                    'assets/brand/vistar_s.png',
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          Padding(padding: padding, child: child),
        ]),
      ),
    );
    if (onTap == null) return card;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(Brand.r), child: card);
  }
}

/// A card with a [SectionTitle] already in place.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.trailingText,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.cornerMark = false,
  });

  final String? title;
  final String? trailingText;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final bool cornerMark;

  @override
  Widget build(BuildContext context) => SpdCard(
        padding: padding,
        cornerMark: cornerMark,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) SectionTitle(title!, trailing: trailingText, trailingWidget: trailing),
          child,
        ]),
      );
}

/// `.kpi` — icon tile, big value, caption, optional delta chip.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.icon,
    required this.value,
    required this.caption,
    this.extra,
    this.gradient = false,
  });

  final IconData icon;
  final String value;
  final String caption;
  final Widget? extra;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    // Compact: one line of value over one line of caption, icon at the side.
    // A dashboard is read across, not down, so eight of these sit in a row.
    final valStyle = display(size: 18, height: 1.05);
    return SpdCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: Brand.pink.withValues(alpha: Brand.isLight ? 0.10 : 0.12),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 14, color: Brand.isLight ? const Color(0xFFC2186F) : Brand.pink),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            gradient
                ? GradientText(value, style: valStyle)
                : Text(value, style: valStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(caption,
                style: body(size: 10.5, weight: FontWeight.w600, color: Brand.txt3),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        if (extra != null) ...[const SizedBox(width: 4), Flexible(child: extra!)],
      ]),
    );
  }
}

/// `.kpi .delta` — the small chip beside a KPI icon.
class DeltaChip extends StatelessWidget {
  const DeltaChip(this.text, {super.key, this.tone = PillTone.ok});

  final String text;
  final PillTone tone;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: body(size: 10.5, weight: FontWeight.w700, color: tone.ink)),
      );
}

/// `.pill` — dot plus label in a tinted capsule.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.tone = PillTone.neutral, this.dot = true, this.size = 10.5, this.icon});

  final String text;
  final PillTone tone;
  final bool dot;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: tone.fill, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: size + 1, color: tone.ink), const SizedBox(width: 4)]
          else if (dot) ...[
            Container(width: 5, height: 5, decoration: BoxDecoration(color: tone.dot, shape: BoxShape.circle)),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(text,
                style: body(size: size, weight: FontWeight.w700, color: tone.ink),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
      );
}

/// A [Pill] coloured by the prototype's status map.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.size = 10.5});

  final String status;
  final double size;

  @override
  Widget build(BuildContext context) => Pill(status, tone: Brand.statusTone(status), size: size);
}

/// `.avatar` — ribbon-filled initials tile.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 34});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: Brand.ribbon,
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: Text(
          initials(name),
          style: body(size: size * 0.37, weight: FontWeight.w800, color: Colors.white, letterSpacing: 0.3),
        ),
      );
}

/// `.phead` — crumb with a gradient accent word, title, blurb and action row.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.crumb,
    required this.accent,
    required this.title,
    this.blurb,
    this.blurbWidget,
    this.actions = const [],
  });

  final String crumb;
  final String accent;
  final String title;
  final String? blurb;
  final Widget? blurbWidget;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    /* One compact row: title, the section it sits in, and the actions.
       The explanatory blurb is behind the (i) rather than in the page — it
       is read once, and on every visit after that it is only space the data
       could have had. */
    final narrow = MediaQuery.sizeOf(context).width < 760;
    final info = blurbWidget ?? (blurb == null ? null : Text(blurb!, style: body(size: 12.5, color: Brand.txt2, height: 1.45)));
    final head = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Flexible(
        child: Text(title, style: display(size: narrow ? 16 : 18), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(width: 8),
      if (!narrow)
        Flexible(
          child: Text('${crumb.replaceAll('·', '').trim()} · $accent'.toUpperCase(),
              style: eyebrow(size: 9.5, tracking: 0.6), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      if (info != null) ...[
        const SizedBox(width: 4),
        Tooltip(
          richMessage: WidgetSpan(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: info)),
          decoration: BoxDecoration(
            color: Brand.isLight ? Colors.white : const Color(0xFF1A1730),
            border: Border.all(color: Brand.line),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(10),
          child: Icon(Icons.info_outline_rounded, size: 14, color: Brand.txt3),
        ),
      ],
    ]);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: narrow
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: actions),
              ],
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: head),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: 10),
                Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.end, children: actions),
              ],
            ]),
    );
  }
}

/// Rich blurb text that mixes plain and bold runs, as several page headers do.
class BlurbText extends StatelessWidget {
  const BlurbText(this.spans, {super.key});

  /// Each entry is (text, bold).
  final List<(String, bool)> spans;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          for (final (t, bold) in spans)
            TextSpan(
              text: t,
              style: body(
                size: 12.5,
                color: bold ? Brand.txt : Brand.txt2,
                weight: bold ? FontWeight.w700 : FontWeight.w500,
                height: 1.45,
              ),
            ),
        ]),
      );
}

/// `.btn-grad` — the primary ribbon button.
class GradButton extends StatelessWidget {
  const GradButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.small = false,
    this.big = false,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool small, big, expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final pad = big
        ? const EdgeInsets.symmetric(horizontal: 18, vertical: 16)
        : small
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    final radius = big ? 12.0 : small ? 7.0 : Brand.rSm;
    final fs = big ? 16.0 : small ? 12.0 : 13.0;

    final btn = Opacity(
      opacity: enabled ? 1 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: Brand.ribbon,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: enabled
              ? [BoxShadow(color: Brand.pink.withValues(alpha: 0.40), blurRadius: 16, spreadRadius: -8, offset: const Offset(0, 6))]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(radius),
            child: Padding(
              padding: pad,
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: big ? 18 : 14, color: Colors.white),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: body(size: fs, weight: FontWeight.w700, color: Colors.white),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

/// `.btn-ghost` — the secondary button.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.icon, this.onPressed, this.small = true, this.danger = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool small, danger;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: danger ? Brand.bad : Brand.txt,
          backgroundColor: danger ? Brand.bad.withValues(alpha: 0.13) : Brand.surface2,
          side: BorderSide(color: danger ? Brand.bad.withValues(alpha: 0.28) : Brand.line),
          padding: small
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: const Size(0, 28),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 7 : Brand.rSm)),
          textStyle: body(size: small ? 12 : 13, weight: FontWeight.w700),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14), const SizedBox(width: 5)],
          Text(label),
        ]),
      );
}

/// `.iconbtn` — the square icon button used in the top bar.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.dot = false,
    this.size = 30,
    this.spinning = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool dot;
  final double size;

  /// Turns the glyph while something is in flight. A refresh that returns
  /// in 80ms looks exactly like a button that did nothing, and the next
  /// thing anybody does is press it again.
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final btn = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: Brand.field,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Brand.fieldLine),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: spinning
                    ? const _SpinningIcon()
                    : Icon(icon, size: 15, color: Brand.txt2),
              ),
            ),
            if (dot)
              Positioned(
                top: 7,
                right: 8,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: Brand.pink,
                    shape: BoxShape.circle,
                    border: Border.all(color: Brand.bg2, width: 2),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// `.lbl` + field, the standard vertical form field.
class Field extends StatelessWidget {
  const Field({super.key, required this.label, required this.child, this.required = false, this.hint, this.bottom = 8});

  final String label;
  final Widget child;
  final bool required;
  final String? hint;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: label.toUpperCase(), style: fieldLabel()),
            if (required) TextSpan(text: ' *', style: fieldLabel(color: Brand.bad)),
          ])),
          const SizedBox(height: 3),
          child,
          if (hint != null) ...[
            const SizedBox(height: 3),
            Text(hint!, style: body(size: 11, color: Brand.txt3)),
          ],
        ]),
      );
}

/// `select.inp` — the app's one dropdown.
///
/// This used to be a `DropdownButtonFormField`, and the invoice filter is what
/// retired it. Material's menu sizes itself to its items and is bounded only by
/// the window, so a shift carrying four hundred invoices opened a list the full
/// height of the screen, laid straight over the table it was filtering, with no
/// visible scrollbar to say there was more and nothing to do but drag. It also
/// draws its own surface, which is why that list looked like a different
/// application from the panel underneath it.
///
/// So the panel is drawn here instead: anchored to the field, bounded, properly
/// scrollable, and — once a list is longer than a glance — searchable, which on
/// four hundred invoices is the difference between a filter and a chore. The
/// closed field keeps the shape it always had, because every filter bar in the
/// console is built out of it.
class SpdDropdown<T> extends StatefulWidget {
  const SpdDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.dense = false,
    this.hint,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;

  /// Null disables the field, as it does on any Material control.
  final ValueChanged<T?>? onChanged;
  final bool dense;

  /// Drawn when nothing is selected. Most pickers here carry an explicit
  /// "All …" row instead and never need it.
  final String? hint;

  @override
  State<SpdDropdown<T>> createState() => _SpdDropdownState<T>();
}

/// A list longer than this gets a search box. Eight rows is about what the eye
/// takes in at once; past that, reading becomes hunting.
const _kSearchAfter = 8;

class _SpdDropdownState<T> extends State<SpdDropdown<T>> {
  final _anchor = GlobalKey();
  bool _open = false;

  bool get _enabled => widget.onChanged != null && widget.items.isNotEmpty;

  DropdownMenuItem<T>? get _selected {
    for (final i in widget.items) {
      if (i.value == widget.value) return i;
    }
    return null;
  }

  Future<void> _openPanel() async {
    final box = _anchor.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;

    setState(() => _open = true);
    final picked = await Navigator.of(context).push(_SpdDropdownRoute<T>(
      anchor: rect,
      overlaySize: overlay.size,
      items: widget.items,
      value: widget.value,
      dense: widget.dense,
    ));
    if (!mounted) return;
    setState(() => _open = false);
    // A dismissal returns null; choosing the row whose value *is* null returns
    // a wrapper around it. The "— unassigned —" seat is a real choice, and
    // before the wrapper it was indistinguishable from pressing Escape.
    if (picked != null) widget.onChanged?.call(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final text = body(size: widget.dense ? 13 : 14, color: _enabled ? Brand.txt : Brand.txt3);
    return Semantics(
      button: true,
      child: Material(
        key: _anchor,
        color: Colors.transparent,
        child: InkWell(
          onTap: _enabled ? _openPanel : null,
          borderRadius: BorderRadius.circular(Brand.rSm),
          child: Container(
            height: widget.dense ? 38 : 44,
            padding: EdgeInsets.symmetric(horizontal: widget.dense ? 12 : 14),
            decoration: BoxDecoration(
              color: Brand.field,
              borderRadius: BorderRadius.circular(Brand.rSm),
              border: Border.all(
                color: _open ? Brand.pink.withValues(alpha: 0.6) : Brand.fieldLine,
                width: _open ? 1.4 : 1,
              ),
            ),
            child: Row(children: [
              Expanded(
                child: DefaultTextStyle(
                  style: text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: selected?.child ??
                      Text(widget.hint ?? '', style: text.copyWith(color: Brand.txt3)),
                ),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Brand.txt3),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// What a row returns when it is chosen. See [_SpdDropdownState._openPanel].
class _Choice<T> {
  const _Choice(this.value);

  final T value;
}

/// The open panel, as a popup route: the barrier it brings is what closes the
/// list on an outside tap, and the route is what closes it on Escape and on
/// the browser's back gesture.
class _SpdDropdownRoute<T> extends PopupRoute<_Choice<T>> {
  _SpdDropdownRoute({
    required this.anchor,
    required this.overlaySize,
    required this.items,
    required this.value,
    required this.dense,
  });

  final Rect anchor;
  final Size overlaySize;
  final List<DropdownMenuItem<T>> items;
  final T? value;
  final bool dense;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'Close the list';

  @override
  bool get opaque => false;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 130);

  @override
  Widget buildPage(BuildContext context, Animation<double> anim, Animation<double> _) {
    const gap = 6.0;
    const edge = 12.0;
    final searchable = items.length > _kSearchAfter;
    final rowH = dense ? 36.0 : 40.0;

    // As wide as the field, but never so narrow that a part description is
    // three letters and an ellipsis — the vendor filter is 150px on a laptop.
    final width = math.min(math.max(anchor.width, 240.0), overlaySize.width - 2 * edge);
    final wanted = math.min(320.0, items.length * rowH + 10 + (searchable ? 49 : 0));
    final below = overlaySize.height - anchor.bottom - gap - edge;
    final above = anchor.top - gap - edge;
    // Below unless it genuinely does not fit and there is more room above: a
    // list that jumps over the field it belongs to is disorienting.
    final useBelow = below >= math.min(wanted, 180) || below >= above;
    final room = math.max(140.0, useBelow ? below : above);
    final height = math.min(wanted, room);

    var left = anchor.left;
    if (left + width > overlaySize.width - edge) left = overlaySize.width - edge - width;
    if (left < edge) left = edge;

    return Stack(children: [
      Positioned(
        left: left,
        top: useBelow ? anchor.bottom + gap : anchor.top - gap - height,
        width: width,
        height: height,
        child: FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: _SpdDropdownPanel<T>(
            items: items,
            value: value,
            dense: dense,
            searchable: searchable,
            rowHeight: rowH,
          ),
        ),
      ),
    ]);
  }
}

class _SpdDropdownPanel<T> extends StatefulWidget {
  const _SpdDropdownPanel({
    required this.items,
    required this.value,
    required this.dense,
    required this.searchable,
    required this.rowHeight,
  });

  final List<DropdownMenuItem<T>> items;
  final T? value;
  final bool dense, searchable;
  final double rowHeight;

  @override
  State<_SpdDropdownPanel<T>> createState() => _SpdDropdownPanelState<T>();
}

class _SpdDropdownPanelState<T> extends State<_SpdDropdownPanel<T>> {
  final _q = TextEditingController();
  final _scroll = ScrollController();
  late List<DropdownMenuItem<T>> _shown = widget.items;

  @override
  void initState() {
    super.initState();
    _q.addListener(_filter);
    // Open on the current selection rather than at the top. On four hundred
    // invoices the one you are looking at is otherwise off-screen, and the
    // panel opens looking like it has forgotten what you picked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final i = _shown.indexWhere((e) => e.value == widget.value);
      if (i < 3) return;
      _scroll.jumpTo(math.min((i - 2) * widget.rowHeight, _scroll.position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter() {
    final q = _q.text.trim().toLowerCase();
    setState(() {
      _shown = q.isEmpty
          ? widget.items
          : widget.items.where((i) => _plainText(i.child).toLowerCase().contains(q)).toList();
    });
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Brand.surface2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Brand.line2),
            boxShadow: Brand.shadow,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.searchable) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(children: [
                  Icon(Icons.search_rounded, size: 16, color: Brand.txt3),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _q,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: body(size: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'Type to filter…',
                        hintStyle: body(size: 13, color: Brand.txt3),
                      ),
                    ),
                  ),
                ]),
              ),
              Divider(height: 1, thickness: 1, color: Brand.line),
            ],
            Flexible(
              child: _shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Text('Nothing matches “${_q.text.trim()}”',
                          style: body(size: 13, color: Brand.txt3), textAlign: TextAlign.center),
                    )
                  : Scrollbar(
                      controller: _scroll,
                      thumbVisibility: _shown.length * widget.rowHeight > 180,
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 5),
                        itemExtent: widget.rowHeight,
                        itemCount: _shown.length,
                        itemBuilder: (context, i) {
                          final item = _shown[i];
                          final on = item.value == widget.value;
                          return InkWell(
                            onTap: () => Navigator.pop(context, _Choice<T>(item.value as T)),
                            borderRadius: BorderRadius.circular(9),
                            hoverColor: Brand.surface3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: on ? Brand.pink.withValues(alpha: 0.13) : null,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(children: [
                                Expanded(
                                  child: DefaultTextStyle(
                                    style: body(
                                      size: widget.dense ? 13 : 13.5,
                                      color: on ? Brand.txt : Brand.txt2,
                                      weight: on ? FontWeight.w700 : FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    child: item.child,
                                  ),
                                ),
                                if (on) ...[
                                  const SizedBox(width: 8),
                                  Icon(Icons.check_rounded, size: 15, color: Brand.pink),
                                ],
                              ]),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ]),
        ),
      );
}

/// The text inside a dropdown row, for the search box to match against.
///
/// A `DropdownMenuItem` carries a widget, not a string, and the call sites in
/// this app all pass a `Text` — sometimes wrapped in a `Row` or a `Padding`.
/// Rather than change seventeen of them, the common containers are unwrapped
/// here: anything whose children this cannot reach simply never matches, which
/// costs that row the search but leaves it selectable.
String _plainText(Widget w) {
  if (w is Text) return w.data ?? w.textSpan?.toPlainText() ?? '';
  if (w is RichText) return w.text.toPlainText();
  if (w is SingleChildRenderObjectWidget) return w.child == null ? '' : _plainText(w.child!);
  if (w is ProxyWidget) return _plainText(w.child);
  if (w is MultiChildRenderObjectWidget) return w.children.map(_plainText).join(' ');
  return '';
}

/// The turning glyph an [IconTile] shows while it is working.
class _SpinningIcon extends StatefulWidget {
  const _SpinningIcon();

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: Icon(Icons.refresh_rounded, size: 17, color: Brand.pink),
      );
}

/// `.filterbar` — a bordered row of filter fields with a reset button.
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.children, this.onReset});

  final List<Widget> children;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        decoration: BoxDecoration(
          gradient: Brand.cardFill,
          border: Border.all(color: Brand.line),
          borderRadius: BorderRadius.circular(Brand.r),
        ),
        child: LayoutBuilder(builder: (context, c) {
          // As many across as fit at 150px each, so a wide screen takes the
          // whole bar in one row instead of stacking it.
          final reset = onReset != null ? 70.0 : 0.0;
          final fit = math.max(1, ((c.maxWidth - reset + 8) / 158).floor());
          final perRow = math.min(children.length, fit);
          final rows = (children.length / perRow).ceil();
          final w = (c.maxWidth - 8 * (perRow - 1) - (rows == 1 ? reset : 0)) / perRow;
          return Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              for (final f in children) SizedBox(width: math.max(140, w), child: f),
              if (onReset != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: GhostButton(label: 'Reset', onPressed: onReset),
                ),
            ],
          );
        }),
      );
}

/// `.alertbox` — the tinted advisory block with an icon and a bold lead line.
class AlertBox extends StatelessWidget {
  const AlertBox({super.key, required this.tone, required this.title, required this.message, this.icon});

  final AlertTone tone;
  final String title;
  final String message;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: tone.fill,
          border: Border.all(color: tone.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon ?? _defaultIcon, size: 14, color: tone.icon),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: body(size: 12, weight: FontWeight.w700, color: tone.ink)),
              const SizedBox(height: 1),
              Text(message, style: body(size: 12, color: tone.ink, height: 1.4)),
            ]),
          ),
        ]),
      );

  IconData get _defaultIcon => switch (tone) {
        AlertTone.ok => Icons.check_rounded,
        AlertTone.bad || AlertTone.warn => Icons.warning_amber_rounded,
        AlertTone.info => Icons.shield_outlined,
      };
}

/// `.bar` — the thin ribbon progress bar.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.percent, this.thin = false});

  final int percent;
  final bool thin;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: thin ? 5 : 7,
          child: Stack(children: [
            Positioned.fill(child: ColoredBox(color: Brand.track)),
            FractionallySizedBox(
              widthFactor: (percent.clamp(0, 100)) / 100,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: Brand.ribbon, borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ]),
        ),
      );
}

/// `.barrow` — label row above a thin bar, used by the productivity panels.
class BarRow extends StatelessWidget {
  const BarRow({super.key, required this.label, required this.value, required this.percent, this.leading});

  final Widget label;
  final String value;
  final int percent;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Flexible(child: label),
            const SizedBox(width: 12),
            // Flexible, not a trailing Text after a Spacer: on a tablet-width
            // column the figures are the longer half of the row, and an
            // unconstrained Text there loses the box count off the right edge.
            Flexible(
              child: Text(
                value,
                style: body(size: 11.5, weight: FontWeight.w600, color: Brand.txt3),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          const SizedBox(height: 3),
          ProgressBar(percent: percent, thin: true),
        ]),
      );
}

/// `.ring-prog` — the conic-gradient completion ring.
class RingProgress extends StatelessWidget {
  const RingProgress({super.key, required this.percent, required this.label, this.size = 132});

  final int percent;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(percent: percent.clamp(0, 100), track: Brand.track, hole: Brand.isLight ? const Color(0xFFFDFCFF) : const Color(0xFF0E0C1B)),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$percent%', style: display(size: 27, height: 1)),
              const SizedBox(height: 3),
              Text(label.toUpperCase(), style: eyebrow(size: 10.5, tracking: 0.6)),
            ]),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.percent, required this.track, required this.hole});

  final int percent;
  final Color track, hole;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final centre = rect.center;
    final radius = size.width / 2;

    // conic-gradient(from -90deg, #7A1FB0 0%, #E0218A 45%, #F0480C 75%, #F0C000 100%)
    // The sweep covers only the completed share; the rest is the track colour.
    canvas.drawCircle(centre, radius, Paint()..color = track);
    if (percent > 0) {
      final sweep = 2 * math.pi * percent / 100;
      final shader = SweepGradient(
        startAngle: 0,
        endAngle: sweep,
        colors: const [Color(0xFF7A1FB0), Color(0xFFE0218A), Color(0xFFF0480C), Color(0xFFF0C000)],
        stops: const [0.0, 0.45, 0.75, 1.0],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
      canvas.drawArc(rect, -math.pi / 2, sweep, true, Paint()..shader = shader);
    }
    // .ring-prog::after { inset: 11px; background: #0E0C1B }
    canvas.drawCircle(centre, radius - 11, Paint()..color = hole);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.percent != percent || old.track != track || old.hole != hole;
}

/* -------------------------------------------------------------- tables --- */

/// Wraps [child] in a [Flexible] only when the surrounding column has a bounded
/// height to divide. Handing a flex to a shrink-wrapping column is the
/// contradiction `RenderFlex` asserts on, and asserts are stripped from release
/// builds — so without this the fault is invisible until someone runs the app.
Widget _maybeFlexible(bool bounded, Widget child) =>
    bounded ? Flexible(child: child) : child;

/// A visible scrollbar, but only when the rows actually have a scroller of
/// their own. Attaching one to a `NeverScrollableScrollPhysics` list throws.
Widget _maybeScrollbar(bool bounded, ScrollController c, Widget child) => bounded
    ? Scrollbar(controller: c, thumbVisibility: true, child: child)
    : child;

/// One column of a [SpdTable].
class SpdCol {
  const SpdCol(this.title, {this.right = false, this.width, this.wrap = false});

  final String title;

  /// `.tar` — right-aligned, for quantities.
  final bool right;

  /// Fixed width; otherwise the column is sized from its content.
  final double? width;

  /// `white-space:normal` — the column may wrap onto several lines.
  final bool wrap;
}

/// One row, optionally tappable for a drill-down.
class SpdRow {
  const SpdRow(this.cells, {this.onTap});

  final List<Widget> cells;
  final VoidCallback? onTap;
}

/// `.tbl-wrap` — a bordered, horizontally scrollable table with a sticky-looking
/// header, the hover tint on rows, and the prototype's empty state.
class SpdTable extends StatefulWidget {
  const SpdTable({
    super.key,
    required this.columns,
    required this.rows,
    this.emptyMessage = 'No records match the current filter.',
    this.maxHeight,
  });

  final List<SpdCol> columns;
  final List<SpdRow> rows;
  final String emptyMessage;
  final double? maxHeight;

  @override
  State<SpdTable> createState() => _SpdTableState();
}

/// Past this many rows a table stops scrolling with the page and takes its own
/// scroller.
///
/// A dozen rows read best as part of the page: they move with everything
/// around them and there is no second scrollbar to find. A shift's GRN is not
/// a dozen rows. An unbounded `ListView` has to `shrinkWrap`, which means
/// laying out every row to measure the total height — so nothing is lazy, and
/// 1,532 imported lines cost 12,968ms to first paint against 255ms bounded.
/// That is the whole of "the app feels buggy after the GRN upload".
///
/// Sixty is about three screens of rows: comfortably more than any table that
/// belongs in the page flow, comfortably less than any that does not.
const _kInnerScrollAbove = 60;

class _SpdTableState extends State<SpdTable> {
  final _h = ScrollController();
  final _v = ScrollController();

  @override
  void dispose() {
    _h.dispose();
    _v.dispose();
    super.dispose();
  }

  double _widthOf(SpdCol c) => c.width ?? (c.wrap ? 240 : 110);

  @override
  Widget build(BuildContext context) {
    if (widget.rows.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: Brand.surface,
          border: Border.all(color: Brand.line),
          borderRadius: BorderRadius.circular(Brand.r),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.inbox_outlined, size: 15, color: Brand.txt3),
          const SizedBox(width: 8),
          Flexible(child: Text(widget.emptyMessage, style: body(size: 12, color: Brand.txt3), textAlign: TextAlign.center)),
        ]),
      );
    }

    final totalW = widget.columns.fold<double>(0, (s, c) => s + _widthOf(c));

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Brand.surface,
        border: Border.all(color: Brand.line),
        borderRadius: BorderRadius.circular(Brand.r),
      ),
      child: LayoutBuilder(builder: (context, c) {
        // The header and every row carry this much horizontal padding, so it is
        // not available to the columns. Sizing them against the full width
        // instead overflows each row by exactly this much — which release
        // builds clip in silence and only an assert ever reports.
        const rowPadding = 20.0; // EdgeInsets.symmetric(horizontal: 10)
        final content = (c.maxWidth - rowPadding).clamp(0.0, double.infinity);

        final fits = totalW <= content;
        final width = fits ? c.maxWidth : totalW + rowPadding;
        // When the columns fit, share the slack proportionally so the table
        // fills its card rather than leaving a gutter on the right.
        final scale = fits && totalW > 0 ? content / totalW : 1.0;

        /* A table with no height shrink-wraps its rows and is almost always
           inside a page-level scroll view, so it is laid out with an unbounded
           height. A Column that both shrink-wraps and hands a child a flex is
           a contradiction the framework asserts on, so the body only takes a
           flex when there is a bounded height to divide.

           A long table bounds itself. See [_kInnerScrollAbove]: the height is
           a share of the window rather than a constant, so the rows fill a
           laptop and a shop-floor monitor alike, with a floor under it for the
           case where the window is tiny and a scroller of three rows would be
           worse than none. */
        final auto = widget.maxHeight == null && widget.rows.length > _kInnerScrollAbove
            ? math.max(360.0, MediaQuery.sizeOf(context).height * 0.72)
            : null;
        /* A height cap is a ceiling, not a size: a capped table with two rows
           must still be two rows tall, not a box of empty space. So the cap
           only applies once the rows would actually reach it (~29px a row). */
        final cap = widget.maxHeight != null && widget.rows.length * 29.0 + 34 > widget.maxHeight!
            ? widget.maxHeight
            : null;
        final maxHeight = cap ?? auto;
        final bounded = maxHeight != null;

        final table = SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            children: [
            // thead
            Container(
              decoration: BoxDecoration(
                color: Brand.surface2,
                border: Border(bottom: BorderSide(color: Brand.line)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(children: [
                for (final col in widget.columns)
                  SizedBox(
                    width: _widthOf(col) * scale - (col == widget.columns.last ? 0 : 0),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        col.title.toUpperCase(),
                        style: eyebrow(size: 9.5, tracking: 0.4),
                        textAlign: col.right ? TextAlign.right : TextAlign.left,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ]),
            ),
            // tbody
            _maybeFlexible(
              bounded,
              // A scroller nobody can see is a table that looks truncated, so
              // the thumb stays up whenever the rows have their own scroller.
              _maybeScrollbar(
                bounded,
                _v,
                ListView.builder(
                controller: bounded ? _v : null,
                shrinkWrap: !bounded,
                physics: bounded ? null : const NeverScrollableScrollPhysics(),
                itemCount: widget.rows.length,
                itemBuilder: (context, i) {
                  final row = widget.rows[i];
                  /* The hover tint is the row's own business.

                     It used to be an index on the table's State, so crossing
                     one row boundary called setState on the table and rebuilt
                     every row in it to re-tint one. On the dozen-row tables
                     this started life on that was free. On a shift's GRN it is
                     not: 1,532 rows cost 1,965ms per mouse-move, which is the
                     whole table rebuilding twice — once to clear the old tint
                     and once to set the new one. Measured at 19ms this way. */
                  return _TableRow(
                    onTap: row.onTap,
                    last: i == widget.rows.length - 1,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (var ci = 0; ci < widget.columns.length; ci++)
                          SizedBox(
                            width: _widthOf(widget.columns[ci]) * scale,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Align(
                                alignment: widget.columns[ci].right
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: ci < row.cells.length ? row.cells[ci] : const SizedBox.shrink(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              ),
            ),
            ],
          ),
        );

        final constrained = maxHeight == null
            ? table
            : ConstrainedBox(constraints: BoxConstraints(maxHeight: maxHeight), child: table);

        return fits
            ? constrained
            : Scrollbar(
                controller: _h,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _h,
                  scrollDirection: Axis.horizontal,
                  child: constrained,
                ),
              );
      }),
    );
  }
}

/// One `.tbl` row, holding its own hover tint.
///
/// Small and dull on purpose: it exists so that tinting a row rebuilds that
/// row and nothing else. See the note at its only call site for what it cost
/// when the table owned the hover instead.
class _TableRow extends StatefulWidget {
  const _TableRow({required this.child, required this.onTap, required this.last});

  final Widget child;
  final VoidCallback? onTap;
  final bool last;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _on = true),
        onExit: (_) => setState(() => _on = false),
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            decoration: BoxDecoration(
              color: _on ? Brand.surface2 : Colors.transparent,
              border: widget.last ? null : Border(bottom: BorderSide(color: Brand.line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: widget.child,
          ),
        ),
      );
}

/* ---- cell helpers, matching the prototype's td classes ------------------ */

/// `td` — the default muted cell.
Widget cell(String text, {int maxLines = 1}) =>
    Text(text, style: body(size: 12, color: Brand.txt2), maxLines: maxLines, overflow: TextOverflow.ellipsis);

/// `td.mono` — tabular figures.
Widget monoCell(String text, {Color? color, FontWeight weight = FontWeight.w600}) =>
    Text(text, style: mono(size: 12, weight: weight, color: color ?? Brand.txt2), maxLines: 1, overflow: TextOverflow.ellipsis);

/// `td.strong.mono` — the identifying column of a row.
Widget strongCell(String text) =>
    Text(text, style: mono(size: 12, weight: FontWeight.w700, color: Brand.txt), maxLines: 1, overflow: TextOverflow.ellipsis);

/// `td[style="white-space:normal"]` — a cell allowed to wrap.
Widget wrapCell(String text, {Color? color}) =>
    Text(text, style: body(size: 12, color: color ?? Brand.txt2, height: 1.35));

/// `.datacell` — avatar plus name.
Widget personCell(String name) => Row(mainAxisSize: MainAxisSize.min, children: [
      Avatar(name, size: 18),
      const SizedBox(width: 6),
      Flexible(child: Text(name, style: body(size: 12, color: Brand.txt), maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);

/* -------------------------------------------------------------- pieces --- */

/// `.kv` — a definition list with the value right-aligned.
class KeyValues extends StatelessWidget {
  const KeyValues(this.pairs, {super.key});

  final List<(String, String)> pairs;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final (k, v) in pairs)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k, style: body(size: 13, weight: FontWeight.w600, color: Brand.txt3)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(v,
                      style: body(size: 13, weight: FontWeight.w700),
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
        ],
      );
}

/// `.listrow` — a bordered row inside a stack.
class ListRow extends StatelessWidget {
  const ListRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          // A list row sits inside a card, which in light mode is also white.
          color: Brand.field,
          border: Border.all(color: Brand.fieldLine),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(children: children),
      );
}

/// `.hairline`
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.margin = 18});

  final double margin;

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: Brand.line, margin: EdgeInsets.symmetric(vertical: margin));
}

/// `.chip` — a filter chip.
class SpdChip extends StatelessWidget {
  const SpdChip(this.label, {super.key, this.selected = false, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? Brand.pink.withValues(alpha: 0.14) : Brand.surface2,
            border: Border.all(color: selected ? Brand.pink.withValues(alpha: 0.42) : Brand.line),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: body(
              size: 12.5,
              weight: FontWeight.w700,
              color: selected ? PillTone.pink.ink : Brand.txt2,
            ),
          ),
        ),
      );
}

/// `.dz` — the GRN drop zone.
class DropZone extends StatefulWidget {
  const DropZone({super.key, required this.title, required this.subtitle, this.onTap});

  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
            decoration: BoxDecoration(
              color: _hover ? Brand.pink.withValues(alpha: 0.05) : Brand.surface2.withValues(alpha: 0.4),
              border: Border.all(
                color: _hover ? Brand.pink.withValues(alpha: 0.45) : Brand.line2,
                width: 1.5,
                style: BorderStyle.solid,
              ),
              borderRadius: BorderRadius.circular(Brand.r),
            ),
            child: Column(children: [
              Opacity(
                opacity: 0.5,
                child: Image.asset('assets/brand/vistar_s.png', width: 46, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
              const SizedBox(height: 12),
              Text(widget.title, style: body(size: 14, weight: FontWeight.w800), textAlign: TextAlign.center),
              const SizedBox(height: 5),
              Text(widget.subtitle,
                  style: body(size: 12.5, color: Brand.txt3), textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}

/// `.partcard` — the touch target on the member's screens.
class PartCard extends StatelessWidget {
  const PartCard({super.key, required this.child, this.selected = false, this.onTap});

  final Widget child;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? Brand.pink.withValues(alpha: 0.07) : Brand.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: selected ? Brand.pink.withValues(alpha: 0.6) : Brand.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: child,
          ),
        ),
      );
}

/// `.tablecard` — one packing table on the allocation board.
class TableCard extends StatelessWidget {
  const TableCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SpdCard(
        padding: const EdgeInsets.all(8),
        onTap: onTap,
        child: child,
      );
}

/// `.emailprev` — the hourly report as the Supervisor receives it.
class EmailPreview extends StatelessWidget {
  const EmailPreview({super.key, required this.subject, required this.meta, required this.content});

  final String subject, meta;
  final Widget content;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          border: Border.all(color: Brand.line2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: double.infinity,
            color: Brand.surface2,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subject, style: body(size: 13.5, weight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(meta, style: body(size: 12.5, color: Brand.txt3)),
            ]),
          ),
          Container(
            width: double.infinity,
            color: Brand.surface,
            padding: const EdgeInsets.all(15),
            child: content,
          ),
        ]),
      );
}

/// `.grid.gN` — responsive equal-width columns with the prototype's breakpoints.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.columns = 3, this.spacing = 8});

  final List<Widget> children;
  final int columns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    // The prototype's breakpoints are CSS media queries, so they read the
    // *viewport*, not the element. Deciding the column count from the local
    // constraint instead would drop the four KPI tiles to two on a 1440px
    // screen, purely because the sidebar takes 248 of them.
    //   @media (max-width:1180px){ .g4 → 2 }
    //   @media (max-width:980px) { .g2,.g3 → 1 }
    //   @media (max-width:640px) { .grid.g4 → 2 }
    final vw = MediaQuery.sizeOf(context).width;
    var n = columns;
    // Compact tiles fit more across than the prototype's tall cards did.
    if (columns >= 6 && vw <= 1100) n = 4;
    if (columns >= 4 && vw <= 980) n = columns >= 6 ? 3 : 2;
    if (columns <= 3 && vw <= 900) n = 1;
    if (vw <= 640) n = columns >= 4 ? 2 : 1;
    n = n.clamp(1, columns);

    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - spacing * (n - 1)) / n;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

/// `.split-l` / `.split-r` — a fixed side column that stacks below 1100px.
class SplitPane extends StatelessWidget {
  const SplitPane({
    super.key,
    required this.main,
    required this.side,
    this.sideWidth = 340,
    this.sideFirst = false,
    this.spacing = 8,
  });

  final Widget main, side;
  final double sideWidth, spacing;
  final bool sideFirst;

  @override
  Widget build(BuildContext context) {
    // @media (max-width:1100px){ .split-l,.split-r{grid-template-columns:1fr} }
    // Viewport-based, for the same reason as [ResponsiveGrid].
    if (MediaQuery.sizeOf(context).width <= 1100) {
      return Column(children: [
        if (sideFirst) ...[side, SizedBox(height: spacing), main]
        else ...[main, SizedBox(height: spacing), side],
      ]);
    }
    final fixed = SizedBox(width: sideWidth, child: side);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: sideFirst
        ? [fixed, SizedBox(width: spacing), Expanded(child: main)]
        : [Expanded(child: main), SizedBox(width: spacing), fixed]);
  }
}

/* ------------------------------------------------------- toast & modal --- */

/// `#toasts` — the bottom-right stack. Kept as an overlay entry so it survives
/// a screen rebuild, which is what the live dashboard does every refresh.
class Toast {
  static void show(BuildContext context, {required String title, required String message, AlertTone tone = AlertTone.ok}) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(builder: (context) => _ToastCard(title: title, message: message, tone: tone));
    overlay.insert(entry);
    Future.delayed(Duration(milliseconds: tone == AlertTone.bad ? 6200 : 4200), () {
      entry.remove();
    });
  }

  static void ok(BuildContext c, String title, String msg) => show(c, title: title, message: msg);
  static void bad(BuildContext c, String title, String msg) => show(c, title: title, message: msg, tone: AlertTone.bad);
  static void warn(BuildContext c, String title, String msg) => show(c, title: title, message: msg, tone: AlertTone.warn);
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({required this.title, required this.message, required this.tone});

  final String title, message;
  final AlertTone tone;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 280))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width <= 640;
    return Positioned(
      right: narrow ? 12 : 22,
      left: narrow ? 12 : null,
      bottom: narrow ? 12 : 22,
      child: SlideTransition(
        position: Tween(begin: const Offset(0.16, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
        child: FadeTransition(
          opacity: _c,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: BoxConstraints(minWidth: narrow ? 0 : 280, maxWidth: narrow ? double.infinity : 400),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: Brand.isLight
                      ? [const Color(0xFFFFFFFF), const Color(0xFFFAF7FF)]
                      : [Brand.surface3.withValues(alpha: 0.98), Brand.surface.withValues(alpha: 0.98)],
                ),
                border: Border.all(color: Brand.line2),
                borderRadius: BorderRadius.circular(14),
                boxShadow: Brand.shadow,
              ),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // .toast::before — the 3px accent stripe
                  Container(
                    width: 3,
                    decoration: BoxDecoration(
                      gradient: widget.tone == AlertTone.bad
                          ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFB6F84), Color(0xFFC8102E)])
                          : widget.tone == AlertTone.warn
                              ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF0C000), Color(0xFFF06000)])
                              : Brand.ribbon,
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 13, 15, 13),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: widget.tone.fill, borderRadius: BorderRadius.circular(8)),
                          child: Icon(
                            widget.tone == AlertTone.ok ? Icons.check_rounded : Icons.warning_amber_rounded,
                            size: 14,
                            color: widget.tone.icon,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Flexible(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text(widget.title, style: body(size: 13.5, weight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(widget.message, style: body(size: 12.5, color: Brand.txt2, height: 1.45)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.modal` — the centred dialog with the prototype's head/body/foot sections.
Future<T?> showSpdModal<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context, void Function(void Function()) setModalState) content,
  List<Widget> Function(BuildContext context, void Function(void Function()) setModalState)? actions,
  bool wide = false,
  bool dismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierColor: Brand.isLight ? const Color(0x4D28164E) : const Color(0xA804030A),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? 880 : 620,
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: Brand.isLight
                    ? [const Color(0xFFFFFFFF), const Color(0xFFF8F5FE)]
                    : [const Color(0xFF16142A), const Color(0xFF110F1E)],
              ),
              border: Border.all(color: Brand.line2),
              borderRadius: BorderRadius.circular(Brand.rLg),
              boxShadow: Brand.shadow,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: display(size: 19)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(subtitle, style: body(size: 12.5, color: Brand.txt3)),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 14),
                  _CloseButton(onTap: () => Navigator.of(context).pop()),
                ]),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                  child: content(context, setModalState),
                ),
              ),
              if (actions != null)
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: Brand.line))),
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    children: actions(context, setModalState),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ),
  );
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 32,
        height: 32,
        child: Material(
          color: Brand.surface2,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: Brand.line),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.close_rounded, size: 16, color: Brand.txt3),
            ),
          ),
        ),
      );
}

/* --------------------------------------------------------------- misc ---- */

/// The route-change loader (`#routeload`) and any in-card wait.
///
/// With [fill] (the default) it centres itself in the space it is given — and
/// inside a scrolling page, which gives it no height at all, in the visible
/// space from where it starts down to the bottom of the viewport. Without that
/// it sat just under whatever preceded it, at the top of an empty page. Pass
/// `fill: false` for a wait inside a card or a list row, where it should take
/// only its own height.
class SpdLoader extends StatefulWidget {
  const SpdLoader({super.key, this.size = 64, this.label, this.fill = true});

  final double size;
  final String? label;
  final bool fill;

  @override
  State<SpdLoader> createState() => _SpdLoaderState();
}

class _SpdLoaderState extends State<SpdLoader> {
  /// The height that reaches the bottom of the viewport; null until measured.
  double? _height;

  void _measure(Duration _) {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    /* The bottom of the viewport as far as it is allowed to reach, not as far
       as it happens to: a scroll view given loose constraints shrinks to its
       content, and while the page is loading the loader *is* the content. */
    final screen = MediaQuery.sizeOf(context).height;
    final Object? viewport = RenderAbstractViewport.maybeOf(box);
    final bottom = viewport is RenderBox && viewport.hasSize && viewport.constraints.hasBoundedHeight
        ? math.min(screen, viewport.localToGlobal(Offset.zero).dy + viewport.constraints.maxHeight)
        : screen;
    final h = math.max(_minHeight, bottom - top - 24);
    if (_height == null || (h - _height!).abs() > 1) setState(() => _height = h);
  }

  double get _minHeight => widget.size * 3;

  @override
  Widget build(BuildContext context) {
    final mark = Column(mainAxisSize: MainAxisSize.min, children: [
      // The glow scales with the mark: a fixed 18px halo swamps a 40px mark
      // and reads as a blur rather than a glow.
      _Breathing(child: SMark(width: widget.size, glowRadius: widget.size * 0.22)),
      if (widget.label != null) ...[
        const SizedBox(height: 14),
        Text(widget.label!, style: body(size: 12.5, color: Brand.txt3)),
      ],
    ]);
    if (!widget.fill) return Center(child: mark);

    return LayoutBuilder(builder: (context, c) {
      if (c.hasBoundedHeight) return SizedBox(height: c.maxHeight, child: Center(child: mark));
      WidgetsBinding.instance.addPostFrameCallback(_measure);
      // Hidden for the one frame before it is measured, so it does not jump.
      return SizedBox(
        height: _height ?? _minHeight,
        child: Center(child: Opacity(opacity: _height == null ? 0 : 1, child: mark)),
      );
    });
  }
}

/// `@keyframes breathe` — the gentle pulse on the brand mark.
class _Breathing extends StatefulWidget {
  const _Breathing({required this.child});

  final Widget child;

  @override
  State<_Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<_Breathing> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: Tween(begin: 0.92, end: 1.04).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: widget.child,
      );
}

/// A failed fetch, shown in place of a screen's content with a retry.
class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => SpdCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AlertBox(tone: AlertTone.bad, title: 'Could not load this screen', message: message),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            GhostButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry),
          ],
        ]),
      );
}

/// Digits-only input formatter for the quantity pads (BR-02).
final digitsOnly = FilteringTextInputFormatter.digitsOnly;
