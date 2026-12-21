import 'dart:math';

import 'package:flutter/material.dart';

import '../fx/fx.dart';

import '../theme.dart';
import 'battle.dart';

/// Draws the battle map and handles dragging tokens, painting and measuring.
///
/// [role] is 'dm' (sees everything), 'player' or 'tv'.
/// [tool] is 'move', 'walls', 'difficult', 'erase', 'fog', 'ruler' or 'template'.
class BattleMapView extends StatefulWidget {
  final BattleView view;
  final ImageProvider? image;
  final String role;
  final String tool;
  final String? myTokenId;
  final void Function(MapToken t, int x, int y)? onMoveToken;
  final void Function(int x, int y)? onTapCell;
  final void Function(MapToken t)? onTokenTap;

  /// Squares painted in one drag with the walls/difficult/erase/fog tools.
  final void Function(Set<String> cells)? onPaint;

  /// A template being placed (follows the pointer before the tap).
  final AreaTemplate? previewTemplate;

  const BattleMapView({
    super.key,
    required this.view,
    required this.role,
    this.image,
    this.tool = 'move',
    this.myTokenId,
    this.onMoveToken,
    this.onTapCell,
    this.onTokenTap,
    this.onPaint,
    this.previewTemplate,
  });

  @override
  State<BattleMapView> createState() => _BattleMapViewState();
}

class _BattleMapViewState extends State<BattleMapView> with SingleTickerProviderStateMixin {
  MapToken? dragging;

