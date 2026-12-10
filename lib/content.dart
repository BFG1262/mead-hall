import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Ability keys in sheet order.
const abilityKeys = ['str', 'dex', 'con', 'int', 'wis', 'cha'];

const abilityNames = {
  'str': 'Strength',
  'dex': 'Dexterity',
  'con': 'Constitution',
  'int': 'Intelligence',
  'wis': 'Wisdom',
  'cha': 'Charisma',
};

/// Skill id -> (display name, ability key).
const skills = <String, (String, String)>{
  'acrobatics': ('Acrobatics', 'dex'),
  'animal-handling': ('Animal Handling', 'wis'),
  'arcana': ('Arcana', 'int'),
  'athletics': ('Athletics', 'str'),
  'deception': ('Deception', 'cha'),
  'history': ('History', 'int'),
  'insight': ('Insight', 'wis'),
  'intimidation': ('Intimidation', 'cha'),
  'investigation': ('Investigation', 'int'),
  'medicine': ('Medicine', 'wis'),
  'nature': ('Nature', 'int'),
  'perception': ('Perception', 'wis'),
  'performance': ('Performance', 'cha'),
  'persuasion': ('Persuasion', 'cha'),
  'religion': ('Religion', 'int'),
  'sleight-of-hand': ('Sleight of Hand', 'dex'),
  'stealth': ('Stealth', 'dex'),
  'survival': ('Survival', 'wis'),
};

String skillName(String id) => skills[id]?.$1 ?? id;

/// Actions every character can take, in Mead Hall's own words.
const standardActions = <(String, String)>[
  ('Attack', 'Make a weapon attack. Your attack cards show exactly what to roll.'),
  ('Cast a Spell', 'Cast a spell with a casting time of one action. Your spell cards show what to roll.'),
  ('Dash', 'Move again: your movement this turn is doubled.'),
  ('Disengage', 'Your movement doesn\'t provoke Opportunity Attacks for the rest of this turn.'),
  ('Dodge', 'Until your next turn, attacks against you have Disadvantage and you have Advantage on Dexterity saves.'),
  ('Help', 'Give an ally Advantage on their next check, or on their next attack against an enemy next to you.'),
  ('Hide', 'Make a Dexterity (Stealth) check to hide when you\'re out of sight.'),
  ('Ready', 'Pick a trigger and an action. When the trigger happens before your next turn, use your Reaction to do it.'),
  ('Search', 'Make a Wisdom (Perception) or Intelligence (Investigation) check to look for something.'),
  ('Use an Object', 'Do something with an object, like drinking a potion or pulling a lever.'),
];

typedef J = Map<String, dynamic>;

List<String> _strs(dynamic v) =>
    v == null ? <String>[] : (v as List).map((e) => e.toString()).toList();

List<J> _maps(dynamic v) =>
    v == null ? <J>[] : (v as List).map((e) => e as J).toList();

Map<String, int> _intMap(dynamic v) => v == null
    ? <String, int>{}
    : (v as J).map((k, val) => MapEntry(k, (val as num).toInt()));

class Trait {
  final String name;
  final String text;
  final int level;
  const Trait(this.name, this.text, [this.level = 1]);
  factory Trait.fromJson(J j) => Trait(
      j['name'] as String, (j['text'] as String?) ?? '', (j['level'] as num?)?.toInt() ?? 1);
}

List<Trait> _traits(dynamic v) => _maps(v).map(Trait.fromJson).toList();

/// One option in a "choose N" feature (an invocation, a metamagic, a maneuver...).
class ChoiceOption {
  final String id, name, text;

  /// Class level needed before it can be picked.
  final int minLevel;
  ChoiceOption(this.id, this.name, this.text, [this.minLevel = 1]);
  ChoiceOption.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        text = (j['text'] as String?) ?? '',
        minLevel = (j['minLevel'] as num?)?.toInt() ?? 1;
}

/// A feature that has you pick options as you level: Eldritch Invocations,
/// Metamagic, Battle Master maneuvers, Favored Enemy...
class ChoiceGroup {
  final String id, name;

  /// How many more picks you get at each class level (added up as you level).
  final Map<int, int> gains;
  final List<ChoiceOption> options;
  ChoiceGroup(this.id, this.name, this.gains, this.options);
  ChoiceGroup.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        gains = (j['gains'] as J? ?? {}).map((k, v) => MapEntry(int.parse(k), (v as num).toInt())),
        options = _maps(j['options']).map(ChoiceOption.fromJson).toList();

