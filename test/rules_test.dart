import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/dice.dart';
import 'package:mead_hall/rules.dart';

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

  test('2014 human fighter', () {
    final c = Character(
      name: 'Test',
      rules: '2014',
      speciesId: 'human-2014',
      classId: 'fighter-2014',
      backgroundId: 'acolyte-2014',
      baseScores: {'str': 15, 'dex': 14, 'con': 13, 'int': 12, 'wis': 10, 'cha': 8},
      classSkills: ['athletics', 'perception'],
      fightingStyleId: 'defense',
      armorId: 'chain-mail',
      shield: true,
      weaponIds: ['longsword'],
    );
    final s = Sheet(c);
    expect(s.score('str'), 16); // +1 human
    expect(s.maxHp, 12); // 10 + con mod 2 (13+1=14)
    expect(s.armorClass, 19); // 16 chain + 2 shield + 1 defense
    expect(s.attacks.first.toHit, 5); // +3 str +2 prof
    expect(s.problems, isEmpty);
  });

  test('2024 human fighter with soldier background', () {
    final c = Character(
      name: 'Test',
      rules: '2024',
      level: 3,
      speciesId: 'human-2024',
      classId: 'fighter-2024',
      subclassId: 'champion-2024',
      backgroundId: 'soldier-2024',
      backgroundBonus: {'str': 2, 'con': 1},
      baseScores: {'str': 15, 'dex': 14, 'con': 13, 'int': 12, 'wis': 10, 'cha': 8},
      classSkills: ['perception', 'survival'],
      speciesSkills: ['stealth'],
      originFeatId: 'alert',
      fightingStyleId: 'archery-2024',
      masteries: ['longsword', 'longbow', 'handaxe'],
      weaponIds: ['longbow'],
    );
    final s = Sheet(c);
    expect(s.score('str'), 17);
    expect(s.critRange, 19);
    expect(s.initiative, 4); // dex +2, alert +2
    expect(s.attacks.first.toHit, 6); // dex 2 + prof 2 + archery 2
    expect(s.secondWindMax, 2);
    expect(s.problems, isEmpty);
  });
}
