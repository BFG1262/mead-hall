import 'character.dart';
import 'content.dart';

int abilityMod(int score) => ((score - 10) / 2).floor();

String signed(int n) => n >= 0 ? '+$n' : '$n';

/// Everything that can be worked out from a character's choices.
class Sheet {
  final Character c;
  final RuleSet content;
  Sheet(this.c) : content = Content.of(c.rules);

  bool get is2024 => c.rules == '2024';

  Species? get species => content.speciesById(c.speciesId);
  Subrace? get subrace {
    final sp = species;
    if (sp == null) return null;
    for (final s in sp.subraces) {
      if (s.id == c.subraceId) return s;
    }
    return null;
  }

  /// "High Elf", "Dragonborn (Red)", "Hill Dwarf"...
  String get speciesName {
    final sp = species;
    final sub = subrace;
    if (sp == null) return '?';
    if (sub == null) return sp.name;
    if (sub.name.contains(': ')) return '${sp.name} (${sub.name.split(': ').last})';
    return sub.name;
  }

  CharClass? get charClass => content.classById(c.classId);
  Background? get background => content.backgroundById(c.backgroundId);
  ClassLevel? get classLevel => charClass?.at(c.level);

  bool get hasSubclass => charClass != null && c.level >= charClass!.subclassLevel;

  Subclass? get subclass {
    final cls = charClass;
    if (cls == null || !hasSubclass) return null;
    for (final s in cls.subclasses) {
      if (s.id == c.subclassId) return s;
    }
    return cls.subclasses.isEmpty ? null : cls.subclasses.first;
  }

  /// ASI levels reached so far.
  List<int> get asiLevelsReached =>
      charClass?.asiLevels.where((l) => l <= c.level).toList() ?? [];

  int score(String a) {
    var s = c.baseScores[a] ?? 10;
    s += species?.abilityBonus[a] ?? 0;
    s += subrace?.abilityBonus[a] ?? 0;
    if (c.speciesAbilityPicks.contains(a)) s += 1;
    if (is2024) s += c.backgroundBonus[a] ?? 0;
    for (final l in asiLevelsReached) {
      final choice = c.asi['$l'];
      if (choice != null && choice.kind == 'asi') s += choice.bonus[a] ?? 0;
    }
    return s > 20 ? 20 : s;
  }

  int mod(String a) => abilityMod(score(a));

  int get profBonus => classLevel?.prof ?? (2 + (c.level - 1) ~/ 4);

  int get hitDie => charClass?.hitDie ?? 8;

  bool hasTrait(String name) =>
      allSpeciesTraits.any((t) => t.name.toLowerCase().contains(name.toLowerCase()));

  bool hasFeature(String name) =>
      classFeatures.any((t) => t.name.toLowerCase() == name.toLowerCase());

  int get maxHp {
    final con = mod('con');
    final first = hitDie + con;
    final perLevel = hitDie ~/ 2 + 1 + con;
    var total = first + (c.level - 1) * perLevel;
    if (hasTrait('Dwarven Toughness')) total += c.level;
    if (subclass?.features.any((f) => f.name == 'Draconic Resilience' && f.level <= c.level) ?? false) {
      total += c.level;
    }
    return total < 1 ? 1 : total;
  }

  int get hpCurrent {
    final hp = c.hpCurrent ?? maxHp;
    return hp > maxHp ? maxHp : hp;
  }

  String get healthStatus {
    final hp = hpCurrent;
    if (hp <= 0) return 'Down';
    if (hp * 2 <= maxHp) return 'Bloodied';
    return 'Healthy';
  }

  Armor get armor => content.armorById(c.armorId);

  bool get wearingArmor => armor.type != 'none';

  String get acNote {
    if (!wearingArmor && charClass?.id == 'barbarian') return 'Unarmored Defense (Dex + Con)';
    if (!wearingArmor && !c.shield && charClass?.id == 'monk') return 'Unarmored Defense (Dex + Wis)';
    return armor.name + (c.shield ? ' + shield' : '');
  }

  int get armorClass {
    final dex = mod('dex');
    var ac = 0;
    if (!wearingArmor && charClass?.id == 'barbarian') {
      ac = 10 + dex + mod('con');
    } else if (!wearingArmor && !c.shield && charClass?.id == 'monk') {
      ac = 10 + dex + mod('wis');
    } else if (!wearingArmor && hasSubclassFeature('Draconic Resilience')) {
      ac = 13 + dex;
    } else {
      final a = armor;
      ac = a.ac + (dex < a.dexMax ? dex : a.dexMax);
    }
    if (c.shield) ac += 2;
    final style = fightingStyleName?.toLowerCase();
    if (wearingArmor && style == 'defense') ac += 1;
    return ac;
  }

