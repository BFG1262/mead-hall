import 'package:flutter/material.dart';

import '../content.dart';
import '../dice.dart';
import '../rules.dart';
import '../theme.dart';
import 'roll_dialog.dart';

/// A guided spell: pick a slot, then roll to hit, tell the DM the save, or roll healing.
class SpellCard extends StatefulWidget {
  final Sheet sheet;
  final Spell spell;
  final bool beginner;
  final bool realDice;

  /// Spend a slot of this level. Returns false if none are left.
  final bool Function(int slotLevel) spendSlot;

  /// Called when the spell is cast. [ritual] is true for a ritual casting.
  final void Function(bool ritual) onCast;

  /// A small line shown under the title (e.g. where a granted spell comes from).
  final String? note;

  const SpellCard({
    super.key,
    required this.sheet,
    required this.spell,
    required this.beginner,
    required this.realDice,
    required this.spendSlot,
    required this.onCast,
    this.note,
  });

  @override
  State<SpellCard> createState() => _SpellCardState();
}

class _SpellCardState extends State<SpellCard> {
  int? slot;
  String? status;
  RollResult? hit;
  bool awaitingHit = false;
  bool canRollEffect = false;
  bool crit = false;

  Spell get sp => widget.spell;
  Sheet get s => widget.sheet;

  String get _name => s.c.name;

  List<int> get _slotOptions {
    if (sp.level == 0) return [];
    if (s.pactMagic) {
      final l = s.maxSpellLevel;
      return l >= sp.level ? [l] : [];
    }
    return [for (var l = sp.level; l <= 9; l++) if (l <= s.spellSlots.length && s.spellSlots[l - 1] > 0) l];
  }

  String? get _damage =>
      sp.level == 0 ? s.cantripDamage(sp) : s.spellDamage(sp, slot ?? sp.level);

  String? get _heal => sp.level == 0 ? null : s.spellHeal(sp, slot ?? sp.level);

  Future<void> _castRitual() async {
    widget.onCast(true);
    setState(() {
      hit = null;
      crit = false;
      awaitingHit = false;
      canRollEffect = false;
      status = 'Cast as a ritual: it takes 10 minutes longer and uses no spell slot. Read the effect below and tell the DM.';
    });
  }

  Future<void> _cast() async {
    if (sp.level > 0) {
      final opts = _slotOptions;
      final chosen = slot ?? (opts.isEmpty ? null : opts.first);
      if (chosen == null || !widget.spendSlot(chosen)) {
        setState(() => status = 'No spell slots left for this spell. Take a rest to recover them.');
        return;
      }
      slot = chosen;
    }
    widget.onCast(false);
    setState(() {
      hit = null;
      crit = false;
      awaitingHit = false;
      canRollEffect = false;
      if (sp.attack != null) {
        status = null;
      } else if (sp.save != null) {
        status = 'Tell the DM: each target makes a ${abilityNames[sp.save]} saving throw against DC ${s.spellSaveDcFor(sp)}.'
            '${_damage != null ? ' Then roll damage.' : ''}';
        canRollEffect = _damage != null;
      } else if (_heal != null) {
        status = 'Roll healing for your target.';
        canRollEffect = true;
      } else {
        status = 'Spell cast${slot != null ? ' with a level $slot slot' : ''}. Read the effect below and tell the DM.';
      }
    });
    if (sp.attack != null) await _rollAttack();
  }

  Future<void> _rollAttack() async {
    final r = await showRollDialog(context,
        label: '$_name: ${sp.name} (spell attack)',
        expr: DiceExpr.parse('1d20${signed(s.spellAttackFor(sp))}'),
        realDice: widget.realDice,
        allowAdvantage: true,
        beginner: widget.beginner,
        help: 'Roll a d20 and add your spell attack bonus. Equal to or higher than the target\'s AC hits.');
    if (r == null) return;
    setState(() {
      hit = r;
      crit = r.natural == 20;
      if (r.natural == 1) {
        status = 'Natural 1 - the spell misses.';
      } else {
        awaitingHit = true;
        status = 'You rolled ${r.total}. Ask the DM if it hits.';
      }
    });
  }

