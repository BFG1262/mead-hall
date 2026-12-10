import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/battle/battle.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/screens/dm/battle_tab.dart';
import 'package:mead_hall/screens/dm/campaign.dart';
import 'package:mead_hall/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> data;

  setUpAll(() async {
    await Content.load();
    data = jsonDecode(File('assets/starter/starter.json').readAsStringSync()) as Map<String, dynamic>;
  });

  test('the four starter heroes are complete level 10 characters', () {
    final heroes = [for (final h in data['heroes'] as List) Character.fromJson(h as Map<String, dynamic>)];
    expect(heroes.length, 4);
    for (final c in heroes) {
      final s = Sheet(c);
      expect(c.level, 10);
      expect(s.problems, isEmpty, reason: '${c.name}: ${s.problems}');
      expect(s.maxHp, greaterThan(60), reason: c.name);
      // Every spell they know is a real spell.
      for (final id in [...c.cantrips, ...c.spells, ...c.spellbook]) {
        expect(s.content.spellById(id), isNotNull, reason: '${c.name}: $id');
      }
      if (c.id == 'starter-torvald') expect(s.armorClass, 19, reason: 'plate 18 + Defense (second style)');
      // ignore: avoid_print
      print('${c.name}: ${s.classLabel} ${c.level}, HP ${s.maxHp}, AC ${s.armorClass}');
    }
  });

  test('the starter campaign loads, and every fight has its monsters and map', () {
    final camp = Campaign.fromJson(data['campaign'] as Map<String, dynamic>);
    final rules = Content.of('2014');
    expect(camp.name, 'The Drowned Lantern');
    expect(camp.partyIds.length, 4);
    expect(camp.encounters.length, greaterThanOrEqualTo(4));
    for (final e in camp.encounters) {
      for (final id in e.monsters.keys) {
        expect(rules.monsterById(id), isNotNull, reason: '${e.name}: $id');
      }
      if (e.battleMapId != null) {
        expect(camp.battleMaps.any((m) => m.id == e.battleMapId), isTrue, reason: e.name);
      }
    }
    for (final m in camp.battleMaps) {
      expect(m.pcStart.length, greaterThanOrEqualTo(4), reason: m.name);
      for (final k in [...m.pcStart, ...m.foeStart]) {
        final (x, y) = parseCell(k);
        expect(m.inside(x, y), isTrue);
        expect(m.walls.contains(k), isFalse, reason: '${m.name} start $k is a wall');
      }
    }
    // Journal pages link to real pages and real fights.
    final ids = {for (final p in camp.journal) p.id};
    final fights = {for (final e in camp.encounters) e.id};
    for (final p in camp.journal) {
      for (final l in p.links) {
        expect(ids.contains(l), isTrue, reason: '${p.title} links to $l');
      }
      for (final line in p.body.split('\n')) {
        if (line.startsWith('@fight ')) expect(fights.contains(line.substring(7).trim()), isTrue, reason: line);
      }
    }
    expect(camp.journal.where((p) => p.kind == 'adventure').length, greaterThanOrEqualTo(10));
  });

  test('round trip keeps spawn squares and the encounter map', () {
    final camp = Campaign.fromJson(data['campaign'] as Map<String, dynamic>);
    final again = Campaign.fromJson(jsonDecode(jsonEncode(camp.toJson())) as Map<String, dynamic>);
    expect(again.battleMaps.first.pcStart, camp.battleMaps.first.pcStart);
    expect(again.encounters.first.battleMapId, camp.encounters.first.battleMapId);
  });

  test('starting a fight puts heroes and monsters on their start squares', () {
    final camp = Campaign.fromJson(data['campaign'] as Map<String, dynamic>);
    final rules = Content.of('2014');
    final e = camp.encounters.firstWhere((x) => x.id == 'sa-fight-4');
    final m = camp.battleMaps.firstWhere((x) => x.id == e.battleMapId);
    for (final id in camp.partyIds) {
      camp.combatants.add(Combatant(name: id, kind: 'pc', characterId: id));
    }
    e.monsters.forEach((id, n) {
      for (var i = 0; i < n; i++) {
        camp.combatants.add(Combatant(name: id, kind: 'monster', monsterId: id));
      }
    });
    expect(placeInitiativeTokens(m, camp, rules), 6);
    final pcs = m.tokens.where((t) => t.kind == 'pc').map((t) => cellKey(t.x, t.y)).toSet();
    expect(pcs, m.pcStart.toSet());
    final aboleth = m.tokens.firstWhere((t) => t.name == 'aboleth');
    expect(aboleth.size, 2);
    // Nobody overlaps a wall.
    for (final t in m.tokens) {
      for (var dx = 0; dx < t.size; dx++) {
        for (var dy = 0; dy < t.size; dy++) {
          expect(m.walls.contains(cellKey(t.x + dx, t.y + dy)), isFalse, reason: t.name);
        }
      }
    }
    // Pressing it again adds nobody.
    expect(placeInitiativeTokens(m, camp, rules), 0);
  });

  test('campaign library: the old single campaign moves in, and campaigns can be made, opened and deleted', () async {
    final tmp = Directory.systemTemp.createTempSync('meadhall-camps');
    Storage.overrideDir = tmp;
    File('${tmp.path}/campaign.json').writeAsStringSync(jsonEncode({'name': 'Old game', 'session': 4}));
    final first = await CampaignStorage.load();
    expect(first['name'], 'Old game');
    expect(File('${tmp.path}/campaign.json').existsSync(), isFalse);
    final oldId = await CampaignStorage.currentId();

    final starter = Map<String, dynamic>.from(data['campaign'] as Map);
    final newId = await CampaignStorage.create(starter);
    expect(await CampaignStorage.currentId(), newId);
    expect((await CampaignStorage.load())['name'], 'The Drowned Lantern');
    final list = await CampaignStorage.list();
    expect(list.map((c) => c.name).toSet(), {'Old game', 'The Drowned Lantern'});

    await CampaignStorage.open(oldId);
    expect((await CampaignStorage.load())['session'], 4);
    await CampaignStorage.delete(newId);
    expect((await CampaignStorage.list()).length, 1);
    Storage.overrideDir = null;
  });
}
