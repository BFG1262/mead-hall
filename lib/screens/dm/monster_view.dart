import 'package:flutter/material.dart';

import '../../content.dart';
import '../../dice.dart';
import '../../rules.dart';
import '../../theme.dart';
import '../../widgets/roll_dialog.dart';

/// A monster stat block with roll buttons for its attacks.
class MonsterView extends StatefulWidget {
  final Monster monster;
  final void Function(int count) onAdd;
  const MonsterView({super.key, required this.monster, required this.onAdd});

  @override
  State<MonsterView> createState() => _MonsterViewState();
}

class _MonsterViewState extends State<MonsterView> {
  int count = 1;

  Monster get m => widget.monster;

  void _roll(String label, String expr) {
    showRollDialog(context,
        label: '${m.name}: $label', expr: DiceExpr.parse(expr), realDice: false, allowAdvantage: true);
  }

  Widget _section(String title, List<MonsterAction> actions) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 12),
      Text(title.toUpperCase(),
          style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700, color: RK.red, letterSpacing: 1.5)),
      const Divider(color: RK.red),
      for (final a in actions)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: '${a.name}. ', style: const TextStyle(fontWeight: FontWeight.bold, fontStyle: FontStyle.italic)),
              TextSpan(text: a.text.replaceAll('**', '')),
            ])),
            if (a.toHit != null || a.damage.isNotEmpty)
              Wrap(spacing: 6, children: [
                if (a.toHit != null)
                  ActionChip(
                    avatar: const Icon(Icons.casino, size: 16),
                    label: Text('Hit ${signed(a.toHit!)}'),
                    onPressed: () => _roll('${a.name} attack', '1d20${signed(a.toHit!)}'),
                  ),
                for (final d in a.damage)
                  ActionChip(
                    avatar: const Icon(Icons.casino, size: 16),
                    label: Text(d),
                    onPressed: () => _roll('${a.name} damage', d.split(' ').first),
                  ),
              ]),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [RK.redDark, RK.panel]),
            borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: theme.textTheme.headlineSmall),
                Text('${m.size} ${m.type}, ${m.alignment}', style: const TextStyle(fontStyle: FontStyle.italic)),
              ]),
            ),
            IconButton(
                onPressed: count > 1 ? () => setState(() => count--) : null, icon: const Icon(Icons.remove)),
            Text('$count', style: theme.textTheme.titleLarge),
            IconButton(onPressed: () => setState(() => count++), icon: const Icon(Icons.add)),
            FilledButton(
              onPressed: () {
                widget.onAdd(count);
                Navigator.pop(context);
              },
              child: const Text('ADD TO ENCOUNTER'),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Armor Class ${m.ac}    Hit Points ${m.hp} (${m.hitDice})    Speed ${m.speed}'),
              const SizedBox(height: 8),
              Wrap(spacing: 16, children: [
                for (final a in abilityKeys)
                  InkWell(
                    onTap: () => _roll('${abilityNames[a]} check', '1d20${signed(abilityMod(m.scores[a] ?? 10))}'),
                    child: Column(children: [
                      Text(a.toUpperCase(), style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                      Text('${m.scores[a]} (${signed(abilityMod(m.scores[a] ?? 10))})'),
                    ]),
                  ),
              ]),
              const SizedBox(height: 8),
              if (m.saves.isNotEmpty) Text('Saving Throws ${m.saves}'),
              if (m.skills.isNotEmpty) Text('Skills ${m.skills}'),
              if (m.vulnerable.isNotEmpty) Text('Vulnerabilities ${m.vulnerable}'),
              if (m.resist.isNotEmpty) Text('Resistances ${m.resist}'),
              if (m.immune.isNotEmpty) Text('Immunities ${m.immune}'),
              if (m.conditionImmune.isNotEmpty) Text('Condition Immunities ${m.conditionImmune}'),
              if (m.senses.isNotEmpty) Text('Senses ${m.senses}'),
              if (m.languages.isNotEmpty) Text('Languages ${m.languages}'),
              Text('Challenge ${m.crLabel} (${m.xp} XP)'),
              _section('Traits', m.traits),
              _section('Actions', m.actions),
              _section('Bonus actions', m.bonusActions),
              _section('Reactions', m.reactions),
              _section('Legendary actions', m.legendary),
            ],
          ),
        ),
      ],
    );
  }
}
