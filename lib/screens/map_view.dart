import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../battle/battle.dart';
import '../battle/battle_view.dart';
import '../fx/fx.dart';
import '../theme.dart';

/// Draws fog of war over a map with the revealed areas cut out.
class FogPainter extends CustomPainter {
  final List<List<double>> reveals;
  final bool fog;
  final double opacity;

  /// An area being dragged out by the DM, shown while dragging.
  final Rect? pending;
  FogPainter(this.reveals, {this.fog = true, this.opacity = 1, this.pending});

  @override
  void paint(Canvas canvas, Size size) {
    if (!fog) return;
    final path = Path()..addRect(Offset.zero & size);
    for (final r in reveals) {
      if (r.length < 4) continue;
      path.addRect(Rect.fromLTRB(r[0] * size.width, r[1] * size.height, r[2] * size.width, r[3] * size.height));
    }
    path.fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: opacity));
    if (pending != null) {
      final p = Rect.fromLTRB(pending!.left * size.width, pending!.top * size.height, pending!.right * size.width,
          pending!.bottom * size.height);
      canvas.drawRect(p, Paint()..color = RK.red.withValues(alpha: 0.25));
      canvas.drawRect(
          p,
          Paint()
            ..color = RK.red
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(FogPainter old) => true;
}

/// A map image with fog. With [onReveal] set, dragging reveals a rectangle.
class FoggedMap extends StatefulWidget {
  final ImageProvider image;
  final List<List<double>> reveals;
  final bool fog;

  /// 1 for players (solid black), less for the DM so they can see underneath.
  final double fogOpacity;
  final void Function(List<double> rect)? onReveal;
  const FoggedMap({
    super.key,
    required this.image,
    required this.reveals,
    this.fog = true,
    this.fogOpacity = 1,
    this.onReveal,
  });

  @override
  State<FoggedMap> createState() => _FoggedMapState();
}

class _FoggedMapState extends State<FoggedMap> {
  Offset? start, end;
  Size? imageSize;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(FoggedMap old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _resolve();
  }

  void _resolve() {
    final stream = widget.image.resolve(const ImageConfiguration());
    stream.addListener(ImageStreamListener((info, _) {
      if (mounted) setState(() => imageSize = Size(info.image.width.toDouble(), info.image.height.toDouble()));
    }, onError: (_, __) {}));
  }

  @override
  Widget build(BuildContext context) {
    final aspect = imageSize == null || imageSize!.height == 0 ? 4 / 3 : imageSize!.width / imageSize!.height;
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: LayoutBuilder(builder: (context, box) {
          Offset frac(Offset p) => Offset((p.dx / box.maxWidth).clamp(0.0, 1.0), (p.dy / box.maxHeight).clamp(0.0, 1.0));
          Rect? pending;
          if (start != null && end != null) pending = Rect.fromPoints(start!, end!);
          return GestureDetector(
            onPanStart: widget.onReveal == null ? null : (d) => setState(() => start = end = frac(d.localPosition)),
            onPanUpdate: widget.onReveal == null ? null : (d) => setState(() => end = frac(d.localPosition)),
            onPanEnd: widget.onReveal == null
                ? null
                : (_) {
                    final r = pending;
                    setState(() => start = end = null);
                    if (r != null && r.width > 0.005 && r.height > 0.005) {
                      widget.onReveal!([r.left, r.top, r.right, r.bottom]);
                    }
                  },
            child: Stack(fit: StackFit.expand, children: [
              Image(image: widget.image, fit: BoxFit.fill, errorBuilder: (_, __, ___) => const Center(child: Text('Image missing'))),
              CustomPaint(
                painter: FogPainter(widget.reveals, fog: widget.fog, opacity: widget.fogOpacity, pending: pending),
              ),
            ]),
          );
        }),
      ),
    );
  }
}

/// The players' view on a second screen or TV. It runs as its own window
/// (Mead Hall started with --player-view) and follows a small state file the
/// DM's window keeps up to date.
class PlayerViewApp extends StatelessWidget {
  final String stateFile;
  const PlayerViewApp({super.key, required this.stateFile});

  @override
  Widget build(BuildContext context) {
    FxCenter.tvWindow = true;
    return _app();
  }

  Widget _app() => MaterialApp(
        title: 'Mead Hall - Player view',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (context, child) => FxOverlay(child: child ?? const SizedBox()),
        home: _PlayerView(stateFile: stateFile),
      );
}

class _PlayerView extends StatefulWidget {
  final String stateFile;
  const _PlayerView({required this.stateFile});

  @override
  State<_PlayerView> createState() => _PlayerViewState();
}

