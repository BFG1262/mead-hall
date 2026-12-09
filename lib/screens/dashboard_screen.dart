import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../dice.dart';
import '../rules.dart';
import '../storage.dart';
import '../widgets/attack_card.dart';
import '../widgets/roll_dialog.dart';
import '../widgets/roll_log.dart';

const _conditions = [
  'Blinded', 'Charmed', 'Deafened', 'Exhaustion', 'Frightened', 'Grappled',
  'Incapacitated', 'Invisible', 'Paralyzed', 'Petrified', 'Poisoned', 'Prone',
  'Restrained', 'Stunned', 'Unconscious',
];

/// The live sheet while playing: guided actions, turn guide, HP and rolls.
class DashboardScreen extends StatefulWidget {
  final Character character;
  const DashboardScreen({super.key, required this.character});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Character c = widget.character;
  Sheet get s => Sheet(c);

  // Turn guide (not saved; resets each turn)
  bool actionUsed = false;
  bool bonusUsed = false;
  bool reactionUsed = false;
  bool moved = false;

  bool get beginner => c.beginnerMode;
  bool get realDice => c.diceMode == 'real';

  void _update(VoidCallback f) {
    setState(f);
    Storage.save(c);
  }

  Future<RollResult?> _roll(String label, String expr,
      {bool adv = true, String? help}) {
    return showRollDialog(context,
        label: '${c.name}: $label',
        expr: DiceExpr.parse(expr),
        realDice: realDice,
        allowAdvantage: adv,
        beginner: beginner,
        help: help);
  }

  String _d20(int mod) => mod == 0 ? '1d20' : '1d20${signed(mod)}';

  // ---------- HP ----------

