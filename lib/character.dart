import 'dart:math';

/// A choice made at an Ability Score Improvement level.
class AsiChoice {
  String kind; // 'asi' or 'feat'
  Map<String, int> bonus; // e.g. {'str': 2} or {'str': 1, 'con': 1}
  String? featId;
  AsiChoice({this.kind = 'asi', Map<String, int>? bonus, this.featId}) : bonus = bonus ?? {};

  Map<String, dynamic> toJson() => {'kind': kind, 'bonus': bonus, 'featId': featId};
  factory AsiChoice.fromJson(Map<String, dynamic> j) => AsiChoice(
        kind: (j['kind'] as String?) ?? 'asi',
        bonus: (j['bonus'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, (v as num).toInt())),
        featId: j['featId'] as String?,
      );
}

/// A second (third...) class when multiclassing.
class ExtraClass {
  String classId;
  String? subclassId;
  int level;

  /// Skills some classes give when you multiclass into them (Bard, Ranger, Rogue).
  List<String> skills;
  ExtraClass({required this.classId, this.subclassId, this.level = 1, List<String>? skills}) : skills = skills ?? [];

  Map<String, dynamic> toJson() => {'classId': classId, 'subclassId': subclassId, 'level': level, 'skills': skills};
  factory ExtraClass.fromJson(Map<String, dynamic> j) => ExtraClass(
        classId: j['classId'] as String,
        subclassId: j['subclassId'] as String?,
        level: (j['level'] as num?)?.toInt() ?? 1,
        skills: (j['skills'] as List? ?? []).map((e) => e.toString()).toList(),
      );
}

/// A familiar, animal companion, mount or other sidekick.
class Companion {
  String id;
  String name;
  String? monsterId;
  int hp, maxHp, ac;
  String notes;
  Companion({String? id, required this.name, this.monsterId, this.hp = 1, this.maxHp = 1, this.ac = 10, this.notes = ''})
      : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'monsterId': monsterId, 'hp': hp, 'maxHp': maxHp, 'ac': ac, 'notes': notes};
  factory Companion.fromJson(Map<String, dynamic> j) => Companion(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Companion',
        monsterId: j['monsterId'] as String?,
        hp: (j['hp'] as num?)?.toInt() ?? 1,
        maxHp: (j['maxHp'] as num?)?.toInt() ?? 1,
        ac: (j['ac'] as num?)?.toInt() ?? 10,
        notes: (j['notes'] as String?) ?? '',
      );
}

/// A timed effect on the hero (Bless, Haste, a potion...), counted in rounds.
class PlayerEffect {
  String label;
  int rounds;
  PlayerEffect(this.label, this.rounds);
  Map<String, dynamic> toJson() => {'label': label, 'rounds': rounds};
  factory PlayerEffect.fromJson(Map<String, dynamic> j) =>
      PlayerEffect((j['label'] as String?) ?? '?', (j['rounds'] as num?)?.toInt() ?? 1);
}

/// A saved character: everything the player chose, plus play state.
/// Calculated values live in rules.dart.
class Character {
  String id;
  String name;
  String rules; // '2014' or '2024'
  String? speciesId;
  String? subraceId;
  String? classId;
  String? subclassId;
  String? backgroundId;

  /// Other classes when multiclassing. [level] is the total character level;
  /// the first class has whatever is left after these.
  List<ExtraClass> extraClasses;

  /// Picks for "choose N" features, keyed "classId:groupId" (option ids, or
  /// the player's own text when the content has no option list).
  Map<String, List<String>> choices;

  /// Experience points, levels the DM has granted but not taken yet, and HP
  /// gained above (or below) the average from rolling Hit Dice on level up.
  int xp;
  int levelsPending;
  int hpAdjust;

  /// Wizards: every spell copied into the spellbook (prepared ones are in [spells]).
  List<String> spellbook;

  List<Companion> companions;

  /// Wild Shape: the beast form (monster id) and its hit points.
  String? wildShapeId;
  int wildShapeHp;

  /// Rounds left on the spell being concentrated on (null: not counted).
  int? concentrationRounds;
  List<PlayerEffect> effects;
  int level;

  Map<String, int> baseScores;
  String abilityMethod; // 'standard', 'pointbuy', 'manual'
  Map<String, int> backgroundBonus; // 2024
  List<String> speciesAbilityPicks; // e.g. Half-Elf +1 picks

  List<String> classSkills;
  List<String> speciesSkills;
  List<String> expertise;
  String? fightingStyleId;
  String? originFeatId;
  List<String> masteries;
  Map<String, AsiChoice> asi; // level (as string) -> choice

  List<String> cantrips;
  List<String> spells;

  String armorId;
  bool shield;
  List<String> weaponIds;
  String inventory;
  int gold;

  // Play state
  int? hpCurrent;
  int hpTemp;
  Map<String, int> resourcesUsed;
  List<int> slotsUsed;
  bool heroicInspiration;
  bool raging;
  List<String> conditions;
  int deathSuccesses;
  int deathFailures;
  int hitDiceUsed;
  String? concentration; // spell id being concentrated on
  String notes;

