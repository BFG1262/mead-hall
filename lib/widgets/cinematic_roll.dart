import 'dart:math';

import 'package:flutter/material.dart';

import '../dice.dart';
import '../fx/fx.dart';

/// The big roll: the screen goes dark, the dice fly in and tumble, slam down,
/// and the result appears. A natural 20 gets golden rays and a fanfare; a
/// natural 1 cracks. Click anywhere to skip.
Future<void> playCinematicRoll(BuildContext context, RollResult r, {bool tumble = true}) async {
  if (!FxCenter.cinematicOn) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => CinematicRoll(result: r, tumble: tumble),
  );
}

class CinematicRoll extends StatefulWidget {
  final RollResult result;

  /// Tumbling app dice (false: real dice typed in, just the reveal).
  final bool tumble;

  /// Freeze at this point of the animation (0 to 1) instead of playing (previews and tests).
  final double? frozenAt;
  const CinematicRoll({super.key, required this.result, this.tumble = true, this.frozenAt});

  @override
  State<CinematicRoll> createState() => _CinematicRollState();
}

class _Die {
  final int sides;
  final int value;
  final bool dropped;
  final Offset from;
  final double spin;
  final List<int> faces;
  _Die(this.sides, this.value, this.dropped, this.from, this.spin, this.faces);
}

class _CinematicRollState extends State<CinematicRoll> with SingleTickerProviderStateMixin {
  late final AnimationController ctrl;
  late final List<_Die> dice;
  late final int extra;
  final played = <String>{};

  /// Where the dice land (0 to 1 of the animation).
  double get landAt => widget.tumble ? 0.42 : 0.12;

  @override
  void initState() {
    super.initState();
    final r = widget.result;
    final rng = Random(r.time.microsecondsSinceEpoch);
    final list = <(int, int, bool)>[];
    if (r.d20Pair.length == 2) {
      final kept = r.values.first;
      final keptIndex = r.d20Pair[0] == kept ? 0 : 1;
      for (var i = 0; i < 2; i++) {
        list.add((20, r.d20Pair[i], i != keptIndex));
      }
    } else {
      for (var i = 0; i < r.values.length; i++) {
        list.add((i < r.sides.length ? r.sides[i] : 6, r.values[i], false));
      }
    }
    const maxShown = 8;
    extra = list.length > maxShown ? list.length - maxShown : 0;
    dice = [
      for (final (sides, value, dropped) in list.take(maxShown))
        _Die(
          sides,
          value,
          dropped,
          Offset(-0.6 - rng.nextDouble() * 0.5, 0.2 + rng.nextDouble() * 0.6),
          (rng.nextBool() ? 1 : -1) * (5 + rng.nextDouble() * 4),
          [for (var k = 0; k < 24; k++) rng.nextInt(sides) + 1],
        ),
    ];
    ctrl = AnimationController(
        vsync: this, duration: Duration(milliseconds: widget.tumble ? 3000 : 1700 + (_special ? 700 : 0)));
    if (widget.frozenAt != null) {
      ctrl.value = widget.frozenAt!;
    } else {
      ctrl.addListener(_tick);
      ctrl.forward().whenComplete(_close);
      if (widget.tumble) _once('throw', () => FxCenter.sound('throw'));
    }
  }

  bool get _special => widget.result.natural == 20 || widget.result.natural == 1;

  void _once(String key, VoidCallback f) {
    if (played.add(key)) f();
  }

  void _tick() {
    final t = ctrl.value;
    if (t >= landAt) {
      _once('land', () => FxCenter.sound('land'));
      final n = widget.result.natural;
      if (t >= landAt + 0.03) {
        if (n == 20) _once('nat20', () => FxCenter.sound('nat20'));
        if (n == 1) _once('nat1', () => FxCenter.sound('nat1'));
      }
    }
    setState(() {});
  }

