import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../character.dart';
import '../../content.dart';
import '../../dice.dart';
import '../../rules.dart';
import '../../storage.dart';
import '../../theme.dart';
import 'campaign.dart';

/// Does an attack roll hit? A natural 20 always hits, a natural 1 always misses.
({bool hit, bool crit}) resolveAttack({required int total, required int natural, required int ac, int critFrom = 20}) {
  if (natural == 1) return (hit: false, crit: false);
  if (natural >= critFrom) return (hit: true, crit: true);
  return (hit: total >= ac, crit: false);
}

/// How many of each attack a Multiattack makes, read from its text
/// ("makes two longsword attacks", "one with its bite and two with its claws").
/// Only the first option is used when the text gives a choice. The DM can change it.
Map<String, int> multiattackPlan(Monster m) {
  final attacks = m.actions.where((a) => a.toHit != null).toList();
  final out = <String, int>{};
  final ma = m.actions.where((a) => a.name.toLowerCase() == 'multiattack').firstOrNull;
  if (ma == null || attacks.isEmpty) return out;
  // Each sentence, up to its first "or" (the first choice).
  final text = ma.text.toLowerCase().split('. ').map((x) => x.split(RegExp(r'\bor\b')).first).join('. ');
  const words = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6};
  for (final a in attacks) {
    var stem = a.name.toLowerCase().replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();
    if (stem.endsWith('s')) stem = stem.substring(0, stem.length - 1);
    final m2 = RegExp('(one|two|three|four|five|six)\\s+(?:with\\s+its\\s+)?(?:[a-z]+\\s+)?${RegExp.escape(stem)}')
        .firstMatch(text);
    if (m2 != null) out[a.name] = words[m2.group(1)]!;
  }
  if (out.isEmpty) {
    final n = RegExp(r'(one|two|three|four|five|six)\s+(?:melee\s+|weapon\s+)*attacks').firstMatch(text);
    out[attacks.first.name] = n == null ? 2 : words[n.group(1)]!;
  }
  return out;
}

/// A monster's saving throw bonus, from its stat block ("DEX +5") or its ability score.
int monsterSave(Monster m, String ability) {
  final match = RegExp('${ability.toUpperCase()} ([+-]\\d+)').firstMatch(m.saves.toUpperCase());
  if (match != null) return int.parse(match.group(1)!);
  return (((m.scores[ability] ?? 10) - 10) / 2).floor();
}

/// One change to someone's hit points, so the DM can undo or fix it.
class HitRecord {
  final String combatantId;
  final String targetName;
  final int before;
  int amount;
  final bool heal;
  final String text;
  bool undone = false;
  HitRecord({
    required this.combatantId,
    required this.targetName,
    required this.before,
    required this.amount,
    required this.text,
    this.heal = false,
  });
}

/// The banner on the TV: written to its own file so the map updates don't overwrite it.
Future<File> feedFile() async => File('${(await Storage.base()).path}${Platform.pathSeparator}player-feed.json');

Future<void> writeFeed(String text, {Map<String, dynamic>? fx}) async {
  try {
    await (await feedFile())
        .writeAsString(jsonEncode({'text': text, 'at': DateTime.now().millisecondsSinceEpoch, if (fx != null) 'fx': fx}));
  } catch (_) {}
}

/// Who an area spell caught, how the save went, and how much they take.
class AreaHit {
  final Combatant target;
  final int saveBonus;
  int? saveRoll;
  bool saved;
  int damage;
  AreaHit(this.target, this.saveBonus) : saved = false, damage = 0;
}

/// Rolls an area effect (Fireball and friends) for everyone inside it and lets the DM fix anything before it lands.
class AreaDamageDialog extends StatefulWidget {
  final String label;
  final List<Combatant> caught;
  final RuleSet content;
  final List<Character> party;
  const AreaDamageDialog({super.key, required this.label, required this.caught, required this.content, required this.party});

  @override
  State<AreaDamageDialog> createState() => _AreaDamageDialogState();
}

class _AreaDamageDialogState extends State<AreaDamageDialog> {
  final dice = TextEditingController(text: '8d6');
  final type = TextEditingController(text: 'fire');
  final dc = TextEditingController(text: '15');
  String save = 'dex';
  bool half = true;
  int? rolled;
  late List<AreaHit> hits;