  bool hasSubclassFeature(String name) =>
      subclass?.features.any((f) => f.name == name && f.level <= c.level) ?? false;

  int get speed {
    var s = species?.speed ?? 30;
    final extra = classLevel?.extra ?? {};
    if (!wearingArmor && !c.shield) {
      final um = extra['unarmored_movement'] ?? extra['unarmored_movement_bonus'];
      if (um is num) s += um.toInt();
    }
    if (charClass?.id == 'barbarian' && c.level >= 5 && armor.type != 'heavy') s += 10;
    if (armor.strReq > score('str') && !is2024) s -= 10;
    return s;
  }

  List<Feat> get feats {
    final res = <Feat>[];
    void add(String? id) {
      final f = content.featById(id);
      if (f != null && !res.any((x) => x.id == f.id)) res.add(f);
    }

    if (is2024) {
      add(c.fightingStyleId);
      add(c.originFeatId);
      add(background?.feat);
    } else {
      if (c.fightingStyleId == 'grappler') add('grappler');
      if (species?.originFeat == true) add(c.originFeatId);
    }
    for (final l in asiLevelsReached) {
      final choice = c.asi['$l'];
      if (choice != null && choice.kind == 'feat') add(choice.featId);
    }
    return res;
  }

  bool hasFeat(String id) => feats.any((f) => f.id == id);

  int get initiative => mod('dex') + (hasFeat('alert') ? profBonus : 0);

  bool get initiativeAdvantage => hasSubclassFeature('Remarkable Athlete') && is2024;

  bool saveProf(String a) => charClass?.saves.contains(a) ?? false;

  int save(String a) => mod(a) + (saveProf(a) ? profBonus : 0);

  Set<String> get skillProfs => {
        ...c.classSkills,
        ...c.speciesSkills,
        ...?species?.skills,
        ...?subrace?.skills,
        ...?background?.skills,
      };

  int skill(String id) {
    final ability = skills[id]!.$2;
    var bonus = mod(ability);
    if (skillProfs.contains(id)) {
      bonus += profBonus;
      if (c.expertise.contains(id)) bonus += profBonus;
    } else if (hasFeature('Jack of All Trades')) {
      bonus += profBonus ~/ 2;
    }
    return bonus;
  }

  int get passivePerception => 10 + skill('perception');

  int get critRange {
    if (hasSubclassFeature('Superior Critical')) return 18;
    if (hasSubclassFeature('Improved Critical')) return 19;
    return 20;
  }

  /// Total attacks when you take the Attack action.
  int get attacksPerAction {
    final extra = classLevel?.extra['extra_attacks'];
    if (extra is num) return 1 + extra.toInt();
    if (hasFeature('Three Extra Attacks')) return 4;
    if (hasFeature('Two Extra Attacks')) return 3;
    if (hasFeature('Extra Attack') || hasSubclassFeature('Extra Attack')) return 2;
    return 1;
  }

  String? get fightingStyleName {
    final id = c.fightingStyleId;
    if (id == null) return null;
    for (final o in charClass?.fightingStyles ?? <StyleOption>[]) {
      if (o.id == id) return o.name;
    }
    return content.featById(id)?.name;
  }

  int get masteryCount {
    final v = classLevel?.extra['weapon_mastery'];
    return v is num ? v.toInt() : 0;
  }

  // ---------- Features ----------

  List<Trait> get classFeatures => [
        for (final l in charClass?.levels ?? <ClassLevel>[])
          if (l.level <= c.level) ...l.features.map((f) => Trait(f.name, f.text, l.level)),
        ...?subclass?.features.where((f) => f.level <= c.level),
      ];

  List<Trait> get allSpeciesTraits => [
        ...?species?.traits,
        ...?subrace?.traits.where((t) => t.level <= c.level),
      ];

  // ---------- Resources ----------

  Map<String, Resource> get resources {
    final res = <String, Resource>{...?classLevel?.resources};
    final cls = charClass?.id;
    final cha = mod('cha');
    if (cls == 'bard') {
      res['Bardic Inspiration'] = Resource(cha < 1 ? 1 : cha, c.level >= 5 ? 'short' : 'long');
    }
    if (cls == 'paladin') res['Lay on Hands (HP pool)'] = Resource(5 * c.level, 'long');
    if (cls == 'fighter' && !is2024) res['Second Wind'] = const Resource(1, 'short');
    if (cls == 'druid' && !is2024 && c.level >= 2) res['Wild Shape'] = const Resource(2, 'short');
    if (cls == 'wizard') res['Arcane Recovery'] = const Resource(1, 'long');
    if (cls == 'cleric' && !is2024 && c.level >= 2 && !res.containsKey('Channel Divinity')) {
      res['Channel Divinity'] = const Resource(1, 'short');
    }
    return res;
  }

