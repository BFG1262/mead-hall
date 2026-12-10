import 'package:flutter/material.dart';

import '../../content.dart';
import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

/// Plan fights ahead: pick monsters, see how hard it is, then start it.
class EncountersTab extends StatefulWidget {
  final Campaign camp;
  final RuleSet content;
  final List<int> partyLevels;
  final void Function(VoidCallback) update;

  /// Puts the encounter into the initiative tracker.
  final void Function(PlannedEncounter e, bool rollHp) onStart;
  final void Function(Monster m) onShowMonster;

  const EncountersTab({
    super.key,
    required this.camp,
    required this.content,
    required this.partyLevels,
    required this.update,
    required this.onStart,
    required this.onShowMonster,
  });

  @override
  State<EncountersTab> createState() => _EncountersTabState();
}

class _EncountersTabState extends State<EncountersTab> {
  String? selectedId;
  String search = '';
  bool rollHp = false;

  Campaign get camp => widget.camp;

  PlannedEncounter? get selected {
    for (final e in camp.encounters) {
      if (e.id == selectedId) return e;
    }
    return camp.encounters.isEmpty ? null : camp.encounters.first;
  }

  EncounterRating rate(PlannedEncounter e) {
    final xp = <int>[];
    e.monsters.forEach((id, n) {
      final m = widget.content.monsterById(id);
      for (var i = 0; i < n; i++) {
        xp.add(m?.xp ?? 0);
      }
    });
    return rateEncounter(widget.partyLevels, xp, camp.rules);
  }

  Color _colour(String d) {
    switch (d) {
      case 'Deadly':
      case 'Beyond high':
        return const Color(0xFFFF5252);
      case 'Hard':
      case 'High':
        return const Color(0xFFFF9100);
      case 'Medium':
      case 'Moderate':
        return const Color(0xFFFFD54F);
      default:
        return const Color(0xFF81C784);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = selected;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 300,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          FilledButton.icon(
            onPressed: () => widget.update(() {
              final n = PlannedEncounter(name: 'Encounter ${camp.encounters.length + 1}');
              camp.encounters.add(n);
              selectedId = n.id;
            }),
            icon: const Icon(Icons.add),
            label: const Text('NEW ENCOUNTER'),
          ),
          const SizedBox(height: 8),
          if (camp.encounters.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Plan fights before the session. Pick monsters, check how hard it is for your party, '
                  'then start it with one click.', style: TextStyle(color: RK.grey)),
            ),
          for (final x in camp.encounters)
            ListTile(
              selected: x.id == e?.id,
              selectedTileColor: RK.redDark,
              title: Text(x.name),
              subtitle: Text(rate(x).difficulty, style: TextStyle(color: _colour(rate(x).difficulty))),
              onTap: () => setState(() => selectedId = x.id),
            ),
        ]),
      ),
      const VerticalDivider(width: 1),
      Expanded(child: e == null ? const SizedBox() : _editor(e)),
    ]);
  }

  Widget _editor(PlannedEncounter e) {
    final r = rate(e);
    final results = search.trim().length < 2
        ? <Monster>[]
        : widget.content.monsters
            .where((m) =>
                m.name.toLowerCase().contains(search.toLowerCase()) || m.type.toLowerCase().contains(search.toLowerCase()))
            .take(30)
            .toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      GamePanel(
        title: 'Encounter',
        trailing: TextButton.icon(
          onPressed: () => widget.update(() {
            camp.encounters.remove(e);
            selectedId = null;
          }),
          icon: const Icon(Icons.delete_outline),
          label: const Text('DELETE'),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextFormField(
            key: ValueKey('enc-name-${e.id}'),
            initialValue: e.name,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (v) => widget.update(() => e.name = v),
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey('enc-notes-${e.id}'),
            initialValue: e.notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Notes (where, tactics, treasure)'),
            onChanged: (v) => widget.update(() => e.notes = v),
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Text('Battle map: '),
            const SizedBox(width: 8),
            DropdownButton<String?>(
              value: camp.battleMaps.any((m) => m.id == e.battleMapId) ? e.battleMapId : null,
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('None')),
                for (final m in camp.battleMaps) DropdownMenuItem<String?>(value: m.id, child: Text(m.name)),
              ],
              onChanged: (v) => widget.update(() => e.battleMapId = v),
            ),
          ]),
          const Text('With a map picked, SEND TO INITIATIVE also opens it and puts everyone on it.',
              style: TextStyle(color: RK.grey, fontSize: 12)),
        ]),
      ),
      GamePanel(
        title: 'Difficulty',
        highlight: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.thresholds.isEmpty ? 'Unknown' : r.difficulty,
              style: TextStyle(fontFamily: titleFont, fontSize: 26, fontWeight: FontWeight.w700, color: _colour(r.difficulty))),
          Text(r.summary, style: const TextStyle(color: RK.grey, fontSize: 12)),
          Text(
              widget.partyLevels.isEmpty
                  ? 'Tick heroes on the Party tab (or have players join) to rate the fight.'
                  : 'Party: ${widget.partyLevels.length} heroes, levels ${widget.partyLevels.join(', ')} · '
                      '${camp.rules == '2024' ? '2024 XP budget' : '2014 encounter guide'}',
              style: const TextStyle(color: RK.grey, fontSize: 12)),
        ]),
      ),
      GamePanel(
        title: 'Monsters',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final entry in e.monsters.entries.toList())
            Builder(builder: (context) {
              final m = widget.content.monsterById(entry.key);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m?.name ?? entry.key),
                subtitle: Text(m == null ? 'Not in this ruleset' : 'CR ${m.crLabel} · ${m.xp} XP each · AC ${m.ac} · HP ${m.hp}'),
                onTap: m == null ? null : () => widget.onShowMonster(m),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () => widget.update(() {
                      if (entry.value <= 1) {
                        e.monsters.remove(entry.key);
                      } else {
                        e.monsters[entry.key] = entry.value - 1;
                      }
                    }),
                  ),
                  Text('${entry.value}', style: Theme.of(context).textTheme.titleMedium),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => widget.update(() => e.monsters[entry.key] = entry.value + 1),
                  ),
                ]),
              );
            }),
          const SizedBox(height: 8),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Add a monster: type a name or type'),
            onChanged: (v) => setState(() => search = v),
          ),
          for (final m in results)
            ListTile(
              dense: true,
              title: Text(m.name),
              subtitle: Text('CR ${m.crLabel} · ${m.xp} XP · ${m.type}'),
              trailing: IconButton(
                icon: const Icon(Icons.add_circle, color: RK.red),
                onPressed: () => widget.update(() => e.monsters[m.id] = (e.monsters[m.id] ?? 0) + 1),
              ),
              onTap: () => widget.onShowMonster(m),
            ),
        ]),
      ),
      GamePanel(
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(
            onPressed: e.monsters.isEmpty ? null : () => widget.onStart(e, rollHp),
            icon: const Icon(Icons.play_arrow),
            label: const Text('SEND TO INITIATIVE'),
          ),
          FilterChip(
            label: const Text('Roll monster HP'),
            selected: rollHp,
            onSelected: (v) => setState(() => rollHp = v),
            tooltip: 'Roll each monster\'s Hit Dice instead of using the average.',
          ),
          const Text('Adds the party and these monsters, and rolls monster initiative.',
              style: TextStyle(color: RK.grey, fontSize: 12)),
        ]),
      ),
    ]);
  }
}
