import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../storage.dart';

/// One effect: someone got hit, healed, missed, dropped...
class Fx {
  /// hit, crit, heal, miss, down, spell
  final String kind;

  /// slashing, piercing, bludgeoning, fire, cold, lightning, thunder, poison,
  /// acid, necrotic, radiant, psychic, force (or empty).
  final String type;
  final int amount;

  /// Big words in the middle ("CRITICAL!", "MISS", "DOWN"). Null: the amount.
  final String? text;

  /// 1 = full screen effect (the hero who was hit, the TV); smaller on the DM's screen.
  final double strength;
  final int seed;

  Fx(this.kind, {this.type = '', this.amount = 0, this.text, this.strength = 1, int? seed})
      : seed = seed ?? Random().nextInt(1 << 30);

  Map<String, dynamic> toJson() =>
      {'kind': kind, 'type': type, 'amount': amount, if (text != null) 'text': text, 'seed': seed};

  factory Fx.fromJson(Map<String, dynamic> j, {double strength = 1}) => Fx(
        (j['kind'] as String?) ?? 'hit',
        type: (j['type'] as String?) ?? '',
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        text: j['text'] as String?,
        strength: strength,
        seed: (j['seed'] as num?)?.toInt(),
      );

  /// The damage type out of something like "2d6+3 slashing" or "fire damage".
  static String typeOf(String s) {
    final l = s.toLowerCase();
    for (final t in const [
      'slashing', 'piercing', 'bludgeoning', 'fire', 'cold', 'lightning', 'thunder', 'poison', //
      'acid', 'necrotic', 'radiant', 'psychic', 'force',
    ]) {
      if (l.contains(t)) return t;
    }
    return '';
  }
}

/// This PC's choices.
class FxSettings {
  final bool sound, visuals, animations, cinematic;
  final double volume;
  const FxSettings({this.sound = true, this.visuals = true, this.animations = true, this.cinematic = true, this.volume = 0.8});

  FxSettings copyWith({bool? sound, bool? visuals, bool? animations, bool? cinematic, double? volume}) => FxSettings(
        sound: sound ?? this.sound,
        visuals: visuals ?? this.visuals,
        animations: animations ?? this.animations,
        cinematic: cinematic ?? this.cinematic,
        volume: volume ?? this.volume,
      );

  Map<String, dynamic> toJson() =>
      {'sound': sound, 'visuals': visuals, 'animations': animations, 'cinematic': cinematic, 'volume': volume};

  factory FxSettings.fromJson(Map<String, dynamic>? j) => j == null
      ? const FxSettings()
      : FxSettings(
          sound: (j['sound'] as bool?) ?? true,
          visuals: (j['visuals'] as bool?) ?? true,
          animations: (j['animations'] as bool?) ?? true,
          cinematic: (j['cinematic'] as bool?) ?? true,
          volume: (j['volume'] as num?)?.toDouble() ?? 0.8,
        );
}

/// Plays effects and sounds, and remembers whether they're switched on.
/// Each PC has its own switches; the DM can also switch things off for the whole table.
class FxCenter {
  static final events = StreamController<Fx>.broadcast();

  /// This PC's switches.
  static final settings = ValueNotifier<FxSettings>(const FxSettings());

  /// Limits the DM has put on this PC (players) or on the TV window. The DM's own screen has none.
  static final table = ValueNotifier<FxSettings>(const FxSettings());

  /// On the DM's PC: the switches the DM chose for the whole table (saved, sent to players, used by the TV).
  static final dmTable = ValueNotifier<FxSettings>(const FxSettings());

  /// This process is the TV window: it follows the DM's table switches.
  static bool tvWindow = false;

  /// Called when the DM changes the table switches (the DM screen sends them to the players).
  static void Function(FxSettings t)? onTableChanged;

  static bool _loaded = false;

  static bool get _testing => Platform.environment.containsKey('FLUTTER_TEST');