  void _close() {
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (widget.frozenAt != null) return;
        // First click jumps to the result; the second closes it.
        if (ctrl.value < landAt + 0.05) {
          ctrl.value = landAt + 0.05;
          FxCenter.sound('land');
          played.add('land');
        } else {
          ctrl.stop();
          _close();
        }
      },
      child: CustomPaint(
        painter: _RollPainter(widget.result, dice, extra, ctrl.value, landAt, widget.tumble),
        size: Size.infinite,
      ),
    );
  }
}

const _gold = Color(0xFFFFC107);
const _red = Color(0xFFD50000);

class _RollPainter extends CustomPainter with _DiceDrawing {
  final RollResult r;
  final List<_Die> dice;
  final int extra;
  final double t;
  final double landAt;
  final bool tumble;
  _RollPainter(this.r, this.dice, this.extra, this.t, this.landAt, this.tumble);

  static const gold = _gold;
  static const red = _red;

  @override
  void paint(Canvas canvas, Size size) {
    final nat = r.natural;
    final after = ((t - landAt) / (1 - landAt)).clamp(0.0, 1.0);
    final out = t > 0.92 ? (1 - (t - 0.92) / 0.08) : 1.0;

    // Darkness.
    final dark = (t / 0.06).clamp(0.0, 1.0) * out;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: 0.82 * dark));

    // A slight push-in when the dice land.
    final punch = t >= landAt ? (1 + 0.06 * exp(-after * 18)) : 1.0;
    canvas.save();
    final c = size.center(Offset.zero);
    canvas.translate(c.dx, c.dy);
    canvas.scale(punch);
    canvas.translate(-c.dx, -c.dy);

    final base = size.shortestSide * (dice.length <= 2 ? 0.2 : dice.length <= 4 ? 0.14 : 0.1);
    final rest = _restPositions(size, base);

    // Natural 20: rotating golden rays behind everything.
    if (nat == 20 && t >= landAt) {
      _rays(canvas, size, c, after, out);
    }

    // The landing shockwave.
    if (t >= landAt && after < 0.35) {
      final p = after / 0.35;
      canvas.drawCircle(
          c,
          size.longestSide * 0.6 * Curves.easeOut.transform(p),
          Paint()
            ..color = (nat == 20 ? gold : nat == 1 ? red : Colors.white).withValues(alpha: (1 - p) * 0.6 * out)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14 * (1 - p) + 1);
    }

    for (var i = 0; i < dice.length; i++) {
      final d = dice[i];
      final end = rest[i];
      Offset pos;
      double angle;
      int face;
      var scale = 1.0;
      if (t < landAt && tumble) {
        // Flying in on an arc, bouncing, slowing down.
        final p = Curves.easeOutCubic.transform((t / landAt).clamp(0.0, 1.0));
        final start = Offset(d.from.dx * size.width, d.from.dy * size.height);
        final x = start.dx + (end.dx - start.dx) * p;
        final bounce = (sin(p * pi * 3) * (1 - p) * size.height * 0.18).abs();
        final y = start.dy + (end.dy - start.dy) * p - bounce;
        pos = Offset(x, y);
        angle = d.spin * (1 - p) * (1 - p) * pi;
        face = d.faces[(p * p * 23).floor().clamp(0, 23)];
        scale = 0.8 + 0.2 * p;
        // A motion trail.
        for (var k = 1; k <= 3; k++) {
          final q = (p - k * 0.035).clamp(0.0, 1.0);
          final tx = start.dx + (end.dx - start.dx) * q;
          final ty = start.dy + (end.dy - start.dy) * q - (sin(q * pi * 3) * (1 - q) * size.height * 0.18).abs();
          _die(canvas, Offset(tx, ty), base * scale, d.spin * (1 - q) * (1 - q) * pi, d.sides, null,
              alpha: 0.12 * (4 - k) * out, glow: null);
        }
      } else {
        pos = end;
        angle = 0;
        face = d.value;
        if (!tumble) scale = 0.6 + 0.4 * Curves.elasticOut.transform((t / landAt).clamp(0.0, 1.0));
      }
      var alpha = out;
      if (d.dropped && t >= landAt) {
        final p = (after / 0.25).clamp(0.0, 1.0);
        alpha *= 1 - 0.7 * p;
        scale *= 1 - 0.25 * p;
      }
      Color? glow;
      if (t >= landAt && !d.dropped) {
        glow = d.sides == 20 && d.value == 20
            ? gold
            : d.sides == 20 && d.value == 1
                ? red
                : const Color(0xFFFF5252);
      }
      _die(canvas, pos, base * scale, angle, d.sides, face, alpha: alpha, glow: glow);
      if (nat == 1 && t >= landAt && !d.dropped) _cracks(canvas, pos, base * scale, after, out);
    }
    canvas.restore();

    // Words.
    _text(canvas, size, r.label, Offset(c.dx, size.height * 0.12), size.shortestSide * 0.035, Colors.white70, out);
    if (t >= landAt) {
      final p = Curves.easeOutBack.transform((after / 0.18).clamp(0.0, 1.0));
      final shown = (r.total * (after / 0.12).clamp(0.0, 1.0)).round();
      _text(canvas, size, '$shown', Offset(c.dx, size.height * 0.8), size.shortestSide * 0.16 * (0.6 + 0.4 * p),
          nat == 20 ? gold : nat == 1 ? red : Colors.white, out * p,
          glow: nat == 20 ? gold : const Color(0xFFD50000));
      final detail = '${r.breakdown}${extra > 0 ? '  (+$extra more dice)' : ''}';
      _text(canvas, size, detail, Offset(c.dx, size.height * 0.92), size.shortestSide * 0.028, Colors.white70,
          out * (after / 0.3).clamp(0.0, 1.0));
      if (nat == 20 || nat == 1) {
        final q = Curves.elasticOut.transform((after / 0.3).clamp(0.0, 1.0));
        _text(canvas, size, nat == 20 ? 'NATURAL 20!' : 'NATURAL 1...', Offset(c.dx, size.height * 0.24),
            size.shortestSide * 0.08 * q, nat == 20 ? gold : red, out,
            glow: nat == 20 ? gold : red);
      }
    }
    if (nat == 20 && t >= landAt) _sparks(canvas, size, c, after, out);
  }

  List<Offset> _restPositions(Size size, double base) {
    final c = size.center(Offset.zero);
    final n = dice.length;
    final perRow = n <= 4 ? n : (n / 2).ceil();
    final gap = base * 2.4;
    return [
      for (var i = 0; i < n; i++)
        Offset(
          c.dx + ((i % perRow) - (min(perRow, n - (i ~/ perRow) * perRow) - 1) / 2) * gap,
          c.dy - size.height * 0.04 + (n > 4 ? ((i ~/ perRow) - 0.5) * gap : 0),
        ),
    ];
  }

  void _rays(Canvas canvas, Size size, Offset c, double after, double out) {
    final grow = Curves.easeOut.transform((after / 0.3).clamp(0.0, 1.0));
    final len = size.longestSide * 0.8 * grow;
    for (var k = 0; k < 16; k++) {
      final a = k * 2 * pi / 16 + after * 1.2;
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.08) * len, c.dy + sin(a - 0.08) * len)
        ..lineTo(c.dx + cos(a + 0.08) * len, c.dy + sin(a + 0.08) * len)
        ..close();
      canvas.drawPath(
          p,
          Paint()
            ..shader = RadialGradient(colors: [gold.withValues(alpha: 0.45 * out), Colors.transparent])
                .createShader(Rect.fromCircle(center: c, radius: max(len, 1))));
    }
  }

  void _sparks(Canvas canvas, Size size, Offset c, double after, double out) {
    final rng = Random(20);
    for (var k = 0; k < 70; k++) {
      final a = rng.nextDouble() * 2 * pi;
      final speed = 0.3 + rng.nextDouble();
      final d = size.shortestSide * 0.6 * speed * Curves.easeOut.transform(after);
      final p = c + Offset(cos(a) * d, sin(a) * d + after * after * size.height * 0.2);
      final fade = (1 - after) * out;
      canvas.drawCircle(p, 2 + rng.nextDouble() * 3, Paint()..color = Color.lerp(gold, Colors.white, rng.nextDouble())!.withValues(alpha: fade));
    }
  }

  void _cracks(Canvas canvas, Offset at, double radius, double after, double out) {
    final p = (after / 0.2).clamp(0.0, 1.0);
    final rng = Random(1);
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.85 * out)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (var k = 0; k < 6; k++) {
      var ang = rng.nextDouble() * 2 * pi;
      var pt = at;
      final path = Path()..moveTo(at.dx, at.dy);
      for (var s = 0; s < 4 * p; s++) {
        ang += (rng.nextDouble() - 0.5) * 0.9;
        pt += Offset(cos(ang), sin(ang)) * radius * 0.28;
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RollPainter old) => true;
}