  int allowedAt(int level) {
    var n = 0;
    gains.forEach((l, g) {
      if (l <= level) n += g;
    });
    return n;
  }

  /// No list of options in the content: the player writes what they picked.
  bool get freeText => options.isEmpty;
}

List<ChoiceGroup> _groups(dynamic v) => _maps(v).map(ChoiceGroup.fromJson).toList();

/// A spell you get from your subclass or species without picking it
/// (domain spells, oath spells, Infernal Legacy...).
class GrantedSpell {
  final String name;

  /// Class level (or character level for species) when you get it.
  final int level;

  /// true: always prepared and doesn't count against your limit.
  /// false: only added to the list you can pick from (e.g. Warlock patrons).
  final bool prepared;

  /// Only when this choice option was picked (e.g. the Land druid's terrain).
  final String? requires;
  const GrantedSpell(this.name, this.level, [this.prepared = true, this.requires]);
  GrantedSpell.fromJson(J j)
      : name = j['name'] as String,
        level = (j['level'] as num?)?.toInt() ?? 1,
        prepared = (j['prepared'] as bool?) ?? true,
        requires = j['requires'] as String?;
}

List<GrantedSpell> _granted(dynamic v) => _maps(v).map(GrantedSpell.fromJson).toList();

class Subrace {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, text;
  final Map<String, int> abilityBonus;
  final List<Trait> traits;
  final List<String> skills;
  List<GrantedSpell> spells = [];
  Subrace(this.id, this.name, this.text, this.abilityBonus, this.traits, this.skills);
  Subrace.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        text = (j['text'] as String?) ?? '',
        abilityBonus = _intMap(j['abilityBonus']),
        traits = _traits(j['traits']),
        skills = _strs(j['skills']),
        spells = _granted(j['spells']);
}

class Species {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, size, languages, text;
  final int speed, skillChoices;
  final bool originFeat;
  final Map<String, int> abilityBonus;
  final int abilityChoiceCount;
  final List<String> abilityChoiceFrom;
  final List<String> skills;
  final List<Trait> traits;
  final List<Subrace> subraces;
  List<GrantedSpell> spells = [];
  Species({
    required this.id,
    required this.name,
    this.size = 'Medium',
    this.languages = '',
    this.text = '',
    this.speed = 30,
    this.skillChoices = 0,
    this.originFeat = false,
    Map<String, int>? abilityBonus,
    this.abilityChoiceCount = 0,
    List<String>? abilityChoiceFrom,
    List<String>? skills,
    List<Trait>? traits,
    List<Subrace>? subraces,
  })  : abilityBonus = abilityBonus ?? {},
        abilityChoiceFrom = abilityChoiceFrom ?? [],
        skills = skills ?? [],
        traits = traits ?? [],
        subraces = subraces ?? [];
  Species.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        size = (j['size'] as String?) ?? 'Medium',
        languages = (j['languages'] as String?) ?? '',
        text = (j['text'] as String?) ?? '',
        speed = (j['speed'] as num?)?.toInt() ?? 30,
        skillChoices = (j['skillChoices'] as num?)?.toInt() ?? 0,
        originFeat = (j['originFeat'] as bool?) ?? false,
        abilityBonus = _intMap(j['abilityBonus']),
        abilityChoiceCount = ((j['abilityChoice'] as J?)?['count'] as num?)?.toInt() ?? 0,
        abilityChoiceFrom = _strs((j['abilityChoice'] as J?)?['from']),
        skills = _strs(j['skills']),
        traits = _traits(j['traits']),
        subraces = _maps(j['subraces']).map(Subrace.fromJson).toList(),
        spells = _granted(j['spells']);
}

class Resource {
  final int max;
  final String rest; // 'short' or 'long'
  const Resource(this.max, this.rest);
}