  Future<void> _changeHp(bool damage) async {
    final ctrl = TextEditingController();
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(damage ? 'Take damage' : 'Heal'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Amount'),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)),
              child: const Text('OK')),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null || amount <= 0) return;
    _update(() {
      if (damage) {
        var left = amount;
        if (c.hpTemp > 0) {
          final used = left < c.hpTemp ? left : c.hpTemp;
          c.hpTemp -= used;
          left -= used;
        }
        final hp = s.hpCurrent - left;
        c.hpCurrent = hp < 0 ? 0 : hp;
      } else {
        final hp = s.hpCurrent + amount;
        c.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
      }
    });
  }

  Future<void> _setTempHp() async {
    final ctrl = TextEditingController(text: '${c.hpTemp}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Temporary hit points'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (t) => Navigator.pop(ctx, int.tryParse(t)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)),
              child: const Text('OK')),
        ],
      ),
    );
    ctrl.dispose();
    if (v != null && v >= 0) _update(() => c.hpTemp = v);
  }

  // ---------- Rests ----------

  void _shortRest() {
    _update(() {
      if (s.is2024) {
        c.secondWindUsed = c.secondWindUsed > 0 ? c.secondWindUsed - 1 : 0;
      } else {
        c.secondWindUsed = 0;
      }
      c.actionSurgeUsed = 0;
    });
    _snack('Short rest done. Second Wind and Action Surge recovered. '
        'You can also spend Hit Dice (d${s.hitDie} + Con each) to heal: use the Heal button.');
  }

  void _longRest() {
    _update(() {
      c.hpCurrent = null;
      c.hpTemp = 0;
      c.secondWindUsed = 0;
      c.actionSurgeUsed = 0;
      if (s.species?.traits.any((t) => t.name == 'Resourceful') ?? false) {
        c.heroicInspiration = true;
      }
    });
    _snack('Long rest done. HP and all uses are back to full.');
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _newTurn() => setState(() {
        actionUsed = false;
        bonusUsed = false;
        reactionUsed = false;
        moved = false;
      });

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${c.name} - ${s.species?.name ?? ''} ${s.charClass?.name ?? ''} ${c.level}'),
        actions: [
          Row(children: [
            const Text('Beginner mode'),
            Switch(value: beginner, onChanged: (v) => _update(() => c.beginnerMode = v)),
          ]),
          const SizedBox(width: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'app', icon: Icon(Icons.casino), label: Text('App dice')),
              ButtonSegment(value: 'real', icon: Icon(Icons.back_hand), label: Text('Real dice')),
            ],
            selected: {c.diceMode},
            onSelectionChanged: (v) => _update(() => c.diceMode = v.first),
          ),
          PopupMenuButton<String>(
            tooltip: 'Rest',
            icon: const Icon(Icons.bedtime),
            onSelected: (v) => v == 'short' ? _shortRest() : _longRest(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'short', child: Text('Short rest (1 hour)')),
              PopupMenuItem(value: 'long', child: Text('Long rest (8 hours)')),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 1200) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 340, child: ListView(padding: const EdgeInsets.all(12), children: _statsColumn())),
              const VerticalDivider(width: 1),
              Expanded(child: ListView(padding: const EdgeInsets.all(12), children: _playColumn())),
              const VerticalDivider(width: 1),
              const SizedBox(width: 320, child: RollLogPanel()),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            ..._playColumn(),
            const Divider(),
            ..._statsColumn(),
            const SizedBox(height: 400, child: RollLogPanel()),
          ],
        );
      }),
    );
  }

  // ---------- Left: stats ----------

  List<Widget> _statsColumn() {
    final theme = Theme.of(context);
    final hp = s.hpCurrent;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text('Hit points', style: theme.textTheme.titleMedium),
              Text('$hp / ${s.maxHp}', style: theme.textTheme.displaySmall),
              if (c.hpTemp > 0) Text('+${c.hpTemp} temporary'),
              if (hp == 0)
                Text(beginner
                    ? 'You\'re down! On your turn, roll a death save: 10 or higher is a success. Three successes and you stabilise; three failures and you die.'
                    : 'Down - roll death saves',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                FilledButton.tonal(onPressed: () => _changeHp(true), child: const Text('Damage')),
                FilledButton.tonal(onPressed: () => _changeHp(false), child: const Text('Heal')),
                TextButton(onPressed: _setTempHp, child: const Text('Temp HP')),
                if (hp == 0)
                  OutlinedButton(
                      onPressed: () => _roll('Death save', '1d20', adv: false),
                      child: const Text('Death save')),
              ]),
            ],
          ),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              _stat('AC', '${s.armorClass}'),
              _stat('Speed', '${s.speed} ft'),
              _stat('Proficiency', signed(s.profBonus)),
              _stat('Passive Perception', '${s.passivePerception}'),
              ActionChip(
                avatar: const Icon(Icons.bolt, size: 18),
                label: Text('Initiative ${signed(s.initiative)}'),
                onPressed: () => showRollDialog(context,
                    label: '${c.name}: Initiative',
                    expr: DiceExpr.parse(_d20(s.initiative)),
                    realDice: realDice,
                    allowAdvantage: true,
                    beginner: beginner,
                    help: 'Initiative decides the turn order in combat. '
                        '${s.initiativeAdvantage ? 'Remarkable Athlete gives you Advantage on this roll.' : ''}'),
              ),
            ],
          ),
        ),
      ),
      _sectionTitle('Abilities and saves'),
      if (beginner)
        _hint('Click an ability for an ability check, or "Save" when the DM asks for a saving throw.'),
      for (final a in abilityKeys)
        ListTile(
          dense: true,
          title: Text('${abilityNames[a]}  ${s.score(a)}'),
          subtitle: Text('Check ${signed(s.mod(a))} · Save ${signed(s.save(a))}${s.saveProf(a) ? ' (proficient)' : ''}'),
          onTap: () => _roll('${abilityNames[a]} check', _d20(s.mod(a))),
          trailing: TextButton(
            onPressed: () => _roll('${abilityNames[a]} save', _d20(s.save(a))),
            child: const Text('Save'),
          ),
        ),
      _sectionTitle('Skills'),
      for (final id in skills.keys)
        ListTile(
          dense: true,
          leading: Icon(s.skillProfs.contains(id) ? Icons.star : Icons.star_border, size: 18),
          title: Text(skillName(id)),
          subtitle: Text(abilityNames[skills[id]!.$2]!),
          trailing: Text(signed(s.skill(id))),
          onTap: () => _roll('${skillName(id)} check', _d20(s.skill(id))),
        ),
      _sectionTitle('Conditions'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final cond in _conditions)
            FilterChip(
              label: Text(cond),
              selected: c.conditions.contains(cond),
              onSelected: (on) => _update(() {
                if (on) {
                  c.conditions.add(cond);
                } else {
                  c.conditions.remove(cond);
                }
              }),
            ),
        ],
      ),
      _sectionTitle('Notes'),
      TextFormField(
        initialValue: c.notes,
        maxLines: 6,
        decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Backstory, loot, NPC names...'),
        onChanged: (v) {
          c.notes = v;
          Storage.save(c);
        },
      ),
    ];
  }

  Widget _stat(String label, String value) => Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _hint(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(t,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  // ---------- Middle: play ----------

  List<Widget> _playColumn() {
    final theme = Theme.of(context);
    return [
      // Turn guide
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('Your turn', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                    onPressed: _newTurn, icon: const Icon(Icons.refresh), label: const Text('New turn')),
              ]),
              if (beginner)
                _hint('Each turn you can move, take one Action and maybe one Bonus Action. '
                    'You get one Reaction per round, used when something triggers it.'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _turnChip('Move ${s.speed} ft', moved, (v) => setState(() => moved = v)),
                _turnChip('Action', actionUsed, (v) => setState(() => actionUsed = v)),
                _turnChip('Bonus Action', bonusUsed, (v) => setState(() => bonusUsed = v)),
                _turnChip('Reaction', reactionUsed, (v) => setState(() => reactionUsed = v)),
              ]),
            ],
          ),
        ),
      ),
      if (c.conditions.isNotEmpty)
        Card(
          color: theme.colorScheme.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.warning),
            title: Text('Conditions: ${c.conditions.join(', ')}'),
          ),
        ),
      _sectionTitle('Attacks (Action)'),
      if (beginner)
        _hint('Pick a weapon and follow the steps. Each attack card tells you exactly what to roll.'),
      for (final atk in s.attacks)
        AttackCard(
          key: ValueKey('${c.id}-${atk.weapon.id}'),
          attack: atk,
          beginner: beginner,
          realDice: realDice,
          characterName: c.name,
          critRange: s.critRange,
          shield: c.shield,
          onAttack: () => setState(() => actionUsed = true),
        ),
      _sectionTitle('Class features'),
      _secondWindCard(),
      if (s.actionSurgeMax > 0) _actionSurgeCard(),
      if (s.species?.traits.any((t) => t.name == 'Resourceful') ?? false)
        Card(
          child: SwitchListTile(
            title: const Text('Heroic Inspiration'),
            subtitle: Text(beginner
                ? 'Spend it to reroll any die right after you roll it. You get it back on a Long Rest.'
                : 'Reroll one die'),
            value: c.heroicInspiration,
            onChanged: (v) => _update(() => c.heroicInspiration = v),
          ),
        ),
      Card(
        child: ExpansionTile(
          title: const Text('What can I do on my turn?'),
          subtitle: const Text('Standard actions everyone can take'),
          children: [
            for (final a in Content.instance.actions)
              ListTile(dense: true, title: Text(a.name), subtitle: Text(a.text)),
          ],
        ),
      ),
      Card(
        child: ExpansionTile(
          title: const Text('All features and feats'),
          children: [
            for (final f in s.classFeatures)
              ListTile(dense: true, title: Text(f.name), subtitle: Text(f.text)),
            for (final t in s.species?.traits ?? <Trait>[])
              ListTile(dense: true, title: Text(t.name), subtitle: Text(t.text)),
            for (final f in s.feats)
              ListTile(dense: true, title: Text('Feat: ${f.name}'), subtitle: Text(f.text)),
            if (s.background?.feature != null)
              ListTile(
                  dense: true,
                  title: Text(s.background!.feature!.name),
                  subtitle: Text(s.background!.feature!.text)),
          ],
        ),
      ),
    ];
  }

  Widget _turnChip(String label, bool used, ValueChanged<bool> onChanged) => FilterChip(
        label: Text(used ? '$label - used' : label),
        selected: used,
        onSelected: onChanged,
      );

  Widget _usesRow(int used, int max) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < max; i++)
            Icon(i < max - used ? Icons.circle : Icons.circle_outlined, size: 14),
        ],
      );

  Widget _secondWindCard() {
    final left = s.secondWindMax - c.secondWindUsed;
    final heal = '1d10${signed(c.level)}';
    return Card(
      child: ListTile(
        title: Row(children: [
          const Text('Second Wind  '),
          _usesRow(c.secondWindUsed, s.secondWindMax),
        ]),
        subtitle: Text(beginner
            ? 'Bonus Action: heal $heal hit points. Uses left: $left.'
            : 'Bonus Action · heal $heal · $left left'),
        trailing: FilledButton.tonal(
          onPressed: left <= 0
              ? null
              : () async {
                  final r = await _roll('Second Wind', heal,
                      adv: false, help: 'Roll a d10 and add your Fighter level. You heal that much.');
                  if (r == null) return;
                  _update(() {
                    c.secondWindUsed++;
                    final hp = s.hpCurrent + r.total;
                    c.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
                  });
                  setState(() => bonusUsed = true);
                },
          child: const Text('Use'),
        ),
      ),
    );
  }

  Widget _actionSurgeCard() {
    final left = s.actionSurgeMax - c.actionSurgeUsed;
    return Card(
      child: ListTile(
        title: Row(children: [
          const Text('Action Surge  '),
          _usesRow(c.actionSurgeUsed, s.actionSurgeMax),
        ]),
        subtitle: Text(beginner
            ? 'Take one extra Action this turn, like a second attack. Uses left: $left.'
            : 'Extra Action · $left left'),
        trailing: FilledButton.tonal(
          onPressed: left <= 0
              ? null
              : () {
                  _update(() => c.actionSurgeUsed++);
                  setState(() => actionUsed = false);
                  _snack('Action Surge! You have another Action this turn.');
                },
          child: const Text('Use'),
        ),
      ),
    );
  }
}