/// Drawing a die and centred text, shared by the single and the multi roll.
mixin _DiceDrawing {
  /// Number of corners for each die's outline (a flat picture of each die).
  static int _corners(int sides) => switch (sides) {
        4 => 3,
        6 => 4,
        8 => 4,
        10 || 100 => 4,
        12 => 5,
        _ => 6,
      };

  void _die(Canvas canvas, Offset at, double radius, double angle, int sides, int? face,
      {required double alpha, required Color? glow}) {
    if (alpha <= 0) return;
    final n = _corners(sides);
    final rot = angle + (sides == 8 || sides == 10 || sides == 100 ? 0 : (sides == 6 ? pi / 4 : -pi / 2));
    final stretch = sides == 10 || sides == 100 ? 1.25 : 1.0;
    Path poly(double rad) {
      final p = Path();
      for (var k = 0; k < n; k++) {
        final a = rot + k * 2 * pi / n;
        final pt = at + Offset(cos(a) * rad, sin(a) * rad * (k % 2 == 0 ? stretch : 1));
        k == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    if (glow != null) {
      canvas.drawPath(
          poly(radius * 1.15),
          Paint()
            ..color = glow.withValues(alpha: 0.55 * alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24));
    }
    final outline = poly(radius);
    canvas.drawPath(
        outline,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: [const Color(0xFFB71C1C).withValues(alpha: alpha), const Color(0xFF3E0000).withValues(alpha: alpha)],
          ).createShader(Rect.fromCircle(center: at, radius: radius)));
    // Facets: lines from the corners towards an inner shape, so it reads as a solid die.
    final inner = <Offset>[
      if (sides == 20)
        for (var k = 0; k < 3; k++) at + Offset(cos(angle - pi / 2 + k * 2 * pi / 3), sin(angle - pi / 2 + k * 2 * pi / 3)) * radius * 0.52
      else
        for (var k = 0; k < n; k++) at + Offset(cos(rot + k * 2 * pi / n), sin(rot + k * 2 * pi / n)) * radius * 0.55,
    ];
    final facet = Paint()
      ..color = const Color(0xFFFF8A80).withValues(alpha: 0.35 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final innerPath = Path()..addPolygon(inner, true);
    canvas.drawPath(innerPath, facet);
    for (var k = 0; k < n; k++) {
      final a = rot + k * 2 * pi / n;
      final corner = at + Offset(cos(a) * radius, sin(a) * radius);
      Offset nearest = inner.first;
      for (final p in inner) {
        if ((p - corner).distance < (nearest - corner).distance) nearest = p;
      }
      canvas.drawLine(corner, nearest, facet);
    }
    canvas.drawPath(
        outline,
        Paint()
          ..color = const Color(0xFFFF5252).withValues(alpha: 0.9 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    if (face != null) {
      final tp = TextPainter(
        text: TextSpan(
          text: '$face',
          style: TextStyle(
            color: Colors.white.withValues(alpha: alpha),
            fontSize: radius * (face >= 10 ? 0.62 : 0.75),
            fontWeight: FontWeight.w900,
            shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle * 0.3);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  void _text(Canvas canvas, Size size, String s, Offset center, double fontSize, Color colour, double alpha,
      {Color? glow, double? maxWidth}) {
    if (alpha <= 0 || fontSize <= 1) return;
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
          color: colour.withValues(alpha: alpha.clamp(0.0, 1.0)),
          shadows: [
            if (glow != null) Shadow(color: glow.withValues(alpha: alpha.clamp(0.0, 1.0)), blurRadius: 30),
            Shadow(color: Colors.black.withValues(alpha: alpha.clamp(0.0, 1.0)), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth ?? size.width * 0.9);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

}

// ---------------------------------------------------------------- several rolls at once

/// One roll in a batch: the dice, what it was for, and what happened.
class RollEntry {
  final RollResult roll;

  /// Above the die, e.g. "Longsword at Pip".
  final String label;

  /// HIT, MISS, CRIT (or null when nobody knows yet).
  final String? verdict;

  /// Under the result, e.g. "9 slashing".
  final String? detail;
  RollEntry(this.roll, {required this.label, this.verdict, this.detail});
}

/// Rolls several things in one go (a Multiattack, or Extra Attack): every die
/// tumbles in together and they land one after another.
Future<void> playMultiRoll(BuildContext context, String title, List<RollEntry> entries) async {
  if (entries.isEmpty || !FxCenter.cinematicOn) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => MultiRoll(title: title, entries: entries),
  );
}

class MultiRoll extends StatefulWidget {
  final String title;
  final List<RollEntry> entries;
  final double? frozenAt;
  const MultiRoll({super.key, required this.title, required this.entries, this.frozenAt});

  @override
  State<MultiRoll> createState() => _MultiRollState();
}

class _MultiRollState extends State<MultiRoll> with SingleTickerProviderStateMixin {
  late final AnimationController ctrl;
  late final List<_Die> dice;
  final played = <String>{};

  static const landAt = 0.38;
  static const stagger = 0.05;

  @override
  void initState() {
    super.initState();
    final rng = Random();
    dice = [
      for (final e in widget.entries)
        _Die(
          e.roll.sides.isEmpty ? 20 : e.roll.sides.first,
          e.roll.values.isEmpty ? 0 : e.roll.values.first,
          false,
          Offset(-0.6 - rng.nextDouble() * 0.5, 0.2 + rng.nextDouble() * 0.6),
          (rng.nextBool() ? 1 : -1) * (5 + rng.nextDouble() * 4),
          [for (var k = 0; k < 24; k++) rng.nextInt(20) + 1],
        ),
    ];
    ctrl = AnimationController(vsync: this, duration: Duration(milliseconds: 3000 + 250 * widget.entries.length));
    if (widget.frozenAt != null) {
      ctrl.value = widget.frozenAt!;
    } else {
      ctrl.addListener(_tick);
      ctrl.forward().whenComplete(_close);
      FxCenter.sound('throw');
    }
  }

  double landOf(int i) => landAt + i * stagger;

  void _tick() {
    final t = ctrl.value;
    for (var i = 0; i < dice.length; i++) {
      if (t >= landOf(i) && played.add('land$i')) {
        FxCenter.sound('land');
        final n = widget.entries[i].roll.natural;
        if (n == 20 && played.add('nat20')) FxCenter.sound('nat20');
        if (n == 1 && played.add('nat1')) FxCenter.sound('nat1');
      }
    }
    setState(() {});
  }

  void _close() {
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (widget.frozenAt != null) return;
        final last = landOf(dice.length - 1) + 0.05;
        if (ctrl.value < last) {
          ctrl.value = last;
        } else {
          ctrl.stop();
          _close();
        }
      },
      child: CustomPaint(
        painter: _MultiPainter(widget.title, widget.entries, dice, ctrl.value, landAt, stagger),
        size: Size.infinite,
      ),
    );
  }
}

class _MultiPainter extends CustomPainter with _DiceDrawing {
  final String title;
  final List<RollEntry> entries;
  final List<_Die> dice;
  final double t, landAt, stagger;
  _MultiPainter(this.title, this.entries, this.dice, this.t, this.landAt, this.stagger);

  @override
  void paint(Canvas canvas, Size size) {
    final out = t > 0.92 ? (1 - (t - 0.92) / 0.08) : 1.0;
    canvas.drawRect(
        Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: 0.84 * (t / 0.06).clamp(0.0, 1.0) * out));
    final n = entries.length;
    final perRow = n <= 4 ? n : (n / 2).ceil();
    final rows = (n / perRow).ceil();
    final colW = size.width / perRow;
    final rowH = size.height * (rows == 1 ? 0.62 : 0.38);
    final base = min(colW * 0.22, rowH * 0.2);
    _text(canvas, size, title, Offset(size.width / 2, size.height * 0.08), size.shortestSide * 0.04, Colors.white70, out);

    for (var i = 0; i < n; i++) {
      final e = entries[i];
      final d = dice[i];
      final col = i % perRow, row = i ~/ perRow;
      final inRow = row == rows - 1 ? n - row * perRow : perRow;
      final x = size.width / 2 + (col - (inRow - 1) / 2) * colW;
      final top = size.height * (rows == 1 ? 0.2 : 0.16) + row * rowH;
      final rest = Offset(x, top + rowH * 0.36);
      final land = landAt + i * stagger;
      final after = ((t - land) / (1 - land)).clamp(0.0, 1.0);
      final nat = e.roll.natural;
      final verdict = e.verdict;
      final good = verdict == 'HIT' || verdict == 'CRIT';
      final accent = nat == 20 || verdict == 'CRIT'
          ? _gold
          : nat == 1 || verdict == 'MISS'
              ? const Color(0xFF9E9E9E)
              : const Color(0xFFFF5252);

      _text(canvas, size, e.label, Offset(x, top), min(base * 0.32, 20), Colors.white70, out, maxWidth: colW * 0.9);

      if (t < land) {
        final p = Curves.easeOutCubic.transform((t / land).clamp(0.0, 1.0));
        final start = Offset(d.from.dx * size.width, d.from.dy * size.height);
        final bounce = (sin(p * pi * 3) * (1 - p) * size.height * 0.14).abs();
        final pos = Offset(start.dx + (rest.dx - start.dx) * p, start.dy + (rest.dy - start.dy) * p - bounce);
        _die(canvas, pos, base * (0.8 + 0.2 * p), d.spin * (1 - p) * (1 - p) * pi, d.sides,
            d.faces[(p * p * 23).floor().clamp(0, 23)],
            alpha: out, glow: null);
        continue;
      }
      // Landed: a ring, the die with its face, the total, HIT or MISS, and the damage.
      if (after < 0.3) {
        final p = after / 0.3;
        canvas.drawCircle(
            rest,
            base * (1 + 2.5 * p),
            Paint()
              ..color = accent.withValues(alpha: (1 - p) * 0.7 * out)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 8 * (1 - p) + 1);
      }
      final dim = verdict == 'MISS' ? 0.55 : 1.0;
      _die(canvas, rest, base, 0, d.sides, d.value, alpha: out * dim, glow: good || nat == 20 ? accent : null);
      final pop = Curves.easeOutBack.transform((after / 0.15).clamp(0.0, 1.0));
      _text(canvas, size, '${e.roll.total}', Offset(x, rest.dy + base * 1.75), base * 0.75 * (0.6 + 0.4 * pop),
          Colors.white, out * pop,
          glow: accent);
      if (verdict != null) {
        final q = Curves.elasticOut.transform(((after - 0.04) / 0.25).clamp(0.0, 1.0));
        _text(canvas, size, verdict == 'CRIT' ? 'CRITICAL!' : verdict, Offset(x, rest.dy + base * 2.55),
            min(base * 0.42, 30) * q, good ? (verdict == 'CRIT' ? _gold : const Color(0xFF69F0AE)) : const Color(0xFFBDBDBD), out,
            glow: good ? accent : null, maxWidth: colW * 0.95);
      }
      if (e.detail != null) {
        _text(canvas, size, e.detail!, Offset(x, rest.dy + base * 3.15), min(base * 0.3, 18), Colors.white70,
            out * ((after - 0.1) / 0.2).clamp(0.0, 1.0),
            maxWidth: colW * 0.9);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MultiPainter old) => true;
}
