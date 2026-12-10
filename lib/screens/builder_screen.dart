import 'dart:math';

import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../dice.dart';
import '../rules.dart';
import '../storage.dart';
import '../theme.dart';
import '../widgets/game.dart';

const _standardArray = [15, 14, 13, 12, 10, 8];
const _pointCost = {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9};
const _pointBudget = 27;

/// Step-by-step character builder. Also used to edit and level up.
class BuilderScreen extends StatefulWidget {
  final Character? existing;

  /// Open on this step ('Class', 'Spells'...) instead of the first.
  final String? initialStep;
  const BuilderScreen({super.key, this.existing, this.initialStep});

  @override
  State<BuilderScreen> createState() => _BuilderScreenState();
}

class _Step {
  final String title;
  final IconData icon;
  final Widget Function() build;
  _Step(this.title, this.icon, this.build);
}

class _BuilderScreenState extends State<BuilderScreen> {
  late Character c;
  late int originalLevel;
  int step = 0;
  final nameCtrl = TextEditingController();
  String spellSearch = '';

  /// Search text for long pick lists (when content packs add many options).
  final Map<String, String> _search = {};
  int _detailsVersion = 0;

  RuleSet get content => Content.of(c.rules);
  Sheet get sheet => Sheet(c);

  @override
  void initState() {
    super.initState();
    c = widget.existing != null ? Character.fromJson(widget.existing!.toJson()) : Character();
    originalLevel = c.level;
    nameCtrl.text = c.name;
    if (widget.initialStep != null) {
      final i = steps.indexWhere((x) => x.title == widget.initialStep);
      if (i >= 0) step = i;
    }
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    super.dispose();
  }

  List<_Step> get steps => [
        _Step('Basics', Icons.edit, _basicsStep),
        _Step('Species', Icons.face, _speciesStep),
        _Step('Class', Icons.shield, _classStep),
        _Step('Background', Icons.history_edu, _backgroundStep),
        _Step('Abilities', Icons.fitness_center, _abilityStep),
        if (sheet.spellAbility != null) _Step('Spells', Icons.auto_awesome, _spellStep),
        _Step('Equipment', Icons.backpack, _equipmentStep),
        _Step('Details', Icons.person, _detailsStep),
        _Step('Review', Icons.check_circle, _reviewStep),
      ];

  void _changeRules(String rules) {
    if (rules == c.rules) return;
    setState(() {
      c.rules = rules;
      c.speciesId = null;
      c.subraceId = null;
      c.classId = null;
      c.subclassId = null;
      c.backgroundId = null;
      c.backgroundBonus = {};
      c.speciesAbilityPicks = [];
      c.fightingStyleId = null;
      c.originFeatId = null;
      c.masteries = [];
      c.speciesSkills = [];
      c.classSkills = [];
      c.expertise = [];
      c.asi = {};
      c.cantrips = [];
      c.spells = [];
      c.weaponIds = [];
      c.armorId = 'none';
    });
  }

  Future<void> _save() async {
    c.name = nameCtrl.text.trim();
    final problems = Sheet(c).problems;
    if (problems.isNotEmpty) {
      setState(() => step = steps.length - 1);
      return;
    }
    if (c.level != originalLevel) {
      c.hpCurrent = null;
      c.slotsUsed = List.filled(9, 0);
      c.resourcesUsed = {};
    }
    await Storage.save(c);
    if (mounted) Navigator.pop(context, c);
  }

  // ---------- Layout ----------