class _PlayerViewState extends State<_PlayerView> {
  Timer? timer;
  DateTime? seen;
  String? path;
  String? text;
  bool fog = true;
  List<List<double>> reveals = [];
  BattleView? battle;
  String? battleImage;

  // The live combat banner ("Goblin attacks Peter... HIT for 7").
  String? feed;
  int feedAt = 0;
  DateTime feedUntil = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _check();
    timer = Timer.periodic(const Duration(milliseconds: 400), (_) => _check());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  int _checks = 0;

  void _checkFeed() {
    // Pick up the DM's switches now and then.
    if (_checks++ % 10 == 0) FxCenter.load(force: true);
    try {
      final f = File(widget.stateFile.replaceAll('player-view.json', 'player-feed.json'));
      if (!f.existsSync()) return;
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final at = (j['at'] as num?)?.toInt() ?? 0;
      if (at == feedAt) {
        if (feed != null && DateTime.now().isAfter(feedUntil)) setState(() => feed = null);
        return;
      }
      final first = feedAt == 0;
      feedAt = at;
      // Don't replay an old line when the window opens.
      if (first && DateTime.now().millisecondsSinceEpoch - at > 8000) return;
      setState(() {
        feed = j['text'] as String?;
        feedUntil = DateTime.now().add(const Duration(seconds: 6));
      });
      final fx = j['fx'];
      if (fx is Map) FxCenter.play(Fx.fromJson(Map<String, dynamic>.from(fx)));
    } catch (_) {}
  }

  void _check() {
    _checkFeed();
    try {
      final f = File(widget.stateFile);
      if (!f.existsSync()) return;
      final m = f.lastModifiedSync();
      if (seen == m) return;
      seen = m;
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      if (j['close'] == true) exit(0);
      setState(() {
        path = j['path'] as String?;
        text = j['text'] as String?;
        battle = j['battle'] == null ? null : BattleView.fromJson(j['battle'] as Map<String, dynamic>);
        battleImage = j['battleImage'] as String?;
        fog = (j['fog'] as bool?) ?? true;
        reveals = ((j['reveals'] as List?) ?? [])
            .map((r) => (r as List).map((e) => (e as num).toDouble()).toList())
            .toList();
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final f = feed;
    return Stack(children: [
      Positioned.fill(child: _body(context)),
      if (f != null)
        Positioned(
          left: 40,
          right: 40,
          bottom: 30,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.85),
                border: Border.all(color: RK.red, width: 2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(f,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
    ]);
  }

  Widget _body(BuildContext context) {
    final b = battle;
    if (b != null) {
      final active = b.active;
      return Scaffold(
        backgroundColor: Colors.black,
        body: Column(children: [
          if (b.round > 0)
            Container(
              width: double.infinity,
              color: RK.redDark,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Round ${b.round}${active != null ? '  ·  ${active.name}\'s turn  ·  ${((b.speed[active.id] ?? 30) - active.movedFt).clamp(0, 999)} ft of movement left' : ''}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          Expanded(
            child: BattleMapView(
              view: b,
              role: 'tv',
              image: battleImage == null ? null : FileImage(File(battleImage!)),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: path != null && path!.isNotEmpty
          ? FoggedMap(image: FileImage(File(path!)), reveals: reveals, fog: fog)
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(48),
                child: Text(text ?? 'Waiting for the DM...',
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
              ),
            ),
    );
  }
}

/// A map the DM shared over the Wi-Fi, shown on a player's device.
class SharedMapScreen extends StatelessWidget {
  final ValueNotifier<Map<String, dynamic>?> map;
  const SharedMapScreen({super.key, required this.map});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: ValueListenableBuilder(valueListenable: map, builder: (_, m, __) => Text((m?['name'] as String?) ?? 'Map'))),
      body: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: map,
        builder: (_, m, __) {
          final bytes = m?['bytes'] as Uint8List?;
          if (m == null || bytes == null) return const Center(child: Text('The DM stopped showing the map.'));
          return InteractiveViewer(
            maxScale: 6,
            child: FoggedMap(
              image: MemoryImage(bytes),
              fog: (m['fog'] as bool?) ?? true,
              reveals: ((m['reveals'] as List?) ?? [])
                  .map((r) => (r as List).map((e) => (e as num).toDouble()).toList())
                  .toList(),
            ),
          );
        },
      ),
    );
  }
}

/// Decodes a 'map' message from the DM.
Map<String, dynamic> decodeSharedMap(Map<String, dynamic> msg) => {
      'id': msg['id'],
      'name': msg['name'],
      'fog': msg['fog'],
      'reveals': msg['reveals'],
      'bytes': base64Decode(msg['image'] as String),
    };
