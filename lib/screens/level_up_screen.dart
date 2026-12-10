import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../dice.dart';
import '../rules.dart';
import '../storage.dart';
import '../theme.dart';
import '../widgets/game.dart';
import '../widgets/roll_dialog.dart';
import 'builder_screen.dart';
import 'dm/campaign.dart';

/// True when the hero has a level waiting (from the DM or from XP).
bool canLevelUp(Character c) =>
    c.level < 20 && (c.levelsPending > 0 || (c.xp > 0 && c.xp >= levelXp[c.level]));

/// Walks a player through gaining a level: which class, hit points, what's
/// new, and the choices to make.
class LevelUpScreen extends StatefulWidget {
  final Character character;
  const LevelUpScreen({super.key, required this.character});

  @override
  State<LevelUpScreen> createState() => _LevelUpScreenState();
}

class _LevelUpScreenState extends State<LevelUpScreen> {
  late Character before;

  /// '' for the first class, otherwise the class id that gets the level.
  String target = '';
  int? rolled;
  bool average = true;

  @override
  void initState() {
    super.initState();
    before = Character.fromJson(widget.character.toJson());
  }

  RuleSet get content => Content.of(before.rules);

  /// The hero after taking the level, with the current choices.
  Character get after {
    final c = Character.fromJson(before.toJson());
    c.level++;
    if (target.isNotEmpty && target != c.classId) {
      final e = c.extraClasses.where((x) => x.classId == target).firstOrNull;
      if (e != null) {
        e.level++;
      } else {
        final k = content.classById(target);
        c.extraClasses.add(ExtraClass(classId: target, subclassId: k?.subclasses.firstOrNull?.id));
      }
    }
    final die = _die;
    final avg = die ~/ 2 + 1;
    if (!average && rolled != null) c.hpAdjust += rolled! - avg;
    if (c.levelsPending > 0) c.levelsPending--;
    return c;
  }

  int get _die {
    final id = target.isEmpty ? before.classId : target;
    return content.classById(id)?.hitDie ?? 8;
  }

  Future<void> _roll() async {
    final r = await showRollDialog(context,
        label: '${before.name}: level ${before.level + 1} hit points', expr: DiceExpr.parse('1d$_die'), realDice: before.diceMode == 'real');
    if (r != null) {
      setState(() {
        rolled = r.total;
        average = false;
      });
    }
  }

