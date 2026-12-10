import 'character.dart';
import 'content.dart';

int abilityMod(int score) => ((score - 10) / 2).floor();

String signed(int n) => n >= 0 ? '+$n' : '$n';

/// The standard spell slot table used for multiclass spellcasters.
const multiclassSlots = <List<int>>[
  [2, 0, 0, 0, 0, 0, 0, 0, 0], [3, 0, 0, 0, 0, 0, 0, 0, 0], [4, 2, 0, 0, 0, 0, 0, 0, 0], [4, 3, 0, 0, 0, 0, 0, 0, 0],
  [4, 3, 2, 0, 0, 0, 0, 0, 0], [4, 3, 3, 0, 0, 0, 0, 0, 0], [4, 3, 3, 1, 0, 0, 0, 0, 0], [4, 3, 3, 2, 0, 0, 0, 0, 0],
  [4, 3, 3, 3, 1, 0, 0, 0, 0], [4, 3, 3, 3, 2, 0, 0, 0, 0], [4, 3, 3, 3, 2, 1, 0, 0, 0], [4, 3, 3, 3, 2, 1, 0, 0, 0],
  [4, 3, 3, 3, 2, 1, 1, 0, 0], [4, 3, 3, 3, 2, 1, 1, 0, 0], [4, 3, 3, 3, 2, 1, 1, 1, 0], [4, 3, 3, 3, 2, 1, 1, 1, 0],
  [4, 3, 3, 3, 2, 1, 1, 1, 1], [4, 3, 3, 3, 3, 1, 1, 1, 1], [4, 3, 3, 3, 3, 2, 1, 1, 1], [4, 3, 3, 3, 3, 2, 2, 1, 1],
];

/// One class the character has levels in.
class ClassPart {
  final CharClass cls;
  final int level;
  final String? subclassId;
  final bool primary;

  /// The saved entry for a second (third...) class.
  final ExtraClass? extra;
  ClassPart(this.cls, this.level, this.subclassId, this.primary, [this.extra]);

  ClassLevel get row => cls.at(level < 1 ? 1 : level);

  bool get hasSubclass => level >= cls.subclassLevel;

  Subclass? get subclass {
    if (!hasSubclass) return null;
    for (final s in cls.subclasses) {
      if (s.id == subclassId) return s;
    }
    return cls.subclasses.isEmpty ? null : cls.subclasses.first;
  }

  /// Spellcasting that comes from the subclass (Eldritch Knight...).
  Subclass? get castingSubclass {
    if (cls.spellAbility != null) return null;
    final s = subclass;
    return s?.castingAbility != null ? s : null;
  }

  String? get spellAbility => cls.spellAbility ?? castingSubclass?.castingAbility;

  String get spellList => castingSubclass?.castingList ?? cls.id;

  /// Slots this class would have on its own.
  List<int> get ownSlots {
    final sub = castingSubclass;
    if (sub != null) return sub.slotsByLevel[level] ?? const [];
    if (cls.spellAbility == null) return const [];
    return row.slots;
  }

  int get ownMaxSpellLevel {
    final s = ownSlots;
    for (var i = s.length - 1; i >= 0; i--) {
      if (s[i] > 0) return i + 1;
    }
    return 0;
  }

  int get cantrips {
    final sub = castingSubclass;
    if (sub != null) return sub.cantripsByLevel[level] ?? 0;
    if (cls.spellAbility == null) return 0;
    return row.cantrips;
  }

  /// 'full', 'half', 'third', 'pact' or 'none'.
  String get casterType {
    if (castingSubclass != null) return 'third';
    if (cls.spellAbility == null) return 'none';
    return cls.caster;
  }

  /// Key prefix for this class's level-based choices (ASIs, picks).
  String get asiPrefix => primary ? '' : '${cls.id}:';
}

/// A "choose N" feature the character has reached.
class ChoiceSlot {
  final String key;
  final ChoiceGroup group;
  final int allowed;
  final ClassPart part;

  /// The subclass it comes from, if any.
  final Subclass? subclass;
  ChoiceSlot(this.key, this.group, this.allowed, this.part, this.subclass);

