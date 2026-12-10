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
      beginnerMode: (j['beginnerMode'] as bool?) ?? true,
      diceMode: (j['diceMode'] as String?) ?? 'app',
      sharing: j['sharing'] == null
          ? null
          : (j['sharing'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as bool)),
    );
  }
}