  Future<void> _finish() async {
    final c = after;
    final gained = Sheet(c).maxHp - Sheet(before).maxHp;
    c.hpCurrent = (Sheet(before).hpCurrent + gained).clamp(1, Sheet(c).maxHp);
    c.slotsUsed = List.filled(9, 0);
    final problems = Sheet(c).problems;
    final b = Sheet(before);
    final needSpells = Sheet(c).cantripsAllowed > b.cantripsAllowed || Sheet(c).spellsAllowed > b.spellsAllowed;
    if (problems.isEmpty && !needSpells) {
      await Storage.save(c);
      if (mounted) Navigator.pop(context, c);
      return;
    }
    // Make the remaining choices in the builder, starting on the step that needs it.
    final step = problems.isEmpty
        ? 'Spells'
        : problems.any((p) => p.contains('Ability Score')) &&
                !problems.any((p) => p.contains('subclass') || p.contains('Pick') || p.contains('fighting'))
            ? 'Abilities'
            : 'Class';
    final saved = await Navigator.push<Character>(
        context, MaterialPageRoute(builder: (_) => BuilderScreen(existing: c, initialStep: step)));
    if (!mounted) return;
    if (saved != null) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final b = Sheet(before);
    final next = after;
    final a = Sheet(next);
    final oldNames = b.classFeatures.map((f) => f.name).toSet();
    final newFeatures = a.classFeatures.where((f) => !oldNames.contains(f.name)).toList();
    final others = content.classes.where((k) => k.id != before.classId && !before.extraClasses.any((e) => e.classId == k.id)).toList();
    final die = _die;
    final con = b.mod('con');
    final slotsText = [
      for (var i = 0; i < 9; i++)
        if (i < a.spellSlots.length && a.spellSlots[i] > (i < b.spellSlots.length ? b.spellSlots[i] : 0))
          'level ${i + 1}: ${i < b.spellSlots.length ? b.spellSlots[i] : 0} to ${a.spellSlots[i]}',
    ];
    final todo = a.problems;
    return GameScaffold(
      title: 'Level up ${before.name}',
      body: ListView(padding: const EdgeInsets.all(24), children: [
        GamePanel(
          highlight: true,
          child: Row(children: [
            Text('LEVEL ${before.level} to ${before.level + 1}',
                style: const TextStyle(fontFamily: titleFont, fontSize: 28, fontWeight: FontWeight.w700)),
            const Spacer(),
            if (before.xp > 0) Text('${before.xp} XP', style: const TextStyle(color: RK.grey)),
          ]),
        ),
        GamePanel(
          title: '1. Which class gets the level?',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RadioListTile<String>(
              value: '',
              groupValue: target,
              onChanged: (v) => setState(() => target = v ?? ''),
              title: Text('${b.charClass?.name ?? '?'} ${b.primaryLevel} to ${b.primaryLevel + 1}'),
            ),
            for (final e in before.extraClasses)
              RadioListTile<String>(
                value: e.classId,
                groupValue: target,
                onChanged: (v) => setState(() => target = v ?? ''),
                title: Text('${content.classById(e.classId)?.name ?? e.classId} ${e.level} to ${e.level + 1}'),
              ),
            if (others.isNotEmpty)
              Row(children: [
                const SizedBox(width: 16),
                const Text('Or start a new class: '),
                DropdownButton<String>(
                  value: others.any((k) => k.id == target) ? target : null,
                  hint: const Text('Multiclass'),
                  items: [
                    for (final k in others)
                      DropdownMenuItem(
                        value: k.id,
                        child: Text('${k.name} (needs ${b.multiclassNeedsText(k)})${b.meetsMulticlass(k) ? '' : '  - too low'}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => target = v ?? ''),
                ),
              ]),
          ]),
        ),
        GamePanel(
          title: '2. Hit points',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your hit die for this level is a d$die. You add your Constitution modifier (${signed(con)}).'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ChoiceChip(
                label: Text('Take the average: ${die ~/ 2 + 1} ${signed(con)}'),
                selected: average,
                onSelected: (_) => setState(() => average = true),
              ),
              FilledButton.icon(onPressed: _roll, icon: const Icon(Icons.casino), label: Text('ROLL 1d$die')),
              if (rolled != null)
                ChoiceChip(
                  label: Text('Use my roll: $rolled ${signed(con)}'),
                  selected: !average,
                  onSelected: (_) => setState(() => average = false),
                ),
            ]),
            const SizedBox(height: 8),
            Text('Max HP ${b.maxHp} to ${a.maxHp}', style: Theme.of(context).textTheme.titleMedium),
          ]),
        ),
        GamePanel(
          title: '3. What you get',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.profBonus > b.profBonus) Text('Proficiency bonus ${signed(b.profBonus)} to ${signed(a.profBonus)}'),
            if (slotsText.isNotEmpty) Text('Spell slots: ${slotsText.join(', ')}'),
            if (a.cantripsAllowed > b.cantripsAllowed) Text('Cantrips: ${b.cantripsAllowed} to ${a.cantripsAllowed}'),
            if (a.spellsAllowed > b.spellsAllowed) Text('${a.spellListLabel}: ${b.spellsAllowed} to ${a.spellsAllowed}'),
            if (a.usesSpellbook && a.spellbookFree > b.spellbookFree)
              Text('Spellbook: copy ${a.spellbookFree - b.spellbookFree} new wizard spells in for free'),
            if (a.attacksPerAction > b.attacksPerAction) Text('Attacks per Attack action: ${a.attacksPerAction}'),
            for (final e in a.resources.entries)
              if ((b.resources[e.key]?.max ?? 0) < e.value.max)
                Text('${e.key}: ${b.resources[e.key]?.max ?? 0} to ${e.value.max} per ${e.value.rest} rest'),
            const SizedBox(height: 8),
            if (newFeatures.isEmpty) const Text('No new class features at this level.', style: TextStyle(color: RK.grey)),
            for (final f in newFeatures)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  children: [Text(f.text.replaceAll('**', ''))],
                ),
              ),
          ]),
        ),
        GamePanel(
          title: '4. Choices to make',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (todo.isEmpty && a.cantripsAllowed <= b.cantripsAllowed && a.spellsAllowed <= b.spellsAllowed)
              const Text('Nothing to pick. You\'re ready.')
            else ...[
              for (final t in todo) Text('- $t'),
              if (a.cantripsAllowed > b.cantripsAllowed || a.spellsAllowed > b.spellsAllowed)
                const Text('- Pick your new spells on the Spells step.'),
              const SizedBox(height: 6),
              const Text('Press LEVEL UP and the builder opens on the step to finish these.', style: TextStyle(color: RK.grey)),
            ],
            if (a.warnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final w in a.warnings) Text(w, style: const TextStyle(color: RK.red)),
            ],
          ]),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _finish,
            icon: const Icon(Icons.trending_up),
            label: Text('LEVEL UP TO ${before.level + 1}'),
          ),
        ),
      ]),
    );
  }
}
