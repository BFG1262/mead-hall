import 'package:xml/xml.dart';

import '../content.dart';

/// Reads Aurora Builder element files (the XML "elements" format) and turns
/// them into Mead Hall content that can be merged into a ruleset.
///
/// Aurora files carry rules as <stat>, <grant> and <select> entries. The
/// common ones (ability bonuses, speed, proficiencies, features by level,
/// spell slots, cantrips and spells known) are converted. Anything more
/// specialised is kept as the feature's text.

class AuroraRule {
  final String kind; // grant, select, stat
  final Map<String, String> attrs;
  AuroraRule(this.kind, this.attrs);
  String? operator [](String k) => attrs[k];
  int? get level => int.tryParse(attrs['level'] ?? '');
  int get number => int.tryParse(attrs['number'] ?? '') ?? 1;
}

class AuroraElement {
  final String id, name, type, source, description;
  final List<String> supports;
  final Map<String, String> setters;
  final Map<String, Map<String, String>> setterAttrs;
  final List<AuroraRule> rules;
  final Map<String, String>? spellcasting;
  final String? spellList;
  final String? usage;
  final Map<String, List<String>> lists;

  /// Spells a <spellcasting extend="true"> adds to a list (Warlock patrons).
  final List<String> spellExtend;

  /// <requirements> and <prerequisite> text on the element.
  final String requirements, prerequisite;

  /// The <multiclass> block on a class.
  final List<AuroraRule> multiclassRules;
  final String multiclassRequirements;

  AuroraElement({
    required this.id,
    required this.name,
    required this.type,
    required this.source,
    required this.description,
    required this.supports,
    required this.setters,
    required this.setterAttrs,
    required this.rules,
    this.spellcasting,
    this.spellList,
    this.usage,
    required this.lists,
    this.spellExtend = const [],
    this.requirements = '',
    this.prerequisite = '',
    this.multiclassRules = const [],
    this.multiclassRequirements = '',
  });

  /// Class level needed, from "[level:9]".
  int get minLevel => int.tryParse(RegExp(r'\[level:(\d+)\]').firstMatch(requirements)?.group(1) ?? '') ?? 1;

  Iterable<AuroraRule> grants(String type) =>
      rules.where((r) => r.kind == 'grant' && r['type'] == type && defaultRequirement(r['requirements']));
  Iterable<AuroraRule> selects(String type) =>
      rules.where((r) => r.kind == 'select' && r['type'] == type && defaultRequirement(r['requirements']));
  Iterable<AuroraRule> stats() => rules.where((r) => r.kind == 'stat' && defaultRequirement(r['requirements']));

  bool supportsAll(Iterable<String> tags) {
    final mine = supports.map((s) => s.toLowerCase()).toSet();
    return tags.every((t) => mine.contains(t.trim().toLowerCase()));
  }
}

/// Rules guarded only by "not this variant" requirements apply by default.
bool defaultRequirement(String? req) {
  if (req == null || req.trim().isEmpty) return true;
  final parts = req.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty);
  return parts.every((p) => p.startsWith('!'));
}

/// Turns Aurora's HTML-like descriptions into plain text with line breaks.
String auroraText(XmlNode? node) {
  if (node == null) return '';
  final b = StringBuffer();
  void walk(XmlNode n) {
    if (n is XmlText) {
      b.write(n.value.replaceAll(RegExp(r'\s+'), ' '));
      return;
    }
    if (n is XmlCDATA) {
      b.write(n.value.replaceAll(RegExp(r'\s+'), ' '));
      return;
    }
    if (n is XmlElement) {
      final tag = n.name.local.toLowerCase();
      if (tag == 'li') b.write('\n- ');
      if (tag == 'td' || tag == 'th') b.write(' | ');
      if (tag == 'br') b.write('\n');
      for (final c in n.children) {
        walk(c);
      }
      if (const ['p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'tr', 'div', 'ul', 'ol', 'table'].contains(tag)) {
        b.write('\n');
      }
    }
  }

  for (final c in node.children) {
    walk(c);
  }
  return b
      .toString()
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .join('\n');
}

/// Parses one Aurora XML file. Files that aren't element files give nothing.
List<AuroraElement> parseAuroraFile(String xmlText) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xmlText.startsWith('\uFEFF') ? xmlText.substring(1) : xmlText);
  } catch (_) {
    return [];
  }
  final root = doc.rootElement;
  if (root.name.local != 'elements') return [];
  final out = <AuroraElement>[];
  for (final e in root.findElements('element')) {
    final id = e.getAttribute('id');
    final name = e.getAttribute('name');
    final type = e.getAttribute('type');
    if (id == null || name == null || type == null) continue;
    final supportsText = e.getElement('supports')?.innerText ?? '';
    final setters = <String, String>{};
    final setterAttrs = <String, Map<String, String>>{};
    for (final s in e.getElement('setters')?.findElements('set') ?? const <XmlElement>[]) {
      final n = s.getAttribute('name');
      if (n == null) continue;
      setters.putIfAbsent(n, () => s.innerText.trim());
      setterAttrs.putIfAbsent(n, () => {for (final a in s.attributes) a.name.local: a.value});
    }
    final rules = <AuroraRule>[];
    final lists = <String, List<String>>{};
    for (final r in e.getElement('rules')?.childElements ?? const <XmlElement>[]) {
      final kind = r.name.local;
      if (kind != 'grant' && kind != 'select' && kind != 'stat') continue;
      final attrs = {for (final a in r.attributes) a.name.local: a.value};
      rules.add(AuroraRule(kind, attrs));
      if (kind == 'select' && attrs['type'] == 'List') {
        final items = [for (final i in r.findElements('item')) i.innerText.trim()];
        if (items.isNotEmpty) lists[attrs['name'] ?? 'List'] = items;
      }
    }
    final sc = e.getElement('spellcasting');
    final mc = e.getElement('multiclass');
    out.add(AuroraElement(
      id: id,
      name: name.trim(),
      type: type,
      source: (e.getAttribute('source') ?? '').replaceAll('’', "'"),
      description: auroraText(e.getElement('description')),
      supports: supportsText.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList(),
      setters: setters,
      setterAttrs: setterAttrs,
      rules: rules,
      spellcasting: sc == null ? null : {for (final a in sc.attributes) a.name.local: a.value},
      spellList: sc?.getElement('list')?.innerText.trim(),
      usage: e.getElement('sheet')?.getAttribute('usage'),
      lists: lists,
      spellExtend: [for (final x in sc?.findElements('extend') ?? const <XmlElement>[]) x.innerText.trim()],
      requirements: e.getElement('requirements')?.innerText.trim() ?? '',
      prerequisite: e.getElement('prerequisite')?.innerText.trim() ?? '',
      multiclassRules: [
        for (final r in mc?.getElement('rules')?.childElements ?? const <XmlElement>[])
          AuroraRule(r.name.local, {for (final a in r.attributes) a.name.local: a.value}),
      ],
      multiclassRequirements: mc?.getElement('requirements')?.innerText.trim() ?? '',
    ));
  }
  return out;
}