  int resourceLeft(String name) {
    final r = resources[name];
    if (r == null) return 0;
    final left = r.max - (c.resourcesUsed[name] ?? 0);
    return left < 0 ? 0 : left;
  }

  /// Handy numbers for the class (Sneak Attack, Rage damage, Martial Arts...).
  Map<String, String> get classNumbers {
    final e = classLevel?.extra ?? {};
    final res = <String, String>{};
    if (e['sneak_attack'] != null) res['Sneak Attack'] = '${e['sneak_attack']}';
    if (e['rage_damage_bonus'] != null) res['Rage damage'] = '+${e['rage_damage_bonus']}';
    if (e['martial_arts'] != null) res['Martial Arts die'] = '${e['martial_arts']}';
    if (e['martial_arts_die'] != null) res['Martial Arts die'] = '1d${e['martial_arts_die']}';
    if (e['bardic_inspiration_die'] != null) res['Bardic Inspiration die'] = 'd${e['bardic_inspiration_die']}';
    if (e['invocations_known'] != null) res['Invocations known'] = '${e['invocations_known']}';
    if (e['eldritch_invocations'] != null) res['Invocations known'] = '${e['eldritch_invocations']}';
    if (e['metamagic_known'] != null) res['Metamagic known'] = '${e['metamagic_known']}';
    if (e['brutal_critical_dice'] is num && (e['brutal_critical_dice'] as num) > 0) {
      res['Brutal Critical'] = '+${e['brutal_critical_dice']} die';
    }
    return res;
  }

  int get rageDamage {
    final v = classLevel?.extra['rage_damage_bonus'];
    return v is num ? v.toInt() : 0;
  }

  String? get martialArtsDie {
    final e = classLevel?.extra ?? {};
    if (e['martial_arts'] != null) return '${e['martial_arts']}';
    if (e['martial_arts_die'] != null) return '1d${e['martial_arts_die']}';
    return null;
  }

  // ---------- Spellcasting ----------

  /// Spellcasting from the subclass (Eldritch Knight, Arcane Trickster...)
  /// when the class itself doesn't cast.
  Subclass? get castingSubclass {
    if (charClass?.spellAbility != null) return null;
    final sc = subclass;
    return sc?.castingAbility != null ? sc : null;
  }

  bool get isCaster {
    if (spellAbility == null) return false;
    return spellSlots.any((s) => s > 0) || cantripsAllowed > 0;
  }

  String? get spellAbility => charClass?.spellAbility ?? castingSubclass?.castingAbility;

  int get spellSaveDc => 8 + profBonus + (spellAbility == null ? 0 : mod(spellAbility!));

  int get spellAttack => profBonus + (spellAbility == null ? 0 : mod(spellAbility!));

  List<int> get spellSlots {
    final sub = castingSubclass;
    if (sub != null) return sub.slotsByLevel[c.level] ?? const [];
    return classLevel?.slots ?? const [];
  }

  bool get pactMagic => charClass?.caster == 'pact';

  int get maxSpellLevel {
    final s = spellSlots;
    for (var i = s.length - 1; i >= 0; i--) {
      if (s[i] > 0) return i + 1;
    }
    return 0;
  }

  int get cantripsAllowed {
    final sub = castingSubclass;
    if (sub != null) return sub.cantripsByLevel[c.level] ?? 0;
    return classLevel?.cantrips ?? 0;
  }

  /// How many levelled spells the character can know or prepare.
  int get spellsAllowed {
    final sub = castingSubclass;
    if (sub != null) return sub.knownByLevel[c.level] ?? 0;
    final lv = classLevel;
    final cls = charClass;
    if (lv == null || cls == null || cls.spellAbility == null) return 0;
    if (lv.prepared != null) return lv.prepared!;
    if (lv.spellsKnown != null) return lv.spellsKnown!;
    if (maxSpellLevel == 0) return 0;
    final m = mod(cls.spellAbility!);
    final half = cls.caster == 'half' || cls.id == 'paladin';
    final n = half ? m + c.level ~/ 2 : m + c.level;
    return n < 1 ? 1 : n;
  }

  String get spellListLabel {
    final cls = charClass;
    if (cls == null) return 'Spells';
    if (castingSubclass != null) return 'Spells known';
    if (!is2024 && cls.prepares) return 'Prepared spells';
    if (is2024) return 'Prepared spells';
    return 'Spells known';
  }