  @override
  Widget build(BuildContext context) {
    final st = steps;
    if (step >= st.length) step = st.length - 1;
    final last = step == st.length - 1;
    return GameScaffold(
      title: widget.existing == null ? 'Forge a hero' : 'Edit ${widget.existing!.name}',
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 220,
            decoration: const BoxDecoration(
              color: Color(0xCC0A0A0C),
              border: Border(right: BorderSide(color: RK.line)),
            ),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                for (var i = 0; i < st.length; i++)
                  _railItem(i, st[i]),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [st[step].build()],
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: Color(0xEE0A0A0C),
                    border: Border(top: BorderSide(color: RK.red, width: 1.5)),
                  ),
                  child: Row(
                    children: [
                      if (step > 0)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('BACK'),
                          onPressed: () => setState(() => step--),
                        ),
                      const Spacer(),
                      FilledButton.icon(
                        icon: Icon(last ? Icons.save : Icons.arrow_forward),
                        label: Text(last ? 'SAVE HERO' : 'NEXT'),
                        onPressed: last ? _save : () => setState(() => step++),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _railItem(int i, _Step s) {
    final selected = i == step;
    return InkWell(
      onTap: () => setState(() => step = i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? RK.redDark : null,
          border: Border(left: BorderSide(color: selected ? RK.red : Colors.transparent, width: 4)),
        ),
        child: Row(children: [
          Icon(s.icon, color: selected ? RK.white : RK.grey, size: 20),
          const SizedBox(width: 12),
          Text(s.title.toUpperCase(),
              style: TextStyle(
                  fontFamily: titleFont,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: selected ? RK.white : RK.grey)),
        ]),
      ),
    );
  }

  // ---------- Helpers ----------

  Widget _help(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: const TextStyle(color: RK.grey)),
      );

  Widget _traitList(List<Trait> traits, {bool showLevel = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in traits)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: showLevel ? 'Level ${t.level} - ${t.name}. ' : '${t.name}. ',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: RK.white)),
                TextSpan(text: t.text, style: const TextStyle(color: Color(0xFFCFCFD6))),
              ])),
            ),
        ],
      );

  /// Grid of selectable tiles where one can be picked.
  Widget _tiles<T>({
    required List<T> items,
    required String? selectedId,
    required String Function(T) id,
    required String Function(T) title,
    String Function(T)? subtitle,
    String Function(T)? source,
    required void Function(T) onPick,
    double width = 260,
    String? searchKey,
  }) {
    final key = searchKey ?? T.toString();
    final q = (_search[key] ?? '').toLowerCase();
    final searchable = items.length > 16;
    final shown = !searchable || q.isEmpty
        ? items
        : items
            .where((i) =>
                title(i).toLowerCase().contains(q) ||
                id(i) == selectedId ||
                (source != null && source(i).toLowerCase().contains(q)))
            .toList();
    String? tag(T item) {
      if (source == null) return null;
      final src = source(item);
      return src.startsWith('SRD') ? null : src;
    }

    final grid = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final item in shown)
          InkWell(
            onTap: () => setState(() => onPick(item)),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: width,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: id(item) == selectedId ? RK.redDark : RK.panel,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: id(item) == selectedId ? RK.red : RK.line, width: 1.5),
                boxShadow: [
                  if (id(item) == selectedId) const BoxShadow(color: RK.redGlow, blurRadius: 12),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title(item),
                      style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700, fontSize: 15)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(subtitle(item),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: RK.grey, fontSize: 12)),
                  ],
                  if (tag(item) != null) ...[
                    const SizedBox(height: 4),
                    Text(tag(item)!.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: RK.red, fontSize: 10, letterSpacing: 1)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
    if (!searchable) return grid;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 360,
        child: TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search ${items.length} options by name or book',
          ),
          onChanged: (v) => setState(() => _search[key] = v),
        ),
      ),
      const SizedBox(height: 10),
      grid,
    ]);
  }

  /// Chips where up to [limit] can be picked.
  Widget _multiPick({
    required List<String> options,
    required List<String> picked,
    required int limit,
    required String Function(String) label,
    Set<String> locked = const {},
    String lockedNote = '',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${picked.length} of $limit picked',
            style: TextStyle(color: picked.length == limit ? RK.white : RK.red)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              FilterChip(
                label: Text(locked.contains(o) ? '${label(o)} $lockedNote' : label(o)),
                selected: picked.contains(o),
                onSelected: locked.contains(o)
                    ? null
                    : (on) => setState(() {
                          if (on && picked.length < limit) picked.add(o);
                          if (!on) picked.remove(o);
                        }),
              ),
          ],
        ),
      ],
    );
  }

  String _short(String text, [int max = 160]) {
    final t = text.replaceAll('\n', ' ').replaceAll('**', '');
    return t.length <= max ? t : '${t.substring(0, max)}...';
  }

  // ---------- Basics ----------

  Widget _basicsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Name your hero',
          child: TextField(
            controller: nameCtrl,
            style: const TextStyle(fontFamily: titleFont, fontSize: 22),
            decoration: const InputDecoration(hintText: 'Character name'),
            onChanged: (v) => c.name = v,
          ),
        ),
        GamePanel(
          title: 'Which rules?',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('2014 is the original 5th edition. 2024 is the revised edition. Use whichever your DM runs. '
                'Changing this clears your other choices.'),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '2014', label: Text('2014 RULES')),
                ButtonSegment(value: '2024', label: Text('2024 RULES')),
              ],
              selected: {c.rules},
              onSelectionChanged: (s) => _changeRules(s.first),
            ),
          ]),
        ),
        GamePanel(
          title: 'Level',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('Start at level 1 unless your DM says otherwise. To level up later, edit the hero and raise this.'),
            Row(children: [
              IconButton(
                  onPressed: c.level > 1 ? () => setState(() => c.level--) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('LEVEL ${c.level}', style: Theme.of(context).textTheme.headlineSmall),
              IconButton(
                  onPressed: c.level < 20 ? () => setState(() => c.level++) : null,
                  icon: const Icon(Icons.add_circle_outline)),
            ]),
          ]),
        ),
      ],
    );
  }

  // ---------- Species ----------

  Widget _speciesStep() {
    final sp = sheet.species;
    final label = c.rules == '2024' ? 'species' : 'race';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Choose your $label',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('Your $label is what your hero is. Each one gives you traits like darkvision or resistances.'),
            _tiles<Species>(
              items: content.species,
              selectedId: c.speciesId,
              id: (s) => s.id,
              title: (s) => s.name,
              source: (s) => s.source,
              subtitle: (s) {
                final b = s.abilityBonus.entries.map((e) => '${e.key.toUpperCase()} +${e.value}').join(', ');
                return 'Speed ${s.speed} ft · ${s.size}${b.isEmpty ? '' : ' · $b'}';
              },
              width: 200,
              onPick: (s) {
                c.speciesId = s.id;
                c.subraceId = s.subraces.length == 1 ? s.subraces.first.id : null;
                c.speciesSkills = [];
                c.speciesAbilityPicks = [];
                c.originFeatId = null;
              },
            ),
          ]),
        ),
        if (sp != null) ...[
          if (sp.subraces.isNotEmpty)
            GamePanel(
              title: c.rules == '2024' ? 'Lineage / legacy' : 'Subrace',
              child: _tiles<Subrace>(
                items: sp.subraces,
                selectedId: c.subraceId,
                id: (s) => s.id,
                source: (s) => s.source,
                title: (s) => s.name.replaceAll(RegExp(r'^[^:]+: '), ''),
                subtitle: (s) => s.traits.map((t) => t.name).join(', '),
                width: 220,
                onPick: (s) => c.subraceId = s.id,
              ),
            ),
          if (sp.abilityChoiceCount > 0)
            GamePanel(
              title: 'Pick ${sp.abilityChoiceCount} abilities to raise by 1',
              child: _multiPick(
                options: sp.abilityChoiceFrom,
                picked: c.speciesAbilityPicks,
                limit: sp.abilityChoiceCount,
                label: (a) => abilityNames[a] ?? a,
              ),
            ),
          if (sp.skillChoices > 0)
            GamePanel(
              title: 'Pick ${sp.skillChoices} skill${sp.skillChoices > 1 ? 's' : ''}',
              child: _multiPick(
                options: skills.keys.toList(),
                picked: c.speciesSkills,
                limit: sp.skillChoices,
                label: skillName,
              ),
            ),
          if (sp.originFeat)
            GamePanel(
              title: c.rules == '2024' ? 'Versatile: pick an Origin feat' : 'Pick a feat',
              child: _tiles<Feat>(
                items: c.rules == '2024' ? content.featsOf('origin') : content.feats,
                searchKey: 'origin-feat',
                selectedId: c.originFeatId,
                id: (f) => f.id,
                title: (f) => f.name,
                source: (f) => f.source,
                subtitle: (f) => _short(f.text),
                onPick: (f) => c.originFeatId = f.id,
              ),
            ),
          GamePanel(
            title: '${sp.name} traits',
            child: _traitList([...sp.traits, ...?sheet.subrace?.traits]),
          ),
        ],
      ],
    );
  }

  // ---------- Class ----------

  Widget _classStep() {
    final cls = sheet.charClass;
    final s = sheet;
    final bgSkills = s.background?.skills.toSet() ?? <String>{};
    final expertiseNeeded =
        s.parts.fold<int>(0, (a, x) => a + x.cls.expertiseLevels.where((l) => l <= x.level).length * 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Choose your class',
          child: _tiles<CharClass>(
            items: content.classes,
            selectedId: c.classId,
            id: (k) => k.id,
            title: (k) => k.name,
            source: (k) => k.source,
            subtitle: (k) => 'Hit die d${k.hitDie} · Saves ${k.saves.map((e) => e.toUpperCase()).join('/')}'
                '${k.spellAbility != null ? ' · Spells (${k.spellAbility!.toUpperCase()})' : ''}',
            width: 200,
            onPick: (k) {
              c.classId = k.id;
              c.subclassId = k.subclasses.isEmpty ? null : k.subclasses.first.id;
              c.classSkills = [];
              c.fightingStyleId = null;
              c.expertise = [];
              c.cantrips = [];
              c.spells = [];
              c.masteries = [];
              c.choices.removeWhere((k, _) => !c.extraClasses.any((e) => k.startsWith('${e.classId}:')));
              c.extraClasses.removeWhere((e) => e.classId == k.id);
            },
          ),
        ),
        if (cls != null) ...[
          if (s.hasSubclass && cls.subclasses.isNotEmpty)
            GamePanel(
              title: 'Subclass',
              child: _tiles<Subclass>(
                items: cls.subclasses,
                selectedId: s.subclass?.id,
                id: (x) => x.id,
                title: (x) => x.name,
                source: (x) => x.source,
                subtitle: (x) => _short(x.text),
                width: 400,
                onPick: (x) => c.subclassId = x.id,
              ),
            ),
          GamePanel(
            title: 'Class skills: pick ${cls.skillCount}',
            child: _multiPick(
              options: cls.skillOptions,
              picked: c.classSkills,
              limit: cls.skillCount,
              label: skillName,
              locked: bgSkills,
              lockedNote: '(background)',
            ),
          ),
          _multiclassPanel(),
          if (s.fightingStyleOptions.isNotEmpty)
            GamePanel(
              title: 'Fighting style',
              child: _tiles<StyleOption>(
                items: s.fightingStyleOptions,
                selectedId: c.fightingStyleId,
                id: (f) => f.id,
                title: (f) => f.name,
                subtitle: (f) => _short(f.text),
                onPick: (f) => c.fightingStyleId = f.id,
              ),
            ),
          if (expertiseNeeded > 0)
            GamePanel(
              title: 'Expertise: pick $expertiseNeeded',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _help('Double your proficiency bonus on these skills. Pick from skills you are proficient in.'),
                _multiPick(
                  options: s.skillProfs.toList()..sort(),
                  picked: c.expertise,
                  limit: expertiseNeeded,
                  label: skillName,
                ),
              ]),
            ),
          if (s.masteryCount > 0)
            GamePanel(
              title: 'Weapon mastery: pick ${s.masteryCount}',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _help('You get the mastery effect of these weapons when you attack with them.'),
                _multiPick(
                  options: content.weapons.where((w) => w.mastery != null).map((w) => w.id).toList(),
                  picked: c.masteries,
                  limit: s.masteryCount,
                  label: (id) {
                    final w = content.weaponById(id)!;
                    return '${w.name} (${w.mastery})';
                  },
                ),
              ]),
            ),
          for (final slot in s.choiceSlots) _choicePanel(slot),
          GamePanel(
            title: s.multiclassed ? 'Class features (${s.classLabel})' : '${cls.name} features to level ${c.level}',
            child: _traitList(s.classFeatures, showLevel: true),
          ),
        ],
      ],
    );
  }

  // ---------- Multiclassing ----------

  Widget _multiclassPanel() {
    final s = sheet;
    final cls = s.charClass!;
    final others = content.classes.where((k) => k.id != cls.id && !c.extraClasses.any((e) => e.classId == k.id)).toList();
    final free = c.level - 1 - s.extraLevels;
    return GamePanel(
      title: 'Multiclassing',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _help(c.extraClasses.isEmpty
            ? 'Optional. Put some of your ${c.level} levels into another class. '
                'Most heroes stay in one class, so skip this if you\'re not sure.'
            : '${cls.name} ${s.primaryLevel}, plus the classes below. Your total level is ${c.level} (set it on Basics).'),
        for (final e in c.extraClasses) _extraClassRow(e),
        const SizedBox(height: 8),
        if (others.isNotEmpty)
          OutlinedButton.icon(
            onPressed: free < 1
                ? null
                : () async {
                    final pick = await showDialog<CharClass>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: const Text('ADD A CLASS'),
                        children: [
                          for (final k in others)
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(ctx, k),
                              child: Text('${k.name}  ·  needs ${s.multiclassNeedsText(k)}'
                                  '${s.meetsMulticlass(k) ? '' : '  (your scores are too low)'}'),
                            ),
                        ],
                      ),
                    );
                    if (pick == null) return;
                    setState(() => c.extraClasses.add(ExtraClass(
                          classId: pick.id,
                          subclassId: pick.subclasses.isEmpty ? null : pick.subclasses.first.id,
                        )));
                  },
            icon: const Icon(Icons.add),
            label: Text(free < 1 ? 'RAISE YOUR LEVEL TO ADD A CLASS' : 'ADD ANOTHER CLASS'),
          ),
        for (final w in s.warnings)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(w, style: const TextStyle(color: RK.red)),
          ),
      ]),
    );
  }

  Widget _extraClassRow(ExtraClass e) {
    final s = sheet;
    final k = content.classById(e.classId);
    if (k == null) return const SizedBox();
    final part = s.parts.where((p) => p.extra == e).firstOrNull;
    final canRaise = s.primaryLevel > 1;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: RK.grey.withValues(alpha: 0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(k.name, style: Theme.of(context).textTheme.titleMedium)),
          IconButton(
            onPressed: e.level > 1 ? () => setState(() => e.level--) : null,
            icon: const Icon(Icons.remove),
          ),
          Text('Level ${e.level}'),
          IconButton(
            onPressed: canRaise ? () => setState(() => e.level++) : null,
            icon: const Icon(Icons.add),
          ),
          TextButton(
            onPressed: () => setState(() {
              c.extraClasses.remove(e);
              c.choices.removeWhere((key, _) => key.startsWith('${k.id}:'));
              c.asi.removeWhere((key, _) => key.startsWith('${k.id}:'));
            }),
            child: const Text('REMOVE'),
          ),
        ]),
        Text('You get: ${k.multiclassProficiencies.isEmpty ? 'no extra proficiencies' : k.multiclassProficiencies.join(', ')}'
            '${k.multiclassSkills > 0 ? ', ${k.multiclassSkills} skill' : ''}. Hit die d${k.hitDie}.',
            style: const TextStyle(color: RK.grey, fontSize: 12)),
        if (k.multiclassSkills > 0) ...[
          const SizedBox(height: 6),
          _multiPick(
            options: k.skillOptions.isEmpty ? skills.keys.toList() : k.skillOptions,
            picked: e.skills,
            limit: k.multiclassSkills,
            label: skillName,
            locked: s.skillProfs.difference(e.skills.toSet()),
            lockedNote: '(have it)',
          ),
        ],
        if (part != null && part.hasSubclass && k.subclasses.isNotEmpty) ...[
          const SizedBox(height: 8),
          DropdownButton<String>(
            value: part.subclass?.id,
            items: [for (final x in k.subclasses) DropdownMenuItem(value: x.id, child: Text(x.name))],
            onChanged: (v) => setState(() => e.subclassId = v),
          ),
        ],
      ]),
    );
  }

  // ---------- Feature picks (invocations, metamagic...) ----------

  Widget _choicePanel(ChoiceSlot slot) {
    final picks = c.choices.putIfAbsent(slot.key, () => []);
    if (slot.group.freeText) {
      return GamePanel(
        title: '${slot.label}: ${slot.allowed}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _help('Pick ${slot.allowed} from the ${slot.part.cls.name} section of the rules and write them here, one per line. '
              'Imported content packs can give you a list to pick from.'),
          TextFormField(
            initialValue: picks.join('\n'),
            maxLines: 4,
            minLines: 2,
            onChanged: (v) {
              picks
                ..clear()
                ..addAll(v.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty));
            },
          ),
        ]),
      );
    }
    final opts = slot.available;
    // Drop picks that are no longer allowed (e.g. after lowering the level).
    picks.removeWhere((id) => !opts.any((o) => o.id == id));
    return GamePanel(
      title: '${slot.label}: pick ${slot.allowed}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${picks.length} of ${slot.allowed} picked',
            style: TextStyle(color: picks.length == slot.allowed ? RK.white : RK.red)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opts)
            Tooltip(
              message: _short(o.text, 400),
              waitDuration: const Duration(milliseconds: 300),
              child: FilterChip(
                label: Text(o.name),
                selected: picks.contains(o.id),
                onSelected: (on) => setState(() {
                  if (on && slot.allowed == 1) {
                    picks
                      ..clear()
                      ..add(o.id);
                  } else if (on && picks.length < slot.allowed) {
                    picks.add(o.id);
                  } else if (!on) {
                    picks.remove(o.id);
                  }
                }),
              ),
            ),
        ]),
        if (slot.group.options.length > opts.length)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${slot.group.options.length - opts.length} more open up at higher ${slot.part.cls.name} levels.',
                style: const TextStyle(color: RK.grey, fontSize: 12)),
          ),
      ]),
    );
  }

  // ---------- Background ----------

  Widget _backgroundStep() {
    final bg = sheet.background;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Choose your background',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help(content.packNames.isEmpty
                ? 'What your hero did before adventuring. The free rules include '
                    '${content.backgrounds.map((b) => b.name).join(', ')}. Add more with Content on the main menu.'
                : 'What your hero did before adventuring.'),
            _tiles<Background>(
              items: content.backgrounds,
              selectedId: c.backgroundId,
              id: (b) => b.id,
              title: (b) => b.name,
              source: (b) => b.source,
              subtitle: (b) => 'Skills: ${b.skills.map(skillName).join(', ')}',
              onPick: (b) {
                c.backgroundId = b.id;
                c.backgroundBonus = {};
                c.classSkills.removeWhere((s) => b.skills.contains(s));
              },
            ),
          ]),
        ),
        if (bg != null)
          GamePanel(
            title: '${bg.name} gives you',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Skills: ${bg.skills.map(skillName).join(', ')}'),
              if (bg.tools.isNotEmpty) Text('Tools: ${bg.tools.join(', ')}'),
              if (bg.languages.isNotEmpty) Text('Languages: ${bg.languages}'),
              if (bg.feat != null && content.featById(bg.feat) != null)
                Text('Feat: ${content.featById(bg.feat)!.name}${bg.featNote != null ? ' (${bg.featNote})' : ''}'),
              if (bg.feature != null) ...[const SizedBox(height: 8), _traitList([bg.feature!])],
              if (bg.abilityOptions.isNotEmpty) _backgroundBonusPicker(bg),
            ]),
          ),
      ],
    );
  }

  Widget _backgroundBonusPicker(Background bg) {
    final twoOne = c.backgroundBonus.isEmpty || c.backgroundBonus.values.contains(2);
    String? plusTwo;
    String? plusOne;
    c.backgroundBonus.forEach((k, v) {
      if (v == 2) plusTwo = k;
      if (v == 1) plusOne = k;
    });
    final opts = bg.abilityOptions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        _help('Your background raises your ability scores: +2 to one and +1 to another, or +1 to all three.'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('+2 AND +1')),
            ButtonSegment(value: false, label: Text('+1 TO ALL THREE')),
          ],
          selected: {twoOne},
          onSelectionChanged: (s) => setState(() {
            c.backgroundBonus = s.first ? {opts[0]: 2, opts[1]: 1} : {for (final a in opts) a: 1};
          }),
        ),
        const SizedBox(height: 12),
        if (twoOne)
          Wrap(spacing: 24, children: [
            DropdownButton<String>(
              hint: const Text('+2 to...'),
              value: plusTwo,
              items: [for (final a in opts) DropdownMenuItem(value: a, child: Text('+2 ${abilityNames[a]}'))],
              onChanged: (v) => setState(() {
                if (v == null) return;
                final one = plusOne == v ? opts.firstWhere((a) => a != v) : plusOne;
                c.backgroundBonus = {v: 2, if (one != null) one: 1};
              }),
            ),
            DropdownButton<String>(
              hint: const Text('+1 to...'),
              value: plusOne,
              items: [
                for (final a in opts)
                  if (a != plusTwo) DropdownMenuItem(value: a, child: Text('+1 ${abilityNames[a]}')),
              ],
              onChanged: (v) => setState(() {
                if (v == null) return;
                c.backgroundBonus = {if (plusTwo != null) plusTwo!: 2, v: 1};
              }),
            ),
          ])
        else
          Text(opts.map((a) => '+1 ${abilityNames[a]}').join(', ')),
      ],
    );
  }

  // ---------- Abilities ----------

  int get _pointsSpent =>
      abilityKeys.fold(0, (sum, a) => sum + (_pointCost[c.baseScores[a] ?? 8] ?? 0));

  void _applyStandardArray() {
    c.abilityMethod = 'standard';
    c.baseScores = {for (var i = 0; i < abilityKeys.length; i++) abilityKeys[i]: _standardArray[i]};
  }

  Widget _abilityStep() {
    final s = sheet;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Ability scores',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'standard', label: Text('STANDARD ARRAY')),
                ButtonSegment(value: 'pointbuy', label: Text('POINT BUY')),
                ButtonSegment(value: 'manual', label: Text('ROLL / TYPE')),
              ],
              selected: {c.abilityMethod},
              onSelectionChanged: (sel) => setState(() {
                final m = sel.first;
                if (m == 'standard') _applyStandardArray();
                if (m == 'pointbuy') {
                  c.abilityMethod = 'pointbuy';
                  c.baseScores = {for (final a in abilityKeys) a: 8};
                }
                if (m == 'manual') c.abilityMethod = 'manual';
              }),
            ),
            const SizedBox(height: 10),
            if (c.abilityMethod == 'standard')
              _help('Assign 15, 14, 13, 12, 10 and 8. Picking a number swaps it with the ability that had it.'),
            if (c.abilityMethod == 'pointbuy')
              _help('Spend $_pointBudget points; scores go from 8 to 15. Points left: ${_pointBudget - _pointsSpent}'),
            if (c.abilityMethod == 'manual')
              _help('Type your scores, or click the die to roll 4d6 and drop the lowest.'),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final a in abilityKeys)
                  Container(
                    width: 136,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: RK.coal,
                      border: Border.all(color: RK.line),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(children: [
                      Text(abilityNames[a]!.toUpperCase(),
                          style: const TextStyle(fontFamily: titleFont, fontSize: 11, color: RK.grey)),
                      Text('${s.score(a)}', style: theme.textTheme.headlineMedium),
                      Text(signed(s.mod(a)),
                          style: const TextStyle(color: RK.red, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      _scoreEditor(a),
                      Text(_bonusText(a), style: const TextStyle(fontSize: 11, color: RK.grey)),
                    ]),
                  ),
              ],
            ),
          ]),
        ),
        for (final (k, label) in s.asiKeys) _asiPanel(k, label),
      ],
    );
  }

  String _bonusText(String a) {
    final s = sheet;
    final total = s.score(a) - (c.baseScores[a] ?? 10);
    return total == 0 ? 'base ${c.baseScores[a]}' : 'base ${c.baseScores[a]} ${signed(total)}';
  }

  Widget _scoreEditor(String a) {
    final value = c.baseScores[a] ?? 8;
    switch (c.abilityMethod) {
      case 'standard':
        return DropdownButton<int>(
          value: _standardArray.contains(value) ? value : null,
          isDense: true,
          items: [for (final v in _standardArray) DropdownMenuItem(value: v, child: Text('$v'))],
          onChanged: (v) => setState(() {
            if (v == null) return;
            final other = abilityKeys.firstWhere((k) => c.baseScores[k] == v, orElse: () => a);
            c.baseScores[other] = value;
            c.baseScores[a] = v;
          }),
        );
      case 'pointbuy':
        final next = _pointCost[value + 1];
        final canUp =
            value < 15 && next != null && _pointsSpent - (_pointCost[value] ?? 0) + next <= _pointBudget;
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove),
              onPressed: value > 8 ? () => setState(() => c.baseScores[a] = value - 1) : null),
          Text('$value'),
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add),
              onPressed: canUp ? () => setState(() => c.baseScores[a] = value + 1) : null),
        ]);
      default:
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
            width: 56,
            child: TextFormField(
              key: ValueKey('$a-$value'),
              initialValue: '$value',
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(isDense: true),
              onChanged: (t) {
                final v = int.tryParse(t);
                if (v != null && v >= 1 && v <= 20) setState(() => c.baseScores[a] = v);
              },
            ),
          ),
          IconButton(
            tooltip: 'Roll 4d6, drop the lowest',
            icon: const Icon(Icons.casino, color: RK.red),
            onPressed: () => setState(() {
              final rolls = [for (var i = 0; i < 4; i++) rollDie(6)]..sort();
              c.baseScores[a] = rolls.skip(1).fold(0, (x, y) => x + y);
            }),
          ),
        ]);
    }
  }

  Widget _asiPanel(String key, String label) {
    final choice = c.asi.putIfAbsent(key, () => AsiChoice());
    final keys = choice.bonus.entries.expand((e) => List.filled(e.value, e.key)).toList();
    final first = keys.isNotEmpty ? keys[0] : null;
    final second = keys.length > 1 ? keys[1] : null;
    final feats = content.feats.where((f) => f.category == 'general').toList();
    void setPair(String? a, String? b) {
      final m = <String, int>{};
      if (a != null) m[a] = (m[a] ?? 0) + 1;
      if (b != null) m[b] = (m[b] ?? 0) + 1;
      choice.bonus = m;
    }

    return GamePanel(
      title: '$label: Ability Score Improvement',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _help('Raise one ability by 2, or two abilities by 1 each (max 20). Or take a feat instead.'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'asi', label: Text('ABILITY SCORES')),
            ButtonSegment(value: 'feat', label: Text('FEAT')),
          ],
          selected: {choice.kind},
          onSelectionChanged: (s) => setState(() => choice.kind = s.first),
        ),
        const SizedBox(height: 10),
        if (choice.kind == 'asi')
          Wrap(spacing: 24, children: [
            DropdownButton<String>(
              hint: const Text('First +1'),
              value: first,
              items: [for (final a in abilityKeys) DropdownMenuItem(value: a, child: Text('+1 ${abilityNames[a]}'))],
              onChanged: (v) => setState(() => setPair(v, second)),
            ),
            DropdownButton<String>(
              hint: const Text('Second +1'),
              value: second,
              items: [for (final a in abilityKeys) DropdownMenuItem(value: a, child: Text('+1 ${abilityNames[a]}'))],
              onChanged: (v) => setState(() => setPair(first, v)),
            ),
          ])
        else
          _tiles<Feat>(
            items: feats,
            selectedId: choice.featId,
            id: (f) => f.id,
            title: (f) => f.name,
            source: (f) => f.source,
            subtitle: (f) => _short(f.text),
            onPick: (f) => choice.featId = f.id,
          ),
      ]),
    );
  }

  // ---------- Spells ----------

  Widget _spellStep() {
    final s = sheet;
    final cls = s.charClass!;
    final list = s.classSpellList;
    final cantripLimit = s.cantripsAllowed;
    final spellLimit = s.spellsAllowed;
    final maxLevel = s.maxSpellLevel;
    bool match(Spell sp) =>
        spellSearch.isEmpty || sp.name.toLowerCase().contains(spellSearch.toLowerCase());
    final cantrips = list.where((sp) => sp.level == 0 && match(sp)).toList();
    final levelled = list.where((sp) => sp.level > 0 && sp.level <= maxLevel && match(sp)).toList()
      ..sort((a, b) => a.level != b.level ? a.level.compareTo(b.level) : a.name.compareTo(b.name));
    if (maxLevel == 0 && cantripLimit == 0) {
      return GamePanel(
        title: 'Spells',
        child: Text('${cls.name}s start casting spells at level ${cls.spellStartLevel ?? 2}. '
            'Come back here when you level up.'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Spellcasting',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final p in s.casterParts)
              Text('${s.casterParts.length > 1 ? '${p.cls.name}: ' : ''}Spellcasting ability: ${abilityNames[p.spellAbility]} · '
                  'Save DC ${8 + s.profBonus + s.mod(p.spellAbility!)} · Spell attack ${signed(s.profBonus + s.mod(p.spellAbility!))}'),
            if (s.casterParts.any((p) => p.castingSubclass?.castingSchools.isNotEmpty ?? false))
              _help(s.casterParts
                  .where((p) => p.castingSubclass?.castingSchools.isNotEmpty ?? false)
                  .map((p) => '${p.castingSubclass!.name} spells must be ${p.castingSubclass!.castingSchools.join(' or ')}, '
                      'except ${p.castingSubclass!.anySchoolByLevel[p.level] ?? 0} from any school.')
                  .join(' ')),
            if (s.grantedSpells.isNotEmpty)
              _help('Always prepared (free): ${s.grantedSpells.where((g) => g.prepared).map((g) => g.spell.name).join(', ')}'
                  '${s.grantedSpells.any((g) => !g.prepared) ? '. Added to your list: ${s.grantedSpells.where((g) => !g.prepared).map((g) => g.spell.name).join(', ')}' : ''}.'),
            Text('Spell slots: ${[for (var i = 0; i < s.spellSlots.length; i++) if (s.spellSlots[i] > 0) 'L${i + 1}×${s.spellSlots[i]}'].join('  ')}'),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search spells'),
              onChanged: (v) => setState(() => spellSearch = v),
            ),
          ]),
        ),
        if (cantripLimit > 0)
          GamePanel(
            title: 'Cantrips: ${c.cantrips.length} of $cantripLimit',
            child: _spellPicker(cantrips, c.cantrips, cantripLimit),
          ),
        if (s.usesSpellbook && maxLevel > 0) ...[
          GamePanel(
            title: 'Spellbook: ${s.spellbookSpells.length} spells',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _help('Wizards copy spells into a spellbook: ${s.spellbookFree} free by now (6 at level 1, 2 more each level), '
                  'plus any you copy from scrolls and other books. Each day you prepare some of them.'),
              _spellPicker(levelled.where((sp) => sp.classes.contains('wizard')).toList(), c.spellbook, 999),
            ]),
          ),
          GamePanel(
            title: 'Prepared today: ${c.spells.length} of $spellLimit',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _help('Pick from your spellbook (and your other class lists if you multiclass). '
                  'You can change these after a long rest on the dashboard.'),
              _spellPicker(
                  levelled.where((sp) => c.spellbook.contains(sp.id) || !sp.classes.contains('wizard') ||
                      c.spells.contains(sp.id)).toList(),
                  c.spells,
                  spellLimit),
            ]),
          ),
        ] else if (spellLimit > 0 && maxLevel > 0)
          GamePanel(
            title: '${s.spellListLabel}: ${c.spells.length} of $spellLimit',
            child: _spellPicker(levelled, c.spells, spellLimit),
          ),
      ],
    );
  }

  Widget _spellPicker(List<Spell> spells, List<String> picked, int limit) {
    return Column(
      children: [
        for (final sp in spells)
          CheckboxListTile(
            dense: true,
            value: picked.contains(sp.id),
            activeColor: RK.red,
            title: Text('${sp.name}  ·  ${sp.levelLabel}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${sp.school} · ${sp.castingTime} · ${sp.range}${sp.concentration ? ' · Concentration' : ''}\n${_short(sp.text, 140)}',
                style: const TextStyle(color: RK.grey)),
            onChanged: (on) => setState(() {
              if (on == true && picked.length < limit) picked.add(sp.id);
              if (on == false) picked.remove(sp.id);
            }),
          ),
      ],
    );
  }

  // ---------- Equipment ----------

  Widget _equipmentStep() {
    final s = sheet;
    final simple = content.weapons.where((w) => w.category == 'simple').toList();
    final martial = content.weapons.where((w) => w.category == 'martial').toList();
    Widget weaponChips(List<Weapon> list) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in list)
              FilterChip(
                label: Text('${w.name} ${w.damage}${w.versatile != null ? '/${w.versatile}' : ''}'),
                selected: c.weaponIds.contains(w.id),
                onSelected: (on) => setState(() {
                  if (on) {
                    c.weaponIds.add(w.id);
                  } else {
                    c.weaponIds.remove(w.id);
                  }
                }),
              ),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Armor (AC ${s.armorClass})',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('Your class can wear: ${s.armorProficiencies.isEmpty ? 'no armor' : s.armorProficiencies.map((a) => a.replaceAll('-', ' ')).join(', ')}. '
                'Heavier armor gives better AC but ignores some or all of your Dexterity.'),
            _tiles<Armor>(
              items: [noArmor, ...content.bodyArmor],
              selectedId: c.armorId,
              id: (a) => a.id,
              title: (a) => a.name,
              source: (a) => a.source,
              subtitle: (a) {
                final dex = a.dexMax == 0 ? '' : (a.dexMax >= 99 ? ' + Dex' : ' + Dex (max ${a.dexMax})');
                return '${a.type} · AC ${a.ac}$dex${a.strReq > 0 ? ' · Str ${a.strReq}' : ''}';
              },
              width: 190,
              onPick: (a) => c.armorId = a.id,
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              title: const Text('Shield (+2 AC)'),
              activeColor: RK.red,
              value: c.shield,
              onChanged: (v) => setState(() => c.shield = v ?? false),
            ),
            Text('AC ${s.armorClass} - ${s.acNote}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
        GamePanel(
          title: 'Weapons',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('Each weapon gets its own guided attack card on your dashboard.'),
            const Text('Simple', style: TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            weaponChips(simple),
            const SizedBox(height: 12),
            const Text('Martial', style: TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            weaponChips(martial),
          ]),
        ),
        GamePanel(
          title: 'Gold and gear',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 200,
              child: TextFormField(
                initialValue: '${c.gold}',
                decoration: const InputDecoration(labelText: 'Gold pieces'),
                keyboardType: TextInputType.number,
                onChanged: (v) => c.gold = int.tryParse(v) ?? c.gold,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: c.inventory,
              maxLines: 5,
              decoration: const InputDecoration(
                  labelText: 'Other gear', hintText: 'Explorer\'s pack, rope, torches, holy symbol...'),
              onChanged: (v) => c.inventory = v,
            ),
          ]),
        ),
      ],
    );
  }

  // ---------- Details ----------

  static const _alignments = [
    'Lawful Good', 'Neutral Good', 'Chaotic Good',
    'Lawful Neutral', 'Neutral', 'Chaotic Neutral',
    'Lawful Evil', 'Neutral Evil', 'Chaotic Evil',
  ];

  Widget _detailField(String key, String label, {double width = 200, int lines = 1, String hint = ''}) {
    return SizedBox(
      width: width,
      child: TextFormField(
        key: ValueKey('detail-$key-$_detailsVersion'),
        initialValue: c.detail(key),
        maxLines: lines,
        minLines: lines > 1 ? 2 : 1,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onChanged: (v) => c.details[key] = v,
      ),
    );
  }

  /// Personality, ideal, bond or flaw with roll/choose buttons from the background's table.
  Widget _tableField(String key, String label, String table, int count) {
    final options = sheet.background?.tables[table] ?? const <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _detailField(key, label, width: double.infinity, lines: 3)),
        if (options.isNotEmpty) ...[
          const SizedBox(width: 8),
          Column(children: [
            IconButton(
              tooltip: 'Roll on the ${sheet.background!.name} table',
              icon: const Icon(Icons.casino, color: RK.red),
              onPressed: () {
                final picks = List.of(options)..shuffle(Random());
                setState(() {
                  c.details[key] = picks.take(count).join('\n');
                  _detailsVersion++;
                });
              },
            ),
            IconButton(
              tooltip: 'Choose from the ${sheet.background!.name} table',
              icon: const Icon(Icons.list),
              onPressed: () async {
                final pick = await showDialog<String>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: Text(label.toUpperCase()),
                    children: [
                      for (final o in options)
                        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, o), child: Text(o)),
                    ],
                  ),
                );
                if (pick == null) return;
                setState(() {
                  final now = c.detail(key).trim();
                  c.details[key] = count > 1 && now.isNotEmpty ? '$now\n$pick' : pick;
                  _detailsVersion++;
                });
              },
            ),
          ]),
        ],
      ]),
      const SizedBox(height: 10),
    ]);
  }

  Widget _detailsStep() {
    final bg = sheet.background;
    final hasTables = bg != null && bg.tables.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GamePanel(
          title: 'Who are they?',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _help('All optional. These print on the character sheet.'),
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<String>(
                value: _alignments.contains(c.detail('alignment')) ? c.detail('alignment') : null,
                decoration: const InputDecoration(labelText: 'Alignment'),
                items: [for (final a in _alignments) DropdownMenuItem(value: a, child: Text(a))],
                onChanged: (v) => setState(() => c.details['alignment'] = v ?? ''),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              _detailField('age', 'Age', width: 120),
              _detailField('height', 'Height', width: 120),
              _detailField('weight', 'Weight', width: 120),
              _detailField('eyes', 'Eyes', width: 140),
              _detailField('skin', 'Skin', width: 140),
              _detailField('hair', 'Hair', width: 140),
            ]),
          ]),
        ),
        GamePanel(
          title: 'Personality',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _help(hasTables
                ? 'Roll the dice for a random pick from the ${bg?.name} tables, or use the list to choose one.'
                : 'Write a line or two for each. Backgrounds with personality tables give you dice to roll them.'),
            _tableField('personality', 'Personality traits', 'Personality Trait', 2),
            _tableField('ideals', 'Ideals', 'Ideal', 1),
            _tableField('bonds', 'Bonds', 'Bond', 1),
            _tableField('flaws', 'Flaws', 'Flaw', 1),
          ]),
        ),
        GamePanel(
          title: 'Story',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _detailField('appearance', 'Appearance', width: double.infinity, lines: 3),
            const SizedBox(height: 10),
            _detailField('allies', 'Allies and organizations', width: double.infinity, lines: 3),
            const SizedBox(height: 10),
            _detailField('treasure', 'Treasure', width: double.infinity, lines: 2),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: TextFormField(
                initialValue: c.notes,
                maxLines: 6,
                minLines: 3,
                decoration: const InputDecoration(labelText: 'Backstory'),
                onChanged: (v) => c.notes = v,
              ),
            ),
          ]),
        ),
      ],
    );
  }

  // ---------- Review ----------

  Widget _reviewStep() {
    c.name = nameCtrl.text.trim();
    final s = sheet;
    final problems = s.problems;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problems.isNotEmpty)
          GamePanel(
            title: 'Before you can save',
            highlight: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final p in problems) Text('•  $p', style: const TextStyle(color: Color(0xFFFF8A8A))),
            ]),
          ),
        GamePanel(
          highlight: problems.isEmpty,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name.isEmpty ? '(no name)' : c.name, style: theme.textTheme.headlineMedium),
            Text('Level ${c.level} ${s.speciesName} ${s.classLabel.isEmpty ? '?' : s.classLabel}'
                '${s.subclassLabel.isNotEmpty ? ' (${s.subclassLabel})' : ''} · ${s.background?.name ?? '?'} · ${c.rules} rules',
                style: const TextStyle(color: RK.grey)),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, children: [
              StatBadge(label: 'HP', value: '${s.maxHp}', accent: true),
              StatBadge(label: 'AC', value: '${s.armorClass}'),
              StatBadge(label: 'Speed', value: '${s.speed}'),
              StatBadge(label: 'Init', value: signed(s.initiative)),
              StatBadge(label: 'Prof', value: signed(s.profBonus)),
              for (final a in abilityKeys) StatBadge(label: a, value: '${s.score(a)}'),
            ]),
            const SizedBox(height: 16),
            Text('Skills: ${s.skillProfs.map(skillName).join(', ')}'),
            if (c.expertise.isNotEmpty) Text('Expertise: ${c.expertise.map(skillName).join(', ')}'),
            if (s.feats.isNotEmpty) Text('Feats: ${s.feats.map((f) => f.name).join(', ')}'),
            if (s.fightingStyleName != null) Text('Fighting style: ${s.fightingStyleName}'),
            if (c.cantrips.isNotEmpty || c.spells.isNotEmpty)
              Text('Spells: ${[...s.chosenCantrips, ...s.chosenSpells].map((x) => x.name).join(', ')}'),
            const SizedBox(height: 8),
            for (final atk in s.attacks)
              Text('${atk.weapon.name}: ${signed(atk.toHit)} to hit, ${atk.damageExpr()} ${atk.weapon.damageType}'),
          ]),
        ),
      ],
    );
  }
}
