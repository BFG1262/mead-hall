import 'dart:collection';
import 'dart:math';

/// A square on the grid, "x,y".
String cellKey(int x, int y) => '$x,$y';

(int, int) parseCell(String k) {
  final p = k.split(',');
  return (int.parse(p[0]), int.parse(p[1]));
}

String _id() => '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(99999)}';

/// A token on the battle map.
class MapToken {
  String id;
  String name;
  String kind; // pc, monster, other

  /// The initiative entry (and for heroes, the character) it stands for.
  String? combatantId;
  String? characterId;
  int x, y;

  /// Squares across: 1 Medium, 2 Large, 3 Huge, 4 Gargantuan.
  int size;
  int color;
  bool hidden;

  /// Feet moved this turn.
  int movedFt;
  MapToken({
    String? id,
    required this.name,
    this.kind = 'other',
    this.combatantId,
    this.characterId,
    this.x = 0,
    this.y = 0,
    this.size = 1,
    this.color = 0xFFD32F2F,
    this.hidden = false,
    this.movedFt = 0,
  }) : id = id ?? _id();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'combatantId': combatantId,
        'characterId': characterId,
        'x': x,
        'y': y,
        'size': size,
        'color': color,
        'hidden': hidden,
        'movedFt': movedFt,
      };
  factory MapToken.fromJson(Map<String, dynamic> j) => MapToken(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? '?',
        kind: (j['kind'] as String?) ?? 'other',
        combatantId: j['combatantId'] as String?,
        characterId: j['characterId'] as String?,
        x: (j['x'] as num?)?.toInt() ?? 0,
        y: (j['y'] as num?)?.toInt() ?? 0,
        size: (j['size'] as num?)?.toInt() ?? 1,
        color: (j['color'] as num?)?.toInt() ?? 0xFFD32F2F,
        hidden: (j['hidden'] as bool?) ?? false,
        movedFt: (j['movedFt'] as num?)?.toInt() ?? 0,
      );

  bool covers(int cx, int cy) => cx >= x && cx < x + size && cy >= y && cy < y + size;
}

/// A spell area on the map: circle (radius), cone, line or cube.
class AreaTemplate {
  String id;
  String shape; // circle, cone, line, cube
  /// Origin in squares (fractions allowed: 0.5 is the middle of the first square).
  double x, y;
  int sizeFt;

  /// Direction for cones and lines, in degrees (0 = right, 90 = down).
  double angle;
  String label;
  AreaTemplate({String? id, this.shape = 'circle', this.x = 0, this.y = 0, this.sizeFt = 20, this.angle = 0, this.label = ''})
      : id = id ?? _id();

  Map<String, dynamic> toJson() => {'id': id, 'shape': shape, 'x': x, 'y': y, 'sizeFt': sizeFt, 'angle': angle, 'label': label};
  factory AreaTemplate.fromJson(Map<String, dynamic> j) => AreaTemplate(
        id: j['id'] as String?,
        shape: (j['shape'] as String?) ?? 'circle',
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        sizeFt: (j['sizeFt'] as num?)?.toInt() ?? 20,
        angle: (j['angle'] as num?)?.toDouble() ?? 0,
        label: (j['label'] as String?) ?? '',
      );

  /// Squares whose centre is inside the area.
  Set<String> cells(int cols, int rows) {
    final out = <String>{};
    final r = sizeFt / 5;
    final a = angle * pi / 180;
    for (var cx = 0; cx < cols; cx++) {
      for (var cy = 0; cy < rows; cy++) {
        final px = cx + 0.5 - x;
        final py = cy + 0.5 - y;
        var inside = false;
        switch (shape) {
          case 'circle':
            inside = px * px + py * py <= r * r;
          case 'cube':
            inside = px >= 0 && py >= 0 && px <= r && py <= r;
          case 'line':
            final along = px * cos(a) + py * sin(a);
            final across = -px * sin(a) + py * cos(a);
            inside = along > 0 && along <= r && across.abs() <= 0.5;
          case 'cone':
            final along = px * cos(a) + py * sin(a);
            final across = (-px * sin(a) + py * cos(a)).abs();
            // A 5e cone is as wide as it is long at its end.
            inside = along > 0 && along <= r && across <= along / 2;
        }
        if (inside) out.add(cellKey(cx, cy));
      }
    }
    return out;
  }
}

/// A battle map: a picture (or plain grid) with tokens, walls and areas.
class BattleMap {
  String id;
  String name;
  String? imagePath;
  int cols, rows;
  Set<String> walls;
  Set<String> difficult;
  List<MapToken> tokens;
  List<AreaTemplate> templates;

  /// Revealed squares for fog of war (empty + fog on = all hidden).
  bool fog;
  Set<String> revealed;

  /// Players' moves wait for the DM to accept them.
  bool approveMoves;

  /// A player's move waiting for the DM: token id, x, y.
  Map<String, dynamic>? pending;

  /// Squares where heroes and foes are placed when a fight starts (cell keys).
  List<String> pcStart;
  List<String> foeStart;

