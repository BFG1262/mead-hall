import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/dice.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/updater.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Content.load();
  });

  test('ability modifiers', () {
    expect(abilityMod(8), -1);
    expect(abilityMod(10), 0);
    expect(abilityMod(15), 2);
    expect(abilityMod(16), 3);
  });

  test('dice expressions parse', () {
    final e = DiceExpr.parse('2d6 + 1d4 - 1');
    expect(e.dieCount, 3);
    expect(e.modifier, -1);
    expect(DiceExpr.parse('1d8+3').doubled().toString(), '2d8 + 3');
  });

  test('all content loads for both rulesets', () {
    for (final r in ['2014', '2024']) {
      final c = Content.of(r);
      expect(c.species.length, 9, reason: r);
      expect(c.classes.length, 12, reason: r);
      expect(c.spells.length, greaterThan(300), reason: r);
      expect(c.monsters.length, greaterThan(300), reason: r);
      for (final cls in c.classes) {
        expect(cls.levels.length, 20, reason: '${cls.name} $r');
        expect(cls.subclasses, isNotEmpty, reason: '${cls.name} $r');
      }
    }
  });

  test('2014 human fighter', () {
    final c = Character(
      name: 'Test',
      rules: '2014',
      speciesId: 'human',
      classId: 'fighter',
      backgroundId: 'acolyte',
      baseScores: {'str': 15, 'dex': 14, 'con': 13, 'int': 12, 'wis': 10, 'cha': 8},
      classSkills: ['athletics', 'perception'],
      fightingStyleId: 'fighter-fighting-style-defense',
      armorId: 'chain-mail',
      shield: true,
      weaponIds: ['longsword'],
    );
    final s = Sheet(c);
    expect(s.score('str'), 16);
    expect(s.maxHp, 12);
    expect(s.armorClass, 19);
    expect(s.attacks.first.toHit, 5);
    expect(s.resources.containsKey('Second Wind'), isTrue);
    expect(s.problems, isEmpty);
  });

  test('2014 hill dwarf cleric level 5 casts spells', () {
    final c = Character(
      name: 'Bruni',
      rules: '2014',
      speciesId: 'dwarf',
      subraceId: 'hill-dwarf',
      classId: 'cleric',
      backgroundId: 'acolyte',
      level: 5,
      baseScores: {'str': 14, 'dex': 10, 'con': 13, 'int': 8, 'wis': 15, 'cha': 12},
      classSkills: ['medicine', 'history'],
    );
    final s = Sheet(c);
    expect(s.score('wis'), 16);
    expect(s.score('con'), 15);
    expect(s.spellSaveDc, 8 + 3 + 3);
    expect(s.spellSlots.take(3), [4, 3, 2]);
    expect(s.cantripsAllowed, 4);
    expect(s.spellsAllowed, 3 + 5);
    expect(s.maxHp, 8 + 2 + 4 * (5 + 2) + 5); // dwarven toughness +1/level
  });

  test('2024 human fighter with soldier background', () {
    final c = Character(
      name: 'Test',
      rules: '2024',
      level: 3,
      speciesId: 'human',
      classId: 'fighter',
      subclassId: 'champion',
      backgroundId: 'soldier',
      backgroundBonus: {'str': 2, 'con': 1},
      baseScores: {'str': 15, 'dex': 14, 'con': 13, 'int': 12, 'wis': 10, 'cha': 8},
      classSkills: ['perception', 'survival'],
      speciesSkills: ['stealth'],
      originFeatId: 'alert',
      fightingStyleId: 'archery',
      masteries: ['longsword', 'longbow', 'handaxe'],
      weaponIds: ['longbow'],
    );
    final s = Sheet(c);
    expect(s.score('str'), 17);
    expect(s.critRange, 19);
    expect(s.initiative, 4);
    expect(s.attacks.first.toHit, 6);
    expect(s.resources['Second Wind']?.max, 2);
    expect(s.problems, isEmpty);
  });

  test('cantrips scale with level', () {
    final c = Character(rules: '2024', classId: 'wizard', level: 5, speciesId: 'elf');
    final s = Sheet(c);
    final fireBolt = s.content.spellById('fire-bolt')!;
    expect(s.cantripDamage(fireBolt), '2d10');
    final c14 = Character(rules: '2014', classId: 'wizard', level: 11, speciesId: 'elf');
    expect(Sheet(c14).cantripDamage(Content.of('2014').spellById('fire-bolt')!), '3d10');
  });

  test('upcast fireball', () {
    final c = Character(rules: '2024', classId: 'wizard', level: 9, speciesId: 'elf');
    final s = Sheet(c);
    expect(s.spellDamage(s.content.spellById('fireball')!, 4), '9d6');
  });

  test('update version comparison', () {
    expect(compareVersions('v0.3.10', '0.3.9'), greaterThan(0));
    expect(compareVersions('0.3.9', '0.3.9'), 0);
    expect(compareVersions('v0.4.1', '0.3.20'), greaterThan(0));
    expect(compareVersions('0.3.8', '0.3.9'), lessThan(0));
  });

  test('old v0.1 character files still load', () {
    final c = Character.fromJson({
      'id': 'x',
      'name': 'Old',
      'rules': '2014',
      'speciesId': 'human-2014',
      'classId': 'fighter-2014',
      'backgroundId': 'acolyte-2014',
    });
    final s = Sheet(c);
    expect(s.species?.name, 'Human');
    expect(s.charClass?.name, 'Fighter');
  });
}