  /// Story details for the sheet: alignment, age, height, weight, eyes, skin,
  /// hair, personality, ideals, bonds, flaws, appearance, allies, treasure.
  Map<String, String> details;

  // Preferences
  bool beginnerMode;
  String diceMode; // 'app' or 'real'
  Map<String, bool> sharing;

  Character({
    String? id,
    this.name = '',
    this.rules = '2014',
    this.speciesId,
    this.subraceId,
    this.classId,
    this.subclassId,
    this.backgroundId,
    this.level = 1,
    Map<String, int>? baseScores,
    this.abilityMethod = 'standard',
    Map<String, int>? backgroundBonus,
    List<String>? speciesAbilityPicks,
    List<String>? classSkills,
    List<String>? speciesSkills,
    List<String>? expertise,
    this.fightingStyleId,
    this.originFeatId,
    List<String>? masteries,
    Map<String, AsiChoice>? asi,
    List<String>? cantrips,
    List<String>? spells,
    this.armorId = 'none',
    this.shield = false,
    List<String>? weaponIds,
    this.inventory = '',
    this.gold = 0,
    this.hpCurrent,
    this.hpTemp = 0,
    Map<String, int>? resourcesUsed,
    List<int>? slotsUsed,
    this.heroicInspiration = false,
    this.raging = false,
    List<String>? conditions,
    this.deathSuccesses = 0,
    this.deathFailures = 0,
    this.hitDiceUsed = 0,
    this.concentration,
    this.notes = '',
    Map<String, String>? details,
    List<ExtraClass>? extraClasses,
    Map<String, List<String>>? choices,
    this.xp = 0,
    this.levelsPending = 0,
    this.hpAdjust = 0,
    List<String>? spellbook,
    List<Companion>? companions,
    this.wildShapeId,
    this.wildShapeHp = 0,
    this.concentrationRounds,
    List<PlayerEffect>? effects,
    this.beginnerMode = true,
    this.diceMode = 'app',
    Map<String, bool>? sharing,
  })  : id = id ?? _newId(),
        baseScores = baseScores ?? {'str': 15, 'dex': 14, 'con': 13, 'int': 12, 'wis': 10, 'cha': 8},
        backgroundBonus = backgroundBonus ?? {},
        speciesAbilityPicks = speciesAbilityPicks ?? [],
        classSkills = classSkills ?? [],
        speciesSkills = speciesSkills ?? [],
        expertise = expertise ?? [],
        masteries = masteries ?? [],
        asi = asi ?? {},
        cantrips = cantrips ?? [],
        spells = spells ?? [],
        weaponIds = weaponIds ?? [],
        resourcesUsed = resourcesUsed ?? {},
        slotsUsed = slotsUsed ?? List.filled(9, 0),
        conditions = conditions ?? [],
        details = details ?? {},
        extraClasses = extraClasses ?? [],
        choices = choices ?? {},
        spellbook = spellbook ?? [],
        companions = companions ?? [],
        effects = effects ?? [],
        sharing = sharing ?? defaultSharing();

  String detail(String key) => details[key] ?? '';

  static Map<String, bool> defaultSharing() => {
        'ac': true,
        'hpExact': false,
        'hpStatus': true,
        'conditions': true,
        'spells': true,
        'slots': false,
        'inventory': false,
        'gold': false,
        'notes': false,
      };

  static String _newId() {
    final r = Random();
    return '${DateTime.now().millisecondsSinceEpoch}-${r.nextInt(1 << 30)}';
  }

  Map<String, dynamic> toJson() => {
        'version': 2,
        'id': id,
        'name': name,
        'rules': rules,
        'speciesId': speciesId,
        'subraceId': subraceId,
        'classId': classId,
        'subclassId': subclassId,
        'backgroundId': backgroundId,
        'level': level,
        'baseScores': baseScores,
        'abilityMethod': abilityMethod,
        'backgroundBonus': backgroundBonus,
        'speciesAbilityPicks': speciesAbilityPicks,
        'classSkills': classSkills,
        'speciesSkills': speciesSkills,
        'expertise': expertise,
        'fightingStyleId': fightingStyleId,
        'originFeatId': originFeatId,
        'masteries': masteries,
        'asi': asi.map((k, v) => MapEntry(k, v.toJson())),
        'cantrips': cantrips,
        'spells': spells,
        'armorId': armorId,
        'shield': shield,
        'weaponIds': weaponIds,
        'inventory': inventory,
        'gold': gold,
        'hpCurrent': hpCurrent,
        'hpTemp': hpTemp,
        'resourcesUsed': resourcesUsed,
        'slotsUsed': slotsUsed,
        'heroicInspiration': heroicInspiration,
        'raging': raging,
        'conditions': conditions,
        'deathSuccesses': deathSuccesses,
        'deathFailures': deathFailures,
        'hitDiceUsed': hitDiceUsed,
        'concentration': concentration,
        'notes': notes,
        'details': details,
        'extraClasses': extraClasses.map((e) => e.toJson()).toList(),
        'choices': choices,
        'xp': xp,
        'levelsPending': levelsPending,
        'hpAdjust': hpAdjust,
        'spellbook': spellbook,
        'companions': companions.map((e) => e.toJson()).toList(),
        'wildShapeId': wildShapeId,
        'wildShapeHp': wildShapeHp,
        'concentrationRounds': concentrationRounds,
        'effects': effects.map((e) => e.toJson()).toList(),
        'beginnerMode': beginnerMode,
        'diceMode': diceMode,
        'sharing': sharing,
      };

