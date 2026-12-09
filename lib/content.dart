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

class Trait {
  final String name;
  final String text;
  final int level;
  Trait(this.name, this.text, [this.level = 1]);
  factory Trait.fromJson(Map<String, dynamic> j) =>
      Trait(j['name'] as String, j['text'] as String, (j['level'] as int?) ?? 1);
}

List<String> _strings(dynamic v) =>
    v == null ? <String>[] : (v as List).map((e) => e as String).toList();

List<Trait> _traits(dynamic v) => v == null
    ? <Trait>[]
    : (v as List).map((e) => Trait.fromJson(e as Map<String, dynamic>)).toList();

class Species {
  final String id, name, rules, size, languages;
  final int speed, skillChoices;
  final bool originFeat;
  final Map<String, int> abilityBonus;
  final List<Trait> traits;
  Species.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        rules = j['rules'] as String,
        size = j['size'] as String,
        languages = j['languages'] as String,
        speed = j['speed'] as int,
        skillChoices = j['skillChoices'] as int,
        originFeat = j['originFeat'] as bool,
        abilityBonus = (j['abilityBonus'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v as int)),
        traits = _traits(j['traits']);
}

class Subclass {
  final String id, name;
  final List<Trait> features;
  Subclass.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        features = _traits(j['features']);
}

class CharClass {
  final String id, name, rules, armorProf, weaponProf;
  final int hitDie, skillCount, masteryCount, subclassLevel;
  final List<String> saves, skillOptions, fightingStyles;
  final List<Trait> features;
  final List<Subclass> subclasses;
  CharClass.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        rules = j['rules'] as String,
        armorProf = j['armorProf'] as String,
        weaponProf = j['weaponProf'] as String,
        hitDie = j['hitDie'] as int,
        skillCount = j['skillCount'] as int,
        masteryCount = j['masteryCount'] as int,
        subclassLevel = j['subclassLevel'] as int,
        saves = _strings(j['saves']),
        skillOptions = _strings(j['skillOptions']),
        fightingStyles = _strings(j['fightingStyles']),
        features = _traits(j['features']),
        subclasses = (j['subclasses'] as List)
            .map((e) => Subclass.fromJson(e as Map<String, dynamic>))
            .toList();
}

class Background {
  final String id, name, rules, languages;
  final List<String> skills, tools, abilityOptions;
  final String? feat;
  final Trait? feature;
  Background.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        rules = j['rules'] as String,
        languages = j['languages'] as String,
        skills = _strings(j['skills']),
        tools = _strings(j['tools']),
        abilityOptions = _strings(j['abilityOptions']),
        feat = j['feat'] as String?,
        feature = j['feature'] == null
            ? null
            : Trait.fromJson(j['feature'] as Map<String, dynamic>);
}

class Feat {
  final String id, name, rules, category, text;
  Feat.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        rules = j['rules'] as String,
        category = j['category'] as String,
        text = j['text'] as String;
}

class Weapon {
  final String id, name, category, damage, damageType, mastery;
  final bool ranged;
  final List<String> properties;
  final String? range, versatile;
  Weapon.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = j['category'] as String,
        damage = j['damage'] as String,
        damageType = j['damageType'] as String,
        mastery = j['mastery'] as String,
        ranged = j['ranged'] as bool,
        properties = _strings(j['properties']),
        range = j['range'] as String?,
        versatile = j['versatile'] as String?;

  bool has(String p) => properties.contains(p);
}

class Armor {
  final String id, name, type;
  final int ac, dexMax, strReq;
  Armor.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        type = j['type'] as String,
        ac = j['ac'] as int,
        dexMax = j['dexMax'] as int,
        strReq = j['strReq'] as int;
}

/// All rules content loaded from the bundled content files.
class Content {
  final List<Species> species;
  final List<CharClass> classes;
  final List<Background> backgrounds;
  final List<Feat> feats;
  final List<Weapon> weapons;
  final List<Armor> armor;
  final Map<String, String> masteries;
  final List<Trait> actions;

  Content._(this.species, this.classes, this.backgrounds, this.feats,
      this.weapons, this.armor, this.masteries, this.actions);

  static late Content instance;

  static Future<void> load() async {
    final raw = await rootBundle.loadString('assets/content/srd.json');
    final j = jsonDecode(raw) as Map<String, dynamic>;
    List<Map<String, dynamic>> list(String k) =>
        (j[k] as List).map((e) => e as Map<String, dynamic>).toList();
    instance = Content._(
      list('species').map(Species.fromJson).toList(),
      list('classes').map(CharClass.fromJson).toList(),
      list('backgrounds').map(Background.fromJson).toList(),
      list('feats').map(Feat.fromJson).toList(),
      list('weapons').map(Weapon.fromJson).toList(),
      list('armor').map(Armor.fromJson).toList(),
      {for (final m in list('masteries')) m['name'] as String: m['text'] as String},
      list('actions').map((a) => Trait(a['name'] as String, a['text'] as String)).toList(),
    );
  }

  List<Species> speciesFor(String rules) =>
      species.where((s) => s.rules == rules).toList();
  List<CharClass> classesFor(String rules) =>
      classes.where((c) => c.rules == rules).toList();
  List<Background> backgroundsFor(String rules) =>
      backgrounds.where((b) => b.rules == rules).toList();
  List<Feat> originFeats(String rules) =>
      feats.where((f) => f.rules == rules && f.category == 'origin').toList();

  Species? speciesById(String? id) => _find(species, id, (s) => s.id);
  CharClass? classById(String? id) => _find(classes, id, (c) => c.id);
  Background? backgroundById(String? id) => _find(backgrounds, id, (b) => b.id);
  Feat? featById(String? id) => _find(feats, id, (f) => f.id);
  Weapon? weaponById(String? id) => _find(weapons, id, (w) => w.id);
  Armor armorById(String? id) =>
      _find(armor, id, (a) => a.id) ?? armor.firstWhere((a) => a.id == 'none');

  static T? _find<T>(List<T> items, String? id, String Function(T) key) {
    if (id == null) return null;
    for (final i in items) {
      if (key(i) == id) return i;
    }
    return null;
  }
}
