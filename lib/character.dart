import 'dart:math';

/// A saved character. Everything the player chose, plus play state
/// (current HP, uses spent, conditions). Calculated values live in rules.dart.
class Character {
  String id;
  String name;
  String rules; // '2014' or '2024'
  String? speciesId;
  String? classId;
  String? subclassId;
  String? backgroundId;
  int level;

  /// Scores before species/background bonuses.
  Map<String, int> baseScores;
  String abilityMethod; // 'standard', 'pointbuy', 'manual'

  /// 2024 rules: ability bonuses picked from the background (+2/+1 or +1/+1/+1).
  Map<String, int> backgroundBonus;

  List<String> classSkills; // picked from the class list
  List<String> speciesSkills; // 2024 Human: Skillful
  String? fightingStyleId;
  String? originFeatId; // 2024 Human: Versatile
  List<String> masteries; // 2024: weapon ids with mastery

  String armorId;
  bool shield;
  List<String> weaponIds;

  // Play state
  int? hpCurrent;
  int hpTemp;
  int secondWindUsed;
  int actionSurgeUsed;
  bool heroicInspiration;
  List<String> conditions;
  String notes;

  // Preferences
  bool beginnerMode;
  String diceMode; // 'app' or 'real'

  Character({
    String? id,
    this.name = '',
    this.rules = '2014',
    this.speciesId,
    this.classId,
    this.subclassId,
    this.backgroundId,
    this.level = 1,
    Map<String, int>? baseScores,
    this.abilityMethod = 'standard',
    Map<String, int>? backgroundBonus,
    List<String>? classSkills,
    List<String>? speciesSkills,
    this.fightingStyleId,
    this.originFeatId,
    List<String>? masteries,
    this.armorId = 'none',
    this.shield = false,
    List<String>? weaponIds,
    this.hpCurrent,
    this.hpTemp = 0,
    this.secondWindUsed = 0,
    this.actionSurgeUsed = 0,
    this.heroicInspiration = false,
    List<String>? conditions,
    this.notes = '',
    this.beginnerMode = true,
    this.diceMode = 'app',
  })  : id = id ?? _newId(),
        baseScores = baseScores ??
            {'str': 8, 'dex': 8, 'con': 8, 'int': 8, 'wis': 8, 'cha': 8},
        backgroundBonus = backgroundBonus ?? {},
        classSkills = classSkills ?? [],
        speciesSkills = speciesSkills ?? [],
        masteries = masteries ?? [],
        weaponIds = weaponIds ?? [],
        conditions = conditions ?? [];

  static String _newId() {
    final r = Random();
    return '${DateTime.now().millisecondsSinceEpoch}-${r.nextInt(1 << 30)}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'rules': rules,
        'speciesId': speciesId,
        'classId': classId,
        'subclassId': subclassId,
        'backgroundId': backgroundId,
        'level': level,
        'baseScores': baseScores,
        'abilityMethod': abilityMethod,
        'backgroundBonus': backgroundBonus,
        'classSkills': classSkills,
        'speciesSkills': speciesSkills,
        'fightingStyleId': fightingStyleId,
        'originFeatId': originFeatId,
        'masteries': masteries,
        'armorId': armorId,
        'shield': shield,
        'weaponIds': weaponIds,
        'hpCurrent': hpCurrent,
        'hpTemp': hpTemp,
        'secondWindUsed': secondWindUsed,
        'actionSurgeUsed': actionSurgeUsed,
        'heroicInspiration': heroicInspiration,
        'conditions': conditions,
        'notes': notes,
        'beginnerMode': beginnerMode,
        'diceMode': diceMode,
      };

  static Map<String, int> _intMap(dynamic v) => v == null
      ? <String, int>{}
      : (v as Map<String, dynamic>).map((k, val) => MapEntry(k, val as int));

  static List<String> _list(dynamic v) =>
      v == null ? <String>[] : (v as List).map((e) => e as String).toList();

  factory Character.fromJson(Map<String, dynamic> j) => Character(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? '',
        rules: (j['rules'] as String?) ?? '2014',
        speciesId: j['speciesId'] as String?,
        classId: j['classId'] as String?,
        subclassId: j['subclassId'] as String?,
        backgroundId: j['backgroundId'] as String?,
        level: (j['level'] as int?) ?? 1,
        baseScores: _intMap(j['baseScores']),
        abilityMethod: (j['abilityMethod'] as String?) ?? 'standard',
        backgroundBonus: _intMap(j['backgroundBonus']),
        classSkills: _list(j['classSkills']),
        speciesSkills: _list(j['speciesSkills']),
        fightingStyleId: j['fightingStyleId'] as String?,
        originFeatId: j['originFeatId'] as String?,
        masteries: _list(j['masteries']),
        armorId: (j['armorId'] as String?) ?? 'none',
        shield: (j['shield'] as bool?) ?? false,
        weaponIds: _list(j['weaponIds']),
        hpCurrent: j['hpCurrent'] as int?,
        hpTemp: (j['hpTemp'] as int?) ?? 0,
        secondWindUsed: (j['secondWindUsed'] as int?) ?? 0,
        actionSurgeUsed: (j['actionSurgeUsed'] as int?) ?? 0,
        heroicInspiration: (j['heroicInspiration'] as bool?) ?? false,
        conditions: _list(j['conditions']),
        notes: (j['notes'] as String?) ?? '',
        beginnerMode: (j['beginnerMode'] as bool?) ?? true,
        diceMode: (j['diceMode'] as String?) ?? 'app',
      );
}