class ClassLevel {
  final int level, prof, cantrips;
  final int? spellsKnown, prepared;
  final List<Trait> features;
  final List<int> slots;
  final Map<String, Resource> resources;
  final Map<String, dynamic> extra;
  ClassLevel({
    required this.level,
    required this.prof,
    this.cantrips = 0,
    this.spellsKnown,
    this.prepared,
    List<Trait>? features,
    List<int>? slots,
    Map<String, Resource>? resources,
    Map<String, dynamic>? extra,
  })  : features = features ?? [],
        slots = slots ?? List.filled(9, 0),
        resources = resources ?? {},
        extra = extra ?? {};
  ClassLevel.fromJson(J j)
      : level = (j['level'] as num).toInt(),
        prof = (j['prof'] as num?)?.toInt() ?? 2,
        cantrips = (j['cantrips'] as num?)?.toInt() ?? 0,
        spellsKnown = (j['spellsKnown'] as num?)?.toInt(),
        prepared = (j['prepared'] as num?)?.toInt(),
        features = _traits(j['features']),
        slots = (j['slots'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        resources = (j['resources'] as J? ?? {}).map((k, v) => MapEntry(
            k, Resource(((v as J)['max'] as num).toInt(), v['rest'] as String))),
        extra = (j['extra'] as J?) ?? {};
}

class Subclass {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, text;
  final List<Trait> features;

  /// Spellcasting that comes from the subclass itself (third casters).
  String? castingAbility;
  String? castingList;
  Map<int, List<int>> slotsByLevel = {};
  Map<int, int> cantripsByLevel = {};
  Map<int, int> knownByLevel = {};

  /// Schools a third caster must pick from (e.g. abjuration and evocation),
  /// and how many picks by level may come from any school.
  List<String> castingSchools = [];
  Map<int, int> anySchoolByLevel = {};

  List<ChoiceGroup> choices = [];
  List<GrantedSpell> spells = [];

  Subclass(this.id, this.name, this.text, this.features);

  Subclass.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        text = (j['text'] as String?) ?? '',
        features = _traits(j['features']),
        choices = _groups(j['choices']),
        spells = _granted(j['spells']);
}

class StyleOption {
  final String id, name, text;
  StyleOption(this.id, this.name, this.text);
  StyleOption.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        text = (j['text'] as String?) ?? '';
}

class CharClass {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, caster;
  final int hitDie, skillCount, subclassLevel;
  final String? spellAbility;
  final int? spellStartLevel, fightingStyleLevel;
  final bool prepares;
  final List<String> saves, skillOptions, proficiencies, armor;
  final List<int> asiLevels, expertiseLevels;
  final List<StyleOption> fightingStyles;
  final List<ClassLevel> levels;
  final List<Subclass> subclasses;
  List<ChoiceGroup> choices = [];

  /// Multiclassing: what you get when this isn't your first class, and the
  /// ability scores you need (all of [multiclassNeeds], or any one when
  /// [multiclassNeedsAny]).
  List<String> multiclassProficiencies = [];
  List<String> multiclassArmor = [];
  int multiclassSkills = 0;
  Map<String, int> multiclassNeeds = {};
  bool multiclassNeedsAny = false;

  CharClass({
    required this.id,
    required this.name,
    this.caster = 'none',
    required this.hitDie,
    this.skillCount = 2,
    this.subclassLevel = 3,
    this.spellAbility,
    this.spellStartLevel,
    this.fightingStyleLevel,
    this.prepares = false,
    List<String>? saves,
    List<String>? skillOptions,
    List<String>? proficiencies,
    List<String>? armor,
    List<int>? asiLevels,
    List<int>? expertiseLevels,
    List<StyleOption>? fightingStyles,
    required this.levels,
    List<Subclass>? subclasses,
  })  : saves = saves ?? [],
        skillOptions = skillOptions ?? [],
        proficiencies = proficiencies ?? [],
        armor = armor ?? [],
        asiLevels = asiLevels ?? [],
        expertiseLevels = expertiseLevels ?? [],
        fightingStyles = fightingStyles ?? [],
        subclasses = subclasses ?? [];
  CharClass.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        caster = (j['caster'] as String?) ?? 'none',
        hitDie = (j['hitDie'] as num).toInt(),
        skillCount = (j['skillCount'] as num?)?.toInt() ?? 0,
        subclassLevel = (j['subclassLevel'] as num?)?.toInt() ?? 3,
        spellAbility = j['spellAbility'] as String?,
        spellStartLevel = (j['spellStartLevel'] as num?)?.toInt(),
        fightingStyleLevel = (j['fightingStyleLevel'] as num?)?.toInt(),
        prepares = (j['prepares'] as bool?) ?? false,
        saves = _strs(j['saves']),
        skillOptions = _strs(j['skillOptions']),
        proficiencies = _strs(j['proficiencies']),
        armor = _strs(j['armor']),
        asiLevels = (j['asiLevels'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        expertiseLevels =
            (j['expertiseLevels'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        fightingStyles = _maps(j['fightingStyles']).map(StyleOption.fromJson).toList(),
        levels = _maps(j['levels']).map(ClassLevel.fromJson).toList(),
        subclasses = _maps(j['subclasses']).map(Subclass.fromJson).toList(),
        choices = _groups(j['choices']);

  ClassLevel at(int level) => levels.firstWhere((l) => l.level == level, orElse: () => levels.first);

  /// Fills in the multiclassing rules for the standard classes by name.
  void applyMulticlassDefaults(String rules) {
    final key = name.toLowerCase();
    final d = (rules == '2024' ? _multiclass2024 : _multiclass2014)[key];
    if (d == null) {
      if (multiclassNeeds.isEmpty && spellAbility != null) multiclassNeeds = {spellAbility!: 13};
      return;
    }
    if (multiclassProficiencies.isEmpty) multiclassProficiencies = List.of(d.$1);
    if (multiclassArmor.isEmpty) {
      multiclassArmor = [
        for (final p in d.$1)
          if (p == 'Light Armor') 'light-armor' else if (p == 'Medium Armor') 'medium-armor' else if (p == 'Shields') 'shields',
      ];
    }
    if (multiclassSkills == 0) multiclassSkills = d.$2;
    if (multiclassNeeds.isEmpty) {
      multiclassNeeds = Map.of(d.$3);
      multiclassNeedsAny = d.$4;
    }
  }
}

// name -> (proficiencies, skills, ability needs, needs any one)
const _multiclass2014 = <String, (List<String>, int, Map<String, int>, bool)>{
  'barbarian': (['Shields', 'Simple Weapons', 'Martial Weapons'], 0, {'str': 13}, false),
  'bard': (['Light Armor', 'One musical instrument'], 1, {'cha': 13}, false),
  'cleric': (['Light Armor', 'Medium Armor', 'Shields'], 0, {'wis': 13}, false),
  'druid': (['Light Armor', 'Medium Armor', 'Shields'], 0, {'wis': 13}, false),
  'fighter': (['Light Armor', 'Medium Armor', 'Shields', 'Simple Weapons', 'Martial Weapons'], 0, {'str': 13, 'dex': 13}, true),
  'monk': (['Simple Weapons', 'Shortswords'], 0, {'dex': 13, 'wis': 13}, false),
  'paladin': (['Light Armor', 'Medium Armor', 'Shields', 'Simple Weapons', 'Martial Weapons'], 0, {'str': 13, 'cha': 13}, false),
  'ranger': (['Light Armor', 'Medium Armor', 'Shields', 'Simple Weapons', 'Martial Weapons'], 1, {'dex': 13, 'wis': 13}, false),
  'rogue': (['Light Armor', "Thieves' Tools"], 1, {'dex': 13}, false),
  'sorcerer': (<String>[], 0, {'cha': 13}, false),
  'warlock': (['Light Armor', 'Simple Weapons'], 0, {'cha': 13}, false),
  'wizard': (<String>[], 0, {'int': 13}, false),
  'artificer': (['Light Armor', 'Medium Armor', 'Shields', "Thieves' Tools", "Tinker's Tools"], 0, {'int': 13}, false),
};

const _multiclass2024 = <String, (List<String>, int, Map<String, int>, bool)>{
  'barbarian': (['Shields', 'Martial Weapons'], 0, {'str': 13}, false),
  'bard': (['Light Armor', 'One musical instrument'], 1, {'cha': 13}, false),
  'cleric': (['Light Armor', 'Medium Armor', 'Shields'], 0, {'wis': 13}, false),
  'druid': (['Light Armor', 'Shields'], 0, {'wis': 13}, false),
  'fighter': (['Light Armor', 'Medium Armor', 'Shields', 'Martial Weapons'], 0, {'str': 13, 'dex': 13}, true),
  'monk': (<String>[], 0, {'dex': 13, 'wis': 13}, false),
  'paladin': (['Light Armor', 'Medium Armor', 'Shields', 'Martial Weapons'], 0, {'str': 13, 'cha': 13}, false),
  'ranger': (['Light Armor', 'Medium Armor', 'Shields', 'Martial Weapons'], 1, {'dex': 13, 'wis': 13}, false),
  'rogue': (['Light Armor', "Thieves' Tools"], 1, {'dex': 13}, false),
  'sorcerer': (<String>[], 0, {'cha': 13}, false),
  'warlock': (['Light Armor'], 0, {'cha': 13}, false),
  'wizard': (<String>[], 0, {'int': 13}, false),
};

class Background {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, languages;
  final List<String> skills, tools, abilityOptions;
  final String? feat, featNote;
  final Trait? feature;

  /// Personality tables from imported content: 'Personality Trait', 'Ideal', 'Bond', 'Flaw'.
  Map<String, List<String>> tables;

  Background({
    required this.id,
    required this.name,
    this.languages = '',
    List<String>? skills,
    List<String>? tools,
    List<String>? abilityOptions,
    this.feat,
    this.featNote,
    this.feature,
    Map<String, List<String>>? tables,
  })  : skills = skills ?? [],
        tools = tools ?? [],
        abilityOptions = abilityOptions ?? [],
        tables = tables ?? {};
  Background.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        languages = (j['languages'] as String?) ?? '',
        skills = _strs(j['skills']),
        tools = _strs(j['tools']),
        abilityOptions = _strs(j['abilityOptions']),
        feat = j['feat'] as String?,
        featNote = j['featNote'] as String?,
        feature = j['feature'] == null ? null : Trait.fromJson(j['feature'] as J),
        tables = (j['tables'] as J? ?? {}).map((k, v) => MapEntry(k, _strs(v)));
}

class Feat {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, category, text;

  /// Fixed bonuses from imported feats (e.g. +1 Constitution, +10 speed).
  Map<String, int> abilityBonus = {};
  int speedBonus = 0;
  int initiativeBonus = 0;
  Feat(this.id, this.name, this.category, this.text);
  Feat.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = (j['category'] as String?) ?? 'general',
        text = (j['text'] as String?) ?? '';
}

class Weapon {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, category, damage, damageType;
  final bool ranged;
  final List<String> properties;
  final String? range, versatile, mastery;
  Weapon({
    required this.id,
    required this.name,
    required this.category,
    required this.damage,
    required this.damageType,
    required this.ranged,
    List<String>? properties,
    this.range,
    this.versatile,
    this.mastery,
  }) : properties = properties ?? [];
  Weapon.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = j['category'] as String,
        damage = j['damage'] as String,
        damageType = j['damageType'] as String,
        ranged = j['ranged'] as bool,
        properties = _strs(j['properties']),
        range = j['range'] as String?,
        versatile = j['versatile'] as String?,
        mastery = j['mastery'] as String?;
  bool has(String p) => properties.contains(p);
}

class Armor {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, type;
  final int ac, dexMax, strReq;
  final bool stealthDis;
  Armor(this.id, this.name, this.type, this.ac, this.dexMax, this.strReq, this.stealthDis);
  Armor.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        type = j['type'] as String,
        ac = (j['ac'] as num).toInt(),
        dexMax = (j['dexMax'] as num).toInt(),
        strReq = (j['strReq'] as num?)?.toInt() ?? 0,
        stealthDis = (j['stealthDis'] as bool?) ?? false;
}

final noArmor = Armor('none', 'No armor', 'none', 10, 99, 0, false);

class SpellDamage {
  final String type;
  final Map<String, String>? byCharLevel, bySlot;
  SpellDamage(this.type, {this.byCharLevel, this.bySlot});
  SpellDamage.fromJson(J j)
      : type = (j['type'] as String?) ?? '',
        byCharLevel = (j['byCharLevel'] as J?)?.map((k, v) => MapEntry(k, v as String)),
        bySlot = (j['bySlot'] as J?)?.map((k, v) => MapEntry(k, v as String));
}

class Spell {
  /// Where this came from: 'SRD 5.1', 'SRD 5.2' or an imported pack's book name.
  String source = 'SRD';
  final String id, name, school, castingTime, range, components, duration, text, higher;
  final int level;
  final bool concentration, ritual;
  final List<String> classes;
  final String? attack, save, upcast;
  final SpellDamage? damage;
  final Map<String, String>? heal;
  Spell({
    required this.id,
    required this.name,
    required this.level,
    this.school = '',
    this.castingTime = '',
    this.range = '',
    this.components = '',
    this.duration = '',
    this.text = '',
    this.higher = '',
    this.concentration = false,
    this.ritual = false,
    List<String>? classes,
    this.attack,
    this.save,
    this.upcast,
    this.damage,
    this.heal,
  }) : classes = classes ?? [];
  Spell.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        school = (j['school'] as String?) ?? '',
        castingTime = (j['castingTime'] as String?) ?? '',
        range = (j['range'] as String?) ?? '',
        components = (j['components'] as String?) ?? '',
        duration = (j['duration'] as String?) ?? '',
        text = (j['text'] as String?) ?? '',
        higher = (j['higher'] as String?) ?? '',
        level = (j['level'] as num).toInt(),
        concentration = (j['concentration'] as bool?) ?? false,
        ritual = (j['ritual'] as bool?) ?? false,
        classes = _strs(j['classes']),
        attack = j['attack'] as String?,
        save = j['save'] as String?,
        upcast = j['upcast'] as String?,
        damage = j['damage'] == null ? null : SpellDamage.fromJson(j['damage'] as J),
        heal = (j['heal'] as J?)?.map((k, v) => MapEntry(k, v as String));

  String get levelLabel => level == 0 ? 'Cantrip' : 'Level $level';
}

/// Gear, tools, packs and magic items for the inventory catalog.
class GearItem {
  final String id, name, category, cost, rarity, text;
  final num weight;
  String source = 'SRD';
  GearItem(this.id, this.name, this.category, this.cost, this.rarity, this.text, this.weight);
  GearItem.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = (j['category'] as String?) ?? 'Gear',
        cost = (j['cost'] as String?) ?? '',
        rarity = (j['rarity'] as String?) ?? '',
        text = (j['text'] as String?) ?? '',
        weight = (j['weight'] as num?) ?? 0;
}

class MonsterAction {
  final String name, text;
  final int? toHit;
  final List<String> damage;
  MonsterAction.fromJson(J j)
      : name = j['name'] as String,
        text = (j['text'] as String?) ?? '',
        toHit = (j['toHit'] as num?)?.toInt(),
        damage = _strs(j['damage']);
}

class Monster {
  final String id, name, size, type, alignment, hitDice, speed, saves, skills;
  final String resist, immune, vulnerable, conditionImmune, senses, languages;
  final int ac, hp, xp;
  final num cr;
  final Map<String, int> scores;
  final List<MonsterAction> traits, actions, bonusActions, reactions, legendary;
  Monster.fromJson(J j)
      : id = j['id'] as String,
        name = j['name'] as String,
        size = (j['size'] as String?) ?? '',
        type = (j['type'] as String?) ?? '',
        alignment = (j['alignment'] as String?) ?? '',
        hitDice = (j['hitDice'] as String?) ?? '',
        speed = (j['speed'] as String?) ?? '',
        saves = (j['saves'] as String?) ?? '',
        skills = (j['skills'] as String?) ?? '',
        resist = (j['resist'] as String?) ?? '',
        immune = (j['immune'] as String?) ?? '',
        vulnerable = (j['vulnerable'] as String?) ?? '',
        conditionImmune = (j['conditionImmune'] as String?) ?? '',
        senses = (j['senses'] as String?) ?? '',
        languages = (j['languages'] as String?) ?? '',
        ac = (j['ac'] as num?)?.toInt() ?? 10,
        hp = (j['hp'] as num?)?.toInt() ?? 1,
        xp = (j['xp'] as num?)?.toInt() ?? 0,
        cr = (j['cr'] as num?) ?? 0,
        scores = _intMap(j['scores']),
        traits = _maps(j['traits']).map(MonsterAction.fromJson).toList(),
        actions = _maps(j['actions']).map(MonsterAction.fromJson).toList(),
        bonusActions = _maps(j['bonusActions']).map(MonsterAction.fromJson).toList(),
        reactions = _maps(j['reactions']).map(MonsterAction.fromJson).toList(),
        legendary = _maps(j['legendary']).map(MonsterAction.fromJson).toList();

  String get crLabel {
    if (cr == 0.125) return '1/8';
    if (cr == 0.25) return '1/4';
    if (cr == 0.5) return '1/2';
    return '${cr.toInt()}';
  }

  int get initiativeMod => (((scores['dex'] ?? 10) - 10) / 2).floor();
}

/// All rules content for one ruleset (2014 or 2024).
class RuleSet {
  final String rules;
  final List<Species> species;
  final List<CharClass> classes;
  final List<Background> backgrounds;
  final List<Feat> feats;
  final List<Weapon> weapons;
  final List<Armor> armor;
  final Map<String, String> masteries;
  final List<Spell> spells;
  final List<Monster> monsters;
  final List<Trait> conditions;
  final List<GearItem> items;

  /// Names of the imported packs merged into this set.
  final List<String> packNames = [];

  RuleSet.fromJson(J j)
      : rules = j['rules'] as String,
        species = _maps(j['species']).map(Species.fromJson).toList(),
        classes = _maps(j['classes']).map(CharClass.fromJson).toList(),
        backgrounds = _maps(j['backgrounds']).map(Background.fromJson).toList(),
        feats = _maps(j['feats']).map(Feat.fromJson).toList(),
        weapons = _maps(j['weapons']).map(Weapon.fromJson).toList(),
        armor = _maps(j['armor']).map(Armor.fromJson).toList(),
        masteries = (j['masteries'] as J? ?? {}).map((k, v) => MapEntry(k, v as String)),
        spells = _maps(j['spells']).map(Spell.fromJson).toList(),
        monsters = _maps(j['monsters']).map(Monster.fromJson).toList(),
        conditions = _maps(j['conditions']).map(Trait.fromJson).toList(),
        items = _maps(j['items']).map(GearItem.fromJson).toList() {
    final label = rules == '2024' ? 'SRD 5.2' : 'SRD 5.1';
    for (final x in species) {
      x.source = label;
      for (final sr in x.subraces) {
        sr.source = label;
      }
    }
    for (final x in classes) {
      x.source = label;
      for (final sc in x.subclasses) {
        sc.source = label;
      }
    }
    for (final x in backgrounds) {
      x.source = label;
    }
    for (final x in feats) {
      x.source = label;
    }
    for (final x in weapons) {
      x.source = label;
    }
    for (final x in armor) {
      x.source = label;
    }
    for (final x in spells) {
      x.source = label;
    }
    for (final x in items) {
      x.source = label;
    }
  }

  static T? _find<T>(List<T> items, String? id, String Function(T) key) {
    if (id == null) return null;
    for (final i in items) {
      if (key(i) == id) return i;
    }
    return null;
  }

  Species? speciesById(String? id) => _find(species, id, (s) => s.id);
  CharClass? classById(String? id) => _find(classes, id, (c) => c.id);
  Background? backgroundById(String? id) => _find(backgrounds, id, (b) => b.id);
  Feat? featById(String? id) => _find(feats, id, (f) => f.id);
  Weapon? weaponById(String? id) => _find(weapons, id, (w) => w.id);
  Spell? spellById(String? id) => _find(spells, id, (s) => s.id);
  Monster? monsterById(String? id) => _find(monsters, id, (m) => m.id);
  Armor armorById(String? id) => _find(armor, id, (a) => a.id) ?? noArmor;

  List<Armor> get bodyArmor => armor.where((a) => a.type != 'shield').toList();
  List<Feat> featsOf(String category) => feats.where((f) => f.category == category).toList();
}

class Content {
  static final Map<String, RuleSet> _sets = {};
  static final Map<String, J> _raw = {};

  /// Called with each ruleset after the SRD loads, to merge imported packs.
  static void Function(RuleSet set)? packMerger;

  static Future<void> load() async {
    for (final r in ['2014', '2024']) {
      final raw = await rootBundle.loadString('assets/content/srd-$r.json');
      _raw[r] = jsonDecode(raw) as J;
    }
    rebuild();
  }

  /// Rebuilds both rulesets from the SRD and the enabled packs.
  static void rebuild() {
    for (final r in _raw.keys) {
      final set = RuleSet.fromJson(_raw[r]!);
      packMerger?.call(set);
      for (final c in set.classes) {
        c.applyMulticlassDefaults(r);
      }
      _sets[r] = set;
    }
  }

  static RuleSet of(String rules) => _sets[rules] ?? _sets['2014']!;
}