  /// Doors (closed ones block movement like walls) and deep water (costs double, drawn blue).
  Set<String> doors;
  Set<String> openDoors;
  Set<String> water;

  BattleMap({
    String? id,
    this.name = 'Battle map',
    this.imagePath,
    this.cols = 20,
    this.rows = 15,
    Set<String>? walls,
    Set<String>? difficult,
    List<MapToken>? tokens,
    List<AreaTemplate>? templates,
    this.fog = false,
    Set<String>? revealed,
    this.approveMoves = false,
    this.pending,
    List<String>? pcStart,
    List<String>? foeStart,
    Set<String>? doors,
    Set<String>? openDoors,
    Set<String>? water,
  })  : id = id ?? _id(),
        pcStart = pcStart ?? [],
        foeStart = foeStart ?? [],
        doors = doors ?? {},
        openDoors = openDoors ?? {},
        water = water ?? {},
        walls = walls ?? {},
        difficult = difficult ?? {},
        tokens = tokens ?? [],
        templates = templates ?? [],
        revealed = revealed ?? {};

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'imagePath': imagePath,
        'cols': cols,
        'rows': rows,
        'walls': walls.toList(),
        'difficult': difficult.toList(),
        'tokens': tokens.map((t) => t.toJson()).toList(),
        'templates': templates.map((t) => t.toJson()).toList(),
        'fog': fog,
        'revealed': revealed.toList(),
        'approveMoves': approveMoves,
        'pending': pending,
        'pcStart': pcStart,
        'foeStart': foeStart,
        'doors': doors.toList(),
        'openDoors': openDoors.toList(),
        'water': water.toList(),
      };

  factory BattleMap.fromJson(Map<String, dynamic> j) => BattleMap(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Battle map',
        imagePath: j['imagePath'] as String?,
        cols: (j['cols'] as num?)?.toInt() ?? 20,
        rows: (j['rows'] as num?)?.toInt() ?? 15,
        walls: ((j['walls'] as List?) ?? []).map((e) => e.toString()).toSet(),
        difficult: ((j['difficult'] as List?) ?? []).map((e) => e.toString()).toSet(),
        tokens: ((j['tokens'] as List?) ?? []).map((e) => MapToken.fromJson(e as Map<String, dynamic>)).toList(),
        templates: ((j['templates'] as List?) ?? []).map((e) => AreaTemplate.fromJson(e as Map<String, dynamic>)).toList(),
        fog: (j['fog'] as bool?) ?? false,
        revealed: ((j['revealed'] as List?) ?? []).map((e) => e.toString()).toSet(),
        approveMoves: (j['approveMoves'] as bool?) ?? false,
        pending: j['pending'] as Map<String, dynamic>?,
        pcStart: ((j['pcStart'] as List?) ?? []).map((e) => e.toString()).toList(),
        foeStart: ((j['foeStart'] as List?) ?? []).map((e) => e.toString()).toList(),
        doors: ((j['doors'] as List?) ?? []).map((e) => e.toString()).toSet(),
        openDoors: ((j['openDoors'] as List?) ?? []).map((e) => e.toString()).toSet(),
        water: ((j['water'] as List?) ?? []).map((e) => e.toString()).toSet(),
      );

  MapToken? tokenById(String? id) {
    for (final t in tokens) {
      if (t.id == id) return t;
    }
    return null;
  }

  MapToken? tokenAt(int x, int y) {
    for (final t in tokens.reversed) {
      if (t.covers(x, y)) return t;
    }
    return null;
  }

  bool inside(int x, int y) => x >= 0 && y >= 0 && x < cols && y < rows;

  /// A wall or a closed door.
  bool blocks(String k) => walls.contains(k) || (doors.contains(k) && !openDoors.contains(k));

  /// First free square near (x, y) for a token of [size].
  (int, int) freeSpotNear(int x, int y, [int size = 1, String? ignore]) {
    bool free(int cx, int cy) {
      for (var dx = 0; dx < size; dx++) {
        for (var dy = 0; dy < size; dy++) {
          final px = cx + dx, py = cy + dy;
          if (!inside(px, py) || walls.contains(cellKey(px, py))) return false;
          final t = tokenAt(px, py);
          if (t != null && t.id != ignore) return false;
        }
      }
      return true;
    }

    for (var r = 0; r < max(cols, rows); r++) {
      for (var dx = -r; dx <= r; dx++) {
        for (var dy = -r; dy <= r; dy++) {
          if (max(dx.abs(), dy.abs()) != r) continue;
          if (free(x + dx, y + dy)) return (x + dx, y + dy);
        }
      }
    }
    return (x, y);
  }

  /// Squares a token can reach with [budgetFt] feet of movement, and what it
  /// costs to get there. Diagonals cost the same as straight moves (5 ft),
  /// difficult terrain costs double, walls block, and creatures on the other
  /// side block (you can move through allies but not stop on them).
  Map<String, int> reachable(MapToken t, int budgetFt) {
    final squares = budgetFt ~/ 5;
    final cost = <String, int>{cellKey(t.x, t.y): 0};
    final queue = Queue<(int, int)>()..add((t.x, t.y));
    bool blocked(int x, int y) {
      for (var dx = 0; dx < t.size; dx++) {
        for (var dy = 0; dy < t.size; dy++) {
          final px = x + dx, py = y + dy;
          if (!inside(px, py) || blocks(cellKey(px, py))) return true;
          final o = tokenAt(px, py);
          if (o != null && o.id != t.id && o.kind != t.kind && !o.hidden) return true;
        }
      }
      return false;
    }

    // Dijkstra on a small grid (costs are 1 or 2).
    final best = <String, int>{cellKey(t.x, t.y): 0};
    while (queue.isNotEmpty) {
      final (x, y) = queue.removeFirst();
      final here = best[cellKey(x, y)]!;
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          if (dx == 0 && dy == 0) continue;
          final nx = x + dx, ny = y + dy;
          if (blocked(nx, ny)) continue;
          final step = difficult.contains(cellKey(nx, ny)) || water.contains(cellKey(nx, ny)) ? 2 : 1;
          final c = here + step;
          if (c > squares) continue;
          final k = cellKey(nx, ny);
          if (best[k] == null || c < best[k]!) {
            best[k] = c;
            queue.add((nx, ny));
          }
        }
      }
    }
    for (final e in best.entries) {
      final (x, y) = parseCell(e.key);
      // Can't end on another creature.
      final o = tokenAt(x, y);
      if (o != null && o.id != t.id) continue;
      cost[e.key] = e.value * 5;
    }
    return cost;
  }

  /// Straight-line distance in feet between two squares (5 ft per square, diagonals too).
  static int distanceFt(int x1, int y1, int x2, int y2) => max((x1 - x2).abs(), (y1 - y2).abs()) * 5;

  /// Tokens standing in a template's area.
  List<MapToken> caughtBy(AreaTemplate a) {
    final cells = a.cells(cols, rows);
    return tokens.where((t) {
      for (var dx = 0; dx < t.size; dx++) {
        for (var dy = 0; dy < t.size; dy++) {
          if (cells.contains(cellKey(t.x + dx, t.y + dy))) return true;
        }
      }
      return false;
    }).toList();
  }
}