  @override
  void initState() {
    super.initState();
    final l = widget.label.toLowerCase();
    if (l.contains('cone of cold')) {
      dice.text = '8d8';
      type.text = 'cold';
      save = 'con';
    } else if (l.contains('lightning')) {
      type.text = 'lightning';
    } else if (l.contains('thunder')) {
      dice.text = '2d8';
      type.text = 'thunder';
      save = 'con';
    } else if (l.contains('breath')) {
      dice.text = '16d6';
    }
    hits = [for (final c in widget.caught) AreaHit(c, _saveBonus(c))];
  }

  int _saveBonus(Combatant c) {
    final m = widget.content.monsterById(c.monsterId);
    if (m != null) return monsterSave(m, save);
    for (final ch in widget.party) {
      if (ch.id == c.characterId) return Sheet(ch).save(save);
    }
    return 0;
  }

  void _roll() {
    final e = DiceExpr.parse(dice.text);
    final r = appRoll('${widget.label} damage', e);
    logRoll(r, share: false);
    final d = int.tryParse(dc.text) ?? 15;
    setState(() {
      rolled = r.total;
      hits = [for (final c in widget.caught) AreaHit(c, _saveBonus(c))];
      for (final h in hits) {
        if (save == 'none') {
          h.damage = r.total;
          continue;
        }
        h.saveRoll = rollDie(20) + h.saveBonus;
        h.saved = h.saveRoll! >= d;
        h.damage = h.saved ? (half ? r.total ~/ 2 : 0) : r.total;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.label.isEmpty ? 'AREA' : widget.label.toUpperCase()}: HIT EVERYONE INSIDE'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 90, child: TextField(controller: dice, decoration: const InputDecoration(labelText: 'Damage'))),
              const SizedBox(width: 8),
              SizedBox(width: 100, child: TextField(controller: type, decoration: const InputDecoration(labelText: 'Type'))),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: save,
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('No save')),
                  DropdownMenuItem(value: 'str', child: Text('STR save')),
                  DropdownMenuItem(value: 'dex', child: Text('DEX save')),
                  DropdownMenuItem(value: 'con', child: Text('CON save')),
                  DropdownMenuItem(value: 'int', child: Text('INT save')),
                  DropdownMenuItem(value: 'wis', child: Text('WIS save')),
                  DropdownMenuItem(value: 'cha', child: Text('CHA save')),
                ],
                onChanged: (v) => setState(() => save = v ?? 'dex'),
              ),
              const SizedBox(width: 8),
              if (save != 'none')
                SizedBox(width: 60, child: TextField(controller: dc, decoration: const InputDecoration(labelText: 'DC'))),
            ]),
            if (save != 'none')
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Half damage on a successful save'),
                value: half,
                onChanged: (v) => setState(() => half = v),
              ),
            const SizedBox(height: 6),
            FilledButton.icon(onPressed: _roll, icon: const Icon(Icons.casino), label: Text(rolled == null ? 'ROLL IT' : 'ROLL AGAIN')),
            if (rolled != null) ...[
              const SizedBox(height: 10),
              Text('Rolled $rolled ${type.text} damage. Change anything that\'s wrong, then press APPLY.',
                  style: const TextStyle(color: RK.grey)),
              for (final h in hits)
                Row(children: [
                  Expanded(child: Text(h.target.name)),
                  if (h.saveRoll != null)
                    FilterChip(
                      label: Text('save ${h.saveRoll}'),
                      selected: h.saved,
                      onSelected: (v) => setState(() {
                        h.saved = v;
                        h.damage = v ? (half ? rolled! ~/ 2 : 0) : rolled!;
                      }),
                    ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 70,
                    child: TextFormField(
                      key: ValueKey('ad-${h.target.id}-${h.damage}'),
                      initialValue: '${h.damage}',
                      keyboardType: TextInputType.number,
                      onChanged: (v) => h.damage = int.tryParse(v) ?? h.damage,
                    ),
                  ),
                ]),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        FilledButton(
          onPressed: rolled == null ? null : () => Navigator.pop(context, (hits, type.text.trim())),
          child: const Text('APPLY'),
        ),
      ],
    );
  }
}