  // Tokens that moved slide from where they were to where they are now.
  late final AnimationController _glide =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 500))..addListener(() => setState(() {}));
  final _from = <String, Offset>{};
  final _to = <String, Offset>{};
  var _last = <String, Offset>{};
  String? _droppedId;

  Map<String, Offset> _positions() => {for (final t in map.tokens) t.id: Offset(t.x.toDouble(), t.y.toDouble())};

  /// Where a token is drawn right now (in squares), while it is sliding.
  Offset? _drawnAt(String id) {
    final f = _from[id], t = _to[id];
    if (f == null || t == null || !_glide.isAnimating) return null;
    return Offset.lerp(f, t, Curves.easeInOut.transform(_glide.value));
  }

  @override
  void initState() {
    super.initState();
    _last = _positions();
  }

  @override
  void didUpdateWidget(covariant BattleMapView old) {
    super.didUpdateWidget(old);
    final now = _positions();
    var longest = 0.0;
    final moving = <String>[];
    for (final e in now.entries) {
      final prev = _drawnAt(e.key) ?? _last[e.key];
      if (prev == null || prev == e.value) continue;
      // The token this screen just dropped is already where it belongs.
      if (e.key == _droppedId) continue;
      _from[e.key] = prev;
      _to[e.key] = e.value;
      moving.add(e.key);
      longest = max(longest, (e.value - prev).distance);
    }
    _droppedId = null;
    _last = now;
    if (!FxCenter.animationsOn) moving.clear();
    if (moving.isNotEmpty) {
      _from.removeWhere((k, _) => !moving.contains(k));
      _to.removeWhere((k, _) => !moving.contains(k));
      _glide.duration = Duration(milliseconds: (150 * longest).clamp(250, 1200).round());
      _glide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }
  (int, int)? hover;
  (int, int)? rulerStart, rulerEnd;
  final painted = <String>{};
  Offset? pointer;

  BattleMap get map => widget.view.map;

  /// Whose movement range to show.
  MapToken? get rangeToken {
    final active = widget.view.active;
    if (dragging != null) return dragging;
    if (widget.role == 'player') {
      return active != null && active.id == widget.myTokenId ? active : null;
    }
    return active;
  }

  Map<String, int> rangeOf(MapToken t) {
    final sp = widget.view.speed[t.id] ?? 30;
    final left = sp - t.movedFt;
    return map.reachable(t, left < 0 ? 0 : left);
  }

  bool canDrag(MapToken t) {
    if (widget.onMoveToken == null || widget.tool != 'move') return false;
    if (widget.role == 'dm') return true;
    if (widget.role == 'player') return t.id == widget.myTokenId && widget.view.activeTokenId == t.id;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: map.cols / map.rows,
        child: LayoutBuilder(builder: (context, box) {
          final cell = box.maxWidth / map.cols;
          (int, int) cellAt(Offset p) =>
              ((p.dx / cell).floor().clamp(0, map.cols - 1), (p.dy / cell).floor().clamp(0, map.rows - 1));
          final rt = rangeToken;
          final range = rt == null ? const <String, int>{} : rangeOf(rt);
          return MouseRegion(
            onHover: (e) {
              if (widget.tool == 'template') setState(() => hover = cellAt(e.localPosition));
            },
            child: GestureDetector(
              onTapUp: (d) {
                final (x, y) = cellAt(d.localPosition);
                final t = map.tokenAt(x, y);
                if (t != null && widget.tool == 'move' && widget.onTokenTap != null) {
                  widget.onTokenTap!(t);
                } else {
                  widget.onTapCell?.call(x, y);
                }
              },
              onPanStart: (d) {
                final (x, y) = cellAt(d.localPosition);
                pointer = d.localPosition;
                if (widget.tool == 'move') {
                  final t = map.tokenAt(x, y);
                  if (t != null && canDrag(t)) setState(() => dragging = t);
                } else if (widget.tool == 'ruler') {
                  setState(() => rulerStart = rulerEnd = (x, y));
                } else if (widget.onPaint != null) {
                  setState(() => painted
                    ..clear()
                    ..add(cellKey(x, y)));
                }
              },
              onPanUpdate: (d) {
                final c = cellAt(d.localPosition);
                pointer = d.localPosition;
                if (dragging != null) {
                  setState(() => hover = c);
                } else if (widget.tool == 'ruler') {
                  setState(() => rulerEnd = c);
                } else if (widget.onPaint != null && widget.tool != 'move') {
                  setState(() => painted.add(cellKey(c.$1, c.$2)));
                }
              },
              onPanEnd: (_) {
                final t = dragging;
                final h = hover;
                if (t != null && h != null) {
                  final ok = widget.role == 'dm' || range.containsKey(cellKey(h.$1, h.$2));
                  if (ok) {
                    _droppedId = t.id;
                    widget.onMoveToken!(t, h.$1, h.$2);
                  }
                }
                if (painted.isNotEmpty && widget.onPaint != null) widget.onPaint!(Set.of(painted));
                setState(() {
                  dragging = null;
                  hover = null;
                  painted.clear();
                  if (widget.tool != 'ruler') rulerStart = rulerEnd = null;
                });
              },
              child: Stack(fit: StackFit.expand, children: [
                if (widget.image != null)
                  Image(image: widget.image!, fit: BoxFit.fill, errorBuilder: (_, __, ___) => const SizedBox())
                else
                  Container(color: const Color(0xFF2B2B2B)),
                CustomPaint(
                  painter: _BattlePainter(
                    view: widget.view,
                    role: widget.role,
                    cell: cell,
                    range: range,
                    rangeToken: rt,
                    dragging: dragging,
                    hover: hover,
                    painted: painted,
                    paintTool: widget.tool,
                    rulerStart: rulerStart,
                    rulerEnd: rulerEnd,
                    sliding: {
                      for (final id in _to.keys)
                        if (_drawnAt(id) != null) id: _drawnAt(id)!,
                    },
                    preview: widget.tool == 'template' && widget.previewTemplate != null && hover != null
                        ? (AreaTemplate.fromJson(widget.previewTemplate!.toJson())
                          ..x = widget.previewTemplate!.shape == 'circle' ? hover!.$1 + 0.5 : hover!.$1.toDouble() + 0.5
                          ..y = hover!.$2 + 0.5)
                        : null,
                  ),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _BattlePainter extends CustomPainter {
  final BattleView view;
  final String role;
  final double cell;
  final Map<String, int> range;
  final MapToken? rangeToken;
  final MapToken? dragging;
  final (int, int)? hover;
  final Set<String> painted;
  final String paintTool;
  final (int, int)? rulerStart, rulerEnd;
  final AreaTemplate? preview;

  /// Tokens part-way through sliding to a new square (position in squares).
  final Map<String, Offset> sliding;

  _BattlePainter({
    required this.view,
    required this.role,
    required this.cell,
    required this.range,
    required this.rangeToken,
    required this.dragging,
    required this.hover,
    required this.painted,
    required this.paintTool,
    required this.rulerStart,
    required this.rulerEnd,
    required this.preview,
    this.sliding = const {},
  });

  BattleMap get map => view.map;

  Rect sq(int x, int y, [int size = 1]) => Rect.fromLTWH(x * cell, y * cell, cell * size, cell * size);

  void _text(Canvas c, String t, Offset centre, double size, {Color color = Colors.white, bool bold = true}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              color: color,
              fontSize: size,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              shadows: const [Shadow(blurRadius: 3, color: Colors.black)])),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, centre - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Range of the creature whose turn it is (or that is being dragged).
    if (rangeToken != null) {
      final fill = Paint()..color = const Color(0xFF42A5F5).withValues(alpha: 0.22);
      for (final k in range.keys) {
        final (x, y) = parseCell(k);
        canvas.drawRect(sq(x, y, rangeToken!.size), fill);
      }
    }
    // Difficult terrain and walls.
    final hatch = Paint()
      ..color = const Color(0xFFFFB300).withValues(alpha: role == 'dm' ? 0.7 : 0.5)
      ..strokeWidth = 1.5;
    for (final k in map.difficult) {
      final (x, y) = parseCell(k);
      final r = sq(x, y);
      canvas.save();
      canvas.clipRect(r);
      for (var i = -1.0; i < 2; i += 0.34) {
        canvas.drawLine(Offset(r.left + i * cell, r.bottom), Offset(r.left + (i + 1) * cell, r.top), hatch);
      }
      canvas.restore();
    }
    final waterPaint = Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.38);
    for (final k in map.water) {
      final (x, y) = parseCell(k);
      canvas.drawRect(sq(x, y), waterPaint);
    }
    final wall = Paint()..color = const Color(0xFF111111).withValues(alpha: 0.85);
    for (final k in map.walls) {
      final (x, y) = parseCell(k);
      canvas.drawRect(sq(x, y), wall);
    }
    for (final k in map.doors) {
      final (x, y) = parseCell(k);
      final r = sq(x, y).deflate(cell * 0.12);
      final open = map.openDoors.contains(k);
      canvas.drawRect(
          r,
          Paint()
            ..color = const Color(0xFF8D6E63)
            ..style = open ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = 3);
    }
    // Where heroes and monsters start (DM only).
    if (role == 'dm') {
      for (final (list, letter, colour) in [
        (map.pcStart, 'H', const Color(0xFF42A5F5)),
        (map.foeStart, 'M', const Color(0xFFEF5350)),
      ]) {
        for (var i = 0; i < list.length; i++) {
          final (x, y) = parseCell(list[i]);
          canvas.drawRect(
              sq(x, y).deflate(2),
              Paint()
                ..color = colour.withValues(alpha: 0.7)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
          _text(canvas, '$letter${i + 1}', sq(x, y).center, cell * 0.3, color: colour);
        }
      }
    }
    // Squares being painted right now.
    if (painted.isNotEmpty) {
      final p = Paint()
        ..color = (paintTool == 'walls'
                ? Colors.black
                : paintTool == 'difficult'
                    ? const Color(0xFFFFB300)
                    : paintTool == 'water'
                        ? const Color(0xFF1E88E5)
                    : paintTool == 'fog'
                        ? Colors.white
                        : RK.red)
            .withValues(alpha: 0.45);
      for (final k in painted) {
        final (x, y) = parseCell(k);
        canvas.drawRect(sq(x, y), p);
      }
    }
    // Grid.
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    for (var x = 0; x <= map.cols; x++) {
      canvas.drawLine(Offset(x * cell, 0), Offset(x * cell, size.height), grid);
    }
    for (var y = 0; y <= map.rows; y++) {
      canvas.drawLine(Offset(0, y * cell), Offset(size.width, y * cell), grid);
    }
    // Spell areas.
    for (final a in [...map.templates, if (preview != null) preview!]) {
      final cells = a.cells(map.cols, map.rows);
      final fill = Paint()..color = const Color(0xFFFF6D00).withValues(alpha: a == preview ? 0.25 : 0.35);
      for (final k in cells) {
        final (x, y) = parseCell(k);
        canvas.drawRect(sq(x, y), fill);
      }
      final o = Offset(a.x * cell, a.y * cell);
      final r = a.sizeFt / 5 * cell;
      final edge = Paint()
        ..color = const Color(0xFFFF6D00)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      final ang = a.angle * pi / 180;
      switch (a.shape) {
        case 'circle':
          canvas.drawCircle(o, r, edge);
        case 'cube':
          canvas.drawRect(Rect.fromLTWH(o.dx, o.dy, r, r), edge);
        case 'line':
          canvas.drawLine(o, o + Offset(cos(ang), sin(ang)) * r, edge..strokeWidth = cell);
        case 'cone':
          final half = atan(0.5);
          final path = Path()
            ..moveTo(o.dx, o.dy)
            ..lineTo(o.dx + cos(ang - half) * r / cos(half), o.dy + sin(ang - half) * r / cos(half))
            ..lineTo(o.dx + cos(ang + half) * r / cos(half), o.dy + sin(ang + half) * r / cos(half))
            ..close();
          canvas.drawPath(path, edge);
      }
      if (a.label.isNotEmpty) _text(canvas, a.label, o + Offset(0, -cell * 0.6), cell * 0.32, color: const Color(0xFFFFCC80));
    }
    // Tokens.
    for (final t in map.tokens) {
      if (t == dragging) continue;
      final at = sliding[t.id];
      _token(canvas, t, at == null ? sq(t.x, t.y, t.size) : Rect.fromLTWH(at.dx * cell, at.dy * cell, cell * t.size, cell * t.size));
    }
    if (dragging != null && hover != null) {
      final ok = role == 'dm' || range.containsKey(cellKey(hover!.$1, hover!.$2));
      final r = sq(hover!.$1, hover!.$2, dragging!.size);
      canvas.drawRect(
          r,
          Paint()
            ..color = (ok ? const Color(0xFF66BB6A) : RK.red).withValues(alpha: 0.35));
      _token(canvas, dragging!, r);
      final cost = range[cellKey(hover!.$1, hover!.$2)];
      _text(canvas, ok ? '${cost ?? BattleMap.distanceFt(dragging!.x, dragging!.y, hover!.$1, hover!.$2)} ft' : 'too far',
          r.topCenter - Offset(0, cell * 0.25), cell * 0.3);
    }
    // Fog of war.
    if (map.fog) {
      final fog = Paint()..color = Colors.black.withValues(alpha: role == 'dm' ? 0.5 : 1);
      for (var x = 0; x < map.cols; x++) {
        for (var y = 0; y < map.rows; y++) {
          if (!map.revealed.contains(cellKey(x, y))) canvas.drawRect(sq(x, y).inflate(0.5), fog);
        }
      }
    }
    // Ruler.
    if (rulerStart != null && rulerEnd != null && rulerStart != rulerEnd) {
      final a = sq(rulerStart!.$1, rulerStart!.$2).center;
      final b = sq(rulerEnd!.$1, rulerEnd!.$2).center;
      canvas.drawLine(
          a,
          b,
          Paint()
            ..color = Colors.white
            ..strokeWidth = 3);
      final ft = BattleMap.distanceFt(rulerStart!.$1, rulerStart!.$2, rulerEnd!.$1, rulerEnd!.$2);
      _text(canvas, '$ft ft', b + Offset(0, -cell * 0.6), cell * 0.4);
    }
  }

  void _token(Canvas canvas, MapToken t, Rect r) {
    final c = r.center;
    final radius = r.width * 0.43;
    final active = t.id == view.activeTokenId;
    if (active) {
      canvas.drawCircle(c, radius + cell * 0.1, Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.9));
    }
    canvas.drawCircle(c, radius, Paint()..color = Color(t.color).withValues(alpha: t.hidden ? 0.4 : 1));
    canvas.drawCircle(
        c,
        radius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    final h = view.health[t.id];
    if (h != null) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.09
        ..color = Color.lerp(RK.red, const Color(0xFF66BB6A), h.clamp(0.0, 1.0))!;
      canvas.drawArc(Rect.fromCircle(center: c, radius: radius + cell * 0.05), -pi / 2, 2 * pi * h.clamp(0.0, 1.0), false, ring);
    } else if (view.bloodied[t.id] ?? false) {
      canvas.drawCircle(
          c,
          radius + cell * 0.05,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.09
            ..color = RK.red);
    }
    final words = t.name.trim().split(RegExp(r'\s+'));
    final tail = RegExp(r'^\d+$').hasMatch(words.last) ? words.last : null;
    final initials = tail != null
        ? '${words.first[0].toUpperCase()}$tail'
        : words.take(2).map((w) => w.isEmpty ? '' : w[0].toUpperCase()).join();
    _text(canvas, initials, c, radius * 0.75);
    final conds = view.conditions[t.id] ?? const [];
    if (conds.isNotEmpty) {
      final p = r.topRight + Offset(-cell * 0.15, cell * 0.15);
      canvas.drawCircle(p, cell * 0.17, Paint()..color = const Color(0xFF7E57C2));
      _text(canvas, conds.length == 1 ? conds.first[0].toUpperCase() : '${conds.length}', p, cell * 0.2);
    }
    if (t.size == 1 && cell > 36) {
      _text(canvas, t.name, r.bottomCenter + Offset(0, cell * 0.05), cell * 0.18, bold: false);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