/// What a viewer needs to draw the battle map, with secrets removed for
/// players and the TV.
class BattleView {
  final BattleMap map;

  /// Per token: health 0..1 (null = not shown), bloodied, conditions, speed in feet.
  final Map<String, double?> health;
  final Map<String, bool> bloodied;
  final Map<String, List<String>> conditions;
  final Map<String, int> speed;
  final String? activeTokenId;
  final int round;
  BattleView({
    required this.map,
    this.health = const {},
    this.bloodied = const {},
    this.conditions = const {},
    this.speed = const {},
    this.activeTokenId,
    this.round = 0,
  });

  MapToken? get active => map.tokenById(activeTokenId);

  Map<String, dynamic> toJson() => {
        'map': map.toJson(),
        'health': health,
        'bloodied': bloodied,
        'conditions': conditions,
        'speed': speed,
        'active': activeTokenId,
        'round': round,
      };

  factory BattleView.fromJson(Map<String, dynamic> j) => BattleView(
        map: BattleMap.fromJson(j['map'] as Map<String, dynamic>),
        health: (j['health'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num?)?.toDouble())),
        bloodied: (j['bloodied'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, v as bool)),
        conditions: (j['conditions'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, (v as List).map((e) => e.toString()).toList())),
        speed: (j['speed'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num).toInt())),
        activeTokenId: j['active'] as String?,
        round: (j['round'] as num?)?.toInt() ?? 0,
      );

  /// A copy for players and the TV: hidden tokens removed, fogged tokens
  /// removed, monster HP turned into a bloodied mark only, no pending move.
  BattleView forPlayers() {
    final m = BattleMap.fromJson(map.toJson())..pending = null;
    m.tokens.removeWhere((t) =>
        t.hidden || (m.fog && t.kind != 'pc' && !m.revealed.contains(cellKey(t.x, t.y))));
    return BattleView(
      map: m,
      health: {for (final t in m.tokens) t.id: t.kind == 'pc' ? health[t.id] : null},
      bloodied: {for (final t in m.tokens) t.id: bloodied[t.id] ?? false},
      conditions: {for (final t in m.tokens) t.id: conditions[t.id] ?? const []},
      speed: speed,
      activeTokenId: m.tokenById(activeTokenId) == null ? null : activeTokenId,
      round: round,
    );
  }
}

/// First number of feet in a speed like "30 ft., fly 60 ft." (walking speed).
int walkSpeed(String speed) => int.tryParse(RegExp(r'(\d+)').firstMatch(speed)?.group(1) ?? '') ?? 30;

/// Squares across for a creature size.
int sizeSquares(String size) {
  switch (size.toLowerCase()) {
    case 'large':
      return 2;
    case 'huge':
      return 3;
    case 'gargantuan':
      return 4;
    default:
      return 1;
  }
}
