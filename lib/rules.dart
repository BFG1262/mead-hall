import 'character.dart';
import 'content.dart';

int abilityMod(int score) => ((score - 10) / 2).floor();

String signed(int n) => n >= 0 ? '+$n' : '$n';

/// Everything that can be worked out from a character's choices.
class Sheet {
  final Character c;
  final Content content;
  Sheet(this.c) : content = Content.instance;

  Species? get species => content.speciesById(c.speciesId);
  CharClass? get charClass => content.classById(c.classId);
  Background? get background => content.backgroundById(c.backgroundId);
  Subclass? get subclass {
    final cls = charClass;
    if (cls == null || c.level < cls.subclassLevel) return null;
    for (final s in cls.subclasses) {
      if (s.id == c.subclassId) return s;
    }
    return cls.subclasses.isEmpty ? null : cls.subclasses.first;
  }

  bool get is2024 => c.rules == '2024';

  int score(String a) {
    var s = c.baseScores[a] ?? 10;
    s += species?.abilityBonus[a] ?? 0;
    if (is2024) s += c.backgroundBonus[a] ?? 0;
    return s > 20 ? 20 : s;
  }

  int mod(String a) => abilityMod(score(a));

  int get profBonus => 2 + (c.level - 1) ~/ 4;

  int get hitDie => charClass?.hitDie ?? 8;

  int get maxHp {
    final con = mod('con');
    final first = hitDie + con;
    final perLevel = hitDie ~/ 2 + 1 + con;
    final total = first + (c.level - 1) * perLevel;
    return total < 1 ? 1 : total;
  }

  int get hpCurrent => c.hpCurrent ?? maxHp;

  Armor get armor => content.armorById(c.armorId);

  int get armorClass {
    final a = armor;
    final dex = mod('dex');
    var ac = a.ac + (dex < a.dexMax ? dex : a.dexMax);
    if (c.shield) ac += 2;
    if (a.type != 'none' &&
        (c.fightingStyleId == 'defense' || c.fightingStyleId == 'defense-2024')) {
      ac += 1;
    }
    return ac;
  }

  int get speed => species?.speed ?? 30;

  bool get hasAlert => c.originFeatId == 'alert';

  int get initiative => mod('dex') + (hasAlert ? profBonus : 0);

  bool get initiativeAdvantage =>
      subclass != null && subclass!.features.any((f) => f.name == 'Remarkable Athlete');

  bool saveProf(String a) => charClass?.saves.contains(a) ?? false;

  int save(String a) => mod(a) + (saveProf(a) ? profBonus : 0);

  Set<String> get skillProfs => {
        ...c.classSkills,
        ...c.speciesSkills,
        ...?background?.skills,
      };

  int skill(String id) {
    final ability = skills[id]!.$2;
    return mod(ability) + (skillProfs.contains(id) ? profBonus : 0);
  }

  int get passivePerception => 10 + skill('perception');

  int get critRange =>
      subclass != null && subclass!.features.any((f) => f.name == 'Improved Critical')
          ? 19
          : 20;

  int get secondWindMax {
    if (charClass == null) return 0;
    if (!is2024) return 1;
    return c.level >= 10 ? 4 : (c.level >= 4 ? 3 : 2);
  }

  int get actionSurgeMax => c.level >= 2 ? (c.level >= 17 ? 2 : 1) : 0;

  List<Trait> get classFeatures => [
        ...?charClass?.features.where((f) => f.level <= c.level),
        ...?subclass?.features.where((f) => f.level <= c.level),
      ];

  List<Feat> get feats => [
        if (content.featById(c.fightingStyleId) != null)
          content.featById(c.fightingStyleId)!,
        if (is2024 && content.featById(c.originFeatId) != null)
          content.featById(c.originFeatId)!,
        if (is2024 && content.featById(background?.feat) != null)
          content.featById(background?.feat)!,
      ];

  List<Attack> get attacks => [
        for (final id in c.weaponIds)
          if (content.weaponById(id) != null) Attack(this, content.weaponById(id)!),
      ];

  /// Problems that stop the character being saved.
  List<String> get problems {
    final p = <String>[];
    if (c.name.trim().isEmpty) p.add('Give your character a name.');
    if (species == null) p.add('Pick a species.');
    if (charClass == null) p.add('Pick a class.');
    if (background == null) p.add('Pick a background.');
    final cls = charClass;
    if (cls != null) {
      if (c.classSkills.length != cls.skillCount) {
        p.add('Pick ${cls.skillCount} class skills.');
      }
      if (c.fightingStyleId == null) p.add('Pick a fighting style.');
      if (cls.masteryCount > 0 && c.masteries.length != cls.masteryCount) {
        p.add('Pick ${cls.masteryCount} weapon masteries.');
      }
    }
    final sp = species;
    if (sp != null) {
      if (c.speciesSkills.length != sp.skillChoices) {
        p.add('Pick ${sp.skillChoices} skill from your species.');
      }
      if (sp.originFeat && c.originFeatId == null) {
        p.add('Pick an Origin feat for your species.');
      }
    }
    if (is2024 && background != null) {
      final total = c.backgroundBonus.values.fold<int>(0, (a, b) => a + b);
      if (total != 3) p.add('Spend your background ability bonuses (+2/+1 or +1/+1/+1).');
    }
    if (c.weaponIds.isEmpty) p.add('Pick at least one weapon.');
    return p;
  }
}

class Attack {
  final Sheet sheet;
  final Weapon weapon;
  Attack(this.sheet, this.weapon);

  String get abilityKey {
    if (weapon.ranged) return 'dex';
    if (weapon.has('finesse')) {
      return sheet.mod('dex') > sheet.mod('str') ? 'dex' : 'str';
    }
    return 'str';
  }

  int get abilityModifier => sheet.mod(abilityKey);

  bool get archery =>
      weapon.ranged &&
      (sheet.c.fightingStyleId == 'archery' ||
          sheet.c.fightingStyleId == 'archery-2024');

  /// Fighters are proficient with simple and martial weapons.
  int get toHit => abilityModifier + sheet.profBonus + (archery ? 2 : 0);

  bool get dueling =>
      !weapon.ranged &&
      !weapon.has('two-handed') &&
      sheet.c.fightingStyleId == 'dueling';

  int get damageBonus => abilityModifier + (dueling ? 2 : 0);

  bool get hasMastery =>
      sheet.is2024 && sheet.c.masteries.contains(weapon.id);

  String? get masteryText =>
      hasMastery ? sheet.content.masteries[weapon.mastery] : null;

  String damageExpr({bool twoHanded = false}) {
    final die = twoHanded && weapon.versatile != null ? weapon.versatile! : weapon.damage;
    return damageBonus == 0 ? die : '$die${signed(damageBonus)}';
  }

  String get description {
    final parts = <String>[
      weapon.ranged ? 'Ranged' : 'Melee',
      if (weapon.range != null) 'range ${weapon.range} ft',
      ...weapon.properties,
    ];
    return parts.join(', ');
  }
}