  String get label => subclass == null ? group.name : '${group.name} (${subclass!.name})';

  List<ChoiceOption> get available => group.options.where((o) => o.minLevel <= part.level).toList();
}

/// A spell the character gets without picking it.
class GrantedSpellView {
  final Spell spell;
  final String from;
  final bool prepared;
  final ClassPart? part;
  GrantedSpellView(this.spell, this.from, this.prepared, this.part);
}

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

  // ---------- Classes (multiclassing) ----------

  int get extraLevels => c.extraClasses.fold<int>(0, (a, e) => a + e.level);

  /// Levels in the first class.
  int get primaryLevel {
    final p = c.level - extraLevels;
    return p < 1 ? 1 : p;
  }

  List<ClassPart> get parts {
    final out = <ClassPart>[];
    final cls = charClass;
    if (cls != null) out.add(ClassPart(cls, primaryLevel, c.subclassId, true));
    for (final e in c.extraClasses) {
      final x = content.classById(e.classId);
      if (x != null && e.level > 0) out.add(ClassPart(x, e.level, e.subclassId, false, e));
    }
    return out;
  }

  bool get multiclassed => parts.length > 1;

  ClassPart? get primary {
    final p = parts;
    return p.isEmpty ? null : p.first;
  }

  int levelIn(String classId) => parts.where((p) => p.cls.id == classId).fold<int>(0, (a, p) => a + p.level);

  ClassPart? partOf(String classId) {
    for (final p in parts) {
      if (p.cls.id == classId) return p;
    }
    return null;
  }

  /// "Wizard" or "Fighter 5 / Wizard 2".
  String get classLabel {
    final p = parts;
    if (p.isEmpty) return '';
    if (p.length == 1) return p.first.cls.name;
    return p.map((x) => '${x.cls.name} ${x.level}').join(' / ');
  }

  /// "Evoker" or "Champion / Evoker".
  String get subclassLabel => parts.map((p) => p.subclass?.name).whereType<String>().join(' / ');

  ClassLevel? get classLevel => charClass?.at(primaryLevel);

  bool get hasSubclass => primary?.hasSubclass ?? false;

  Subclass? get subclass => primary?.subclass;

  /// ASI levels of the first class reached so far.
  List<int> get asiLevelsReached =>
      charClass?.asiLevels.where((l) => l <= primaryLevel).toList() ?? [];

  /// Every ASI the character has reached: (key in c.asi, label).
  List<(String, String)> get asiKeys => [
        for (final p in parts)
          for (final l in p.cls.asiLevels)
            if (l <= p.level) ('${p.asiPrefix}$l', multiclassed ? '${p.cls.name} level $l' : 'Level $l'),
      ];

  int score(String a) {
    var s = c.baseScores[a] ?? 10;
    s += species?.abilityBonus[a] ?? 0;
    s += subrace?.abilityBonus[a] ?? 0;
    if (c.speciesAbilityPicks.contains(a)) s += 1;
    if (is2024) s += c.backgroundBonus[a] ?? 0;
    for (final (k, _) in asiKeys) {
      final choice = c.asi[k];
      if (choice != null && choice.kind == 'asi') s += choice.bonus[a] ?? 0;
    }
    for (final f in feats) {
      s += f.abilityBonus[a] ?? 0;
    }
    return s > 20 ? 20 : s;
  }

  int mod(String a) => abilityMod(score(a));

  int get profBonus => 2 + ((c.level < 1 ? 1 : c.level) - 1) ~/ 4;

  int get hitDie => charClass?.hitDie ?? 8;

  /// Hit Dice by die size, e.g. {10: 5, 6: 2}.
  Map<int, int> get hitDicePool {
    final m = <int, int>{};
    for (final p in parts) {
      m[p.cls.hitDie] = (m[p.cls.hitDie] ?? 0) + p.level;
    }
    if (m.isEmpty) m[8] = c.level;
    return m;
  }

  /// "5d10 + 2d6".
  String get hitDiceLabel {
    final m = hitDicePool.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    return m.map((e) => '${e.value}d${e.key}').join(' + ');
  }

  /// Hit Dice left by size. Spent dice are taken from the largest first.
  Map<int, int> get hitDiceLeftBySize {
    final sizes = hitDicePool.keys.toList()..sort((a, b) => b.compareTo(a));
    var used = c.hitDiceUsed;
    final out = <int, int>{};
    for (final d in sizes) {
      final have = hitDicePool[d]!;
      final take = used > have ? have : used;
      used -= take;
      out[d] = have - take;
    }
    return out;
  }

  /// The die to roll when spending the next Hit Die (largest left), or null.
  int? get nextHitDie {
    final left = hitDiceLeftBySize;
    final sizes = left.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final d in sizes) {
      if (left[d]! > 0) return d;
    }
    return null;
  }

  bool hasTrait(String name) =>
      allSpeciesTraits.any((t) => t.name.toLowerCase().contains(name.toLowerCase()));

  bool hasFeature(String name) =>
      classFeatures.any((t) => t.name.toLowerCase() == name.toLowerCase());

  int get maxHp {
    final con = mod('con');
    var total = 0;
    for (final p in parts) {
      final avg = p.cls.hitDie ~/ 2 + 1 + con;
      if (p.primary) {
        total += p.cls.hitDie + con + (p.level - 1) * avg;
      } else {
        total += p.level * avg;
      }
    }
    if (parts.isEmpty) total = 8 + con + (c.level - 1) * (5 + con);
    total += c.hpAdjust;
    if (hasTrait('Dwarven Toughness')) total += c.level;
    for (final p in parts) {
      if (p.subclass?.features.any((f) => f.name == 'Draconic Resilience' && f.level <= p.level) ?? false) {
        total += p.level;
      }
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

  /// Armor kinds the character can wear well ('light-armor', 'shields'...).
  Set<String> get armorProficiencies => {
        ...?charClass?.armor,
        for (final p in parts)
          if (!p.primary) ...p.cls.multiclassArmor,
      };

  bool get _barbarianUnarmored => !wearingArmor && levelIn('barbarian') > 0 && (primary?.cls.id == 'barbarian' || partOf('monk') == null);
  bool get _monkUnarmored => !wearingArmor && !c.shield && levelIn('monk') > 0 && !_barbarianUnarmored;

  String get acNote {
    if (_barbarianUnarmored) return 'Unarmored Defense (Dex + Con)';
    if (_monkUnarmored) return 'Unarmored Defense (Dex + Wis)';
    return armor.name + (c.shield ? ' + shield' : '');
  }

  int get armorClass {
    final dex = mod('dex');
    var ac = 0;
    if (_barbarianUnarmored) {
      ac = 10 + dex + mod('con');
    } else if (_monkUnarmored) {
      ac = 10 + dex + mod('wis');
    } else if (!wearingArmor && hasSubclassFeature('Draconic Resilience')) {
      ac = 13 + dex;
    } else {
      final a = armor;
      ac = a.ac + (dex < a.dexMax ? dex : a.dexMax);
    }
    if (c.shield) ac += 2;
    final style = fightingStyleName?.toLowerCase();
    // A second fighting style (Champion level 10) can be Defense too.
    final extraDefense = chosenFeatures.any((f) => f.name.toLowerCase().endsWith(': defense'));
    if (wearingArmor && (style == 'defense' || extraDefense)) ac += 1;
    return ac;
  }

  bool hasSubclassFeature(String name) => parts.any(
      (p) => p.subclass?.features.any((f) => f.name == name && f.level <= p.level) ?? false);

  int get speed {
    var s = species?.speed ?? 30;
    final monk = partOf('monk');
    if (monk != null && !wearingArmor && !c.shield) {
      final extra = monk.row.extra;
      final um = extra['unarmored_movement'] ?? extra['unarmored_movement_bonus'];
      if (um is num) s += um.toInt();
    }
    if (levelIn('barbarian') >= 5 && armor.type != 'heavy') s += 10;
    if (armor.strReq > score('str') && !is2024) s -= 10;
    for (final f in feats) {
      s += f.speedBonus;
    }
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
    for (final (k, _) in asiKeys) {
      final choice = c.asi[k];
      if (choice != null && choice.kind == 'feat') add(choice.featId);
    }
    return res;
  }

  bool hasFeat(String id) => feats.any((f) => f.id == id);

  int get initiative =>
      mod('dex') + (hasFeat('alert') ? profBonus : 0) + feats.fold<int>(0, (a, f) => a + f.initiativeBonus);

  bool get initiativeAdvantage => hasSubclassFeature('Remarkable Athlete') && is2024;

  bool saveProf(String a) => charClass?.saves.contains(a) ?? false;

  int save(String a) => mod(a) + (saveProf(a) ? profBonus : 0);

  Set<String> get skillProfs => {
        ...c.classSkills,
        ...c.speciesSkills,
        ...?species?.skills,
        ...?subrace?.skills,
        ...?background?.skills,
        for (final e in c.extraClasses) ...e.skills,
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

  /// Total attacks when you take the Attack action (Extra Attack doesn't stack).
  int get attacksPerAction {
    var best = 1;
    for (final p in parts) {
      final extra = p.row.extra['extra_attacks'];
      if (extra is num && 1 + extra.toInt() > best) best = 1 + extra.toInt();
    }
    if (hasFeature('Three Extra Attacks') && best < 4) best = 4;
    if (hasFeature('Two Extra Attacks') && best < 3) best = 3;
    if ((hasFeature('Extra Attack') || hasSubclassFeature('Extra Attack')) && best < 2) best = 2;
    return best;
  }

  /// Fighting style options from every class the character has.
  List<StyleOption> get fightingStyleOptions {
    final out = <StyleOption>[];
    for (final p in parts) {
      final lvl = p.cls.fightingStyleLevel;
      if (lvl == null || p.level < lvl) continue;
      for (final o in p.cls.fightingStyles) {
        if (!out.any((x) => x.id == o.id)) out.add(o);
      }
    }
    return out;
  }

  String? get fightingStyleName {
    final id = c.fightingStyleId;
    if (id == null) return null;
    for (final p in parts) {
      for (final o in p.cls.fightingStyles) {
        if (o.id == id) return o.name;
      }
    }
    return content.featById(id)?.name;
  }

  int get masteryCount {
    var best = 0;
    for (final p in parts) {
      final v = p.row.extra['weapon_mastery'];
      if (v is num && v.toInt() > best) best = v.toInt();
    }
    return best;
  }

  // ---------- Features ----------

  /// "Choose N" features reached (invocations, metamagic, maneuvers...).
  List<ChoiceSlot> get choiceSlots {
    final out = <ChoiceSlot>[];
    for (final p in parts) {
      for (final g in p.cls.choices) {
        final n = g.allowedAt(p.level);
        if (n > 0) out.add(ChoiceSlot('${p.cls.id}:${g.id}', g, n, p, null));
      }
      final sub = p.subclass;
      if (sub != null) {
        for (final g in sub.choices) {
          final n = g.allowedAt(p.level);
          if (n > 0) out.add(ChoiceSlot('${p.cls.id}:${sub.id}:${g.id}', g, n, p, sub));
        }
      }
    }
    return out;
  }

  List<String> picksFor(ChoiceSlot slot) => c.choices[slot.key] ?? const [];

  /// The picked options, as features.
  List<Trait> get chosenFeatures {
    final out = <Trait>[];
    for (final slot in choiceSlots) {
      final picks = picksFor(slot);
      if (picks.isEmpty) continue;
      if (slot.group.freeText) {
        out.add(Trait(slot.group.name, picks.join('\n'), 1));
        continue;
      }
      for (final id in picks) {
        for (final o in slot.group.options) {
          if (o.id == id) out.add(Trait('${slot.group.name}: ${o.name}', o.text, o.minLevel));
        }
      }
    }
    return out;
  }

  List<Trait> get classFeatures => [
        for (final p in parts) ...[
          for (final l in p.cls.levels)
            if (l.level <= p.level)
              ...l.features.map((f) => Trait(multiclassed && !p.primary ? '${f.name} (${p.cls.name})' : f.name, f.text, l.level)),
          ...?p.subclass?.features.where((f) => f.level <= p.level),
        ],
        ...chosenFeatures,
      ];

  List<Trait> get allSpeciesTraits => [
        ...?species?.traits,
        ...?subrace?.traits.where((t) => t.level <= c.level),
      ];

  // ---------- Resources ----------

  Map<String, Resource> get resources {
    final res = <String, Resource>{};
    for (final p in parts) {
      p.row.resources.forEach((k, v) {
        final old = res[k];
        if (old == null || v.max > old.max) res[k] = v;
      });
    }
    final cha = mod('cha');
    final bard = levelIn('bard');
    if (bard > 0) res['Bardic Inspiration'] = Resource(cha < 1 ? 1 : cha, bard >= 5 ? 'short' : 'long');
    final paladin = levelIn('paladin');
    if (paladin > 0) res['Lay on Hands (HP pool)'] = Resource(5 * paladin, 'long');
    if (levelIn('fighter') > 0 && !is2024) res['Second Wind'] = const Resource(1, 'short');
    if (levelIn('druid') >= 2 && !is2024) res['Wild Shape'] = const Resource(2, 'short');
    if (levelIn('wizard') > 0) res['Arcane Recovery'] = const Resource(1, 'long');
    if (levelIn('cleric') >= 2 && !is2024 && !res.containsKey('Channel Divinity')) {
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

  dynamic _extra(String key) {
    for (final p in parts) {
      final v = p.row.extra[key];
      if (v != null) return v;
    }
    return null;
  }

  /// Handy numbers for the classes (Sneak Attack, Rage damage, Martial Arts...).
  Map<String, String> get classNumbers {
    final res = <String, String>{};
    for (final p in parts) {
      final e = p.row.extra;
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
    }
    return res;
  }

  int get rageDamage {
    final v = partOf('barbarian')?.row.extra['rage_damage_bonus'] ?? _extra('rage_damage_bonus');
    return v is num ? v.toInt() : 0;
  }

  String? get martialArtsDie {
    final e = partOf('monk')?.row.extra ?? const {};
    if (e['martial_arts'] != null) return '${e['martial_arts']}';
    if (e['martial_arts_die'] != null) return '1d${e['martial_arts_die']}';
    return null;
  }

  // ---------- Spellcasting ----------

  List<ClassPart> get casterParts => parts.where((p) => p.spellAbility != null).toList();

  ClassPart? get mainCaster {
    final cp = casterParts;
    return cp.isEmpty ? null : cp.first;
  }

  /// Spellcasting from the first class's subclass (Eldritch Knight...).
  Subclass? get castingSubclass => primary?.castingSubclass;

  bool get isCaster {
    if (spellAbility == null) return false;
    return spellSlots.any((s) => s > 0) || cantripsAllowed > 0 || grantedSpells.isNotEmpty;
  }

  String? get spellAbility => mainCaster?.spellAbility;

  int get spellSaveDc => 8 + profBonus + (spellAbility == null ? 0 : mod(spellAbility!));

  int get spellAttack => profBonus + (spellAbility == null ? 0 : mod(spellAbility!));

  /// The ability a particular spell is cast with when classes differ.
  String? abilityFor(Spell sp) {
    for (final p in casterParts) {
      if (sp.classes.contains(p.spellList)) return p.spellAbility;
    }
    for (final g in grantedSpells) {
      if (g.spell.id == sp.id && g.part != null) return g.part!.spellAbility;
    }
    return spellAbility;
  }

  int spellSaveDcFor(Spell sp) {
    final a = abilityFor(sp);
    return 8 + profBonus + (a == null ? 0 : mod(a));
  }

  int spellAttackFor(Spell sp) {
    final a = abilityFor(sp);
    return profBonus + (a == null ? 0 : mod(a));
  }

  List<int> get spellSlots {
    final cp = casterParts;
    if (cp.isEmpty) return const [];
    final normal = cp.where((p) => p.casterType != 'pact').toList();
    final pact = cp.where((p) => p.casterType == 'pact').toList();
    var slots = List<int>.filled(9, 0);
    if (normal.length == 1) {
      final own = normal.first.ownSlots;
      for (var i = 0; i < own.length && i < 9; i++) {
        slots[i] = own[i];
      }
    } else if (normal.length > 1) {
      var lvl = 0;
      for (final p in normal) {
        switch (p.casterType) {
          case 'full':
            lvl += p.level;
          case 'half':
            lvl += is2024 ? (p.level + 1) ~/ 2 : (p.level >= 2 ? p.level ~/ 2 : 0);
          case 'third':
            lvl += p.level ~/ 3;
        }
      }
      if (lvl > 0) slots = List.of(multiclassSlots[(lvl > 20 ? 20 : lvl) - 1]);
    }
    for (final p in pact) {
      final own = p.ownSlots;
      for (var i = 0; i < own.length && i < 9; i++) {
        slots[i] += own[i];
      }
    }
    return slots;
  }

  /// Pure Warlock: all slots come back on a short rest.
  bool get pactMagic {
    final cp = casterParts;
    return cp.isNotEmpty && cp.every((p) => p.casterType == 'pact');
  }

  /// Pact Magic slots mixed in with other slots (Warlock multiclass): (slot level, count).
  (int, int)? get pactSlots {
    if (pactMagic) return null;
    for (final p in casterParts) {
      if (p.casterType != 'pact') continue;
      final own = p.ownSlots;
      for (var i = own.length - 1; i >= 0; i--) {
        if (own[i] > 0) return (i + 1, own[i]);
      }
    }
    return null;
  }

  int get maxSpellLevel {
    final s = spellSlots;
    for (var i = s.length - 1; i >= 0; i--) {
      if (s[i] > 0) return i + 1;
    }
    return 0;
  }

  int get cantripsAllowed => casterParts.fold<int>(0, (a, p) => a + p.cantrips);

  int _allowedFor(ClassPart p) {
    final sub = p.castingSubclass;
    if (sub != null) return sub.knownByLevel[p.level] ?? 0;
    final lv = p.row;
    final cls = p.cls;
    if (cls.spellAbility == null) return 0;
    if (lv.prepared != null) return lv.prepared!;
    if (lv.spellsKnown != null) return lv.spellsKnown!;
    if (p.ownMaxSpellLevel == 0) return 0;
    final m = mod(cls.spellAbility!);
    final half = cls.caster == 'half' || cls.id == 'paladin';
    final n = half ? m + p.level ~/ 2 : m + p.level;
    return n < 1 ? 1 : n;
  }

  /// How many levelled spells the character can know or prepare.
  int get spellsAllowed => casterParts.fold<int>(0, (a, p) => a + _allowedFor(p));

  String get spellListLabel {
    final cls = charClass;
    if (cls == null) return 'Spells';
    if (castingSubclass != null) return 'Spells known';
    if (!is2024 && cls.prepares) return 'Prepared spells';
    if (is2024) return 'Prepared spells';
    return 'Spells known';
  }

  /// The spell list of the first casting class.
  String? get spellListId => mainCaster?.spellList ?? charClass?.id;

  Spell? spellNamed(String name) {
    final n = name.toLowerCase();
    for (final s in content.spells) {
      if (s.name.toLowerCase() == n) return s;
    }
    return null;
  }

  /// Spells from the subclass (domain, oath...) and species.
  List<GrantedSpellView> get grantedSpells {
    final out = <GrantedSpellView>[];
    void add(GrantedSpell g, String from, ClassPart? part) {
      final sp = spellNamed(g.name);
      if (sp == null || out.any((x) => x.spell.id == sp.id)) return;
      out.add(GrantedSpellView(sp, from, g.prepared, part));
    }

    for (final p in parts) {
      final sub = p.subclass;
      if (sub == null) continue;
      final picked = {
        for (final slot in choiceSlots)
          if (slot.part.cls.id == p.cls.id) ...picksFor(slot),
      };
      for (final g in sub.spells) {
        if (g.level > p.level) continue;
        if (g.requires != null && !picked.contains(g.requires)) continue;
        add(g, sub.name, p);
      }
    }
    for (final g in [...?species?.spells, ...?subrace?.spells]) {
      if (g.level <= c.level) add(g, speciesName, null);
    }
    return out;
  }

  /// Spells the character can pick from, for every class they cast with.
  List<Spell> get classSpellList {
    final out = <Spell>[];
    final ids = <String>{};
    for (final p in casterParts) {
      final max = p.ownMaxSpellLevel;
      final schools = p.castingSubclass?.castingSchools ?? const <String>[];
      final anySchool = (p.castingSubclass?.anySchoolByLevel[p.level] ?? 0) > 0;
      for (final s in content.spells) {
        if (!s.classes.contains(p.spellList)) continue;
        if (s.level == 0 && p.cantrips == 0) continue;
        if (s.level > 0 && s.level > max) continue;
        if (s.level > 0 && schools.isNotEmpty && !anySchool && !schools.contains(s.school.toLowerCase())) continue;
        if (ids.add(s.id)) out.add(s);
      }
    }
    for (final g in grantedSpells) {
      if (g.prepared) continue;
      if (g.part != null && g.spell.level > g.part!.ownMaxSpellLevel) continue;
      if (ids.add(g.spell.id)) out.add(g.spell);
    }
    return out;
  }

  List<Spell> get chosenCantrips =>
      [for (final id in c.cantrips) if (content.spellById(id) != null) content.spellById(id)!];

  List<Spell> get chosenSpells =>
      [for (final id in c.spells) if (content.spellById(id) != null) content.spellById(id)!];

  int slotsLeft(int spellLevel) {
    final i = spellLevel - 1;
    final slots = spellSlots;
    if (i < 0 || i >= slots.length) return 0;
    final left = slots[i] - c.slotsUsed[i];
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
    final a = abilityFor(s);
    final m = a == null ? 0 : mod(a);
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

  // ---------- Spellbook ----------

  /// Wizards copy spells into a spellbook and prepare some of them each day.
  bool get usesSpellbook => levelIn('wizard') > 0;

  /// Spells in a wizard's book (the prepared ones are always in it too).
  List<Spell> get spellbookSpells => [
        for (final id in {...c.spellbook, ...c.spells.where((id) => content.spellById(id)?.classes.contains('wizard') ?? false)})
          if (content.spellById(id) != null) content.spellById(id)!,
      ];

  /// Spells a wizard gets free in the book: 6 at level 1 and 2 more per level.
  int get spellbookFree {
    final w = levelIn('wizard');
    return w == 0 ? 0 : 6 + 2 * (w - 1);
  }

  /// Casters who change their prepared spells after a long rest.
  bool get preparesDaily =>
      casterParts.any((p) => is2024 || p.cls.prepares || (p.row.prepared != null && p.castingSubclass == null));

  // ---------- Wild Shape ----------

  /// Highest beast CR and whether flying/swimming forms are allowed.
  (num, bool, bool)? get wildShapeLimits {
    final d = levelIn('druid');
    if (d < 2) return null;
    final moon = partOf('druid')?.subclass?.name.toLowerCase().contains('moon') ?? false;
    num cr = d >= 8 ? 1 : (d >= 4 ? 0.5 : 0.25);
    if (moon && !is2024) cr = d >= 6 ? d ~/ 3 : 1;
    if (moon && is2024) cr = d >= 3 ? d ~/ 3 : cr;
    final swim = d >= 4;
    final fly = d >= 8;
    return (cr, swim, fly);
  }

  Monster? get wildShape => content.monsterById(c.wildShapeId);

  // ---------- Multiclass checks ----------

  /// Ability scores a class needs for multiclassing, as text ("Str 13 or Dex 13").
  String multiclassNeedsText(CharClass cls) {
    final parts = cls.multiclassNeeds.entries.map((e) => '${e.key[0].toUpperCase()}${e.key.substring(1)} ${e.value}');
    return parts.join(cls.multiclassNeedsAny ? ' or ' : ' and ');
  }

  bool meetsMulticlass(CharClass cls) {
    if (cls.multiclassNeeds.isEmpty) return true;
    bool ok(MapEntry<String, int> e) => score(e.key) >= e.value;
    return cls.multiclassNeedsAny ? cls.multiclassNeeds.entries.any(ok) : cls.multiclassNeeds.entries.every(ok);
  }

  /// Rules worth pointing out that don't stop the hero being saved.
  List<String> get warnings {
    final w = <String>[];
    if (multiclassed) {
      for (final p in parts) {
        if (!meetsMulticlass(p.cls)) {
          w.add('Multiclassing ${p.primary ? 'out of' : 'into'} ${p.cls.name} needs ${multiclassNeedsText(p.cls)}.');
        }
      }
    }
    return w;
  }

  // ---------- Attacks ----------

  List<Attack> get attacks => [
        for (final id in c.weaponIds)
          if (content.weaponById(id) != null) Attack(this, content.weaponById(id)!),
      ];

  bool weaponProficient(Weapon w) {
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), ' ').split(RegExp(r'\s+')).where((t) => t.isNotEmpty).map((t) => t.endsWith('s') && t.length > 3 ? t.substring(0, t.length - 1) : t).toSet().join(' ');
    final profs = [
      ...?charClass?.proficiencies,
      for (final p in parts)
        if (!p.primary) ...p.cls.multiclassProficiencies,
    ].map((p) => p.toLowerCase()).toList();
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
      if (extraLevels >= c.level && c.extraClasses.isNotEmpty) {
        p.add('Your other classes use up all ${c.level} levels. Raise your level or lower the other classes.');
      }
      for (final e in c.extraClasses) {
        final x = content.classById(e.classId);
        if (x == null) {
          p.add('One of your other classes is missing from the content.');
          continue;
        }
        if (x.id == cls.id || c.extraClasses.where((y) => y.classId == e.classId).length > 1) {
          p.add('${x.name} is listed twice. Put all your ${x.name} levels in one place.');
        }
        if (e.skills.length != x.multiclassSkills) p.add('Pick ${x.multiclassSkills} skill(s) from multiclassing into ${x.name}.');
      }
      if (fightingStyleOptions.isNotEmpty && c.fightingStyleId == null) {
        p.add('Pick a fighting style.');
      }
      if (masteryCount > 0 && c.masteries.length != masteryCount) {
        p.add('Pick $masteryCount weapon masteries.');
      }
      final expertiseNeeded = parts.fold<int>(0, (a, x) => a + x.cls.expertiseLevels.where((l) => l <= x.level).length * 2);
      if (c.expertise.length != expertiseNeeded) p.add('Pick $expertiseNeeded Expertise skills.');
      for (final (k, label) in asiKeys) {
        final ch = c.asi[k];
        if (ch == null ||
            (ch.kind == 'asi' && ch.bonus.values.fold<int>(0, (a, b) => a + b) != 2) ||
            (ch.kind == 'feat' && ch.featId == null)) {
          p.add('Finish your $label Ability Score Improvement.');
        }
      }
      for (final slot in choiceSlots) {
        if (slot.group.freeText) continue;
        final n = picksFor(slot).length;
        if (n < slot.allowed) p.add('Pick ${slot.allowed - n} more ${slot.label}.');
        if (n > slot.allowed) p.add('Too many ${slot.label}: you can have ${slot.allowed}.');
      }
      for (final x in casterParts) {
        final sub = x.castingSubclass;
        if (sub == null || sub.castingSchools.isEmpty) continue;
        final free = sub.anySchoolByLevel[x.level] ?? 0;
        final outside = chosenSpells
            .where((sp) => sp.classes.contains(x.spellList) && !sub.castingSchools.contains(sp.school.toLowerCase()))
            .length;
        if (outside > free) {
          p.add('${sub.name}: only $free of your spells can come from outside ${sub.castingSchools.join(' and ')}.');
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
      sheet.levelIn('monk') > 0 &&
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