  static bool get soundOn => settings.value.sound && table.value.sound;
  static bool get visualsOn => settings.value.visuals && table.value.visuals;
  static bool get animationsOn => settings.value.animations && table.value.animations;
  static bool get cinematicOn => animationsOn && settings.value.cinematic && table.value.cinematic;

  static Future<File> _file() async => File('${(await Storage.base()).path}${Platform.pathSeparator}fx-settings.json');

  static Future<void> load({bool force = false}) async {
    if (_loaded && !force) return;
    _loaded = true;
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      settings.value = FxSettings.fromJson(j);
      dmTable.value = FxSettings.fromJson(j['table'] as Map<String, dynamic>?);
      if (tvWindow) table.value = dmTable.value;
    } catch (_) {}
  }

  static Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode({...settings.value.toJson(), 'table': dmTable.value.toJson()}));
    } catch (_) {}
  }

  static Future<void> set({bool? sound, bool? visuals, bool? animations, bool? cinematic, double? volume}) async {
    settings.value = settings.value
        .copyWith(sound: sound, visuals: visuals, animations: animations, cinematic: cinematic, volume: volume);
    await _save();
  }

  /// The DM's switches for the whole table.
  static Future<void> setTable({bool? sound, bool? visuals, bool? animations, bool? cinematic}) async {
    dmTable.value = dmTable.value.copyWith(sound: sound, visuals: visuals, animations: animations, cinematic: cinematic);
    onTableChanged?.call(dmTable.value);
    await _save();
  }

  /// A player's PC receiving the DM's switches (not saved: they last while connected).
  static void applyTable(Map<String, dynamic> j) => table.value = FxSettings.fromJson(j);

  /// Back to no table limits (a player leaving the game).
  static void clearTable() => table.value = const FxSettings();

  static void play(Fx fx) {
    if (visualsOn) events.add(fx);
    sound(soundFor(fx), quieter: fx.strength < 1);
  }

  static String soundFor(Fx fx) {
    switch (fx.kind) {
      case 'heal':
        return 'heal';
      case 'miss':
        return 'miss';
      case 'down':
        return 'down';
      case 'crit':
        return 'crit';
    }
    return switch (fx.type) {
      'fire' => 'fire',
      'cold' => 'cold',
      'lightning' || 'thunder' => 'lightning',
      'necrotic' || 'poison' || 'acid' || 'psychic' => 'necrotic',
      'radiant' || 'force' => 'magic',
      'piercing' || 'bludgeoning' => 'hit',
      _ => 'claws',
    };
  }

  static final _players = <AudioPlayer>[];
  static int _next = 0;

  /// Plays assets/sfx/<name>.wav. Several can overlap.
  static Future<void> sound(String name, {bool quieter = false}) async {
    final s = settings.value;
    if (!soundOn || _testing) return;
    try {
      if (_players.isEmpty) {
        for (var i = 0; i < 4; i++) {
          _players.add(AudioPlayer()..setReleaseMode(ReleaseMode.stop));
        }
      }
      final p = _players[_next++ % _players.length];
      await p.stop();
      await p.play(AssetSource('sfx/$name.wav'), volume: s.volume * (quieter ? 0.5 : 1));
    } catch (_) {
      // No sound device, or the plugin isn't there: carry on silently.
    }
  }
}

