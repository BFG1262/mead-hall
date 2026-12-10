import 'package:flutter/material.dart';

import '../../character.dart';
import '../../net/party_link.dart';
import '../../storage.dart';
import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

/// Gives loot to a hero: on this PC it saves the hero; for a player on the
/// Wi-Fi it sends it to their device.
Future<void> giveLoot(Character ch, {int gold = 0, List<String> items = const [], int xp = 0, int levels = 0}) async {
  final host = PartyHost.current;
  if (host != null && host.players.containsKey(ch.id)) {
    host.sendTo(ch.id, {'type': 'loot', 'gold': gold, 'items': items, 'xp': xp, 'levels': levels});
    return;
  }
  applyLoot(ch, gold: gold, items: items, xp: xp, levels: levels);
  await Storage.save(ch);
}

/// Adds loot to a character (used on the DM's PC and on the player's device).
void applyLoot(Character ch, {int gold = 0, List<String> items = const [], int xp = 0, int levels = 0}) {
  ch.gold += gold;
  if (items.isNotEmpty) {
    final inv = ch.inventory.trimRight();
    ch.inventory = [if (inv.isNotEmpty) inv, ...items].join('\n');
  }
  ch.xp += xp;
  ch.levelsPending += levels;
}

/// The DM's loot box: gold, items and XP to hand out to the party.
class LootPanel extends StatefulWidget {
  final Campaign camp;
  final List<Character> party;
  final void Function(VoidCallback) update;
  const LootPanel({super.key, required this.camp, required this.party, required this.update});

  @override
  State<LootPanel> createState() => _LootPanelState();
}

class _LootPanelState extends State<LootPanel> {
  final itemCtrl = TextEditingController();
  final assign = <int, String>{}; // item index -> character id
  int version = 0;

  Campaign get camp => widget.camp;

  @override
  void dispose() {
    itemCtrl.dispose();
    super.dispose();
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _splitGold() async {
    final p = widget.party;
    if (p.isEmpty || camp.lootGold <= 0) return;
    final each = camp.lootGold ~/ p.length;
    if (each == 0) return _snack('Not enough gold to split ${p.length} ways.');
    for (final ch in p) {
      await giveLoot(ch, gold: each);
    }
    final left = camp.lootGold - each * p.length;
    widget.update(() {
      camp.addLog('loot', 'Split ${camp.lootGold} gp: $each gp each${left > 0 ? ', $left gp left over' : ''}.');
      camp.lootGold = left;
      version++;
    });
    _snack('Gave each hero $each gp.');
  }

  Future<void> _awardXp() async {
    final p = widget.party;
    if (p.isEmpty || camp.lootXp <= 0) return;
    final each = camp.lootXp ~/ p.length;
    for (final ch in p) {
      await giveLoot(ch, xp: each);
    }
    widget.update(() {
      camp.addLog('xp', 'Awarded ${camp.lootXp} XP: $each each.', amount: each);
      camp.lootXp = 0;
      version++;
    });
    _snack('Gave each hero $each XP.');
  }

  Future<void> _milestone() async {
    for (final ch in widget.party) {
      await giveLoot(ch, levels: 1);
    }
    widget.update(() => camp.addLog('xp', 'The party gained a level.'));
    _snack('Each hero can now level up from their dashboard.');
  }

  Future<void> _giveItems() async {
    final given = <String>[];
    final keep = <String>[];
    for (var i = 0; i < camp.lootItems.length; i++) {
      final to = assign[i];
      final ch = widget.party.where((c) => c.id == to).firstOrNull;
      if (ch == null) {
        keep.add(camp.lootItems[i]);
        continue;
      }
      await giveLoot(ch, items: [camp.lootItems[i]]);
      given.add('${camp.lootItems[i]} to ${ch.name}');
    }
    if (given.isEmpty) return _snack('Pick who gets each item first.');
    widget.update(() {
      camp.addLog('loot', 'Handed out ${given.join(', ')}.');
      camp.lootItems = keep;
      assign.clear();
    });
    _snack('Handed out ${given.length} item${given.length == 1 ? '' : 's'}.');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.party;
    return GamePanel(
      title: 'Loot and XP',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (p.isEmpty)
          const Text('Tick heroes in the party (or have players join) to hand out loot.', style: TextStyle(color: RK.grey)),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 140,
            child: TextFormField(
              key: ValueKey('gold-$version'),
              initialValue: '${camp.lootGold}',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Gold (gp)'),
              onChanged: (v) => widget.update(() => camp.lootGold = int.tryParse(v) ?? 0),
            ),
          ),
          FilledButton.tonal(onPressed: p.isEmpty ? null : _splitGold, child: const Text('SPLIT EVENLY')),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            child: TextFormField(
              key: ValueKey('xp-$version'),
              initialValue: '${camp.lootXp}',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'XP'),
              onChanged: (v) => widget.update(() => camp.lootXp = int.tryParse(v) ?? 0),
            ),
          ),
          FilledButton.tonal(onPressed: p.isEmpty ? null : _awardXp, child: const Text('SPLIT XP')),
          OutlinedButton.icon(
            onPressed: p.isEmpty ? null : _milestone,
            icon: const Icon(Icons.trending_up),
            label: const Text('LEVEL UP THE PARTY'),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: itemCtrl,
              decoration: const InputDecoration(labelText: 'Add an item to the loot (e.g. Potion of Healing)'),
              onSubmitted: (v) {
                if (v.trim().isEmpty) return;
                widget.update(() => camp.lootItems.add(v.trim()));
                itemCtrl.clear();
              },
            ),
          ),
          IconButton(
            onPressed: () {
              if (itemCtrl.text.trim().isEmpty) return;
              widget.update(() => camp.lootItems.add(itemCtrl.text.trim()));
              itemCtrl.clear();
            },
            icon: const Icon(Icons.add_circle, color: RK.red),
          ),
        ]),
        for (var i = 0; i < camp.lootItems.length; i++)
          Row(children: [
            Expanded(child: Text(camp.lootItems[i])),
            DropdownButton<String>(
              value: assign[i],
              hint: const Text('Who gets it?'),
              items: [for (final ch in p) DropdownMenuItem(value: ch.id, child: Text(ch.name))],
              onChanged: (v) => setState(() => assign[i] = v ?? ''),
            ),
            IconButton(
              onPressed: () => widget.update(() {
                camp.lootItems.removeAt(i);
                assign.clear();
              }),
              icon: const Icon(Icons.close),
            ),
          ]),
        if (camp.lootItems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: p.isEmpty ? null : _giveItems,
              icon: const Icon(Icons.card_giftcard),
              label: const Text('HAND OUT ITEMS'),
            ),
          ),
      ]),
    );
  }
}
