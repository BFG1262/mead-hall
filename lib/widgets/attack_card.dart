import 'package:flutter/material.dart';

import '../dice.dart';
import '../rules.dart';
import 'roll_dialog.dart';

/// A guided attack: roll to hit, ask the DM, roll damage.
class AttackCard extends StatefulWidget {
  final Attack attack;
  final bool beginner;
  final bool realDice;
  final String characterName;
  final int critRange;
  final bool shield;
  final VoidCallback onAttack;

  /// When playing over Wi-Fi with a target picked: asks the DM if the roll hits
  /// (null means no answer, so the player says it themselves).
  final Future<bool?> Function(RollResult r, bool crit)? askDm;

  /// Sends the damage to the DM, who applies it to the target.
  final void Function(RollResult r)? onDamage;

  const AttackCard({
    super.key,
    required this.attack,
    required this.beginner,
    required this.realDice,
    required this.characterName,
    required this.critRange,
    required this.shield,
    required this.onAttack,
    this.askDm,
    this.onDamage,
  });

  @override
  State<AttackCard> createState() => _AttackCardState();
}

enum _Stage { start, askHit, rollDamage, done }

class _AttackCardState extends State<AttackCard> {
  _Stage stage = _Stage.start;
  RollResult? hitRoll;
  RollResult? damageRoll;
  bool crit = false;
  bool missed = false;
  bool twoHanded = false;

  /// Waiting for the DM to say if it hit.
  bool waiting = false;

  Attack get atk => widget.attack;

  String get _toHitExpr => '1d20${signed(atk.toHit)}';

  String get _damageExpr => atk.damageExpr(twoHanded: twoHanded);

  void _reset() => setState(() {
        stage = _Stage.start;
        hitRoll = null;
        damageRoll = null;
        crit = false;
        missed = false;
      });

  Future<void> _rollToHit() async {
    final r = await showRollDialog(
      context,
      label: '${widget.characterName}: ${atk.weapon.name} attack',
      expr: DiceExpr.parse(_toHitExpr),
      realDice: widget.realDice,
      allowAdvantage: true,
      beginner: widget.beginner,
      help: 'Roll a d20 and add ${signed(atk.toHit)}. If the total is equal to or higher than '
          'the target\'s Armor Class, you hit.',
    );
    if (r == null) return;
    widget.onAttack();
    setState(() {
      hitRoll = r;
      final nat = r.natural ?? 0;
      crit = nat >= widget.critRange;
      if (nat == 1) {
        missed = true;
        stage = _Stage.done;
      } else if (crit) {
        stage = _Stage.rollDamage;
      } else {
        stage = _Stage.askHit;
      }
    });
    final ask = widget.askDm;
    if (ask == null || stage == _Stage.done) return;
    setState(() => waiting = true);
    final hit = await ask(r, crit);
    if (!mounted) return;
    setState(() {
      waiting = false;
      if (hit == true) {
        stage = _Stage.rollDamage;
      } else if (hit == false) {
        missed = true;
        stage = _Stage.done;
      }
    });
  }

  Future<void> _rollDamage() async {
    var e = DiceExpr.parse(_damageExpr);
    if (crit) e = e.doubled();
    final r = await showRollDialog(
      context,
      label: '${widget.characterName}: ${atk.weapon.name} damage${crit ? ' (critical)' : ''}',
      expr: e,
      realDice: widget.realDice,
      beginner: widget.beginner,
      help: crit
          ? 'Critical hit! Roll the weapon\'s damage dice twice, then add your modifier once.'
          : 'Roll the weapon\'s damage dice and add your modifier. Tell the DM the total and the damage type '
              '(${atk.weapon.damageType}).',
    );
    if (r == null) return;
    widget.onDamage?.call(r);
    setState(() {
      damageRoll = r;
      stage = _Stage.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = atk.weapon;
    final canTwoHand = w.versatile != null && !widget.shield;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(w.ranged ? Icons.gps_fixed : Icons.hardware, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(w.name, style: theme.textTheme.titleMedium),
                const Spacer(),
                Text('${signed(atk.toHit)} to hit · $_damageExpr ${w.damageType}'),
              ],
            ),
            const SizedBox(height: 4),
            Text(atk.description, style: theme.textTheme.bodySmall),
            if (canTwoHand)
              Row(children: [
                Switch(value: twoHanded, onChanged: (v) => setState(() => twoHanded = v)),
                Text('Using two hands (${w.versatile})'),
              ]),
            if (atk.archery) Text('Archery: +2 to hit is included.', style: theme.textTheme.bodySmall),
            if (atk.dueling)
              Text('Dueling: +2 damage is included (one hand, no other weapon).',
                  style: theme.textTheme.bodySmall),
            if (atk.masteryText != null)
              Text('Mastery - ${w.mastery}: ${atk.masteryText}', style: theme.textTheme.bodySmall),
            const Divider(),
            ..._steps(theme),
          ],
        ),
      ),
    );
  }

  List<Widget> _steps(ThemeData theme) {
    final b = widget.beginner;
    switch (stage) {
      case _Stage.start:
        return [
          if (b) Text('Step 1: Roll $_toHitExpr to see if you hit.'),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.casino),
            label: Text('Roll to hit ($_toHitExpr)'),
            onPressed: _rollToHit,
          ),
        ];
      case _Stage.askHit:
        if (waiting) {
          return [
            Text('You rolled ${hitRoll!.total} to hit.', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Row(children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('Checking with the DM...'),
            ]),
          ];
        }
        return [
          Text('You rolled ${hitRoll!.total} to hit.', style: theme.textTheme.titleMedium),
          if (b) const Text('Step 2: Tell the DM your total. The DM says if it hits.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton(
                onPressed: () => setState(() => stage = _Stage.rollDamage),
                child: const Text('It hit')),
            OutlinedButton(
                onPressed: () => setState(() {
                      missed = true;
                      stage = _Stage.done;
                    }),
                child: const Text('It missed')),
          ]),
        ];
      case _Stage.rollDamage:
        return [
          if (crit)
            Text('Critical hit! (natural ${hitRoll!.natural})',
                style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary))
          else
            Text('Hit with ${hitRoll!.total}.', style: theme.textTheme.titleMedium),
          if (b) Text('Step 3: Roll $_damageExpr damage${crit ? ' (dice doubled for the critical)' : ''}.'),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.casino),
            label: const Text('Roll damage'),
            onPressed: _rollDamage,
          ),
        ];
      case _Stage.done:
        final grazeDamage = atk.abilityModifier;
        return [
          if (missed && hitRoll?.natural == 1)
            Text('Natural 1 - an automatic miss.', style: theme.textTheme.titleMedium)
          else if (missed)
            Text('Missed.', style: theme.textTheme.titleMedium)
          else if (damageRoll != null)
            Text('${damageRoll!.total} ${atk.weapon.damageType} damage.${widget.onDamage != null ? ' Sent to the DM.' : ' Tell the DM.'}',
                style: theme.textTheme.titleMedium),
          if (missed && atk.hasMastery && atk.weapon.mastery == 'Graze' && grazeDamage > 0)
            Text('Graze: the target still takes $grazeDamage ${atk.weapon.damageType} damage.'),
          if (!missed && atk.masteryText != null && b)
            Text('Don\'t forget ${atk.weapon.mastery}: ${atk.masteryText}'),
          const SizedBox(height: 8),
          TextButton.icon(
              icon: const Icon(Icons.refresh), label: const Text('Attack again'), onPressed: _reset),
        ];
    }
  }
}