  static Map<String, int> _intMap(dynamic v) => v == null
      ? <String, int>{}
      : (v as Map<String, dynamic>).map((k, val) => MapEntry(k, (val as num).toInt()));

  static List<String> _list(dynamic v) =>
      v == null ? <String>[] : (v as List).map((e) => e as String).toList();

  factory Character.fromJson(Map<String, dynamic> j) {
    // Version 1 files (first test build) used ids like "human-2014".
    String? fix(String? id) =>
        id?.replaceAll(RegExp(r'-(2014|2024)$'), '');
    final slots = (j['slotsUsed'] as List?)?.map((e) => (e as num).toInt()).toList();
    return Character(
      id: j['id'] as String?,
      name: (j['name'] as String?) ?? '',
      rules: (j['rules'] as String?) ?? '2014',
      speciesId: fix(j['speciesId'] as String?),
      subraceId: j['subraceId'] as String?,
      classId: fix(j['classId'] as String?),
      subclassId: fix(j['subclassId'] as String?),
      backgroundId: fix(j['backgroundId'] as String?),
      level: (j['level'] as num?)?.toInt() ?? 1,
      baseScores: j['baseScores'] == null ? null : _intMap(j['baseScores']),
      abilityMethod: (j['abilityMethod'] as String?) ?? 'standard',
      backgroundBonus: _intMap(j['backgroundBonus']),
      speciesAbilityPicks: _list(j['speciesAbilityPicks']),
      classSkills: _list(j['classSkills']),
      speciesSkills: _list(j['speciesSkills']),
      expertise: _list(j['expertise']),
      fightingStyleId: j['fightingStyleId'] as String?,
      originFeatId: j['originFeatId'] as String?,
      masteries: _list(j['masteries']),
      asi: (j['asi'] as Map<String, dynamic>? ?? {})
          .map((k, v) => MapEntry(k, AsiChoice.fromJson(v as Map<String, dynamic>))),
      cantrips: _list(j['cantrips']),
      spells: _list(j['spells']),
      armorId: (j['armorId'] as String?) ?? 'none',
      shield: (j['shield'] as bool?) ?? false,
      weaponIds: _list(j['weaponIds']),
      inventory: (j['inventory'] as String?) ?? '',
      gold: (j['gold'] as num?)?.toInt() ?? 0,
      hpCurrent: (j['hpCurrent'] as num?)?.toInt(),
      hpTemp: (j['hpTemp'] as num?)?.toInt() ?? 0,
      resourcesUsed: _intMap(j['resourcesUsed']),
      slotsUsed: slots != null && slots.length == 9 ? slots : null,
      heroicInspiration: (j['heroicInspiration'] as bool?) ?? false,
      raging: (j['raging'] as bool?) ?? false,
      conditions: _list(j['conditions']),
      deathSuccesses: (j['deathSuccesses'] as num?)?.toInt() ?? 0,
      deathFailures: (j['deathFailures'] as num?)?.toInt() ?? 0,
      hitDiceUsed: (j['hitDiceUsed'] as num?)?.toInt() ?? 0,
      concentration: j['concentration'] as String?,
      notes: (j['notes'] as String?) ?? '',
      details: (j['details'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, v.toString())),
      extraClasses: (j['extraClasses'] as List? ?? [])
          .map((e) => ExtraClass.fromJson(e as Map<String, dynamic>))
          .toList(),
      choices: (j['choices'] as Map<String, dynamic>? ?? {})
          .map((k, v) => MapEntry(k, (v as List).map((e) => e.toString()).toList())),
      xp: (j['xp'] as num?)?.toInt() ?? 0,
      levelsPending: (j['levelsPending'] as num?)?.toInt() ?? 0,
      hpAdjust: (j['hpAdjust'] as num?)?.toInt() ?? 0,
      spellbook: (j['spellbook'] as List?)?.map((e) => e.toString()).toList(),
      companions: (j['companions'] as List?)?.map((e) => Companion.fromJson(e as Map<String, dynamic>)).toList(),
      wildShapeId: j['wildShapeId'] as String?,
      wildShapeHp: (j['wildShapeHp'] as num?)?.toInt() ?? 0,
      concentrationRounds: (j['concentrationRounds'] as num?)?.toInt(),
      effects: (j['effects'] as List?)?.map((e) => PlayerEffect.fromJson(e as Map<String, dynamic>)).toList(),
      beginnerMode: (j['beginnerMode'] as bool?) ?? true,
      diceMode: (j['diceMode'] as String?) ?? 'app',
      sharing: j['sharing'] == null
          ? null
          : (j['sharing'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as bool)),
    );
  }
}