  Future<void> _rollEffect() async {
    final heal = _heal;
    final dmg = _damage;
    final expr = heal ?? dmg;
    if (expr == null) return;
    var e = DiceExpr.parse(expr);
    if (crit && heal == null) e = e.doubled();
    final r = await showRollDialog(context,
        label: '$_name: ${sp.name} ${heal != null ? 'healing' : 'damage'}${crit ? ' (critical)' : ''}',
        expr: e,
        realDice: widget.realDice,
        beginner: widget.beginner);
    if (r == null) return;
    setState(() {
      canRollEffect = false;
      status = heal != null
          ? 'Your target regains ${r.total} hit points.'
          : '${r.total} ${sp.damage?.type ?? ''} damage${sp.save != null ? ' (targets that succeed their save may take less - check the spell)' : ''}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final opts = _slotOptions;
    final noSlots = sp.level > 0 && opts.every((l) => s.slotsLeft(l) <= 0);
    return Card(
      child: ExpansionTile(
        leading: Icon(sp.level == 0 ? Icons.flare : Icons.auto_awesome, color: RK.red),
        title: Text(sp.name, style: theme.textTheme.titleMedium),
        subtitle: Text([
          sp.levelLabel,
          if (sp.castingTime.toLowerCase().contains('bonus')) 'BONUS ACTION'
          else if (sp.castingTime.toLowerCase().contains('reaction')) 'REACTION'
          else sp.castingTime,
          sp.range,
          if (sp.attack != null) 'Attack ${signed(s.spellAttackFor(sp))}',
          if (sp.save != null) '${sp.save!.toUpperCase()} save DC ${s.spellSaveDcFor(sp)}',
          if (_damage != null) '${_damage!} ${sp.damage?.type ?? ''}',
          if (_heal != null) 'Heals ${_heal!}',
          if (sp.concentration) 'Concentration',
          if (sp.ritual) 'Ritual',
          if (widget.note != null) widget.note!,
        ].join('  ·  ')),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${sp.school} · Components: ${sp.components} · Duration: ${sp.duration}',
              style: const TextStyle(color: RK.grey, fontSize: 12)),
          const SizedBox(height: 8),
          Text(sp.text.replaceAll('**', '')),
          if (sp.higher.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('At higher levels: ${sp.higher}', style: const TextStyle(color: RK.grey)),
          ],
          const Divider(),
          if (widget.beginner)
            Text(sp.attack != null
                ? 'Cast it, then roll to hit. If it hits, roll damage.'
                : sp.save != null
                    ? 'Cast it and tell the DM which save the targets make and your DC (${s.spellSaveDcFor(sp)}).'
                    : 'Cast it and read the effect to the DM.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (opts.length > 1)
              DropdownButton<int>(
                value: slot ?? opts.first,
                items: [
                  for (final l in opts)
                    DropdownMenuItem(value: l, child: Text('Level $l slot (${s.slotsLeft(l)} left)')),
                ],
                onChanged: (v) => setState(() => slot = v),
              ),
            FilledButton.icon(
              icon: const Icon(Icons.auto_fix_high),
              label: Text(sp.level == 0 ? 'CAST' : 'CAST (USE SLOT)'),
              onPressed: noSlots ? null : _cast,
            ),
            if (sp.ritual && sp.level > 0)
              OutlinedButton.icon(
                icon: const Icon(Icons.hourglass_bottom),
                label: const Text('CAST AS RITUAL'),
                onPressed: _castRitual,
              ),
            if (awaitingHit) ...[
              FilledButton(
                  onPressed: () => setState(() {
                        awaitingHit = false;
                        canRollEffect = _damage != null;
                        status = crit ? 'Critical hit! Roll damage (dice doubled).' : 'Hit! Roll damage.';
                      }),
                  child: const Text('IT HIT')),
              OutlinedButton(
                  onPressed: () => setState(() {
                        awaitingHit = false;
                        status = 'Missed.';
                      }),
                  child: const Text('IT MISSED')),
            ],
            if (canRollEffect)
              FilledButton.icon(
                icon: const Icon(Icons.casino),
                label: Text(_heal != null ? 'ROLL HEALING' : 'ROLL DAMAGE'),
                onPressed: _rollEffect,
              ),
          ]),
          if (status != null) ...[
            const SizedBox(height: 8),
            Text(status!, style: theme.textTheme.titleSmall?.copyWith(color: RK.white)),
          ],
        ],
      ),
    );
  }
}