// ---------------------------------------------------------------- helpers

const _abilityWords = {
  'strength': 'str',
  'dexterity': 'dex',
  'constitution': 'con',
  'intelligence': 'int',
  'wisdom': 'wis',
  'charisma': 'cha',
};

String _letters(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

String? skillFromId(String id) {
  if (!id.startsWith('ID_PROFICIENCY_SKILL_')) return null;
  final key = _letters(id.substring('ID_PROFICIENCY_SKILL_'.length));
  for (final s in skills.keys) {
    if (_letters(s) == key) return s;
  }
  return null;
}

String? saveFromId(String id) {
  if (!id.startsWith('ID_PROFICIENCY_SAVINGTHROW_')) return null;
  return _abilityWords[id.substring('ID_PROFICIENCY_SAVINGTHROW_'.length).toLowerCase()];
}

String _title(String raw) => raw
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// "ID_PROFICIENCY_WEAPON_PROFICIENCY_SIMPLE_WEAPONS" -> "Simple Weapons".
String proficiencyName(String id) {
  for (final p in [
    'ID_PROFICIENCY_WEAPON_PROFICIENCY_',
    'ID_PROFICIENCY_ARMOR_PROFICIENCY_',
    'ID_PROFICIENCY_TOOL_PROFICIENCY_',
    'ID_PROFICIENCY_',
  ]) {
    if (id.startsWith(p)) return _title(id.substring(p.length));
  }
  return _title(id.replaceFirst(RegExp(r'^ID_'), ''));
}

String languageName(String id) => _title(id.replaceFirst(RegExp(r'^ID_(LANGUAGE_)?'), ''));

/// Name of a spell from its element, or from its id when the spell lives in
/// another pack ("ID_PHB_SPELL_CURE_WOUNDS" -> "Cure Wounds").
String spellNameFromId(String id, Map<String, AuroraElement> byId) {
  final e = byId[id];
  if (e != null) return e.name;
  final m = RegExp(r'_SPELL_(.+)$').firstMatch(id);
  return _title(m?.group(1) ?? id);
}

String slug(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

/// Which class a 2014 subclass group belongs to, for packs that add subclasses
/// without the class itself (Xanathar's, Tasha's...).
const archetypeGroups = {
  'primal path': 'barbarian',
  'bard college': 'bard',
  'divine domain': 'cleric',
  'druid circle': 'druid',
  'martial archetype': 'fighter',
  'monastic tradition': 'monk',
  'sacred oath': 'paladin',
  'ranger archetype': 'ranger',
  'ranger conclave': 'ranger',
  'roguish archetype': 'rogue',
  'sorcerous origin': 'sorcerer',
  'otherworldly patron': 'warlock',
  'arcane tradition': 'wizard',
};

String _weaponProperty(String raw) {
  final r = raw.toLowerCase();
  if (r == 'twohanded' || r == 'two_handed') return 'two-handed';
  if (r.startsWith('special')) return 'special';
  return r.replaceAll('_', '-');
}

String? _firstDamage(String text) =>
    RegExp(r'(\d+d\d+)(?:\s*\+\s*\d+)?\)?\s+([a-z]+) damage', caseSensitive: false).firstMatch(text)?.group(1);

String? _firstDamageType(String text) =>
    RegExp(r'\d+d\d+(?:\s*\+\s*\d+)?\)?\s+([a-z]+) damage', caseSensitive: false).firstMatch(text)?.group(1)?.toLowerCase();

// ---------------------------------------------------------------- converter

/// Everything converted from one pack, ready to merge.
class PackContent {
  final String name;
  final List<Species> species = [];
  final List<CharClass> classes = [];

  /// Subclasses to add to an existing class, by class id.
  final Map<String, List<Subclass>> subclasses = {};
  final List<Background> backgrounds = [];
  final List<Feat> feats = [];
  final List<Spell> spells = [];
  final List<Weapon> weapons = [];
  final List<Armor> armor = [];
  final List<GearItem> items = [];
  PackContent(this.name);

  Map<String, int> get counts => {
        'races/species': species.length,
        'classes': classes.length,
        'subclasses': subclasses.values.fold(0, (a, l) => a + l.length) +
            classes.fold(0, (a, c) => a + c.subclasses.length),
        'backgrounds': backgrounds.length,
        'feats': feats.length,
        'spells': spells.length,
        'weapons': weapons.length,
        'armor': armor.length,
        'items': items.length,
      };
}

class AuroraConverter {
  final List<AuroraElement> all;
  final Map<String, AuroraElement> byId = {};
  final String packName;

  AuroraConverter(this.all, this.packName) {
    for (final e in all) {
      byId[e.id] = e;
    }
  }

  Iterable<AuroraElement> ofType(String type) => all.where((e) => e.type == type);

  Trait? _trait(String id, [int level = 1]) {
    final e = byId[id];
    if (e == null) return null;
    return Trait(e.name, e.description, level);
  }

  PackContent convert() {
    final p = PackContent(packName);
    for (final e in ofType('Race')) {
      p.species.add(_race(e)..source = _src(e));
    }
    // Race variants (e.g. Variant Human) become their own choice.
    for (final v in ofType('Race Variant')) {
      final parent = ofType('Race').where((r) =>
          r.selects('Race Variant').any((sel) => (sel['supports'] ?? '').split('|').contains(v.supports.isEmpty ? '' : v.supports.first)) ||
          v.supports.any((x) => x.toLowerCase() == r.name.toLowerCase()));
      if (parent.isEmpty) continue;
      p.species.add(_variant(v, parent.first)..source = _src(v));
    }
    for (final e in ofType('Background')) {
      p.backgrounds.add(_background(e));
    }
    for (final e in ofType('Feat')) {
      final f = Feat('pk-${e.id.toLowerCase()}', e.name, 'general', e.description)..source = _src(e);
      f.abilityBonus = _abilityStats(e);
      for (final st in e.stats()) {
        final v = int.tryParse(st['value'] ?? '');
        if (v == null) continue;
        if (st['name'] == 'speed') f.speedBonus += v;
        if (st['name'] == 'initiative') f.initiativeBonus += v;
      }
      p.feats.add(f);
    }
    for (final e in ofType('Spell')) {
      p.spells.add(_spell(e));
    }
    for (final e in ofType('Weapon')) {
      final w = _weapon(e);
      if (w != null) p.weapons.add(w);
    }
    for (final e in ofType('Armor')) {
      final a = _armor(e);
      if (a != null) p.armor.add(a);
    }
    for (final e in [...ofType('Item'), ...ofType('Magic Item')]) {
      p.items.add(GearItem(
        'pk-${e.id.toLowerCase()}',
        e.name,
        e.setters['category'] ?? (e.type == 'Magic Item' ? 'Magic item' : 'Gear'),
        _cost(e),
        e.setters['rarity'] ?? '',
        e.description,
        num.tryParse(e.setterAttrs['weight']?['lb'] ?? '') ?? 0,
      )..source = _src(e));
    }

    // Classes, then subclasses grouped by the class they belong to.
    final groupToClass = Map<String, String>.from(archetypeGroups);
    for (final e in ofType('Class')) {
      final c = _class(e, groupToClass);
      p.classes.add(c);
    }
    for (final a in ofType('Archetype')) {
      String? classId;
      for (final s in a.supports) {
        classId ??= groupToClass[s.toLowerCase()];
      }
      if (classId == null) continue;
      final sc = _archetype(a);
      final own = p.classes.where((c) => c.id == classId).toList();
      if (own.isNotEmpty) {
        own.first.subclasses.add(sc);
      } else {
        p.subclasses.putIfAbsent(classId, () => []).add(sc);
      }
    }
    // Sub races for races defined elsewhere (e.g. a supplement adding to Elf).
    final ownRaceNames = p.species.map((s) => s.name.toLowerCase()).toSet();
    for (final e in ofType('Sub Race')) {
      final parent = e.supports.isEmpty ? null : e.supports.first;
      if (parent == null || ownRaceNames.contains(parent.toLowerCase())) continue;
      p.species.add(Species(id: '__sub__${parent.toLowerCase()}', name: parent, subraces: [_subrace(e)])
        ..source = '__subraces_only__');
    }
    return p;
  }

  String _src(AuroraElement e) => e.source.isEmpty ? packName : e.source;

  String _cost(AuroraElement e) {
    final c = e.setters['cost'];
    if (c == null || c.isEmpty) return '';
    return '$c ${e.setterAttrs['cost']?['currency'] ?? 'gp'}';
  }

  // ---------- choose-N features

  /// Turns <select type="Class Feature|Archetype Feature"> picks (invocations,
  /// metamagic, maneuvers, totems...) into choice groups.
  List<ChoiceGroup> _choiceGroups(Iterable<AuroraElement> scan, Map<String, int> featureLevel) {
    final groups = <String, ChoiceGroup>{};
    for (final f in scan) {
      for (final type in const ['Class Feature', 'Archetype Feature']) {
        for (final sel in f.selects(type)) {
          final sup = (sel['supports'] ?? '').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
          if (sup.isEmpty || sup.any((x) => x.contains(r'$('))) continue;
          final first = sup.first.toLowerCase();
          if (first.startsWith('improvement option') || first == 'fighting style' || first == 'expertise') continue;
          final options = [
            for (final o in all.where((o) => (o.type == 'Class Feature' || o.type == 'Archetype Feature') && o.supportsAll(sup)))
              ChoiceOption('pk-${o.id.toLowerCase()}', o.name,
                  '${o.prerequisite.isEmpty ? '' : 'Prerequisite: ${o.prerequisite}. '}${o.description}', o.minLevel),
          ];
          if (options.isEmpty) continue;
          final id = slug(sup.first);
          final name = (sel['name'] ?? sup.first).replaceAll(RegExp(r'\s*\(.*\)\s*$'), '');
          final lvl = sel.level ?? featureLevel[f.id] ?? 1;
          final g = groups.putIfAbsent(id, () => ChoiceGroup(id, name, {}, []));
          g.gains[lvl] = (g.gains[lvl] ?? 0) + sel.number;
          for (final o in options) {
            if (!g.options.any((x) => x.id == o.id)) g.options.add(o);
          }
        }
      }
    }
    return groups.values.toList();
  }

  /// <grant type="Spell"> entries (domain spells, racial spells...).
  List<GrantedSpell> _grantedSpells(Iterable<AuroraElement> scan, Map<String, int> featureLevel, {bool prepared = true}) {
    final out = <GrantedSpell>[];
    for (final f in scan) {
      for (final g in f.grants('Spell')) {
        final id = g['id'];
        if (id == null) continue;
        final name = spellNameFromId(id, byId);
        if (out.any((x) => x.name == name)) continue;
        out.add(GrantedSpell(name, g.level ?? featureLevel[f.id] ?? 1, prepared));
      }
      for (final id in f.spellExtend) {
        final name = spellNameFromId(id, byId);
        if (!out.any((x) => x.name == name)) out.add(GrantedSpell(name, 1, false));
      }
    }
    return out;
  }

  // ---------- races

  Map<String, int> _abilityStats(AuroraElement e) {
    final m = <String, int>{};
    for (final s in e.stats()) {
      final a = _abilityWords[(s['name'] ?? '').toLowerCase()];
      final v = int.tryParse(s['value'] ?? '');
      if (a != null && v != null) m[a] = (m[a] ?? 0) + v;
    }
    return m;
  }

  /// Traits, fixed skills and skill choices granted by an element and its traits.
  (List<Trait>, List<String>, int) _traitsOf(AuroraElement e) {
    final traits = <Trait>[];
    final sk = <String>[];
    var choices = 0;
    void scan(AuroraElement x) {
      for (final g in x.grants('Proficiency')) {
        final s = skillFromId(g['id'] ?? '');
        if (s != null) sk.add(s);
      }
      for (final sel in x.selects('Proficiency')) {
        if ((sel['supports'] ?? '').toLowerCase().contains('skill')) choices += sel.number;
      }
    }

    scan(e);
    for (final v in e.grants('Vision')) {
      final id = v['id'] ?? '';
      if (id.contains('SUPERIORDARKVISION')) {
        traits.add(const Trait('Superior Darkvision', 'You can see in dim light within 120 feet as if it were bright light, and in darkness as if it were dim light.'));
      } else if (id.contains('DARKVISION')) {
        traits.add(const Trait('Darkvision', 'You can see in dim light within 60 feet as if it were bright light, and in darkness as if it were dim light.'));
      }
    }
    for (final g in e.grants('Racial Trait')) {
      final t = byId[g['id']];
      if (t == null) continue;
      scan(t);
      if (t.description.isNotEmpty) traits.add(Trait(t.name, t.description));
    }
    return (traits, sk, choices);
  }

  Species _race(AuroraElement e) {
    final (traits, sk, choices) = _traitsOf(e);
    var abilityCount = 0;
    var abilityFrom = <String>[];
    for (final sel in e.selects('Racial Trait')) {
      if (!(sel['name'] ?? '').toLowerCase().contains('ability score')) continue;
      abilityCount += sel.number;
      final tag = sel['supports'] ?? '';
      final opts = <String>{};
      for (final t in ofType('Racial Trait').where((t) => t.supports.contains(tag))) {
        opts.addAll(_abilityStats(t).keys);
      }
      abilityFrom = opts.isEmpty ? List.of(abilityKeys) : abilityKeys.where(opts.contains).toList();
    }
    final speed = e.stats().where((s) => s['name'] == 'innate speed').map((s) => int.tryParse(s['value'] ?? ''));
    final size = e.grants('Size').map((g) => _title((g['id'] ?? '').replaceFirst('ID_SIZE_', ''))).join(' or ');
    final langs = e.grants('Language').map((g) => languageName(g['id'] ?? '')).toList();
    final extraLangs = e.selects('Language').fold<int>(0, (a, s) => a + s.number);
    final subs = <Subrace>[];
    for (final s in ofType('Sub Race')) {
      if (s.supports.any((x) => x.toLowerCase() == e.name.toLowerCase())) subs.add(_subrace(s));
    }
    final first = e.description.split('\n').first;
    final raceTraits = [e, for (final g in e.grants('Racial Trait')) if (byId[g['id']] != null) byId[g['id']]!];
    final sp = Species(
      id: 'pk-${e.id.toLowerCase()}',
      name: e.name,
      size: size.isEmpty ? 'Medium' : size,
      speed: speed.whereType<int>().isEmpty ? 30 : speed.whereType<int>().first,
      languages: [
        ...langs,
        if (extraLangs > 0) '$extraLangs more of your choice',
      ].join(', '),
      text: first.length > 300 ? '${first.substring(0, 297)}...' : first,
      abilityBonus: _abilityStats(e),
      abilityChoiceCount: abilityCount,
      abilityChoiceFrom: abilityFrom,
      skills: sk,
      skillChoices: choices,
      traits: traits,
      subraces: subs,
    );
    sp.spells = _grantedSpells(raceTraits, const {});
    return sp;
  }

  Species _variant(AuroraElement v, AuroraElement parent) {
    final base = _race(parent);
    final own = _race(v);
    final skillSelects = v.selects('Proficiency').isNotEmpty;
    return Species(
      id: 'pk-${v.id.toLowerCase()}',
      name: v.name,
      size: base.size,
      speed: base.speed,
      languages: base.languages,
      text: own.text.isEmpty ? base.text : own.text,
      abilityBonus: own.abilityBonus.isEmpty && own.abilityChoiceCount == 0 ? base.abilityBonus : own.abilityBonus,
      abilityChoiceCount: own.abilityBonus.isEmpty && own.abilityChoiceCount == 0 ? base.abilityChoiceCount : own.abilityChoiceCount,
      abilityChoiceFrom: own.abilityBonus.isEmpty && own.abilityChoiceCount == 0 ? base.abilityChoiceFrom : own.abilityChoiceFrom,
      skills: [...base.skills, ...own.skills],
      skillChoices: skillSelects ? own.skillChoices : base.skillChoices,
      originFeat: v.selects('Feat').isNotEmpty,
      traits: [...base.traits, ...own.traits],
    );
  }

  Subrace _subrace(AuroraElement s) {
    final (traits, sk, _) = _traitsOf(s);
    final scan = [s, for (final g in s.grants('Racial Trait')) if (byId[g['id']] != null) byId[g['id']]!];
    return Subrace('pk-${s.id.toLowerCase()}', s.name, s.description.split('\n').first, _abilityStats(s), traits, sk)
      ..source = _src(s)
      ..spells = _grantedSpells(scan, const {});
  }

  // ---------- backgrounds

  Background _background(AuroraElement e) {
    final sk = <String>[];
    final tools = <String>[];
    for (final g in e.grants('Proficiency')) {
      final id = g['id'] ?? '';
      final s = skillFromId(id);
      if (s != null) {
        sk.add(s);
      } else {
        tools.add(proficiencyName(id));
      }
    }
    final langCount = e.selects('Language').fold<int>(0, (a, s) => a + s.number);
    Trait? feature;
    for (final g in e.grants('Background Feature')) {
      feature ??= _trait(g['id'] ?? '');
    }
    final b = Background(
      id: 'pk-${e.id.toLowerCase()}',
      name: e.name,
      skills: sk,
      tools: tools,
      languages: langCount > 0 ? '$langCount language${langCount > 1 ? 's' : ''} of your choice' : '',
      feature: feature,
    )..source = _src(e);
    b.tables = e.lists;
    return b;
  }

  // ---------- spells

  Spell _spell(AuroraElement e) {
    final s = e.setters;
    final level = int.tryParse(s['level'] ?? '') ?? 0;
    final text = e.description;
    final lower = text.toLowerCase();
    final comps = [
      if (s['hasVerbalComponent'] == 'true') 'V',
      if (s['hasSomaticComponent'] == 'true') 'S',
      if (s['hasMaterialComponent'] == 'true') 'M',
    ].join(', ');
    final material = s['materialComponent'] ?? '';
    final dmg = _firstDamage(text);
    final dmgType = _firstDamageType(text) ?? '';
    final save = RegExp(r'(strength|dexterity|constitution|intelligence|wisdom|charisma) saving throw', caseSensitive: false)
        .firstMatch(text)
        ?.group(1)
        ?.toLowerCase();
    final heal = RegExp(r'regains? (?:a number of )?hit points equal to (\d+d\d+)(\s*\+\s*your spellcasting ability modifier)?',
            caseSensitive: false)
        .firstMatch(text);
    final upcast = RegExp(r'increases by (\d+d\d+) for each (?:spell )?slot level above', caseSensitive: false).firstMatch(text);
    final higherIdx = lower.indexOf('at higher levels');
    return Spell(
      id: 'pk-${e.id.toLowerCase()}',
      name: e.name,
      level: level,
      school: s['school'] ?? '',
      castingTime: s['time'] ?? '',
      range: s['range'] ?? '',
      components: material.isEmpty ? comps : '$comps ($material)',
      duration: s['duration'] ?? '',
      text: higherIdx > 0 ? text.substring(0, higherIdx).trim() : text,
      higher: higherIdx > 0 ? text.substring(higherIdx).replaceFirst(RegExp(r'^at higher levels\.?\s*', caseSensitive: false), '') : '',
      concentration: s['isConcentration'] == 'true',
      ritual: s['isRitual'] == 'true',
      classes: e.supports.where((x) => RegExp(r'^[A-Za-z ]+$').hasMatch(x)).map(slug).toList(),
      attack: lower.contains('ranged spell attack') ? 'ranged' : (lower.contains('melee spell attack') ? 'melee' : null),
      save: save == null ? null : _abilityWords[save],
      upcast: upcast?.group(1),
      damage: dmg == null ? null : SpellDamage(dmgType, bySlot: {'$level': dmg}),
      heal: heal == null ? null : {'$level': heal.group(1)! + (heal.group(2) != null ? ' + MOD' : '')},
    )..source = _src(e);
  }

  // ---------- equipment

  Weapon? _weapon(AuroraElement e) {
    final dmg = e.setters['damage']?.trim();
    if (dmg == null || dmg.isEmpty) return null;
    final tags = e.supports.map((s) => s.toUpperCase()).toList();
    final cat = tags.firstWhere((t) => t.startsWith('ID_INTERNAL_WEAPON_CATEGORY_'), orElse: () => '');
    final props = <String>{
      for (final t in tags)
        if (t.startsWith('ID_INTERNAL_WEAPON_PROPERTY_'))
          _weaponProperty(t.substring('ID_INTERNAL_WEAPON_PROPERTY_'.length)),
    }.toList();
    final type = (e.setterAttrs['damage']?['type'] ??
        tags
            .firstWhere((t) => t.startsWith('ID_INTERNAL_DAMAGE_TYPE_'), orElse: () => '')
            .replaceFirst('ID_INTERNAL_DAMAGE_TYPE_', ''))
        .toLowerCase();
    final range = e.setters['range'];
    return Weapon(
      id: 'pk-${e.id.toLowerCase()}',
      name: e.name,
      category: cat.contains('MARTIAL') ? 'martial' : 'simple',
      damage: dmg,
      damageType: type,
      ranged: cat.contains('RANGED'),
      properties: props,
      range: range == null || range.isEmpty ? null : range,
      versatile: e.setters['versatile'],
    )..source = _src(e);
  }

  Armor? _armor(AuroraElement e) {
    final kind = (e.setters['armor'] ?? '').toLowerCase();
    final ac = int.tryParse(RegExp(r'^\s*(\d+)').firstMatch(e.setters['armorClass'] ?? '')?.group(1) ?? '');
    if (ac == null || !(kind == 'light' || kind == 'medium' || kind == 'heavy')) return null;
    return Armor(
      'pk-${e.id.toLowerCase()}',
      e.name,
      kind,
      ac,
      kind == 'light' ? 99 : (kind == 'medium' ? 2 : 0),
      int.tryParse(e.setters['strength'] ?? '') ?? 0,
      (e.setters['stealth'] ?? '').toLowerCase().contains('disadvantage'),
    )..source = _src(e);
  }

  // ---------- classes

  /// Adds cumulative "<name>:spellcasting:slots:N" stats into a table by level.
  Map<int, List<int>> _slots(Iterable<AuroraElement> features, String castName, Map<String, int> featureLevel) {
    final perLevel = <int, List<int>>{for (var l = 1; l <= 20; l++) l: List.filled(9, 0)};
    final prefix = '${castName.toLowerCase()}:spellcasting:slots:';
    for (final f in features) {
      for (final s in f.stats()) {
        final n = (s['name'] ?? '').toLowerCase();
        if (!n.startsWith(prefix)) continue;
        final sl = int.tryParse(n.substring(prefix.length));
        final v = int.tryParse(s['value'] ?? '');
        if (sl == null || v == null || sl < 1 || sl > 9) continue;
        final from = s.level ?? featureLevel[f.id] ?? 1;
        for (var l = from; l <= 20; l++) {
          perLevel[l]![sl - 1] += v;
        }
      }
    }
    for (final l in perLevel.values) {
      for (var i = 0; i < 9; i++) {
        if (l[i] < 0) l[i] = 0;
      }
    }
    return perLevel;
  }

  /// Cumulative cantrips and spells known from <select type="Spell"> entries.
  (Map<int, int>, Map<int, int>) _spellCounts(Iterable<AuroraElement> features, String castName, Map<String, int> featureLevel) {
    final cantrips = {for (var l = 1; l <= 20; l++) l: 0};
    final known = {for (var l = 1; l <= 20; l++) l: 0};
    for (final f in features) {
      for (final s in f.selects('Spell')) {
        final sc = s['spellcasting'];
        if (sc != null && sc.toLowerCase() != castName.toLowerCase()) continue;
        final tokens = (s['supports'] ?? '').split(RegExp(r'[,|() ]+')).map((t) => t.trim()).toList();
        final isCantrip = tokens.contains('0');
        final from = s.level ?? featureLevel[f.id] ?? 1;
        for (var l = from; l <= 20; l++) {
          if (isCantrip) {
            cantrips[l] = cantrips[l]! + s.number;
          } else {
            known[l] = known[l]! + s.number;
          }
        }
      }
    }
    return (cantrips, known);
  }

  CharClass _class(AuroraElement e, Map<String, String> groupToClass) {
    final id = slug(e.name);
    final hd = int.tryParse((e.setters['hd'] ?? 'd8').replaceAll(RegExp(r'[^0-9]'), '')) ?? 8;
    final saves = <String>[];
    final profs = <String>[];
    final armor = <String>[];
    for (final g in e.grants('Proficiency')) {
      final pid = g['id'] ?? '';
      final sv = saveFromId(pid);
      if (sv != null) {
        saves.add(sv);
        continue;
      }
      if (skillFromId(pid) != null) continue;
      final name = proficiencyName(pid);
      profs.add(name);
      if (pid.startsWith('ID_PROFICIENCY_ARMOR_PROFICIENCY_')) {
        final a = name.toLowerCase();
        if (a.contains('light')) armor.add('light-armor');
        if (a.contains('medium')) armor.add('medium-armor');
        if (a.contains('heavy')) armor.add('heavy-armor');
        if (a.contains('shield')) armor.add('shields');
      }
    }
    final skillCount = e.selects('Proficiency')
        .where((s) => (s['supports'] ?? '').toLowerCase().contains('skill'))
        .fold<int>(0, (a, s) => a + s.number);

    // Features by level. The class element itself is scanned too (some
    // packs put spellcasting or limited uses on it).
    final featureLevel = <String, int>{e.id: 1};
    final features = <AuroraElement>[];
    final grantsAt = <(AuroraElement, int)>[];
    for (final g in e.grants('Class Feature')) {
      final f = byId[g['id']];
      if (f == null) continue;
      final lvl = g.level ?? 1;
      grantsAt.add((f, lvl));
      if (!featureLevel.containsKey(f.id)) {
        featureLevel[f.id] = lvl;
        features.add(f);
      }
    }
    final scan = [e, ...features];
    var subclassLevel = 3;
    int? fightingLevel;
    final styles = <StyleOption>[];
    final asi = <int>{};
    final expertise = <int>[];
    String? castName, castAbility;
    var prepares = false;
    int? castStart;
    for (final f in scan) {
      final lvl = featureLevel[f.id]!;
      for (final s in f.selects('Archetype')) {
        subclassLevel = s.level ?? lvl;
        final group = (s['supports'] ?? '').toLowerCase();
        if (group.isNotEmpty) groupToClass[group] = id;
      }
      for (final s in f.selects('Class Feature')) {
        final sup = (s['supports'] ?? '').split(',').map((x) => x.trim()).toList();
        if (sup.isNotEmpty && sup.first.toLowerCase().startsWith('improvement option')) {
          asi.add(s.level ?? lvl);
        } else if (sup.isNotEmpty && sup.first.toLowerCase() == 'fighting style') {
          fightingLevel ??= s.level ?? lvl;
          for (final o in ofType('Class Feature').where((o) => o.supportsAll(sup))) {
            styles.add(StyleOption('pk-${o.id.toLowerCase()}', o.name, o.description));
          }
        }
      }
      if (f.spellcasting != null && f.spellcasting!['extend'] != 'true') {
        castName = f.spellcasting!['name'];
        castAbility = _abilityWords[(f.spellcasting!['ability'] ?? '').toLowerCase()];
        prepares = f.spellcasting!['prepare'] == 'true';
        castStart = lvl;
      }
    }
    for (final (f, lvl) in grantsAt) {
      if (f.name.startsWith('Ability Score Improvement') && f.selects('Class Feature').isEmpty) asi.add(lvl);
      if (f.name.startsWith('Expertise') && !expertise.contains(lvl)) expertise.add(lvl);
    }
    final slots = castName == null ? <int, List<int>>{} : _slots(scan, castName, featureLevel);
    final (cantrips, known) = castName == null ? (<int, int>{}, <int, int>{}) : _spellCounts(scan, castName, featureLevel);

    // Limited-use features ("1/Short Rest", "{{stat}}/Long Rest").
    final statTotals = <String, Map<int, int>>{};
    for (final f in scan) {
      for (final s in f.stats()) {
        final n = (s['name'] ?? '').toLowerCase();
        final v = int.tryParse(s['value'] ?? '');
        if (v == null) continue;
        final from = s.level ?? featureLevel[f.id]!;
        final m = statTotals.putIfAbsent(n, () => {for (var l = 1; l <= 20; l++) l: 0});
        for (var l = from; l <= 20; l++) {
          m[l] = m[l]! + v;
        }
      }
    }

    final levels = <ClassLevel>[];
    for (var l = 1; l <= 20; l++) {
      final res = <String, Resource>{};
      for (final f in features) {
        if (featureLevel[f.id]! > l || f.usage == null) continue;
        final m = RegExp(r'^(.+)/(Short|Long) Rest$', caseSensitive: false).firstMatch(f.usage!);
        if (m == null) continue;
        var count = int.tryParse(m.group(1)!);
        final stat = RegExp(r'^\{\{(.+)\}\}$').firstMatch(m.group(1)!)?.group(1);
        if (count == null && stat != null) count = statTotals[stat.toLowerCase()]?[l];
        if (count != null && count > 0) res[f.name] = Resource(count, m.group(2)!.toLowerCase());
      }
      levels.add(ClassLevel(
        level: l,
        prof: 2 + (l - 1) ~/ 4,
        cantrips: cantrips[l] ?? 0,
        spellsKnown: !prepares && (known[l] ?? 0) > 0 ? known[l] : null,
        features: [
          for (final (f, lvl) in grantsAt)
            if (lvl == l && !f.name.startsWith('Ability Score Improvement')) Trait(f.name, f.description, l),
          if (asi.contains(l)) Trait('Ability Score Improvement', 'Raise one ability score by 2, or two by 1 each, or take a feat.', l),
        ],
        slots: slots[l] ?? List.filled(9, 0),
        resources: res,
      ));
    }
    final choices = _choiceGroups(scan, featureLevel);
    final top = levels.last.slots;
    final caster = castName == null
        ? 'none'
        : (id == 'warlock' ? 'pact' : (top[8] > 0 ? 'full' : (top[4] > 0 ? 'half' : 'third')));
    final cls = CharClass(
      id: id,
      name: e.name,
      hitDie: hd,
      caster: caster,
      saves: saves,
      skillCount: skillCount == 0 ? 2 : skillCount,
      skillOptions: skills.keys.toList(),
      proficiencies: profs,
      armor: armor,
      spellAbility: castAbility,
      spellStartLevel: castStart,
      prepares: prepares,
      subclassLevel: subclassLevel,
      asiLevels: (asi.toList()..sort()),
      expertiseLevels: expertise,
      fightingStyleLevel: fightingLevel,
      fightingStyles: styles,
      levels: levels,
    )
      ..source = _src(e)
      ..choices = choices;
    _multiclass(e, cls);
    return cls;
  }

  void _multiclass(AuroraElement e, CharClass cls) {
    for (final g in e.multiclassRules.where((r) => r.kind == 'grant' && r['type'] == 'Proficiency')) {
      final pid = g['id'] ?? '';
      final name = proficiencyName(pid);
      cls.multiclassProficiencies.add(name);
      if (pid.startsWith('ID_PROFICIENCY_ARMOR_PROFICIENCY_')) {
        final a = name.toLowerCase();
        if (a.contains('light')) cls.multiclassArmor.add('light-armor');
        if (a.contains('medium')) cls.multiclassArmor.add('medium-armor');
        if (a.contains('heavy')) cls.multiclassArmor.add('heavy-armor');
        if (a.contains('shield')) cls.multiclassArmor.add('shields');
      }
    }
    cls.multiclassSkills = e.multiclassRules
        .where((r) => r.kind == 'select' && r['type'] == 'Proficiency' && (r['supports'] ?? '').toLowerCase().contains('skill'))
        .fold<int>(0, (a, r) => a + r.number);
    for (final m in RegExp(r'\[(str|dex|con|int|wis|cha):(\d+)\]').allMatches(e.multiclassRequirements)) {
      cls.multiclassNeeds[m.group(1)!] = int.parse(m.group(2)!);
    }
    cls.multiclassNeedsAny = e.multiclassRequirements.contains('||');
  }

  Subclass _archetype(AuroraElement a) {
    final featureLevel = <String, int>{a.id: 3};
    final feats = <AuroraElement>[a];
    final traits = <Trait>[];
    for (final g in a.grants('Archetype Feature')) {
      final f = byId[g['id']];
      if (f == null || featureLevel.containsKey(f.id)) continue;
      featureLevel[f.id] = g.level ?? 3;
      feats.add(f);
      traits.add(Trait(f.name, f.description, g.level ?? 3));
    }
    traits.sort((x, y) => x.level.compareTo(y.level));
    final sc = Subclass('pk-${a.id.toLowerCase()}', a.name, a.description.split('\n').first, traits)..source = _src(a);
    sc.choices = _choiceGroups(feats, featureLevel);
    sc.spells = _grantedSpells(feats, featureLevel);
    for (final f in feats) {
      final cast = f.spellcasting;
      if (cast == null || cast['extend'] == 'true') continue;
      final name = cast['name'] ?? a.name;
      sc.castingAbility = _abilityWords[(cast['ability'] ?? '').toLowerCase()];
      final listText = f.spellList ?? 'Wizard';
      final list = listText.split(RegExp(r'[,(|]')).first.trim();
      sc.castingList = slug(list.isEmpty ? 'Wizard' : list);
      final schools = RegExp(r'\(([^)]*)\)').firstMatch(listText)?.group(1);
      if (schools != null) {
        sc.castingSchools = schools.split('||').map((x) => x.trim().toLowerCase()).where((x) => x.isNotEmpty).toList();
      }
      sc.slotsByLevel = _slots(feats, name, featureLevel);
      final (c, k) = _spellCounts(feats, name, featureLevel);
      sc.cantripsByLevel = c;
      sc.knownByLevel = k;
      // Picks that may come from any school ("(Wizard||$(spellcasting:list))").
      final any = {for (var l = 1; l <= 20; l++) l: 0};
      for (final x in feats) {
        for (final sel in x.selects('Spell')) {
          final sup = sel['supports'] ?? '';
          if (sel['spellcasting']?.toLowerCase() != name.toLowerCase() || !sup.contains('||')) continue;
          final from = sel.level ?? featureLevel[x.id] ?? 3;
          for (var l = from; l <= 20; l++) {
            any[l] = any[l]! + sel.number;
          }
        }
      }
      sc.anySchoolByLevel = any;
    }
    return sc;
  }
}

/// Merges converted pack content into a ruleset built from the SRD.
/// Things the SRD already has (same name) are kept; new subraces, subclasses
/// and spell class lists are added to them.
String _groupKey(String name) {
  final n = name.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').trim();
  return n.endsWith('s') ? n.substring(0, n.length - 1) : n;
}

/// Adds a pack's options to the SRD's version of the same feature (e.g. the
/// full list of Eldritch Invocations), keeping the SRD's counts.
void _mergeChoices(List<ChoiceGroup> into, List<ChoiceGroup> from) {
  for (final g in from) {
    final same = into.where((x) => _groupKey(x.name) == _groupKey(g.name)).toList();
    if (same.isEmpty) {
      into.add(g);
      continue;
    }
    final target = same.first;
    for (final o in g.options) {
      if (!target.options.any((x) => x.name.toLowerCase() == o.name.toLowerCase())) target.options.add(o);
    }
  }
}

/// Matching key for names that differ only in wording between the SRD and
/// a book ("Life" / "Life Domain", "Leather Armor" / "Leather").
String nameKey(String name, [String? parent]) {
  const filler = {
    'path', 'of', 'the', 'college', 'domain', 'circle', 'way', 'oath', 'school', 'bloodline',
    'tradition', 'archetype', 'conclave', 'patron', 'origin', 'armor',
  };
  final drop = parent == null ? <String>{} : parent.toLowerCase().split(RegExp(r'[^a-z]+')).toSet();
  final words = name
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.isNotEmpty && !filler.contains(w) && !drop.contains(w))
      .toList();
  return words.isEmpty ? name.toLowerCase() : words.join(' ');
}

void mergePack(RuleSet set, PackContent p) {
  bool has<T>(List<T> list, String name, String Function(T) n) =>
      list.any((x) => n(x).toLowerCase() == name.toLowerCase());
  bool hasSub(List<Subclass> list, String name) => list.any((x) => nameKey(x.name) == nameKey(name));

  for (final sp in p.species) {
    final existing = set.species.where((s) => s.name.toLowerCase() == sp.name.toLowerCase()).toList();
    if (existing.isEmpty) {
      if (sp.source != '__subraces_only__') set.species.add(sp);
      continue;
    }
    final race = existing.first;
    for (final sr in sp.subraces) {
      final key = nameKey(sr.name, race.name);
      if (!race.subraces.any((x) => nameKey(x.name.replaceAll(RegExp(r'^[^:]+: '), ''), race.name) == key)) {
        race.subraces.add(sr);
      }
    }
  }
  for (final c in p.classes) {
    final existing = set.classes.where((x) => x.name.toLowerCase() == c.name.toLowerCase()).toList();
    if (existing.isEmpty) {
      set.classes.add(c);
      continue;
    }
    for (final sc in c.subclasses) {
      if (!hasSub(existing.first.subclasses, sc.name)) existing.first.subclasses.add(sc);
    }
    _mergeChoices(existing.first.choices, c.choices);
  }
  p.subclasses.forEach((classId, list) {
    final target = set.classes.where((c) => c.id == classId).toList();
    if (target.isEmpty) return;
    for (final sc in list) {
      if (!hasSub(target.first.subclasses, sc.name)) target.first.subclasses.add(sc);
    }
  });
  for (final b in p.backgrounds) {
    final existing = set.backgrounds.where((x) => x.name.toLowerCase() == b.name.toLowerCase()).toList();
    if (existing.isEmpty) {
      set.backgrounds.add(b);
    } else if (existing.first.tables.isEmpty) {
      existing.first.tables = b.tables;
    }
  }
  for (final f in p.feats) {
    if (!has(set.feats, f.name, (Feat x) => x.name)) set.feats.add(f);
  }
  for (final s in p.spells) {
    final existing = set.spells.where((x) => x.name.toLowerCase() == s.name.toLowerCase()).toList();
    if (existing.isEmpty) {
      set.spells.add(s);
    } else {
      for (final c in s.classes) {
        if (!existing.first.classes.contains(c)) existing.first.classes.add(c);
      }
    }
  }
  for (final w in p.weapons) {
    if (!has(set.weapons, w.name, (Weapon x) => x.name)) set.weapons.add(w);
  }
  for (final a in p.armor) {
    if (!set.armor.any((x) => nameKey(x.name) == nameKey(a.name))) set.armor.add(a);
  }
  for (final i in p.items) {
    if (!has(set.items, i.name, (GearItem x) => x.name)) set.items.add(i);
  }
  set.packNames.add(p.name);
}
