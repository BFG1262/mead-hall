import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/battle/battle.dart';
import 'package:mead_hall/screens/dm/campaign.dart';

void main() {
  test('movement range: diagonals, walls, difficult terrain and enemies', () {
    final m = BattleMap(cols: 10, rows: 10);
    final hero = MapToken(name: 'Hero', kind: 'pc', x: 0, y: 0);
    m.tokens.add(hero);
    var r = m.reachable(hero, 30);
    expect(r[cellKey(6, 6)], 30); // diagonals cost 5 ft
    expect(r.containsKey(cellKey(7, 0)), isFalse);

    m.walls.addAll([cellKey(1, 0), cellKey(1, 1), cellKey(1, 2)]);
    r = m.reachable(hero, 15);
    expect(r.containsKey(cellKey(1, 1)), isFalse);
    expect(r.containsKey(cellKey(2, 1)), isFalse);
    // Round the bottom of the wall: down 2, diagonal past it, then up 2 = 5 squares.
    expect(m.reachable(hero, 25)[cellKey(2, 1)], 25);
    m.walls.clear();

    m.difficult.add(cellKey(1, 0));
    r = m.reachable(hero, 10);
    expect(r[cellKey(1, 0)], 10);

    // An enemy blocks its square; an ally can be passed but not stood on.
    m.difficult.clear();
    final orc = MapToken(name: 'Orc', kind: 'monster', x: 1, y: 0);
    final ally = MapToken(name: 'Ally', kind: 'pc', x: 0, y: 1);
    m.tokens.addAll([orc, ally]);
    r = m.reachable(hero, 5);
    expect(r.containsKey(cellKey(1, 0)), isFalse);
    expect(r.containsKey(cellKey(0, 1)), isFalse);
    expect(r.containsKey(cellKey(1, 1)), isTrue);
  });

  test('spell areas catch the right squares', () {
    final m = BattleMap(cols: 20, rows: 20);
    final fireball = AreaTemplate(shape: 'circle', x: 10, y: 10, sizeFt: 20);
    final cells = fireball.cells(20, 20);
    expect(cells.contains(cellKey(9, 9)), isTrue);
    expect(cells.contains(cellKey(13, 9)), isTrue); // 3.5 squares away
    expect(cells.contains(cellKey(15, 10)), isFalse);
    final cone = AreaTemplate(shape: 'cone', x: 0.5, y: 10.5, sizeFt: 15, angle: 0);
    final cc = cone.cells(20, 20);
    expect(cc.contains(cellKey(3, 10)), isTrue);
    expect(cc.contains(cellKey(4, 10)), isFalse);
    expect(cc.contains(cellKey(0, 10)), isFalse);
    final line = AreaTemplate(shape: 'line', x: 0.5, y: 0.5, sizeFt: 30, angle: 0);
    expect(line.cells(20, 20).length, 6);
    m.tokens.add(MapToken(name: 'Goblin', x: 10, y: 10));
    m.tokens.add(MapToken(name: 'Far', x: 0, y: 0));
    expect(m.caughtBy(fireball).map((t) => t.name), ['Goblin']);
  });

  test('players and the TV get no secrets', () {
    final m = BattleMap(fog: true, revealed: {cellKey(5, 5)});
    m.tokens.addAll([
      MapToken(id: 'p', name: 'Hero', kind: 'pc', x: 0, y: 0),
      MapToken(id: 'g', name: 'Goblin', kind: 'monster', x: 5, y: 5),
      MapToken(id: 'o', name: 'Ogre', kind: 'monster', x: 8, y: 8),
      MapToken(id: 'h', name: 'Spy', kind: 'other', x: 5, y: 5, hidden: true),
    ]);
    m.pending = {'token': 'p', 'x': 1, 'y': 1};
    final v = BattleView(map: m, health: {'p': 0.5, 'g': 0.2, 'o': 1}, bloodied: {'g': true}).forPlayers();
    expect(v.map.tokens.map((t) => t.id), ['p', 'g']);
    expect(v.health['p'], 0.5);
    expect(v.health['g'], isNull);
    expect(v.bloodied['g'], isTrue);
    expect(v.map.pending, isNull);
    final back = BattleView.fromJson(v.toJson());
    expect(back.map.tokens.length, 2);
    expect(back.map.revealed, {cellKey(5, 5)});
  });

  test('battle maps are saved with the campaign', () {
    final camp = Campaign(battleMaps: [BattleMap(name: 'Bridge', walls: {cellKey(1, 1)})]);
    camp.activeBattleId = camp.battleMaps.first.id;
    final back = Campaign.fromJson(camp.toJson());
    expect(back.activeBattle?.name, 'Bridge');
    expect(back.activeBattle?.walls, {cellKey(1, 1)});
    expect(walkSpeed('30 ft., fly 60 ft.'), 30);
    expect(sizeSquares('Large'), 2);
  });
}
