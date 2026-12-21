import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/screens/dm/builtin_tables.dart';
import 'package:mead_hall/battle/battle.dart';
import 'package:mead_hall/screens/dm/campaign.dart';
import 'package:mead_hall/screens/dm/combat_live.dart';
import 'package:mead_hall/screens/dm/session_tools.dart';
import 'package:mead_hall/screens/dm/loot_panel.dart';
import 'package:mead_hall/screens/dm/tables_tab.dart';
import 'package:mead_hall/screens/level_up_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(Content.load);

  test('encounter difficulty, 2014 and 2024', () {
    // Four level 3 heroes vs four 50 XP goblins: 200 XP x2 = 400 adjusted.
    final r14 = rateEncounter([3, 3, 3, 3], [50, 50, 50, 50], '2014');
    expect(r14.xp, 200);
    expect(r14.adjusted, 400);
    expect(r14.difficulty, 'Easy'); // easy 300, medium 600
    final hard = rateEncounter([3, 3, 3, 3], [450, 450, 50], '2014');
    expect(hard.difficulty, 'Deadly'); // 950 x 2 = 1900 >= 1600
    final r24 = rateEncounter([3, 3, 3, 3], [50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50], '2024');
    expect(r24.xp, 600);
    expect(r24.difficulty, 'Low'); // low 600, moderate 900
    expect(rateEncounter([3, 3, 3, 3], [2000], '2024').difficulty, 'Beyond high');
    expect(rateEncounter([], [100], '2014').thresholds, isEmpty);
  });

  test('durations, recharge and uses', () {
    expect(durationRounds('Concentration, up to 1 minute'), 10);
    expect(durationRounds('1 round'), 1);
    expect(durationRounds('Up to 10 minutes'), 100);
    expect(durationRounds('1 hour'), 600);
    expect(durationRounds('Instantaneous'), isNull);
    expect(rechargeOn('Fire Breath (Recharge 5–6)'), 5);
    expect(rechargeOn('Bite'), isNull);
    expect(usesPerDay('Fireball (3/Day)'), 3);
    expect(legendaryCount('The dragon can take 3 legendary actions'), 3);
  });

  test('timers tick at the start of the turn and clear conditions', () {
    final c = Combatant(name: 'Goblin', kind: 'monster', conditions: ['Poisoned'], timers: [
      EffectTimer('Poisoned', 2, condition: true),
      EffectTimer('Bless', 1),
    ]);
    expect(c.tickTimers(), ['Bless']);
    expect(c.conditions, ['Poisoned']);
    expect(c.tickTimers(), ['Poisoned']);
    expect(c.conditions, isEmpty);
    expect(c.timers, isEmpty);
  });

  test('random tables: weights, nesting, dice and import', () {
    final t = RandomTable(name: 'T', entries: ['9x common', 'rare']);
    final rng = Random(1);
    final rolls = [for (var i = 0; i < 200; i++) t.roll(rng)];
    expect(rolls.where((r) => r == 'common').length, greaterThan(150));
    final inner = RandomTable(name: 'Inner', entries: ['owl']);
    final outer = RandomTable(name: 'Outer', entries: ['a {Inner} with 2d6 coins']);
    final r = rollOnTable(outer, [inner, outer], Random(2));
    expect(r, startsWith('a owl with '));
    expect(r, contains('(2d6) coins'));
    final csv = RandomTable.fromText('Loot', '# comment\n1,Gold\n2-3,"A sword"\nJust a line\n\n');
    expect(csv.entries, ['Gold', 'A sword', 'Just a line']);
    for (final b in builtinTables()) {
      expect(b.entries, isNotEmpty, reason: b.name);
      expect(rollOnTable(b, builtinTables()), isNotEmpty);
    }
  });

  test('session recap', () {
    final camp = Campaign();
    camp.addLog('start', 'Combat started');
    camp.addLog('damage', 'x', amount: 12, source: 'Brandr', target: 'Goblin 1');
    camp.addLog('damage', 'x', amount: 5, source: 'Elowen', target: 'Goblin 2');
    camp.addLog('down', 'x', source: 'monster', target: 'Goblin 1');
    camp.addLog('down', 'x', source: 'monster', target: 'Goblin 2');
    camp.addLog('down', 'x', source: 'pc', target: 'Elowen');
    camp.addLog('crit', 'x', source: 'Brandr');
    camp.addLog('end', 'x', amount: 4);
    camp.addLog('loot', 'Split 100 gp: 50 gp each.');
    final r = sessionRecap(camp);
    expect(r, contains('One fight, 4 rounds'));
    expect(r, contains('Defeated: 2 Goblin'));
    expect(r, contains('Went down: Elowen'));
    expect(r, contains('Biggest hit: 12 by Brandr on Goblin 1'));
    expect(r, contains('Critical hits: 1'));
    expect(r, contains('Split 100 gp'));
    camp.session++;
    expect(sessionRecap(camp), contains('Nothing was logged'));
  });

  test('campaign keeps everything when saved and loaded', () {
    final camp = Campaign(
      encounters: [PlannedEncounter(name: 'Ambush', monsters: {'goblin': 4})],
      journal: [JournalEntry(kind: 'npc', title: 'Old Tom', links: ['x'])],
      tables: [RandomTable(name: 'Mine', entries: ['a', 'b'])],
      maps: [MapItem(name: 'Cave', path: '/tmp/cave.png', reveals: [[0, 0, 0.5, 0.5]])],
      lootGold: 50,
      lootItems: ['Rope'],
      combatants: [Combatant(name: 'Orc', kind: 'monster', timers: [EffectTimer('Prone', 1, condition: true)], used: {'Breath (Recharge 5-6)': 1})],
    )..addLog('note', 'hello');
    final back = Campaign.fromJson(camp.toJson());
    expect(back.encounters.single.monsters, {'goblin': 4});
    expect(back.journal.single.links, ['x']);
    expect(back.tables.single.entries, ['a', 'b']);
    expect(back.maps.single.reveals.single, [0, 0, 0.5, 0.5]);
    expect(back.lootItems, ['Rope']);
    expect(back.log.single.text, 'hello');
    expect(back.combatants.single.timers.single.condition, isTrue);
    expect(back.combatants.single.used.length, 1);
  });

  test('loot, XP and levelling up', () {
    final c = Character(name: 'Hero', rules: '2014', speciesId: 'human', classId: 'fighter', backgroundId: 'acolyte');
    applyLoot(c, gold: 30, items: ['Rope', 'Torch'], xp: 300);
    expect(c.gold, greaterThanOrEqualTo(30));
    expect(c.inventory, contains('Rope\nTorch'));
    expect(c.xp, 300);
    expect(levelForXp(300), 2);
    expect(canLevelUp(c), isTrue);
    c.level = 2;
    expect(canLevelUp(c), isFalse);
    applyLoot(c, levels: 1);
    expect(canLevelUp(c), isTrue);
    final hp = Sheet(c).maxHp;
    c.hpAdjust = 3;
    expect(Sheet(c).maxHp, hp + 3);
  });

  test('wizard spellbook and daily preparation', () {
    final c = Character(name: 'W', rules: '2014', speciesId: 'human', classId: 'wizard', backgroundId: 'acolyte', level: 3)
      ..spellbook = ['magic-missile', 'shield', 'sleep']
      ..spells = ['magic-missile', 'mage-armor'];
    final s = Sheet(c);
    expect(s.usesSpellbook, isTrue);
    expect(s.spellbookFree, 10);
    expect(s.spellbookSpells.map((x) => x.id), containsAll(['magic-missile', 'shield', 'sleep', 'mage-armor']));
    expect(s.preparesDaily, isTrue);
    final sorc = Sheet(Character(name: 'S', rules: '2014', speciesId: 'human', classId: 'sorcerer', backgroundId: 'acolyte'));
    expect(sorc.preparesDaily, isFalse);
    expect(sorc.usesSpellbook, isFalse);
  });

  test('wild shape limits', () {
    Character druid(int level, [String? sub]) =>
        Character(name: 'D', rules: '2014', speciesId: 'human', classId: 'druid', backgroundId: 'acolyte', level: level, subclassId: sub);
    expect(Sheet(druid(1)).wildShapeLimits, isNull);
    expect(Sheet(druid(2)).wildShapeLimits, (0.25, false, false));
    expect(Sheet(druid(4)).wildShapeLimits, (0.5, true, false));
    expect(Sheet(druid(8)).wildShapeLimits, (1, true, true));
    final beasts = Content.of('2014').monsters.where((m) => m.type.toLowerCase().contains('beast'));
    expect(beasts.length, greaterThan(20));
  });

  test('attacks: natural 20 always hits, natural 1 always misses, otherwise against AC', () {
    expect(resolveAttack(total: 14, natural: 10, ac: 15).hit, isFalse);
    expect(resolveAttack(total: 15, natural: 11, ac: 15).hit, isTrue);
    expect(resolveAttack(total: 30, natural: 1, ac: 10).hit, isFalse);
    final crit = resolveAttack(total: 21, natural: 20, ac: 25);
    expect(crit.hit && crit.crit, isTrue);
    expect(resolveAttack(total: 20, natural: 19, ac: 25, critFrom: 19).crit, isTrue);
  });

  test('monster saving throws come from the stat block, or the ability score', () {
    final rules = Content.of('2014');
    final aboleth = rules.monsterById('aboleth')!;
    expect(monsterSave(aboleth, 'con'), 6);
    expect(monsterSave(aboleth, 'dex'), -1);
  });

  test('campaign keeps roster, fallen heroes, side quest rewards, clocks, clues and NPC sheets', () {
    final camp = Campaign(name: 'Test')
      ..roster['h1'] = 'Torvald, level 10 Dwarf Fighter'
      ..fallen['h2'] = 'Eaten by a dragon'
      ..pending['h3'] = {'xp': 500, 'gold': 20, 'items': ['Potion of Healing'], 'story': 'Hunted a beast.'}
      ..present.add('h1')
      ..clocks.add(StoryClock(name: 'Spring tide', size: 6, filled: 2))
      ..clues.add(Clue(text: 'Calder wrote the letter', found: true))
      ..journal.add(JournalEntry(kind: 'npc', title: 'Bram', fields: {'voice': 'Deep', 'attitude': 'friendly'}, order: 3));
    final again = Campaign.fromJson(jsonDecode(jsonEncode(camp.toJson())) as Map<String, dynamic>);
    expect(again.roster['h1'], startsWith('Torvald'));
    expect(again.fallen['h2'], 'Eaten by a dragon');
    expect(again.pending['h3']!['xp'], 500);
    expect(again.present, ['h1']);
    expect(again.clocks.single.display, 'Spring tide: ##---- (2 of 6)');
    expect(again.clues.single.found, isTrue);
    expect(again.journal.single.fields['attitude'], 'friendly');
    expect(again.journal.single.order, 3);
  });

  test('ending a session: XP each from the log, and the recap reads the session page', () {
    final camp = Campaign(name: 'Saltmere');
    camp.addLog('xp', 'Awarded 1000 XP: 250 each.', amount: 250);
    camp.addLog('xp', 'Awarded 400 XP: 100 each.', amount: 100);
    expect(sessionXpEach(camp), 350);
    camp.journal.add(JournalEntry(
        kind: 'session',
        title: 'Session 1 (2026-12-10)',
        body: '## At the table\nTorvald, Pip\n\n## What happened\nThe heroes reached Saltmere.\n\n## Recap from the log\n- One fight.'));
    final text = previouslyOn(camp);
    expect(text, startsWith('Previously, in Saltmere...'));
    expect(text, contains('The heroes reached Saltmere.'));
    expect(text, contains('One fight.'));
    expect(randomSideQuest('Pip', Random(1)), contains('Pip'));
  });

  test('closed doors block movement, open doors and water do not (water costs double)', () {
    final m = BattleMap(cols: 5, rows: 1);
    final t = MapToken(name: 'Hero', kind: 'pc', x: 0, y: 0);
    m.tokens.add(t);
    m.doors.add(cellKey(2, 0));
    expect(m.reachable(t, 30).containsKey(cellKey(3, 0)), isFalse);
    m.openDoors.add(cellKey(2, 0));
    expect(m.reachable(t, 30)[cellKey(3, 0)], 15);
    m.water.add(cellKey(1, 0));
    expect(m.reachable(t, 30)[cellKey(3, 0)], 20);
  });

  test('multiattack: how many of each attack, from the stat block', () {
    final rules = Content.of('2014');
    expect(multiattackPlan(rules.monsterById('aboleth')!), {'Tentacle': 3});
    expect(multiattackPlan(rules.monsterById('wight')!), {'Longsword': 2});
    final dragon = multiattackPlan(rules.monsterById('young-red-dragon')!);
    expect(dragon['Bite'], 1);
    expect(dragon['Claw'], 2);
    expect(multiattackPlan(rules.monsterById('veteran')!).values.fold<int>(0, (a, b) => a + b), greaterThanOrEqualTo(2));
  });
}