/// A speaker button with this PC's switches (and, for the DM, the whole table's).
class FxSettingsButton extends StatelessWidget {
  /// Show the "whole table" switches too.
  final bool dm;
  const FxSettingsButton({super.key, this.dm = false});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([FxCenter.settings, FxCenter.table, FxCenter.dmTable]),
      builder: (context, _) {
        final s = FxCenter.settings.value, tb = FxCenter.dmTable.value, lim = FxCenter.table.value;
        final limited = !lim.sound || !lim.visuals || !lim.animations || !lim.cinematic;
        return PopupMenuButton<String>(
          tooltip: 'Sound, effects and animations',
          icon: Icon(FxCenter.soundOn ? Icons.volume_up : Icons.volume_off),
          onSelected: (v) {
            switch (v) {
              case 'sound':
                FxCenter.set(sound: !s.sound);
              case 'visuals':
                FxCenter.set(visuals: !s.visuals);
              case 'animations':
                FxCenter.set(animations: !s.animations);
              case 'cinematic':
                FxCenter.set(cinematic: !s.cinematic);
              case 't-sound':
                FxCenter.setTable(sound: !tb.sound);
              case 't-visuals':
                FxCenter.setTable(visuals: !tb.visuals);
              case 't-animations':
                FxCenter.setTable(animations: !tb.animations);
              case 't-cinematic':
                FxCenter.setTable(cinematic: !tb.cinematic);
              case 'test':
                FxCenter.play(Fx('hit', type: 'slashing', amount: 7));
              case 'testheal':
                FxCenter.play(Fx('heal', amount: 9));
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(enabled: false, child: Text('ON THIS PC')),
            CheckedPopupMenuItem(value: 'sound', checked: s.sound, child: const Text('Sound effects')),
            CheckedPopupMenuItem(value: 'visuals', checked: s.visuals, child: const Text('Screen effects (claws, glows)')),
            CheckedPopupMenuItem(
                value: 'animations', checked: s.animations, child: const Text('Animations (dice, sliding tokens, shake)')),
            CheckedPopupMenuItem(value: 'cinematic', checked: s.cinematic, child: const Text('Cinematic dice rolls')),
            if (dm) ...[
              const PopupMenuDivider(),
              const PopupMenuItem(enabled: false, child: Text('FOR THE WHOLE TABLE (PLAYERS AND TV)')),
              CheckedPopupMenuItem(value: 't-sound', checked: tb.sound, child: const Text('Sound effects')),
              CheckedPopupMenuItem(value: 't-visuals', checked: tb.visuals, child: const Text('Screen effects')),
              CheckedPopupMenuItem(value: 't-animations', checked: tb.animations, child: const Text('Animations')),
              CheckedPopupMenuItem(value: 't-cinematic', checked: tb.cinematic, child: const Text('Cinematic dice rolls')),
            ] else if (limited)
              const PopupMenuItem(enabled: false, child: Text('The DM has switched some of these off for the table.')),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 'test', child: Text('Try a hit')),
            const PopupMenuItem(value: 'testheal', child: Text('Try a heal')),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- the overlay

class _Running {
  final Fx fx;
  final AnimationController ctrl;
  final List<_Particle> particles;
  _Running(this.fx, this.ctrl, this.particles);
}

class _Particle {
  final double x, y, vx, vy, size, phase;
  _Particle(this.x, this.y, this.vx, this.vy, this.size, this.phase);
}

List<_Particle> _particlesFor(Fx fx) {
  final r = Random(fx.seed);
  final n = switch (fx.kind) {
    'heal' => 60,
    'hit' || 'crit' || 'spell' => fx.type == 'slashing' || fx.type == '' ? 0 : 50,
    _ => 0,
  };
  return [
    for (var i = 0; i < n; i++)
      _Particle(r.nextDouble(), r.nextDouble(), r.nextDouble() * 2 - 1, r.nextDouble(), 0.5 + r.nextDouble(),
          r.nextDouble() * pi * 2),
  ];
}

Duration _lengthOf(Fx fx) => switch (fx.kind) {
      'heal' => const Duration(milliseconds: 1800),
      'down' => const Duration(milliseconds: 2200),
      'miss' => const Duration(milliseconds: 900),
      'crit' => const Duration(milliseconds: 1600),
      _ => const Duration(milliseconds: 1300),
    };

/// Draws effects over the whole app (wrap the app with it). Clicks go straight through.
class FxOverlay extends StatefulWidget {
  final Widget child;
  const FxOverlay({super.key, required this.child});

  @override
  State<FxOverlay> createState() => _FxOverlayState();
}

class _FxOverlayState extends State<FxOverlay> with TickerProviderStateMixin {
  final running = <_Running>[];
  StreamSubscription<Fx>? sub;

  @override
  void initState() {
    super.initState();
    FxCenter.load();
    sub = FxCenter.events.stream.listen(_start);
  }

  void _start(Fx fx) {
    if (!mounted) return;
    final parts = _particlesFor(fx);
    final ctrl = AnimationController(vsync: this, duration: _lengthOf(fx));
    final run = _Running(fx, ctrl, parts);
    ctrl.addListener(() => setState(() {}));
    ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => running.remove(run));
        ctrl.dispose();
      }
    });
    setState(() {
      running.add(run);
      if (running.length > 4) {
        final old = running.removeAt(0);
        old.ctrl.dispose();
      }
    });
    ctrl.forward();
  }

