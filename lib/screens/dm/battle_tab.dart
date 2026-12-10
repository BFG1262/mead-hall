import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../battle/battle.dart';
import '../../battle/battle_view.dart';
import '../../character.dart';
import '../../content.dart';
import '../../rules.dart';
import '../../storage.dart';
import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

const _pcColours = [0xFF1E88E5, 0xFF43A047, 0xFF8E24AA, 0xFFF9A825, 0xFF00897B, 0xFF6D4C41, 0xFF3949AB, 0xFFD81B60];

/// Puts a token on [m] for everyone in initiative who doesn't have one yet:
/// heroes on the map's hero start squares (or down the left side), foes on
/// the foe start squares (or down the right side). Returns how many it added.
int placeInitiativeTokens(BattleMap m, Campaign camp, RuleSet content) {
  var pcs = m.tokens.where((t) => t.kind == 'pc').length;
  var foes = m.tokens.where((t) => t.kind != 'pc').length;
  var added = 0;
  for (final c in camp.combatants) {
    if (m.tokens.any((t) => t.combatantId == c.id)) continue;
    final mon = content.monsterById(c.monsterId);
    final size = mon == null ? 1 : sizeSquares(mon.size);
    final pc = c.kind == 'pc';
    final starts = pc ? m.pcStart : m.foeStart;
    final n = pc ? pcs : foes;
    final (int, int) want;
    if (n < starts.length) {
      want = parseCell(starts[n]);
    } else {
      want = pc ? (1, 1 + n) : (m.cols - 1 - size, 1 + n);
    }
    final (x, y) = m.freeSpotNear(want.$1, want.$2, size);
    m.tokens.add(MapToken(
      name: c.name,
      kind: c.kind,
      combatantId: c.id,
      characterId: c.characterId,
      x: x,
      y: y,
      size: size,
      color: pc ? _pcColours[pcs % _pcColours.length] : 0xFFC62828,
    ));
    if (pc) {
      pcs++;
    } else {
      foes++;
    }
    added++;
  }
  return added;
}

/// Everything a viewer needs to draw [m] right now (the DM's full view).
BattleView buildBattleView(Campaign camp, BattleMap m, RuleSet content, List<Character> party) {
  Combatant? combatantOf(MapToken t) {
    for (final c in camp.combatants) {
      if (c.id == t.combatantId) return c;
    }
    return null;
  }

  Character? characterOf(MapToken t) {
    final id = t.characterId ?? combatantOf(t)?.characterId;
    for (final ch in party) {
      if (ch.id == id) return ch;
    }
    return null;
  }

  final health = <String, double?>{};
  final bloodied = <String, bool>{};
  final conditions = <String, List<String>>{};
  final speed = <String, int>{};
  for (final t in m.tokens) {
    final c = combatantOf(t);
    final ch = characterOf(t);
    if (c != null && c.maxHp > 0) {
      health[t.id] = c.hp / c.maxHp;
      bloodied[t.id] = c.hp * 2 <= c.maxHp;
      conditions[t.id] = List.of(c.conditions);
    } else if (ch != null) {
      final s = Sheet(ch);
      health[t.id] = s.hpCurrent / s.maxHp;
      bloodied[t.id] = s.hpCurrent * 2 <= s.maxHp;
      conditions[t.id] = List.of(ch.conditions);
    }
    if (ch != null) {
      speed[t.id] = Sheet(ch).speed;
    } else {
      final mon = content.monsterById(c?.monsterId);
      speed[t.id] = mon == null ? 30 : walkSpeed(mon.speed);
    }
    if ((conditions[t.id] ?? const []).any((x) => x.toLowerCase().contains('grappled') || x.toLowerCase().contains('restrained'))) {
      speed[t.id] = 0;
    }
  }
  String? active;
  if (camp.round > 0 && camp.turn < camp.combatants.length) {
    final now = camp.combatants[camp.turn];
    for (final t in m.tokens) {
      if (t.combatantId == now.id || (now.characterId != null && t.characterId == now.characterId)) active = t.id;
    }
  }
  return BattleView(
    map: m,
    health: health,
    bloodied: bloodied,
    conditions: conditions,
    speed: speed,
    activeTokenId: active,
    round: camp.round,
  );
}

