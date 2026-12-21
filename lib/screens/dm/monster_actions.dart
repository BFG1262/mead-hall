import 'package:flutter/material.dart';

import '../../content.dart';
import '../../dice.dart';
import '../../rules.dart';
import '../../theme.dart';
import '../../widgets/roll_dialog.dart';
import 'campaign.dart';

/// A monster's actions as roll buttons, for use during a fight. Tracks
/// recharge abilities, x/Day uses and legendary actions on the combatant.
class MonsterActions extends StatelessWidget {
  final Monster monster;

  /// The creature in the fight (null for a companion card that doesn't track uses).
  final Combatant? combatant;
  final String name;

  /// Called after any roll, so the caller can log it.
  final void Function(String label, RollResult r)? onRolled;

  /// Called when uses change so the caller can save.
  final VoidCallback? onChanged;

  /// In a fight: an attack picks its target and lands on its own (roll, hit or miss, damage).
  final void Function(MonsterAction a)? onAttack;

  /// In a fight: rolls every attack of the Multiattack at once.
  final VoidCallback? onMultiattack;

  const MonsterActions({
    super.key,
    required this.monster,
    required this.name,
    this.combatant,
    this.onRolled,
    this.onChanged,
    this.onAttack,
    this.onMultiattack,
  });

  Future<void> _roll(BuildContext context, String label, String expr, {bool attack = false}) async {
    final r = await showRollDialog(context,
        label: '$name: $label', expr: DiceExpr.parse(expr), realDice: false, allowAdvantage: attack);
    if (r != null) onRolled?.call(label, r);
  }

  /// Marks a use; returns false if none are left.
  bool _use(BuildContext context, MonsterAction a) {
    final c = combatant;
    if (c == null) return true;
    final recharge = rechargeOn(a.name);
    final perDay = usesPerDay(a.name);
    if (recharge != null) {
      if ((c.used[a.name] ?? 0) > 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${a.name} hasn\'t recharged. It rolls to recharge at the start of $name\'s turn.')));
        return false;
      }
      c.used[a.name] = 1;
    } else if (perDay != null) {
      final u = c.used[a.name] ?? 0;
      if (u >= perDay) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No uses of ${a.name} left today.')));
        return false;
      }
      c.used[a.name] = u + 1;
    }
    onChanged?.call();
    return true;
  }

  Widget _row(BuildContext context, MonsterAction a, {bool legendary = false}) {
    final c = combatant;
    final recharge = rechargeOn(a.name);
    final perDay = usesPerDay(a.name);
    final spent = c != null && recharge != null && (c.used[a.name] ?? 0) > 0;
    final usesLeft = perDay == null ? null : perDay - (c?.used[a.name] ?? 0);
    final hasDice = a.toHit != null || a.damage.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Tooltip(
          message: a.text.replaceAll('**', ''),
          waitDuration: const Duration(milliseconds: 300),
          child: Text(a.name,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: spent || usesLeft == 0 ? RK.grey : RK.white,
                  decoration: spent ? TextDecoration.lineThrough : null)),
        ),
        if (usesLeft != null) Text('($usesLeft left)', style: const TextStyle(color: RK.grey, fontSize: 12)),
        if (onMultiattack != null && a.name.toLowerCase() == 'multiattack')
          ActionChip(
            avatar: const Icon(Icons.casino, size: 14),
            label: const Text('ROLL ALL'),
            onPressed: onMultiattack,
          ),
        if (spent) const Text('(spent)', style: TextStyle(color: RK.grey, fontSize: 12)),
        if (a.toHit != null)
          ActionChip(
            avatar: const Icon(Icons.casino, size: 14),
            label: Text(onAttack != null ? 'Attack ${signed(a.toHit!)}' : 'Hit ${signed(a.toHit!)}'),
            onPressed: () {
              if (!legendary && !_use(context, a)) return;
              if (onAttack != null) {
                onAttack!(a);
              } else {
                _roll(context, '${a.name} attack', '1d20${signed(a.toHit!)}', attack: true);
              }
            },
          ),
        for (final d in a.damage)
          ActionChip(
            avatar: const Icon(Icons.casino, size: 14),
            label: Text(d),
            onPressed: () {
              if (a.toHit == null && !legendary && !_use(context, a)) return;
              _roll(context, '${a.name} damage', d.split(' ').first);
            },
          ),
        if (!hasDice && c != null && (recharge != null || perDay != null))
          ActionChip(
            label: const Text('USE'),
            onPressed: () => _use(context, a),
          ),
        if (c != null && (recharge != null || perDay != null) && (c.used[a.name] ?? 0) > 0)
          TextButton(
            onPressed: () {
              c.used.remove(a.name);
              onChanged?.call();
            },
            child: const Text('RESET'),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = combatant;
    final legendaryMax = monster.legendary.isEmpty
        ? 0
        : legendaryCount([...monster.traits, ...monster.legendary].map((a) => a.text).join(' '));
    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Text(t.toUpperCase(),
              style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700, color: RK.red, fontSize: 12)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (monster.actions.isNotEmpty) title('Actions'),
      for (final a in monster.actions) _row(context, a),
      if (monster.bonusActions.isNotEmpty) title('Bonus actions'),
      for (final a in monster.bonusActions) _row(context, a),
      if (monster.reactions.isNotEmpty) title('Reactions'),
      for (final a in monster.reactions) _row(context, a),
      if (monster.legendary.isNotEmpty) ...[
        Row(children: [
          title('Legendary actions'),
          const SizedBox(width: 8),
          if (c != null) ...[
            for (var i = 0; i < legendaryMax; i++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  onTap: () {
                    c.legendaryUsed = i < c.legendaryUsed ? i : i + 1;
                    onChanged?.call();
                  },
                  child: Icon(i < legendaryMax - c.legendaryUsed ? Icons.circle : Icons.circle_outlined,
                      size: 16, color: RK.red),
                ),
              ),
            Text('${legendaryMax - c.legendaryUsed} of $legendaryMax left · back at the start of its turn',
                style: const TextStyle(color: RK.grey, fontSize: 11)),
          ],
        ]),
        for (final a in monster.legendary) _row(context, a, legendary: true),
      ],
    ]);
  }
}