  @override
  void dispose() {
    sub?.cancel();
    for (final r in running) {
      r.ctrl.dispose();
    }
    super.dispose();
  }

  Offset get _shake {
    var dx = 0.0, dy = 0.0;
    if (!FxCenter.animationsOn) return Offset.zero;
    for (final r in running) {
      final k = r.fx.kind;
      final heavy = k == 'crit' || k == 'down' || r.fx.type == 'bludgeoning' || r.fx.type == 'thunder';
      if (k != 'hit' && !heavy) continue;
      final t = r.ctrl.value;
      if (t > 0.35) continue;
      final amp = (heavy ? 14.0 : 6.0) * r.fx.strength * (1 - t / 0.35);
      dx += sin(t * 90 + r.fx.seed) * amp;
      dy += cos(t * 77 + r.fx.seed) * amp * 0.6;
    }
    return Offset(dx, dy);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(textDirection: TextDirection.ltr, children: [
      Positioned.fill(child: Transform.translate(offset: _shake, child: widget.child)),
      if (running.isNotEmpty)
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: FxPainter([for (final r in running) (r.fx, r.ctrl.value, r.particles)])),
          ),
        ),
    ]);
  }
}

/// Paints the running effects. t goes from 0 to 1 over each effect's life.
class FxPainter extends CustomPainter {
  final List<(Fx, double, List<_Particle>)> items;
  FxPainter(this.items);

  /// One effect frozen at [t] (0 to 1), for previews and tests.
  FxPainter.single(Fx fx, double t) : items = [(fx, t, _particlesFor(fx))];

  static Color colourOf(String type) => switch (type) {
        'fire' => const Color(0xFFFF6D00),
        'cold' => const Color(0xFF81D4FA),
        'lightning' => const Color(0xFFE1F5FE),
        'thunder' => const Color(0xFF90A4AE),
        'poison' => const Color(0xFF76FF03),
        'acid' => const Color(0xFFC6FF00),
        'necrotic' => const Color(0xFF7B1FA2),
        'radiant' => const Color(0xFFFFD54F),
        'psychic' => const Color(0xFFF06292),
        'force' => const Color(0xFF7C4DFF),
        _ => const Color(0xFFD50000),
      };

  @override
  void paint(Canvas canvas, Size size) {
    for (final (fx, t, parts) in items) {
      final s = fx.strength;
      switch (fx.kind) {
        case 'heal':
          _heal(canvas, size, t, s, parts);
        case 'miss':
          _miss(canvas, size, t, s, fx);
        case 'down':
          _vignette(canvas, size, const Color(0xFF8B0000), (t < 0.15 ? t / 0.15 : 1 - (t - 0.15) / 0.85) * 0.9 * s,
              pulse: 0.15 * sin(t * pi * 6).abs());
        default:
          _damage(canvas, size, t, s, fx, parts);
      }
      _words(canvas, size, t, s, fx);
    }
  }

  // ---- damage: claws for slashing (and monsters' default), impact cracks, or an element