/// The DM's battle map: grid, tokens, walls, spell areas and fog.
class BattleTab extends StatefulWidget {
  final Campaign camp;
  final RuleSet content;
  final List<Character> party;
  final void Function(VoidCallback) update;

  /// Sends the map to the TV and players after a change.
  final VoidCallback onBroadcast;
  final Future<void> Function() onShowOnTv;

  /// Hits everyone inside a spell area (rolls the damage and saves).
  final Future<void> Function(AreaTemplate a, List<MapToken> caught)? onAreaDamage;
  const BattleTab({
    super.key,
    required this.camp,
    required this.content,
    required this.party,
    required this.update,
    required this.onBroadcast,
    required this.onShowOnTv,
    this.onAreaDamage,
  });

  @override
  State<BattleTab> createState() => _BattleTabState();
}

class _BattleTabState extends State<BattleTab> {
  String tool = 'move';
  String? selectedTokenId;
  AreaTemplate template = AreaTemplate(shape: 'circle', sizeFt: 20, label: 'Fireball');

  Campaign get camp => widget.camp;

  void _change(VoidCallback f) {
    widget.update(f);
    widget.onBroadcast();
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  // ---------- Map library (shared by all campaigns) ----------

  static Future<Directory> _libraryDir() async {
    final d = Directory('${(await Storage.base()).path}${Platform.pathSeparator}map-library');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Saves the map (without creatures or spell areas) so any campaign can use it.
  Future<void> _saveToLibrary(BattleMap m) async {
    final copy = BattleMap.fromJson(m.toJson())
      ..tokens.clear()
      ..templates.clear()
      ..pending = null
      ..openDoors.clear();
    final safe = m.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
    final f = File('${(await _libraryDir()).path}${Platform.pathSeparator}${safe.isEmpty ? 'map' : safe}-${m.id}.json');
    await f.writeAsString(jsonEncode(copy.toJson()));
    _snack('${m.name} is in the map library. Any campaign can add it with FROM THE LIBRARY.');
  }

  Future<void> _fromLibrary() async {
    final maps = <BattleMap>[];
    await for (final f in (await _libraryDir()).list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        maps.add(BattleMap.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>));
      } catch (_) {}
    }
    maps.sort((a, b) => a.name.compareTo(b.name));
    if (!mounted) return;
    final pick = await showDialog<BattleMap>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('MAP LIBRARY'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: maps.isEmpty
              ? const Text('The library is empty. Design a map, then press SAVE TO MAP LIBRARY on the right.')
              : ListView(children: [
                  for (final b in maps)
                    ListTile(
                      leading: Icon(b.imagePath == null ? Icons.grid_on : Icons.image),
                      title: Text(b.name),
                      subtitle: Text('${b.cols} x ${b.rows}${b.pcStart.isEmpty ? '' : ' · start squares set'}'),
                      onTap: () => Navigator.pop(ctx, b),
                    ),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE'))],
      ),
    );
    if (pick == null) return;
    final copy = BattleMap.fromJson(pick.toJson()..remove('id'));
    _change(() {
      camp.battleMaps.add(copy);
      camp.activeBattleId = copy.id;
    });
  }

  Future<void> _newMap({bool picture = false}) async {
    String? path;
    var name = 'Battle map ${camp.battleMaps.length + 1}';
    if (picture) {
      final res = await FilePicker.platform.pickFiles(
        dialogTitle: 'Pick a battle map picture',
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
      );
      final f = res?.files.firstOrNull;
      if (f?.path == null) return;
      final dir = Directory('${(await Storage.base()).path}${Platform.pathSeparator}maps');
      if (!await dir.exists()) await dir.create(recursive: true);
      path = '${dir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}-${f!.name}';
      await File(f.path!).copy(path);
      name = f.name.replaceAll(RegExp(r'\.[A-Za-z]+$'), '');
    }
    final m = BattleMap(name: name, imagePath: path);
    widget.update(() {
      camp.battleMaps.add(m);
      camp.activeBattleId = m.id;
    });
    widget.onBroadcast();
    if (picture) _snack('Count the squares on the picture and set COLUMNS and ROWS so the grid lines up.');
  }

  void _addInitiativeTokens(BattleMap m) {
    var added = 0;
    _change(() => added = placeInitiativeTokens(m, camp, widget.content));
    if (added == 0) _snack('Everyone in initiative already has a token. Add creatures on the Initiative tab first.');
  }

  Future<void> _addToken(BattleMap m) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ADD A TOKEN'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Name (an NPC, a barrel, a horse...)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('ADD')),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;
    final (x, y) = m.freeSpotNear(m.cols ~/ 2, m.rows ~/ 2);
    _change(() => m.tokens.add(MapToken(name: name, kind: 'other', x: x, y: y, color: 0xFF757575)));
  }

