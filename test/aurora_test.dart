import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/packs/aurora.dart';
import 'package:mead_hall/packs/pack_store.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/storage.dart';

const _fixture = 'test/fixtures/pack/test-pack.xml';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PackContent pack;

  setUpAll(() async {
    await Content.load();
    final elements = parseAuroraFile(File(_fixture).readAsStringSync());
    pack = AuroraConverter(elements, 'Mead Hall Test Pack').convert();
    Content.packMerger = (set) {
      if (set.rules == '2014') mergePack(set, pack);
    };
    Content.rebuild();
  });

  tearDownAll(() {
    Content.packMerger = null;
    Content.rebuild();
  });

  test('reads the element file', () {
    final elements = parseAuroraFile(File(_fixture).readAsStringSync());
    expect(elements.length, greaterThan(25));
    expect(parseAuroraFile('<not-elements/>'), isEmpty);
    expect(parseAuroraFile('this is not xml'), isEmpty);
    final race = elements.firstWhere((e) => e.name == 'Stoneborn');
    expect(race.description, 'Folk carved from the hills, slow to anger.\nSecond paragraph.');
  });

  test('races, subraces and variants', () {
    final set = Content.of('2014');
    expect(set.packNames, ['Mead Hall Test Pack']);
    final stone = set.species.firstWhere((s) => s.name == 'Stoneborn');
    expect(stone.source, 'Test Pack');
    expect(stone.speed, 25);
    expect(stone.abilityBonus, {'con': 2});
    expect(stone.skills, ['athletics']);
    expect(stone.languages, 'Common, Dwarvish, 1 more of your choice');
    expect(stone.traits.map((t) => t.name), containsAll(['Darkvision', 'Stone Skin']));
    expect(stone.subraces.map((s) => s.name), ['Hill Stoneborn']);
    expect(stone.subraces.first.abilityBonus, {'wis': 1});

    final variant = set.species.firstWhere((s) => s.name == 'Stoneborn Variant');
    expect(variant.speed, 25);
    expect(variant.abilityChoiceCount, 2);
    expect(variant.abilityChoiceFrom, ['str', 'dex']);
    expect(variant.skillChoices, 1);
    expect(variant.originFeat, isTrue);

    final elf = set.species.firstWhere((s) => s.name == 'Elf');
    expect(elf.subraces.map((s) => s.name), containsAll(['High Elf', 'Moon Elf']));
    expect(set.species.where((s) => s.name == 'Elf').length, 1);

    // 2024 rules are untouched.
    expect(Content.of('2024').species.any((s) => s.name == 'Stoneborn'), isFalse);
  });

  test('backgrounds, feats, spells and equipment', () {
    final set = Content.of('2014');
    final bg = set.backgrounds.firstWhere((b) => b.name == 'Quarry Worker');
    expect(bg.skills, ['athletics', 'survival']);
    expect(bg.tools, ['Masons Tools']);
    expect(bg.languages, '1 language of your choice');
    expect(bg.feature?.name, 'Stone Sense');
    expect(bg.tables['Personality Trait']?.length, 3);
    expect(bg.tables['Flaw'], ["I can't resist a shortcut."]);
    // SRD backgrounds have their tables too.
    expect(set.backgrounds.firstWhere((b) => b.name == 'Acolyte').tables['Ideal'], isNotEmpty);

    expect(set.feats.any((f) => f.name == 'Rock Steady'), isTrue);

    final pebble = set.spells.firstWhere((s) => s.name == 'Pebble Shot');
    expect(pebble.level, 0);
    expect(pebble.attack, 'ranged');
    expect(pebble.damage?.bySlot?['0'], '1d8');
    expect(pebble.damage?.type, 'bludgeoning');
    expect(pebble.classes, containsAll(['sorcerer', 'wizard', 'geomancer']));

    final rain = set.spells.firstWhere((s) => s.name == 'Stone Rain');
    expect(rain.save, 'dex');
    expect(rain.upcast, '1d6');
    expect(rain.concentration, isTrue);
    expect(rain.components, 'V, S, M (a pebble)');
    expect(rain.higher, contains('4th level or higher'));
    expect(rain.text, isNot(contains('At Higher Levels')));

    final mend = set.spells.firstWhere((s) => s.name == 'Mend Stone');
    expect(mend.heal, {'1': '1d8 + MOD'});
    expect(mend.upcast, '1d8');
    expect(mend.ritual, isTrue);
    expect(mend.castingTime, '1 Bonus Action');

    final fireballs = set.spells.where((s) => s.name == 'Fireball').toList();
    expect(fireballs.length, 1);
    expect(fireballs.first.classes, contains('geomancer'));
    expect(fireballs.first.source, 'SRD 5.1');

    final hammer = set.weapons.firstWhere((w) => w.name == 'Quarry Hammer');
    expect(hammer.category, 'martial');
    expect(hammer.damage, '2d6');
    expect(hammer.damageType, 'bludgeoning');
    expect(hammer.ranged, isFalse);
    expect(hammer.properties, containsAll(['two-handed', 'heavy']));

    final plate = set.armor.firstWhere((a) => a.name == 'Slate Plate');
    expect(plate.type, 'heavy');
    expect(plate.ac, 17);
    expect(plate.dexMax, 0);
    expect(plate.strReq, 15);
    expect(plate.stealthDis, isTrue);

    final kit = set.items.firstWhere((i) => i.name == 'Chisel Kit');
    expect(kit.cost, '5 gp');
    expect(kit.weight, 3);
    expect(kit.category, 'Tools');
    expect(set.items.firstWhere((i) => i.name == 'Ring of Stone').rarity, 'Uncommon');
  });

  test('a new class with spellcasting, limited uses and subclasses', () {
    final set = Content.of('2014');
    final geo = set.classById('geomancer')!;
    expect(geo.hitDie, 8);
    expect(geo.saves, ['con', 'wis']);
    expect(geo.skillCount, 2);
    expect(geo.armor, ['light-armor']);
    expect(geo.proficiencies, containsAll(['Light Armor', 'Simple Weapons']));
    expect(geo.spellAbility, 'wis');
    expect(geo.prepares, isFalse);
    expect(geo.caster, 'full');
    expect(geo.subclassLevel, 2);
    expect(geo.asiLevels, [4, 8]);
    expect(geo.at(1).slots.take(3), [2, 0, 0]);
    expect(geo.at(3).slots.take(3), [4, 2, 0]);
    expect(geo.at(5).slots.take(3), [4, 3, 2]);
    expect(geo.at(17).slots[8], 1);
    expect(geo.at(1).cantrips, 2);
    expect(geo.at(4).cantrips, 3);
    expect(geo.at(1).spellsKnown, 2);
    expect(geo.at(3).spellsKnown, 4);
    expect(geo.at(1).resources['Tremor']?.max, 2);
    expect(geo.at(5).resources['Tremor']?.max, 3);
    expect(geo.at(5).resources['Tremor']?.rest, 'long');
    expect(geo.subclasses.map((s) => s.name), ['Path of Granite']);
    expect(geo.at(4).features.map((f) => f.name), contains('Ability Score Improvement'));

    final c = Character(
      name: 'Pebble',
      rules: '2014',
      speciesId: 'pk-id_test_race_stoneborn',
      subraceId: 'pk-id_test_sub_race_hill_stoneborn',
      classId: 'geomancer',
      subclassId: 'pk-id_test_archetype_granite',
      backgroundId: 'pk-id_test_background_quarry_worker',
      level: 3,
      baseScores: {'str': 10, 'dex': 12, 'con': 13, 'int': 8, 'wis': 15, 'cha': 14},
      weaponIds: ['pk-id_test_weapon_quarry_hammer', 'club'],
    );
    final s = Sheet(c);
    expect(s.speed, 25);
    expect(s.score('con'), 15);
    expect(s.score('wis'), 16);
    expect(s.spellAbility, 'wis');
    expect(s.isCaster, isTrue);
    expect(s.spellSlots.take(2), [4, 2]);
    expect(s.cantripsAllowed, 2);
    expect(s.spellsAllowed, 4);
    // Level 3 geomancer has level 2 slots: only cantrips and level 1-2 spells to learn.
    expect(s.classSpellList.map((x) => x.name), containsAll(['Pebble Shot', 'Mend Stone']));
    expect(s.classSpellList.any((x) => x.name == 'Stone Rain'), isFalse);
    c.level = 5;
    expect(Sheet(c).classSpellList.map((x) => x.name), containsAll(['Stone Rain', 'Fireball']));
    c.level = 3;
    expect(s.classFeatures.map((f) => f.name), contains('Granite Skin'));
    expect(s.skillProfs, containsAll(['athletics', 'survival']));
    expect(s.resources['Tremor']?.max, 2);
    // Simple weapons only.
    final club = s.attacks.firstWhere((a) => a.weapon.id == 'club');
    final hammer = s.attacks.firstWhere((a) => a.weapon.name == 'Quarry Hammer');
    expect(club.proficient, isTrue);
    expect(hammer.proficient, isFalse);
  });

  test('a subclass for an SRD class casts spells (third caster)', () {
    final set = Content.of('2014');
    final fighter = set.classById('fighter')!;
    expect(fighter.subclasses.map((s) => s.name), containsAll(['Champion', 'Rune Carver']));
    expect(set.classById('barbarian')!.subclasses.length, 1, reason: 'Path of the Berserker = Berserker');
    final rc = fighter.subclasses.firstWhere((s) => s.name == 'Rune Carver');
    expect(rc.castingAbility, 'int');
    expect(rc.castingList, 'wizard');
    expect(rc.slotsByLevel[3]![0], 2);
    expect(rc.slotsByLevel[4]![0], 3);
    expect(rc.slotsByLevel[7]!.take(2), [3, 2]);
    expect(rc.cantripsByLevel[3], 2);
    expect(rc.knownByLevel[3], 3);
    expect(rc.knownByLevel[4], 4);
    expect(rc.features.map((f) => f.name), contains('Carved Runes'));

    final c = Character(
      name: 'Runa',
      rules: '2014',
      speciesId: 'human',
      classId: 'fighter',
      subclassId: rc.id,
      backgroundId: 'acolyte',
      level: 3,
      weaponIds: ['pk-id_test_weapon_quarry_hammer'],
    );
    final s = Sheet(c);
    expect(s.isCaster, isTrue);
    expect(s.spellAbility, 'int');
    expect(s.spellSlots[0], 2);
    expect(s.cantripsAllowed, 2);
    expect(s.spellsAllowed, 3);
    expect(s.classSpellList.any((x) => x.name == 'Magic Missile'), isTrue);
    expect(s.attacks.first.proficient, isTrue);

    // Level 2 fighter: no subclass casting yet.
    c.level = 2;
    expect(Sheet(c).isCaster, isFalse);
  });

  test('2014 race feat from a variant', () {
    final c = Character(
      name: 'Vary',
      rules: '2014',
      speciesId: 'pk-id_test_race_variant_stoneborn',
      speciesAbilityPicks: ['str', 'dex'],
      speciesSkills: ['stealth'],
      classId: 'fighter',
      backgroundId: 'acolyte',
      classSkills: ['athletics', 'perception'],
      fightingStyleId: 'fighter-fighting-style-defense',
    );
    var s = Sheet(c);
    expect(s.problems.any((p) => p.contains('feat')), isTrue);
    c.originFeatId = 'pk-id_test_feat_rock_steady';
    s = Sheet(c);
    expect(s.feats.map((f) => f.name), contains('Rock Steady'));
    expect(s.problems.any((p) => p.contains('feat')), isFalse);
    expect(s.score('str'), 16);
  });

  test('names that differ only in wording still match', () {
    expect(nameKey('Life Domain'), nameKey('Life'));
    expect(nameKey('School of Evocation'), nameKey('Evocation'));
    expect(nameKey('The Fiend'), nameKey('Fiend'));
    expect(nameKey('Leather Armor'), nameKey('Leather'));
    expect(nameKey('Lightfoot Halfling', 'Halfling'), nameKey('Lightfoot', 'Halfling'));
    expect(nameKey('Battle Master'), isNot(nameKey('Champion')));
  });

  test('pack store installs, switches rules, disables and removes packs', () async {
    final tmp = await Directory.systemTemp.createTemp('meadhall-packs');
    Storage.overrideDir = tmp;
    try {
      await PackStore.loadAll();
      expect(PackStore.packs, isEmpty);
      final p = await PackStore.installFromFolder(Directory('test/fixtures/pack').absolute.path);
      expect(p.files, 1);
      expect(p.counts['classes'], 1);
      expect(p.counts['spells'], 4);
      expect(Content.of('2014').species.any((s) => s.name == 'Stoneborn'), isTrue);

      await PackStore.setRules(p, '2024');
      expect(Content.of('2014').species.any((s) => s.name == 'Stoneborn'), isFalse);
      expect(Content.of('2024').species.any((s) => s.name == 'Stoneborn'), isTrue);

      await PackStore.setEnabled(p, false);
      expect(Content.of('2024').species.any((s) => s.name == 'Stoneborn'), isFalse);

      // The manifest survives a restart.
      await PackStore.loadAll();
      expect(PackStore.packs.single.enabled, isFalse);
      expect(PackStore.packs.single.rules, '2024');

      await PackStore.remove(PackStore.packs.single);
      expect(PackStore.packs, isEmpty);
      expect(Directory('${tmp.path}/content/${p.id}').existsSync(), isFalse);
    } finally {
      Storage.overrideDir = null;
      await tmp.delete(recursive: true);
    }
  });
}