  void _damage(Canvas canvas, Size size, double t, double s, Fx fx, List<_Particle> parts) {
    final type = fx.type;
    final fade = t < 0.5 ? 1.0 : 1 - (t - 0.5) / 0.5;
    if (fx.kind == 'crit' && t < 0.12) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: (1 - t / 0.12) * 0.55 * s));
    }
    final colour = colourOf(type);
    _vignette(canvas, size, colour, (t < 0.1 ? t / 0.1 : fade) * 0.6 * s);
    switch (type) {
      case '' || 'slashing':
        _claws(canvas, size, t, s, fade, fx);
      case 'piercing':
        _stabs(canvas, size, t, s, fade, fx);
      case 'bludgeoning':
        _cracks(canvas, size, t, s, fade, fx);
      case 'lightning':
        _bolts(canvas, size, t, s, fx);
      case 'thunder' || 'force' || 'psychic':
        _rings(canvas, size, t, s, colour);
      default:
        if (type == 'fire' || type == 'radiant') {
          final rect = Offset.zero & size;
          canvas.drawRect(
              rect,
              Paint()
                ..shader = LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    colour.withValues(alpha: 0.65 * fade * s),
                    const Color(0xFFFFD180).withValues(alpha: 0.2 * fade * s),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.35, 0.8],
                ).createShader(rect));
        }
        _particles(canvas, size, t, s, colour, parts, rising: type == 'fire' || type == 'radiant' || type == 'necrotic');
    }
    if (fx.kind == 'crit' && type != '' && type != 'slashing') _claws(canvas, size, t, s, fade, fx);
  }

  void _claws(Canvas canvas, Size size, double t, double s, double fade, Fx fx) {
    final r = Random(fx.seed);
    final w = size.width, h = size.height;
    final count = fx.kind == 'crit' ? 4 : 3;
    final gap = w * 0.09 * s;
    final cx = w * (0.4 + r.nextDouble() * 0.2), cy = h * (0.4 + r.nextDouble() * 0.2);
    final angle = -0.9 + r.nextDouble() * 0.4;
    final dir = Offset(cos(angle), -sin(angle).abs() * -1);
    final perp = Offset(-dir.dy, dir.dx);
    final len = max(w, h) * 0.75 * (0.6 + 0.4 * s);
    for (var i = 0; i < count; i++) {
      final delay = i * 0.05;
      final p = ((t - delay) / 0.18).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final mid = Offset(cx, cy) + perp * (gap * (i - (count - 1) / 2)) + Offset(r.nextDouble() * 12, r.nextDouble() * 12);
      final a = mid - dir * (len / 2);
      final b = a + dir * (len * p);
      final thick = (w * 0.018 + 6) * s * (i == 1 ? 1.2 : 1);
      // Tapered slash: a thin sliver, widest in the middle.
      Path sliver(double width) {
        final path = Path()..moveTo(a.dx, a.dy);
        const steps = 12;
        final pts = <Offset>[];
        for (var k = 0; k <= steps; k++) {
          final q = k / steps;
          final c = Offset.lerp(a, b, q)!;
          final wv = width * sin(pi * q) * (1 + 0.15 * sin(q * 30 + fx.seed));
          pts.add(c + perp * wv);
        }
        for (final pt in pts) {
          path.lineTo(pt.dx, pt.dy);
        }
        for (var k = steps; k >= 0; k--) {
          final q = k / steps;
          final c = Offset.lerp(a, b, q)!;
          path.lineTo((c - perp * (width * sin(pi * q) * 0.5)).dx, (c - perp * (width * sin(pi * q) * 0.5)).dy);
        }
        return path..close();
      }

      canvas.drawPath(
          sliver(thick * 1.8),
          Paint()
            ..color = const Color(0xFFFF1744).withValues(alpha: 0.45 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      canvas.drawPath(sliver(thick), Paint()..color = const Color(0xFF5D0000).withValues(alpha: 0.95 * fade));
      canvas.drawPath(sliver(thick * 0.35), Paint()..color = const Color(0xFFFF5252).withValues(alpha: 0.9 * fade));
    }
  }

  void _stabs(Canvas canvas, Size size, double t, double s, double fade, Fx fx) {
    final r = Random(fx.seed);
    for (var i = 0; i < 3; i++) {
      final p = ((t - i * 0.06) / 0.12).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final c = Offset(size.width * (0.3 + r.nextDouble() * 0.4), size.height * (0.3 + r.nextDouble() * 0.4));
      final ang = r.nextDouble() * pi;
      final d = Offset(cos(ang), sin(ang)) * (size.shortestSide * 0.25 * s);
      canvas.drawLine(
          c - d * p,
          c + d * p * 0.2,
          Paint()
            ..color = const Color(0xFFB71C1C).withValues(alpha: fade)
            ..strokeWidth = 5 * s
            ..strokeCap = StrokeCap.round);
      canvas.drawCircle(c, 10 * s * p, Paint()..color = const Color(0xFF5D0000).withValues(alpha: fade));
    }
  }

  void _cracks(Canvas canvas, Size size, double t, double s, double fade, Fx fx) {
    final r = Random(fx.seed);
    final c = Offset(size.width * (0.35 + r.nextDouble() * 0.3), size.height * (0.35 + r.nextDouble() * 0.3));
    final p = (t / 0.15).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85 * fade)
      ..strokeWidth = 2.5 * s
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 9; i++) {
      var ang = i / 9 * pi * 2 + r.nextDouble() * 0.4;
      var pt = c;
      final path = Path()..moveTo(c.dx, c.dy);
      final segs = 5 + r.nextInt(4);
      for (var k = 0; k < segs * p; k++) {
        ang += (r.nextDouble() - 0.5) * 0.6;
        pt += Offset(cos(ang), sin(ang)) * (size.shortestSide * 0.06 * s * (1 + r.nextDouble()));
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, paint);
    }
    canvas.drawCircle(
        c,
        size.shortestSide * 0.05 * s,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20));
  }

  void _bolts(Canvas canvas, Size size, double t, double s, Fx fx) {
    if (t > 0.55) return;
    final flicker = (sin(t * 120) > -0.2) ? 1.0 : 0.25;
    final r = Random(fx.seed + (t * 8).floor());
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFB3E5FC).withValues(alpha: 0.18 * flicker * s));
    for (var i = 0; i < 2; i++) {
      var pt = Offset(size.width * (0.2 + r.nextDouble() * 0.6), 0);
      final path = Path()..moveTo(pt.dx, pt.dy);
      while (pt.dy < size.height) {
        pt += Offset((r.nextDouble() - 0.5) * size.width * 0.12, size.height * (0.05 + r.nextDouble() * 0.07));
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF80D8FF).withValues(alpha: 0.7 * flicker)
            ..strokeWidth = 12 * s
            ..style = PaintingStyle.stroke
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(alpha: flicker)
            ..strokeWidth = 3 * s
            ..style = PaintingStyle.stroke);
    }
  }

  void _rings(Canvas canvas, Size size, double t, double s, Color colour) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t - i * 0.12).clamp(0.0, 1.0);
      if (p <= 0) continue;
      canvas.drawCircle(
          c,
          size.longestSide * 0.7 * p,
          Paint()
            ..color = colour.withValues(alpha: (1 - p) * 0.8 * s)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 18 * s * (1 - p) + 2);
    }
  }

  void _particles(Canvas canvas, Size size, double t, double s, Color colour, List<_Particle> parts, {required bool rising}) {
    final fade = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
    for (final p in parts) {
      final x = p.x * size.width + p.vx * 40 * t + sin(p.phase + t * 8) * 12;
      final y = rising ? size.height * (1.05 - (p.y * 0.4 + t * (0.5 + p.vy * 0.6))) : size.height * (p.y * 0.3 + t * (0.3 + p.vy * 0.5) - 0.05);
      final rad = (4 + 7 * p.size) * s;
      canvas.drawCircle(
          Offset(x, y),
          rad * 2.2,
          Paint()
            ..color = colour.withValues(alpha: 0.35 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(Offset(x, y), rad, Paint()..color = Color.lerp(colour, Colors.white, 0.4)!.withValues(alpha: 0.9 * fade));
    }
  }

  // ---- healing: a soft blue light rising from below, with sparkles

  void _heal(Canvas canvas, Size size, double t, double s, List<_Particle> parts) {
    final glow = t < 0.25 ? t / 0.25 : (1 - (t - 0.25) / 0.75);
    const blue = Color(0xFF29B6F6);
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              blue.withValues(alpha: 0.55 * glow * s),
              blue.withValues(alpha: 0.18 * glow * s),
              Colors.transparent,
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect));
    _vignette(canvas, size, const Color(0xFF4FC3F7), 0.45 * glow * s);
    for (final p in parts) {
      final y = size.height * (1.05 - (p.y * 0.3 + t * (0.6 + p.vy * 0.7)));
      final x = p.x * size.width + sin(p.phase + t * 6) * 18;
      final tw = 0.5 + 0.5 * sin(p.phase + t * 25);
      final rad = (2 + 4 * p.size) * s;
      final paint = Paint()..color = const Color(0xFFE1F5FE).withValues(alpha: glow * tw);
      canvas.drawCircle(Offset(x, y), rad, paint);
      canvas.drawCircle(
          Offset(x, y),
          rad * 3,
          Paint()
            ..color = blue.withValues(alpha: 0.4 * glow * tw)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
  }

  void _miss(Canvas canvas, Size size, double t, double s, Fx fx) {
    if (t > 0.5) return;
    final r = Random(fx.seed);
    final base = size.height * (0.35 + r.nextDouble() * 0.2);
    for (var i = 0; i < 4; i++) {
      final p = ((t - i * 0.03) / 0.4).clamp(0.0, 1.0);
      if (p <= 0 || p >= 1) continue;
      final y = base + i * size.height * 0.035;
      final x = size.width * (-0.3 + 1.6 * p);
      final thick = (10 - i * 2) * s;
      final rect = Rect.fromLTWH(x - size.width * 0.35, y - thick / 2, size.width * 0.35, thick);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(thick)),
          Paint()
            ..shader = LinearGradient(colors: [Colors.transparent, Colors.white.withValues(alpha: 0.85 * s)])
                .createShader(rect)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    }
  }

  void _vignette(Canvas canvas, Size size, Color colour, double alpha, {double pulse = 0}) {
    if (alpha <= 0) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            radius: 0.85 - pulse,
            colors: [Colors.transparent, colour.withValues(alpha: alpha.clamp(0.0, 1.0))],
            stops: const [0.55, 1],
          ).createShader(rect));
  }

  // ---- the number or word in the middle

  void _words(Canvas canvas, Size size, double t, double s, Fx fx) {
    final text = fx.text ??
        switch (fx.kind) {
          'heal' => fx.amount > 0 ? '+${fx.amount}' : null,
          'miss' => 'MISS',
          'down' => 'DOWN',
          'crit' => fx.amount > 0 ? 'CRITICAL! -${fx.amount}' : 'CRITICAL!',
          _ => fx.amount > 0 ? '-${fx.amount}' : null,
        };
    if (text == null) return;
    final colour = switch (fx.kind) {
      'heal' => const Color(0xFF81D4FA),
      'miss' => const Color(0xFFE0E0E0),
      _ => const Color(0xFFFF5252),
    };
    final appear = (t / 0.12).clamp(0.0, 1.0);
    final fade = t < 0.65 ? 1.0 : 1 - (t - 0.65) / 0.35;
    final scale = 0.7 + 0.3 * Curves.elasticOut.transform(appear);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size.shortestSide * 0.12 * s * scale,
          fontWeight: FontWeight.w900,
          color: colour.withValues(alpha: fade),
          shadows: [Shadow(color: Colors.black.withValues(alpha: fade), blurRadius: 12, offset: const Offset(0, 3))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pos = size.center(Offset(-tp.width / 2, -tp.height / 2 - size.height * 0.08 * t));
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant FxPainter old) => true;
}