  void _move(BattleMap m, BattleView v, MapToken t, int x, int y) {
    _change(() {
      if (t.id == v.activeTokenId) {
        final cost = m.reachable(t, 10000)[cellKey(x, y)] ?? BattleMap.distanceFt(t.x, t.y, x, y);
        t.movedFt += cost;
      }
      t.x = x;
      t.y = y;
    });
  }

  void _paint(BattleMap m, Set<String> cells) {
    _change(() {
      for (final k in cells) {
        switch (tool) {
          case 'walls':
            m.walls.add(k);
            m.difficult.remove(k);
            m.water.remove(k);
            m.doors.remove(k);
          case 'difficult':
            m.difficult.add(k);
            m.walls.remove(k);
          case 'water':
            m.water.add(k);
            m.walls.remove(k);
          case 'door':
            m.doors.add(k);
            m.walls.remove(k);
          case 'heroStart':
            if (!m.pcStart.remove(k)) m.pcStart.add(k);
          case 'foeStart':
            if (!m.foeStart.remove(k)) m.foeStart.add(k);
          case 'erase':
            m.walls.remove(k);
            m.difficult.remove(k);
            m.water.remove(k);
            m.doors.remove(k);
            m.openDoors.remove(k);
            m.pcStart.remove(k);
            m.foeStart.remove(k);
          case 'fog':
            if (m.revealed.contains(k)) {
              m.revealed.remove(k);
            } else {
              m.revealed.add(k);
            }
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = camp.activeBattle ?? (camp.battleMaps.isEmpty ? null : camp.battleMaps.first);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 230,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          FilledButton.icon(onPressed: () => _newMap(), icon: const Icon(Icons.grid_on), label: const Text('NEW GRID')),
          const SizedBox(height: 6),
          OutlinedButton.icon(
              onPressed: () => _newMap(picture: true), icon: const Icon(Icons.image), label: const Text('FROM A PICTURE')),
          const SizedBox(height: 6),
          OutlinedButton.icon(
              onPressed: _fromLibrary, icon: const Icon(Icons.collections_bookmark), label: const Text('FROM THE LIBRARY')),
          const SizedBox(height: 8),
          if (camp.battleMaps.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Make a battle map: a plain grid, or a map picture with the grid lined up over it. '
                  'Show it on the TV and players see whose turn it is and where they can move.',
                  style: TextStyle(color: RK.grey)),
            ),
          for (final b in camp.battleMaps)
            ListTile(
              selected: b.id == m?.id,
              selectedTileColor: RK.redDark,
              leading: const Icon(Icons.map),
              title: Text(b.name),
              subtitle: Text('${b.cols} x ${b.rows} · ${b.tokens.length} tokens'),
              onTap: () {
                widget.update(() => camp.activeBattleId = b.id);
                widget.onBroadcast();
              },
            ),
        ]),
      ),
      const VerticalDivider(width: 1),
      Expanded(child: m == null ? const Center(child: Text('No battle map yet.', style: TextStyle(color: RK.grey))) : _editor(m)),
    ]);
  }

  Widget _toolChip(String id, String label, IconData icon) => ChoiceChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        selected: tool == id,
        onSelected: (_) => setState(() => tool = id),
      );

  Widget _stepper(String label, int value, void Function(int) set, {int min = 4, int max = 80}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label),
        IconButton(visualDensity: VisualDensity.compact, onPressed: value > min ? () => set(value - 1) : null, icon: const Icon(Icons.remove)),
        Text('$value'),
        IconButton(visualDensity: VisualDensity.compact, onPressed: value < max ? () => set(value + 1) : null, icon: const Icon(Icons.add)),
      ]);

  Widget _editor(BattleMap m) {
    final v = buildBattleView(camp, m, widget.content, widget.party);
    final pending = m.pending;
    final pendingToken = m.tokenById(pending?['token'] as String?);
    final sel = m.tokenById(selectedTokenId);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _toolChip('move', 'Move', Icons.open_with),
              _toolChip('walls', 'Walls', Icons.square),
              _toolChip('difficult', 'Difficult', Icons.grass),
              _toolChip('water', 'Water', Icons.water),
              _toolChip('door', 'Doors', Icons.door_front_door),
              _toolChip('heroStart', 'Hero starts', Icons.shield),
              _toolChip('foeStart', 'Monster starts', Icons.pest_control),
              _toolChip('erase', 'Erase', Icons.auto_fix_off),
              _toolChip('fog', 'Fog', Icons.visibility),
              _toolChip('ruler', 'Ruler', Icons.straighten),
              _toolChip('template', 'Spell area', Icons.blur_circular),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: widget.onShowOnTv, icon: const Icon(Icons.tv), label: const Text('SHOW ON TV')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              switch (tool) {
                'move' => 'Drag any token. The creature whose turn it is shows its movement range in blue.',
                'walls' => 'Drag over squares to make walls. Nobody can move through them.',
                'difficult' => 'Drag over squares for difficult terrain: each square costs 10 ft.',
                'erase' => 'Drag to remove walls, terrain, water, doors and start squares.',
                'water' => 'Drag over squares for deep water: it costs double movement to swim through.',
                'door' => 'Drag to place doors. Closed doors block movement. With Move picked, tap a door to open or close it.',
                'heroStart' => 'Tap squares where the heroes start (H1, H2...). Fights that use this map put the heroes there.',
                'foeStart' => 'Tap squares where the monsters start (M1, M2...), in the order they are listed in the fight.',
                'fog' => 'Turn fog on (right), then drag to reveal squares. Drag again to hide them.',
                'ruler' => 'Drag to measure. Everyone can do this on their own screen too.',
                _ => 'Pick the shape and size on the right, then tap where it goes. Tap a placed area\'s X to remove it.',
              },
              style: const TextStyle(color: RK.grey, fontSize: 12),
            ),
          ),
          if (pending != null && pendingToken != null)
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(10),
              color: RK.redDark,
              child: Row(children: [
                Expanded(
                  child: Text('${pendingToken.name} wants to move '
                      '${BattleMap.distanceFt(pendingToken.x, pendingToken.y, pending['x'] as int, pending['y'] as int)} ft.'),
                ),
                FilledButton(
                  onPressed: () {
                    _move(m, v, pendingToken, pending['x'] as int, pending['y'] as int);
                    _change(() => m.pending = null);
                  },
                  child: const Text('ACCEPT'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: () => _change(() => m.pending = null), child: const Text('DECLINE')),
              ]),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: BattleMapView(
                view: v,
                role: 'dm',
                tool: tool,
                image: m.imagePath == null ? null : FileImage(File(m.imagePath!)),
                previewTemplate: template,
                onMoveToken: (t, x, y) => _move(m, v, t, x, y),
                onTokenTap: (t) => setState(() => selectedTokenId = t.id),
                onPaint: (cells) => _paint(m, cells),
                onTapCell: (x, y) {
                  if (tool == 'template') {
                    _change(() => m.templates.add(AreaTemplate.fromJson(template.toJson())
                      ..id = '${DateTime.now().microsecondsSinceEpoch}'
                      ..x = x + 0.5
                      ..y = y + 0.5));
                  } else if (tool == 'heroStart' || tool == 'foeStart') {
                    _paint(m, {cellKey(x, y)});
                  } else if (tool == 'move' && m.doors.contains(cellKey(x, y))) {
                    final k = cellKey(x, y);
                    _change(() => m.openDoors.contains(k) ? m.openDoors.remove(k) : m.openDoors.add(k));
                  } else {
                    setState(() => selectedTokenId = null);
                  }
                },
              ),
            ),
          ),
        ]),
      ),
      SizedBox(
        width: 300,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          GamePanel(
            title: m.name,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _stepper('Columns', m.cols, (n) => _change(() => m.cols = n)),
              _stepper('Rows', m.rows, (n) => _change(() => m.rows = n)),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Fog of war'),
                value: m.fog,
                onChanged: (on) => _change(() => m.fog = on),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('I accept players\' moves'),
                subtitle: const Text('Off: players move straight away'),
                value: m.approveMoves,
                onChanged: (on) => _change(() => m.approveMoves = on),
              ),
              Wrap(spacing: 6, runSpacing: 6, children: [
                OutlinedButton(onPressed: () => _addInitiativeTokens(m), child: const Text('TOKENS FROM INITIATIVE')),
                OutlinedButton(onPressed: () => _addToken(m), child: const Text('ADD A TOKEN')),
                OutlinedButton(onPressed: () => _saveToLibrary(m), child: const Text('SAVE TO MAP LIBRARY')),
                TextButton(
                  onPressed: () => _change(() {
                    camp.battleMaps.remove(m);
                    camp.activeBattleId = null;
                  }),
                  child: const Text('DELETE MAP'),
                ),
              ]),
            ]),
          ),
          if (sel != null)
            GamePanel(
              title: sel.name,
              highlight: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${sel.kind == 'pc' ? 'Hero' : sel.kind == 'monster' ? 'Monster' : 'Token'} · '
                    'speed ${v.speed[sel.id] ?? 30} ft · moved ${sel.movedFt} ft'),
                _stepper('Size', sel.size, (n) => _change(() => sel.size = n), min: 1, max: 4),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hidden from players'),
                  value: sel.hidden,
                  onChanged: (on) => _change(() => sel.hidden = on),
                ),
                Wrap(spacing: 6, children: [
                  for (final c in [..._pcColours, 0xFFC62828, 0xFF757575])
                    InkWell(
                      onTap: () => _change(() => sel.color = c),
                      child: CircleAvatar(radius: 10, backgroundColor: Color(c), child: sel.color == c ? const Icon(Icons.check, size: 12) : null),
                    ),
                ]),
                Row(children: [
                  TextButton(onPressed: () => _change(() => sel.movedFt = 0), child: const Text('RESET MOVEMENT')),
                  TextButton(
                    onPressed: () => _change(() {
                      m.tokens.remove(sel);
                      selectedTokenId = null;
                    }),
                    child: const Text('REMOVE'),
                  ),
                ]),
              ]),
            ),
          GamePanel(
            title: 'Spell areas',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (id, label) in const [('circle', 'Sphere'), ('cone', 'Cone'), ('line', 'Line'), ('cube', 'Cube')])
                  ChoiceChip(
                    label: Text(label),
                    selected: template.shape == id,
                    onSelected: (_) => setState(() {
                      template.shape = id;
                      tool = 'template';
                    }),
                  ),
              ]),
              _stepper(template.shape == 'circle' ? 'Radius ft' : 'Size ft', template.sizeFt,
                  (n) => setState(() => template.sizeFt = n), min: 5, max: 120),
              if (template.shape == 'cone' || template.shape == 'line')
                Row(children: [
                  const Text('Direction'),
                  Expanded(
                    child: Slider(
                      value: template.angle,
                      min: 0,
                      max: 315,
                      divisions: 7,
                      label: const ['right', 'down-right', 'down', 'down-left', 'left', 'up-left', 'up', 'up-right'][template.angle ~/ 45],
                      onChanged: (a) => setState(() => template.angle = a),
                    ),
                  ),
                ]),
              TextFormField(
                initialValue: template.label,
                decoration: const InputDecoration(labelText: 'Label (e.g. Fireball)'),
                onChanged: (t) => template.label = t,
              ),
              const SizedBox(height: 8),
              for (final a in m.templates)
                Row(children: [
                  Expanded(
                    child: Text('${a.label.isEmpty ? a.shape : a.label}: '
                        '${m.caughtBy(a).isEmpty ? 'nobody' : m.caughtBy(a).map((t) => t.name).join(', ')}'),
                  ),
                  if (widget.onAreaDamage != null && m.caughtBy(a).isNotEmpty)
                    TextButton(
                      onPressed: () => widget.onAreaDamage!(a, m.caughtBy(a)),
                      child: const Text('HIT THEM'),
                    ),
                  IconButton(onPressed: () => _change(() => m.templates.remove(a)), icon: const Icon(Icons.close, size: 18)),
                ]),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