  /// The spell list this character picks from (their class's, or the
  /// subclass's list for third casters).
  String? get spellListId => castingSubclass?.castingList ?? charClass?.id;

  List<Spell> get classSpellList {
    final list = spellListId;
    if (list == null) return [];
    return content.spells.where((s) => s.classes.contains(list)).toList();
  }

  List<Spell> get chosenCantrips =>
      [for (final id in c.cantrips) if (content.spellById(id) != null) content.spellById(id)!];

  List<Spell> get chosenSpells =>
      [for (final id in c.spells) if (content.spellById(id) != null) content.spellById(id)!];

  int slotsLeft(int spellLevel) {
    final i = spellLevel - 1;
    if (i < 0 || i >= spellSlots.length) return 0;
    final left = spellSlots[i] - c.slotsUsed[i];
    return left < 0 ? 0 : left;
  }

  /// Cantrip damage dice at the character's level.
  String? cantripDamage(Spell s) {
    final d = s.damage;
    if (d == null) return null;
    final byChar = d.byCharLevel;
    if (byChar != null && byChar.isNotEmpty) {
      String? best;
      var bestLevel = 0;
      byChar.forEach((k, v) {
        final l = int.tryParse(k) ?? 0;
        if (l <= c.level && l >= bestLevel) {
          bestLevel = l;
          best = v;
        }
      });
      return best;
    }
    final base = d.bySlot?['0'];
    if (base == null) return null;
    final tier = c.level >= 17 ? 4 : c.level >= 11 ? 3 : c.level >= 5 ? 2 : 1;
    final m = RegExp(r'^(\d+)d(\d+)(.*)$').firstMatch(base.replaceAll(' ', ''));
    if (m == null) return base;
    return '${int.parse(m.group(1)!) * tier}d${m.group(2)}${m.group(3)}';
  }

  /// Damage dice for a levelled spell cast at [slot].
  String? spellDamage(Spell s, int slot) {
    final by = s.damage?.bySlot;
    if (by == null || by.isEmpty) return null;
    if (by['$slot'] != null) return by['$slot'];
    final base = by['${s.level}'] ?? by.values.first;
    return _upcast(base, s.upcast, slot - s.level);
  }

  String? spellHeal(Spell s, int slot) {
    final h = s.heal;
    if (h == null || h.isEmpty) return null;
    var expr = h['$slot'] ?? _upcast(h['${s.level}'] ?? h.values.first, s.upcast, slot - s.level);
    final m = spellAbility == null ? 0 : mod(spellAbility!);
    expr = expr.replaceAll('MOD', '$m');
    return expr;
  }

  String _upcast(String base, String? upcast, int steps) {
    if (upcast == null || steps <= 0) return base;
    final b = RegExp(r'^(\d+)d(\d+)').firstMatch(base.replaceAll(' ', ''));
    final u = RegExp(r'^(\d+)d(\d+)').firstMatch(upcast);
    if (b == null || u == null || b.group(2) != u.group(2)) return '$base + ${steps}x$upcast';
    final count = int.parse(b.group(1)!) + int.parse(u.group(1)!) * steps;
    return base.replaceFirst(RegExp(r'^\s*\d+d'), '${count}d');
  }

  // ---------- Attacks ----------

  List<Attack> get attacks => [
        for (final id in c.weaponIds)
          if (content.weaponById(id) != null) Attack(this, content.weaponById(id)!),
      ];

