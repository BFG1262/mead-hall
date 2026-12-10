import 'dart:math';

import 'package:pdf/pdf.dart';

/// Decorations for the printed sheet, drawn by Mead Hall (original artwork):
/// notched boxes, a scroll banner and a vine border around the page.
/// PDF painters draw with the origin at the bottom-left of the widget.

const _ink = PdfColors.black;

/// A box whose corners are cut inwards, in the style of a classic sheet frame.
void notchedBox(PdfGraphics g, PdfPoint size, {double r = 5, double width = 0.8}) {
  final w = size.x, h = size.y;
  const k = 0.55;
  final i = width / 2;
  g
    ..setStrokeColor(_ink)
    ..setLineWidth(width)
    ..moveTo(r, i)
    ..lineTo(w - r, i)
    ..curveTo(w - r, i + r * k, w - i - r * k, r, w - i, r)
    ..lineTo(w - i, h - r)
    ..curveTo(w - i - r * k, h - r, w - r, h - i - r * k, w - r, h - i)
    ..lineTo(r, h - i)
    ..curveTo(r, h - i - r * k, i + r * k, h - r, i, h - r)
    ..lineTo(i, r)
    ..curveTo(i + r * k, r, r, i + r * k, r, i)
    ..closePath()
    ..strokePath();
}

/// A parchment scroll for the character name.
void scrollBanner(PdfGraphics g, PdfPoint size) {
  final w = size.x, h = size.y;
  const end = 11.0; // width of each rolled end
  final top = h - 5, bottom = 5.0;
  g
    ..setStrokeColor(_ink)
    ..setLineWidth(0.9);
  // Body with gently curved top and bottom edges.
  g
    ..moveTo(end, top)
    ..curveTo(w * 0.35, top + 3, w * 0.65, top - 3, w - end, top)
    ..moveTo(end, bottom)
    ..curveTo(w * 0.35, bottom + 3, w * 0.65, bottom - 3, w - end, bottom)
    ..strokePath();
  // Rolled ends.
  for (final cx in [end, w - end]) {
    final ry = (top - bottom) / 2;
    final cy = bottom + ry;
    g
      ..drawEllipse(cx, cy, end * 0.55, ry)
      ..strokePath()
      ..drawEllipse(cx, cy, end * 0.25, ry * 0.55)
      ..strokePath();
  }
  // Curled tails under each roll.
  g
    ..moveTo(end, bottom)
    ..curveTo(end - 9, bottom - 1, end - 10, bottom + 6, end - 5, bottom + 6)
    ..moveTo(w - end, bottom)
    ..curveTo(w - end + 9, bottom - 1, w - end + 10, bottom + 6, w - end + 5, bottom + 6)
    ..strokePath();
}

typedef _Map = PdfPoint Function(double along, double inward);

void _leaf(PdfGraphics g, PdfPoint base, PdfPoint tip) {
  final dx = tip.x - base.x, dy = tip.y - base.y;
  // Perpendicular for the leaf's width.
  final px = -dy * 0.35, py = dx * 0.35;
  g
    ..moveTo(base.x, base.y)
    ..curveTo(base.x + dx * 0.3 + px, base.y + dy * 0.3 + py, base.x + dx * 0.8 + px * 0.6,
        base.y + dy * 0.8 + py * 0.6, tip.x, tip.y)
    ..curveTo(base.x + dx * 0.8 - px * 0.6, base.y + dy * 0.8 - py * 0.6, base.x + dx * 0.3 - px,
        base.y + dy * 0.3 - py, base.x, base.y)
    ..fillPath();
}

void _curl(PdfGraphics g, PdfPoint c, double r, double start, int dir) {
  var first = true;
  for (var a = 0.0; a <= 3 * pi; a += 0.25) {
    final rr = r * (1 - a / (3.4 * pi));
    final x = c.x + rr * cos(start + dir * a), y = c.y + rr * sin(start + dir * a);
    if (first) {
      g.moveTo(x, y);
      first = false;
    } else {
      g.lineTo(x, y);
    }
  }
  g.strokePath();
}

/// A vine running along one edge of the page frame.
void _vine(PdfGraphics g, _Map at, double length, double amp, double period) {
  g
    ..setStrokeColor(_ink)
    ..setFillColor(_ink)
    ..setLineWidth(0.6);
  final first = at(0, amp * sin(0));
  g.moveTo(first.x, first.y);
  for (var t = 1.0; t <= length; t += 1.5) {
    final p = at(t, amp * sin(2 * pi * t / period));
    g.lineTo(p.x, p.y);
  }
  g.strokePath();
  var n = 0;
  for (var t = period / 4; t < length - period / 4; t += period / 2) {
    final side = n.isEven ? 1.0 : -1.0;
    final o = amp * sin(2 * pi * t / period);
    if (n % 6 == 5) {
      _curl(g, at(t + 2, o - side * 3), 2.6, 0, n.isEven ? 1 : -1);
    } else {
      _leaf(g, at(t, o), at(t + 5, o + side * 4.5));
      _leaf(g, at(t, o), at(t - 4, o + side * 3.2));
    }
    n++;
  }
}

void _rosette(PdfGraphics g, PdfPoint c) {
  g
    ..setStrokeColor(_ink)
    ..setFillColor(_ink)
    ..setLineWidth(0.7)
    ..drawEllipse(c.x, c.y, 5, 5)
    ..strokePath()
    ..drawEllipse(c.x, c.y, 1.8, 1.8)
    ..fillPath();
  for (var i = 0; i < 4; i++) {
    final a = pi / 4 + i * pi / 2;
    _leaf(g, PdfPoint(c.x + 5 * cos(a), c.y + 5 * sin(a)), PdfPoint(c.x + 10 * cos(a), c.y + 10 * sin(a)));
  }
}

/// Double-line page border with vines along every edge and rosettes in the corners.
void pageFrame(PdfGraphics g, PdfPoint size) {
  final w = size.x, h = size.y;
  const outer = 9.0, inner = 22.0;
  const mid = (outer + inner) / 2;
  g
    ..setStrokeColor(_ink)
    ..setLineWidth(1.1)
    ..drawRect(outer, outer, w - 2 * outer, h - 2 * outer)
    ..strokePath()
    ..setLineWidth(0.5)
    ..drawRect(inner, inner, w - 2 * inner, h - 2 * inner)
    ..strokePath();
  const gap = 16.0; // leave room for the corner rosettes
  const amp = 3.0, period = 26.0;
  // Top, bottom, left, right.
  _vine(g, (t, o) => PdfPoint(mid + gap + t, h - mid + o), w - 2 * (mid + gap), amp, period);
  _vine(g, (t, o) => PdfPoint(mid + gap + t, mid + o), w - 2 * (mid + gap), amp, period);
  _vine(g, (t, o) => PdfPoint(mid + o, mid + gap + t), h - 2 * (mid + gap), amp, period);
  _vine(g, (t, o) => PdfPoint(w - mid + o, mid + gap + t), h - 2 * (mid + gap), amp, period);
  for (final c in [
    PdfPoint(mid, mid),
    PdfPoint(w - mid, mid),
    PdfPoint(mid, h - mid),
    PdfPoint(w - mid, h - mid),
  ]) {
    // Clear the lines behind the rosette, then draw it.
    g
      ..setFillColor(PdfColors.white)
      ..drawEllipse(c.x, c.y, 9, 9)
      ..fillPath();
    _rosette(g, c);
  }
}
