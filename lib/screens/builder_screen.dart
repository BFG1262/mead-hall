import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../dice.dart';
import '../rules.dart';
import '../storage.dart';

const _standardArray = [15, 14, 13, 12, 10, 8];
const _pointCost = {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9};
const _pointBudget = 27;
const _maxLevel = 3;

/// Step-by-step character builder. Also used to edit and level up.
class BuilderScreen extends StatefulWidget {
  final Character? existing;
  const BuilderScreen({super.key, this.existing});

  @override
  State<BuilderScreen> createState() => _BuilderScreenState();
}

class _BuilderScreenState extends State<BuilderScreen> {
  late Character c;
  late int originalLevel;
  int step = 0;
  final nameCtrl = TextEditingController();
  Content get content => Content.instance;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      c = Character.fromJson(widget.existing!.toJson());
    } else {
      c = Character(
        armorId: 'chain-mail',
        shield: true,
        weaponIds: ['longsword', 'javelin'],
      );
      _applyStandardArray();
      _pickDefaultsForRules();
    }
    originalLevel = c.level;
    nameCtrl.text = c.name;
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    super.dispose();
  }

  Sheet get sheet => Sheet(c);

  void _pickDefaultsForRules() {
    final classes = content.classesFor(c.rules);
    c.classId = classes.isEmpty ? null : classes.first.id;
    final sp = content.speciesFor(c.rules);
    c.speciesId = sp.isEmpty ? null : sp.first.id;
    final cls = content.classById(c.classId);
    c.subclassId = (cls == null || cls.subclasses.isEmpty) ? null : cls.subclasses.first.id;
  }

  void _changeRules(String rules) {
    if (rules == c.rules) return;
    setState(() {
      c.rules = rules;
      c.backgroundId = null;
      c.backgroundBonus = {};
      c.fightingStyleId = null;
      c.originFeatId = null;
      c.masteries = [];
      c.speciesSkills = [];
      c.classSkills = [];
      _pickDefaultsForRules();
    });
  }

  void _applyStandardArray() {
    c.abilityMethod = 'standard';
    c.baseScores = {
      for (var i = 0; i < abilityKeys.length; i++) abilityKeys[i]: _standardArray[i],
    };
  }

  // ---------- Save ----------

  Future<void> _save() async {
    c.name = nameCtrl.text.trim();
    final problems = Sheet(c).problems;
    if (problems.isNotEmpty) {
      setState(() => step = 6);
      return;
    }
    if (c.level != originalLevel) c.hpCurrent = null; // heal to new max
    await Storage.save(c);
    if (mounted) Navigator.pop(context, c);
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New character' : 'Edit ${widget.existing!.name}'),
      ),
      body: Stepper(
        currentStep: step,
        onStepTapped: (i) => setState(() => step = i),
        onStepContinue: step < 6 ? () => setState(() => step++) : _save,
        onStepCancel: step > 0 ? () => setState(() => step--) : null,
        controlsBuilder: (context, details) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            children: [
              FilledButton(
                onPressed: details.onStepContinue,
                child: Text(step < 6 ? 'Next' : 'Save character'),
              ),
              const SizedBox(width: 8),
              if (step > 0)
                TextButton(onPressed: details.onStepCancel, child: const Text('Back')),
            ],
          ),
        ),
        steps: [
          Step(title: const Text('Basics'), content: _basicsStep(), isActive: step >= 0),
          Step(title: const Text('Species'), content: _speciesStep(), isActive: step >= 1),
          Step(title: const Text('Class'), content: _classStep(), isActive: step >= 2),
          Step(title: const Text('Background'), content: _backgroundStep(), isActive: step >= 3),
          Step(title: const Text('Ability scores'), content: _abilityStep(), isActive: step >= 4),
          Step(title: const Text('Equipment'), content: _equipmentStep(), isActive: step >= 5),
          Step(title: const Text('Review'), content: _reviewStep(), isActive: step >= 6),
        ],
      ),
    );
  }

  Widget _help(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _traitList(List<Trait> traits) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in traits)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${t.name}. ', style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: t.text),
              ])),
            ),
        ],
      );

  /// A list of choices where one can be picked.
  Widget _choiceList<T>({
    required List<T> items,
    required String? selectedId,
    required String Function(T) id,
    required String Function(T) title,
    String Function(T)? subtitle,
    required void Function(T) onPick,
  }) {
    return Column(
      children: [
        for (final item in items)
          Card(
            color: id(item) == selectedId
                ? Theme.of(context).colorScheme.primaryContainer
                : null,
            child: ListTile(
              leading: Icon(id(item) == selectedId
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked),
              title: Text(title(item)),
              subtitle: subtitle == null ? null : Text(subtitle(item)),
              onTap: () => setState(() => onPick(item)),
            ),
          ),
      ],
    );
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
        Text('${picked.length} of $limit picked'),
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

  // ---------- Step 1: Basics ----------

  Widget _basicsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Character name', border: OutlineInputBorder()),
          onChanged: (v) => c.name = v,
        ),
        _heading('Which rules?'),
        _help('2014 is the original 5th edition. 2024 is the revised edition. '
            'Use whichever your DM is running.'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '2014', label: Text('2014 rules')),
            ButtonSegment(value: '2024', label: Text('2024 rules')),
          ],
          selected: {c.rules},
          onSelectionChanged: (s) => _changeRules(s.first),
        ),
        _heading('Level'),
        _help('Start at level 1 unless your DM says otherwise. This version goes up to level $_maxLevel.'),
        DropdownButton<int>(
          value: c.level,
          items: [
            for (var l = 1; l <= _maxLevel; l++) DropdownMenuItem(value: l, child: Text('Level $l')),
          ],
          onChanged: (v) => setState(() => c.level = v ?? 1),
        ),
      ],
    );
  }

  // ---------- Step 2: Species ----------

  Widget _speciesStep() {
    final list = content.speciesFor(c.rules);
    final sp = sheet.species;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _help('Your species is what your character is. Each one gives you some traits.'),
        _choiceList<Species>(
          items: list,
          selectedId: c.speciesId,
          id: (s) => s.id,
          title: (s) => s.name,
          subtitle: (s) => 'Speed ${s.speed} ft · ${s.size}',
          onPick: (s) {
            c.speciesId = s.id;
            c.speciesSkills = [];
            c.originFeatId = null;
          },
        ),
        if (sp != null) ...[
          _heading('${sp.name} traits'),
          _traitList(sp.traits),
          if (sp.skillChoices > 0) ...[
            _heading('Skillful: pick ${sp.skillChoices} skill'),
            _multiPick(
              options: skills.keys.toList(),
              picked: c.speciesSkills,
              limit: sp.skillChoices,
              label: skillName,
            ),
          ],
          if (sp.originFeat) ...[
            _heading('Versatile: pick an Origin feat'),
            _choiceList<Feat>(
              items: content.originFeats(c.rules),
              selectedId: c.originFeatId,
              id: (f) => f.id,
              title: (f) => f.name,
              subtitle: (f) => f.text,
              onPick: (f) => c.originFeatId = f.id,
            ),
          ],
        ],
      ],
    );
  }

  // ---------- Step 3: Class ----------

  Widget _classStep() {
    final classes = content.classesFor(c.rules);
    final cls = sheet.charClass;
    final bgSkills = sheet.background?.skills.toSet() ?? <String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _help('Your class is how your character fights and what they are good at. '
            'The free rules in this version include the Fighter.'),
        _choiceList<CharClass>(
          items: classes,
          selectedId: c.classId,
          id: (k) => k.id,
          title: (k) => k.name,
          subtitle: (k) => 'Hit die d${k.hitDie} · ${k.armorProf} · ${k.weaponProf}',
          onPick: (k) {
            c.classId = k.id;
            c.subclassId = k.subclasses.isEmpty ? null : k.subclasses.first.id;
          },
        ),
        if (cls != null) ...[
          _heading('Class skills: pick ${cls.skillCount}'),
          _help('You add your proficiency bonus when you roll these skills.'),
          _multiPick(
            options: cls.skillOptions,
            picked: c.classSkills,
            limit: cls.skillCount,
            label: skillName,
            locked: bgSkills,
            lockedNote: '(from background)',
          ),
          _heading('Fighting Style'),
          _help('A permanent bonus to how you fight. Pick one that matches your weapons.'),
          _choiceList<Feat>(
            items: [
              for (final id in cls.fightingStyles)
                if (content.featById(id) != null) content.featById(id)!,
            ],
            selectedId: c.fightingStyleId,
            id: (f) => f.id,
            title: (f) => f.name,
            subtitle: (f) => f.text,
            onPick: (f) => c.fightingStyleId = f.id,
          ),
          if (cls.masteryCount > 0) ...[
            _heading('Weapon Mastery: pick ${cls.masteryCount} weapons'),
            _help('With these weapons you also get their mastery effect when you attack.'),
            _multiPick(
              options: content.weapons.map((w) => w.id).toList(),
              picked: c.masteries,
              limit: cls.masteryCount,
              label: (id) {
                final w = content.weaponById(id)!;
                return '${w.name} (${w.mastery})';
              },
            ),
          ],
          if (c.level >= cls.subclassLevel && cls.subclasses.isNotEmpty) ...[
            _heading('Subclass'),
            _choiceList<Subclass>(
              items: cls.subclasses,
              selectedId: c.subclassId,
              id: (s) => s.id,
              title: (s) => s.name,
              subtitle: (s) => s.features.map((f) => f.name).join(', '),
              onPick: (s) => c.subclassId = s.id,
            ),
          ],
          _heading('${cls.name} features up to level ${c.level}'),
          _traitList(sheet.classFeatures),
        ],
      ],
    );
  }

  // ---------- Step 4: Background ----------

  Widget _backgroundStep() {
    final list = content.backgroundsFor(c.rules);
    final bg = sheet.background;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _help('Your background is what your character did before adventuring.'),
        _choiceList<Background>(
          items: list,
          selectedId: c.backgroundId,
          id: (b) => b.id,
          title: (b) => b.name,
          subtitle: (b) => 'Skills: ${b.skills.map(skillName).join(', ')}',
          onPick: (b) {
            c.backgroundId = b.id;
            c.backgroundBonus = {};
            c.classSkills.removeWhere((s) => b.skills.contains(s));
          },
        ),
        if (bg != null) ...[
          _heading('${bg.name} gives you'),
          Text('Skills: ${bg.skills.map(skillName).join(', ')}'),
          if (bg.tools.isNotEmpty) Text('Tools: ${bg.tools.join(', ')}'),
          if (bg.languages.isNotEmpty) Text('Languages: ${bg.languages}'),
          if (bg.feat != null && content.featById(bg.feat) != null)
            Text('Feat: ${content.featById(bg.feat)!.name}. ${content.featById(bg.feat)!.text}'),
          if (bg.feature != null) ...[
            const SizedBox(height: 6),
            _traitList([bg.feature!]),
          ],
          if (bg.abilityOptions.isNotEmpty) _backgroundBonusPicker(bg),
        ],
      ],
    );
  }

  Widget _backgroundBonusPicker(Background bg) {
    final twoOne = c.backgroundBonus.values.contains(2);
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
        _heading('Ability bonuses'),
        _help('In the 2024 rules your background raises your ability scores. '
            'Pick +2 to one and +1 to another, or +1 to all three.'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('+2 and +1')),
            ButtonSegment(value: false, label: Text('+1 to all three')),
          ],
          selected: {twoOne || c.backgroundBonus.isEmpty},
          onSelectionChanged: (s) => setState(() {
            c.backgroundBonus = s.first
                ? {opts[0]: 2, opts[1]: 1}
                : {for (final a in opts) a: 1};
          }),
        ),
        const SizedBox(height: 12),
        if (twoOne || c.backgroundBonus.isEmpty)
          Wrap(
            spacing: 24,
            children: [
              DropdownButton<String>(
                hint: const Text('+2 to...'),
                value: plusTwo,
                items: [
                  for (final a in opts)
                    DropdownMenuItem(value: a, child: Text('+2 ${abilityNames[a]}')),
                ],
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
                    if (a != plusTwo)
                      DropdownMenuItem(value: a, child: Text('+1 ${abilityNames[a]}')),
                ],
                onChanged: (v) => setState(() {
                  if (v == null) return;
                  c.backgroundBonus = {if (plusTwo != null) plusTwo!: 2, v: 1};
                }),
              ),
            ],
          )
        else
          Text(opts.map((a) => '+1 ${abilityNames[a]}').join(', ')),
      ],
    );
  }

  // ---------- Step 5: Ability scores ----------

  int get _pointsSpent =>
      abilityKeys.fold(0, (sum, a) => sum + (_pointCost[c.baseScores[a] ?? 8] ?? 0));

  Widget _abilityStep() {
    final s = sheet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _help('Your six ability scores. Fighters usually want high Strength (or Dexterity for '
            'bows and finesse weapons) and good Constitution for hit points.'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'standard', label: Text('Standard array')),
            ButtonSegment(value: 'pointbuy', label: Text('Point buy')),
            ButtonSegment(value: 'manual', label: Text('Roll / type in')),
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
        const SizedBox(height: 8),
        if (c.abilityMethod == 'standard')
          _help('Assign 15, 14, 13, 12, 10 and 8. Picking a number swaps it with the ability that had it.'),
        if (c.abilityMethod == 'pointbuy')
          _help('Spend $_pointBudget points. Scores go from 8 to 15. '
              'Points left: ${_pointBudget - _pointsSpent}'),
        if (c.abilityMethod == 'manual')
          _help('Type your scores, or click the dice to roll 4d6 and drop the lowest die.'),
        const SizedBox(height: 8),
        for (final a in abilityKeys)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(width: 130, child: Text(abilityNames[a]!)),
                SizedBox(width: 200, child: _scoreEditor(a)),
                const SizedBox(width: 16),
                Text(_bonusText(a)),
                const SizedBox(width: 16),
                Text('= ${s.score(a)}  (${signed(s.mod(a))})',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
      ],
    );
  }

  String _bonusText(String a) {
    final sp = sheet.species?.abilityBonus[a] ?? 0;
    final bg = sheet.is2024 ? (c.backgroundBonus[a] ?? 0) : 0;
    final total = sp + bg;
    return total == 0 ? '' : '${signed(total)} ${sp != 0 ? 'species' : 'background'}';
  }

  Widget _scoreEditor(String a) {
    final value = c.baseScores[a] ?? 8;
    switch (c.abilityMethod) {
      case 'standard':
        return DropdownButton<int>(
          value: value,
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
        final canUp = value < 15 &&
            next != null &&
            _pointsSpent - (_pointCost[value] ?? 0) + next <= _pointBudget;
        return Row(
          children: [
            IconButton(
              icon: const Icon(Icons.remove),
              onPressed: value > 8 ? () => setState(() => c.baseScores[a] = value - 1) : null,
            ),
            Text('$value'),
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: canUp ? () => setState(() => c.baseScores[a] = value + 1) : null,
            ),
          ],
        );
      default:
        return Row(
          children: [
            SizedBox(
              width: 70,
              child: TextFormField(
                key: ValueKey('$a-$value'),
                initialValue: '$value',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(isDense: true),
                onChanged: (t) {
                  final v = int.tryParse(t);
                  if (v != null && v >= 1 && v <= 20) setState(() => c.baseScores[a] = v);
                },
              ),
            ),
            IconButton(
              tooltip: 'Roll 4d6, drop the lowest',
              icon: const Icon(Icons.casino),
              onPressed: () => setState(() {
                final rolls = [for (var i = 0; i < 4; i++) rollDie(6)]..sort();
                c.baseScores[a] = rolls.skip(1).fold(0, (x, y) => x + y);
              }),
            ),
          ],
        );
    }
  }

  // ---------- Step 6: Equipment ----------

  Widget _equipmentStep() {
    final s = sheet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('Armor'),
        _help('Heavier armor gives a better Armor Class (AC) but ignores some or all of your Dexterity.'),
        _choiceList<Armor>(
          items: content.armor,
          selectedId: c.armorId,
          id: (a) => a.id,
          title: (a) => a.name,
          subtitle: (a) {
            final dex = a.dexMax == 0
                ? ''
                : (a.dexMax >= 99 ? ' + Dex' : ' + Dex (max ${a.dexMax})');
            final str = a.strReq > 0 ? ' · needs Strength ${a.strReq}' : '';
            return 'AC ${a.ac}$dex$str';
          },
          onPick: (a) => c.armorId = a.id,
        ),
        CheckboxListTile(
          title: const Text('Shield (+2 AC)'),
          subtitle: const Text('Takes one hand, so no two-handed weapons while it\'s held.'),
          value: c.shield,
          onChanged: (v) => setState(() => c.shield = v ?? false),
        ),
        Text('Your AC: ${s.armorClass}', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (s.armor.strReq > s.score('str'))
          Text('Your Strength is below ${s.armor.strReq}, so this armor lowers your speed by 10 ft.',
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        _heading('Weapons'),
        _help('Each weapon you carry gets its own attack card on your dashboard.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in content.weapons)
              FilterChip(
                label: Text('${w.name} (${w.damage}${w.versatile != null ? '/${w.versatile}' : ''} ${w.damageType})'),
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
        ),
      ],
    );
  }

  // ---------- Step 7: Review ----------

  Widget _reviewStep() {
    c.name = nameCtrl.text.trim();
    final s = sheet;
    final problems = s.problems;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (problems.isNotEmpty) ...[
          Text('Before you can save:', style: TextStyle(color: theme.colorScheme.error)),
          for (final p in problems) Text('•  $p', style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 12),
        ],
        Text(c.name.isEmpty ? '(no name)' : c.name, style: theme.textTheme.headlineSmall),
        Text('${s.species?.name ?? '?'} ${s.charClass?.name ?? '?'} ${c.level}'
            '${s.subclass != null ? ' (${s.subclass!.name})' : ''} · ${s.background?.name ?? '?'} · ${c.rules} rules'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            for (final a in abilityKeys) Text('${a.toUpperCase()} ${s.score(a)} (${signed(s.mod(a))})'),
          ],
        ),
        const SizedBox(height: 8),
        Text('HP ${s.maxHp} · AC ${s.armorClass} · Speed ${s.speed} ft · '
            'Initiative ${signed(s.initiative)} · Proficiency ${signed(s.profBonus)}'),
        Text('Skills: ${s.skillProfs.map(skillName).join(', ')}'),
        Text('Feats: ${s.feats.map((f) => f.name).join(', ')}'),
        const SizedBox(height: 8),
        for (final atk in s.attacks)
          Text('${atk.weapon.name}: ${signed(atk.toHit)} to hit, ${atk.damageExpr()} ${atk.weapon.damageType}'),
      ],
    );
  }
}
