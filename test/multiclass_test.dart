import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/packs/aurora.dart';
import 'package:mead_hall/rules.dart';

Character hero(String rules, String classId, int level, {List<ExtraClass>? extra, String? subclassId}) => Character(
      name: 'Test',
      rules: rules,
      speciesId: 'human',
      classId: classId,
      subclassId: subclassId,
      backgroundId: rules == '2014' ? 'acolyte' : 'sage',
      level: level,
      baseScores: {'str': 15, 'dex': 13, 'con': 14, 'int': 13, 'wis': 13, 'cha': 13},
      extraClasses: extra,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Content.load();
    final pack = AuroraConverter(
      parseAuroraFile(File('test/fixtures/pack/test-pack.xml').readAsStringSync()),
      'Mead Hall Test Pack',
    ).convert();
    Content.packMerger = (set) {
      if (set.rules == '2014') mergePack(set, pack);
    };
    Content.rebuild();
  });

  tearDownAll(() {
    Content.packMerger = null;
    Content.rebuild();
  });

  group('multiclassing', () {
    test('fighter 5 / wizard 2', () {
      final c = hero('2014', 'fighter', 7, extra: [ExtraClass(classId: 'wizard', level: 2)]);
      final s = Sheet(c);
      expect(s.primaryLevel, 5);
      expect(s.multiclassed, isTrue);
      expect(s.classLabel, 'Fighter 5 / Wizard 2');
      expect(s.profBonus, 3);
      // Human: Con 15 (+2). Fighter 10+2 + 4x(6+2), Wizard 2x(4+2).
      expect(s.maxHp, 56);
      expect(s.hitDiceLabel, '5d10 + 2d6');
      expect(s.spellSlots.take(2), [3, 0]);
      expect(s.cantripsAllowed, 3);
      expect(s.spellsAllowed, 4); // Int 14 (+2) + wizard level 2
      expect(s.attacksPerAction, 2);
      expect(s.saveProf('str'), isTrue);
      expect(s.saveProf('int'), isFalse, reason: 'saves come from the first class only');
      expect(s.asiKeys.map((k) => k.$1), ['4']);
      expect(s.classFeatures.map((f) => f.name), containsAll(['Second Wind', 'Arcane Recovery (Wizard)']));
      expect(s.warnings, isEmpty);
      expect(s.classSpellList.any((x) => x.level > 1), isFalse, reason: 'wizard 2 only learns level 1 spells');
    });

    test('hit dice are spent largest first', () {
      final c = hero('2014', 'fighter', 7, extra: [ExtraClass(classId: 'wizard', level: 2)]);
      expect(Sheet(c).nextHitDie, 10);
      c.hitDiceUsed = 5;
      expect(Sheet(c).nextHitDie, 6);
      c.hitDiceUsed = 7;
      expect(Sheet(c).nextHitDie, isNull);
    });

    test('spell slots add up across casters', () {
      final cw = hero('2014', 'cleric', 6, extra: [ExtraClass(classId: 'wizard', level: 3)]);
      expect(Sheet(cw).spellSlots.take(4), [4, 3, 3, 0]);

      // Paladin 3 / Sorcerer 2: 2014 rounds the paladin down, 2024 rounds up.
      final ps14 = hero('2014', 'paladin', 5, extra: [ExtraClass(classId: 'sorcerer', level: 2)]);
      expect(Sheet(ps14).spellSlots.take(3), [4, 2, 0]);
      final ps24 = hero('2024', 'paladin', 5, extra: [ExtraClass(classId: 'sorcerer', level: 2)]);
      expect(Sheet(ps24).spellSlots.take(3), [4, 3, 0]);

      // Warlock 2 / Sorcerer 3: Pact Magic slots are added on top.
      final ws = hero('2014', 'warlock', 5, extra: [ExtraClass(classId: 'sorcerer', level: 3)]);
      final s = Sheet(ws);
      expect(s.spellSlots.take(3), [6, 2, 0]);
      expect(s.pactMagic, isFalse);
      expect(s.pactSlots, (1, 2));
      expect(s.casterParts.length, 2);
    });

    test('each spell uses the ability of its class', () {
      final c = hero('2014', 'cleric', 2, extra: [ExtraClass(classId: 'wizard', level: 1)]);
      c.baseScores = {'str': 10, 'dex': 10, 'con': 10, 'int': 16, 'wis': 12, 'cha': 8};
      final s = Sheet(c);
      final magicMissile = s.content.spellById('magic-missile')!;
      final bless = s.content.spellById('bless')!;
      expect(s.abilityFor(magicMissile), 'int');
      expect(s.abilityFor(bless), 'wis');
      expect(s.spellSaveDcFor(magicMissile), greaterThan(s.spellSaveDcFor(bless)));
    });

    test('multiclass skills, proficiencies and ability checks', () {
      final c = hero('2014', 'fighter', 2, extra: [ExtraClass(classId: 'rogue', level: 1)]);
      var s = Sheet(c);
      expect(s.problems.any((p) => p.contains('multiclassing into Rogue')), isTrue);
      c.extraClasses.first.skills = ['stealth'];
      s = Sheet(c);
      expect(s.problems.any((p) => p.contains('multiclassing into Rogue')), isFalse);
      expect(s.skillProfs, contains('stealth'));

      final w = hero('2014', 'wizard', 2, extra: [ExtraClass(classId: 'fighter', level: 1)]);
      w.baseScores = {'str': 8, 'dex': 8, 'con': 14, 'int': 16, 'wis': 10, 'cha': 10};
      final ws = Sheet(w);
      expect(ws.warnings.single, contains('Fighter needs Str 13 or Dex 13'));
      expect(ws.armorProficiencies, containsAll(['light-armor', 'medium-armor', 'shields']));
      expect(ws.armorProficiencies, isNot(contains('heavy-armor')));
      final longsword = ws.content.weaponById('longsword')!;
      expect(ws.weaponProficient(longsword), isTrue);
    });

    test('too many levels in other classes is a problem', () {
      final c = hero('2014', 'fighter', 3, extra: [ExtraClass(classId: 'wizard', level: 3)]);
      expect(Sheet(c).problems.any((p) => p.contains('use up all')), isTrue);
    });

    test('ASIs for each class have their own keys', () {
      final c = hero('2014', 'fighter', 8, extra: [ExtraClass(classId: 'wizard', level: 4)]);
      final s = Sheet(c);
      expect(s.asiKeys.map((k) => k.$1), ['4', 'wizard:4']);
      c.asi['wizard:4'] = AsiChoice(kind: 'asi', bonus: {'int': 2});
      expect(Sheet(c).score('int'), 16); // 13 + 1 human + 2
    });
  });

  group('feature picks', () {
    test('2014 warlock invocations and pact boon', () {
      final c = hero('2014', 'warlock', 5);
      var s = Sheet(c);
      final inv = s.choiceSlots.firstWhere((x) => x.key == 'warlock:eldritch-invocations');
      expect(inv.allowed, 3);
      expect(inv.group.options.length, greaterThan(20));
      expect(inv.available.length, lessThan(inv.group.options.length), reason: 'some need a higher level');
      expect(s.choiceSlots.any((x) => x.key == 'warlock:pact-boon' && x.allowed == 1), isTrue);
      expect(s.problems.any((p) => p.contains('Eldritch Invocations')), isTrue);
      c.choices['warlock:eldritch-invocations'] = [
        'eldritch-invocation-agonizing-blast',
        'eldritch-invocation-armor-of-shadows',
        'eldritch-invocation-devils-sight',
      ];
      s = Sheet(c);
      expect(s.problems.any((p) => p.contains('Eldritch Invocations')), isFalse);
      expect(s.classFeatures.map((f) => f.name), contains('Eldritch Invocations: Agonizing Blast'));
    });

    test('2014 sorcerer metamagic counts grow', () {
      final slot3 = Sheet(hero('2014', 'sorcerer', 3)).choiceSlots.firstWhere((x) => x.group.id == 'metamagic');
      final slot10 = Sheet(hero('2014', 'sorcerer', 10)).choiceSlots.firstWhere((x) => x.group.id == 'metamagic');
      expect(slot3.allowed, 2);
      expect(slot10.allowed, 3);
    });

    test('2024 picks without an option list are written in', () {
      final c = hero('2024', 'sorcerer', 2);
      final s = Sheet(c);
      final mm = s.choiceSlots.firstWhere((x) => x.group.id == 'metamagic');
      expect(mm.group.freeText, isTrue);
      expect(mm.allowed, 2);
      expect(s.problems.any((p) => p.contains('Metamagic')), isFalse);
      c.choices[mm.key] = ['Quickened Spell', 'Twinned Spell'];
      expect(Sheet(c).classFeatures.any((f) => f.name == 'Metamagic' && f.text.contains('Twinned')), isTrue);
    });

    test('imported class picks open up by level', () {
      final c = hero('2014', 'geomancer', 3, subclassId: 'pk-id_test_archetype_granite');
      var slot = Sheet(c).choiceSlots.firstWhere((x) => x.key == 'geomancer:earth-secret');
      expect(slot.allowed, 2);
      expect(slot.available.map((o) => o.name), ['Stone Tongue', 'Sand Step']);
      c.level = 5;
      slot = Sheet(c).choiceSlots.firstWhere((x) => x.key == 'geomancer:earth-secret');
      expect(slot.allowed, 3);
      expect(slot.available.map((o) => o.name), contains('Quake Heart'));
    });
  });

  group('granted spells and special rules', () {
    test('domain spells are always prepared', () {
      final s = Sheet(hero('2014', 'cleric', 3, subclassId: 'life'));
      final names = s.grantedSpells.map((g) => g.spell.name).toList();
      expect(names, containsAll(['Bless', 'Cure Wounds', 'Lesser Restoration', 'Spiritual Weapon']));
      expect(s.grantedSpells.every((g) => g.prepared), isTrue);
    });

    test('land druid circle spells follow the chosen terrain', () {
      final c = hero('2014', 'druid', 3, subclassId: 'land');
      var s = Sheet(c);
      expect(s.grantedSpells, isEmpty);
      expect(s.problems.any((p) => p.contains('Circle of the Land')), isTrue);
      c.choices['druid:land:circle-of-the-land'] = ['circle-of-the-land-arctic'];
      s = Sheet(c);
      expect(s.grantedSpells.map((g) => g.spell.name), containsAll(['Hold Person', 'Spike Growth']));
      expect(s.grantedSpells.any((g) => g.spell.name == 'Sleet Storm'), isFalse, reason: 'that one is at level 5');
    });

    test('warlock patron spells are added to the list, not prepared', () {
      final s = Sheet(hero('2014', 'warlock', 3, subclassId: 'fiend'));
      final burning = s.grantedSpells.firstWhere((g) => g.spell.name == 'Burning Hands');
      expect(burning.prepared, isFalse);
      expect(s.classSpellList.any((x) => x.name == 'Burning Hands'), isTrue);
    });

    test('pack subclass and race spells', () {
      final c = hero('2014', 'geomancer', 5, subclassId: 'pk-id_test_archetype_granite');
      c.speciesId = 'pk-id_test_race_stoneborn';
      c.subraceId = 'pk-id_test_sub_race_hill_stoneborn';
      final names = Sheet(c).grantedSpells.map((g) => g.spell.name).toList();
      expect(names, containsAll(['Stone Rain', 'Shield', 'Pebble Shot']));
      c.level = 4;
      expect(Sheet(c).grantedSpells.any((g) => g.spell.name == 'Stone Rain'), isFalse);
    });

    test('third caster school limits', () {
      final set = Content.of('2014');
      final rc = set.classById('fighter')!.subclasses.firstWhere((x) => x.name == 'Rune Carver');
      expect(rc.castingSchools, ['abjuration', 'evocation']);
      expect(rc.anySchoolByLevel[3], 1);
      final c = hero('2014', 'fighter', 3, subclassId: rc.id)..spells = ['charm-person', 'sleep', 'magic-missile'];
      expect(Sheet(c).problems.any((p) => p.contains('outside abjuration and evocation')), isTrue);
      c.spells = ['charm-person', 'shield', 'magic-missile'];
      expect(Sheet(c).problems.any((p) => p.contains('outside')), isFalse);
    });

    test('pack feats with fixed bonuses', () {
      final c = Character(
        name: 'Vary',
        rules: '2014',
        speciesId: 'pk-id_test_race_variant_stoneborn',
        speciesAbilityPicks: ['str', 'dex'],
        speciesSkills: ['stealth'],
        classId: 'fighter',
        backgroundId: 'acolyte',
        originFeatId: 'pk-id_test_feat_rock_steady',
        baseScores: {'str': 15, 'dex': 14, 'con': 13, 'int': 10, 'wis': 10, 'cha': 8},
      );
      final s = Sheet(c);
      expect(s.score('con'), 14);
      expect(s.speed, 30);
    });

    test('pack class multiclass rules', () {
      final geo = Content.of('2014').classById('geomancer')!;
      expect(geo.multiclassProficiencies, ['Light Armor']);
      expect(geo.multiclassArmor, ['light-armor']);
      expect(geo.multiclassSkills, 1);
      expect(geo.multiclassNeeds, {'wis': 13});
    });
  });
}