  bool weaponProficient(Weapon w) {
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), ' ').split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) => t.endsWith('s') && t.length > 3 ? t.substring(0, t.length - 1) : t).toSet().join(' ');
    final profs = charClass?.proficiencies.map((p) => p.toLowerCase()).toList() ?? [];
    if (profs.any((p) => p.startsWith(w.category) && p.contains('weapon'))) return true;
    // Species weapon training (e.g. Dwarven Combat Training) names weapons in its text.
    final words = norm(w.name).split(' ').toSet();
    for (final p in profs) {
      final pw = norm(p).split(' ').toSet();
      if (pw.isNotEmpty && pw.length == words.length && pw.containsAll(words)) return true;
    }
    for (final t in allSpeciesTraits) {
      if (t.name.toLowerCase().contains('weapon training') || t.name.toLowerCase().contains('combat training')) {
        if (t.text.toLowerCase().contains(w.name.toLowerCase())) return true;
      }
    }
    return false;
  }

  // ---------- Checks ----------

  /// Problems that stop the character being saved.
  List<String> get problems {
    final p = <String>[];
    if (c.name.trim().isEmpty) p.add('Give your character a name.');
    final sp = species;
    if (sp == null) p.add('Pick a species.');
    if (sp != null) {
      if (sp.subraces.isNotEmpty && subrace == null) p.add('Pick a ${sp.name} option (subrace or lineage).');
      if (c.speciesSkills.length != sp.skillChoices) {
        p.add('Pick ${sp.skillChoices} skill(s) from your species.');
      }
      if (sp.abilityChoiceCount > 0 && c.speciesAbilityPicks.length != sp.abilityChoiceCount) {
        p.add('Pick ${sp.abilityChoiceCount} abilities to raise by 1 for your species.');
      }
      if (sp.originFeat && c.originFeatId == null) {
        p.add(is2024 ? 'Pick an Origin feat for your species.' : 'Pick a feat for your race.');
      }
    }
    final cls = charClass;
    if (cls == null) p.add('Pick a class.');
    if (cls != null) {
      if (c.classSkills.length != cls.skillCount) p.add('Pick ${cls.skillCount} class skills.');
      if (cls.fightingStyleLevel != null &&
          c.level >= cls.fightingStyleLevel! &&
          c.fightingStyleId == null) {
        p.add('Pick a fighting style.');
      }
      if (masteryCount > 0 && c.masteries.length != masteryCount) {
        p.add('Pick $masteryCount weapon masteries.');
      }
      final expertiseNeeded = cls.expertiseLevels.where((l) => l <= c.level).length * 2;
      if (c.expertise.length != expertiseNeeded) p.add('Pick $expertiseNeeded Expertise skills.');
      for (final l in asiLevelsReached) {
        final ch = c.asi['$l'];
        if (ch == null ||
            (ch.kind == 'asi' && ch.bonus.values.fold<int>(0, (a, b) => a + b) != 2) ||
            (ch.kind == 'feat' && ch.featId == null)) {
          p.add('Finish your level $l Ability Score Improvement.');
        }
      }
    }
    if (background == null) p.add('Pick a background.');
    if (is2024 && background != null) {
      final total = c.backgroundBonus.values.fold<int>(0, (a, b) => a + b);
      if (total != 3) p.add('Spend your background ability bonuses (+2/+1 or +1/+1/+1).');
    }
    return p;
  }
}

class Attack {
  final Sheet sheet;
  final Weapon weapon;
  Attack(this.sheet, this.weapon);

  bool get monkWeapon =>
      sheet.charClass?.id == 'monk' &&
      !weapon.ranged &&
      !weapon.has('two-handed') &&
      !weapon.has('heavy') &&
      (weapon.category == 'simple' || weapon.id == 'shortsword');

  String get abilityKey {
    if (weapon.ranged) return 'dex';
    if (weapon.has('finesse') || monkWeapon) {
      return sheet.mod('dex') > sheet.mod('str') ? 'dex' : 'str';
    }
    return 'str';
  }

  int get abilityModifier => sheet.mod(abilityKey);

  bool get proficient => sheet.weaponProficient(weapon);

  bool get archery => weapon.ranged && sheet.fightingStyleName?.toLowerCase() == 'archery';

  int get toHit => abilityModifier + (proficient ? sheet.profBonus : 0) + (archery ? 2 : 0);

  bool get dueling =>
      !weapon.ranged && !weapon.has('two-handed') && sheet.fightingStyleName?.toLowerCase() == 'dueling';

  bool get rageApplies => sheet.c.raging && !weapon.ranged && abilityKey == 'str';

  int get damageBonus =>
      abilityModifier + (dueling ? 2 : 0) + (rageApplies ? sheet.rageDamage : 0);

  bool get hasMastery => sheet.is2024 && weapon.mastery != null && sheet.c.masteries.contains(weapon.id);

  String? get masteryText => hasMastery ? sheet.content.masteries[weapon.mastery] : null;

  String damageDie({bool twoHanded = false}) {
    var die = twoHanded && weapon.versatile != null ? weapon.versatile! : weapon.damage;
    final ma = sheet.martialArtsDie;
    if (monkWeapon && ma != null) {
      final a = int.tryParse(ma.split('d').last) ?? 0;
      final b = int.tryParse(die.split('d').last) ?? 0;
      if (a > b) die = ma;
    }
    return die;
  }

  String damageExpr({bool twoHanded = false}) {
    final die = damageDie(twoHanded: twoHanded);
    return damageBonus == 0 ? die : '$die${signed(damageBonus)}';
  }

  String get description {
    final parts = <String>[
      weapon.ranged ? 'Ranged' : 'Melee',
      if (weapon.range != null) 'range ${weapon.range} ft',
      ...weapon.properties,
      if (!proficient) 'not proficient',
    ];
    return parts.join(', ');
  }
}
