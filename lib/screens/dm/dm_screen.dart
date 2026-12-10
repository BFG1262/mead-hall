import 'package:flutter/material.dart';

import '../../character.dart';
import '../../content.dart';
import '../../dice.dart';
import '../../net/party_link.dart';
import '../../rules.dart';
import '../../storage.dart';
import '../../theme.dart';
import '../../widgets/game.dart';
import '../../widgets/roll_dialog.dart';
import '../../widgets/roll_log.dart';
import '../sheet_screen.dart';
import 'campaign.dart';
import 'monster_view.dart';

/// DM mode: party overview, initiative tracker, monsters and notes.
class DmScreen extends StatefulWidget {
  const DmScreen({super.key});

  @override
  State<DmScreen> createState() => _DmScreenState();
}

class _DmScreenState extends State<DmScreen> {
  Campaign? campaign;
  List<Character> characters = [];
  String monsterSearch = '';
  String crFilter = 'Any';

  RuleSet get content => Content.of(campaign?.rules ?? '2014');

  PartyHost? get host => PartyHost.current;
  List<String> addresses = [];

  @override
  void initState() {
    super.initState();
    _load();
    host?.changes.addListener(_hostChanged);
    host?.onPlayerRoll = _playerRolled;
    localAddresses().then((a) {
      if (mounted) setState(() => addresses = a);
    });
  }

  @override
  void dispose() {
    host?.changes.removeListener(_hostChanged);
    super.dispose();
  }

  void _hostChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _startHost() async {
    final h = PartyHost(campaign?.name ?? 'Mead Hall');
    try {
      await h.start();
    } catch (e) {
      _snack('Couldn\'t start hosting: $e');
      return;
    }
    h.changes.addListener(_hostChanged);
    h.onPlayerRoll = _playerRolled;
    setState(() {});
    _snack('Hosting on port ${h.port}. Players can now join from their dashboard (Wi-Fi button).');
  }

  Future<void> _stopHost() async {
    final h = host;
    if (h == null) return;
    h.changes.removeListener(_hostChanged);
    await h.stop();
    setState(() {});
  }

  /// A player's initiative roll goes straight into the tracker.
  void _playerRolled(RollResult r) {
    final camp = campaign;
    if (camp == null || !r.label.endsWith(': Initiative')) return;
    final name = r.label.substring(0, r.label.length - ': Initiative'.length);
    for (final c in camp.combatants) {
      if (c.kind == 'pc' && c.name == name) {
        _update(() {
          c.initiative = r.total;
          if (camp.round == 0) camp.sortInitiative();
        });
        _snack('$name rolled ${r.total} for initiative.');
      }
    }
  }

  bool _isRemote(Character ch) => host?.players.containsKey(ch.id) ?? false;

  Future<void> _askForRoll() async {
    final options = <(String, String, String)>[
      ('Initiative', 'initiative', 'dex'),
      for (final a in abilityKeys) ('${abilityNames[a]} save', 'save', a),
      for (final a in abilityKeys) ('${abilityNames[a]} check', 'check', a),
      for (final sk in skills.keys) ('${skillName(sk)} check', 'skill', sk),
    ];
    final pick = await showDialog<(String, String, String)>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('ASK EVERYONE TO ROLL'),
        children: [
          SizedBox(
            width: 420,
            height: 480,
            child: ListView(children: [
              for (final o in options)
                ListTile(dense: true, title: Text(o.$1), onTap: () => Navigator.pop(ctx, o)),
            ]),
          ),
        ],
      ),
    );
    if (pick == null) return;
    host?.requestRoll(pick.$1, pick.$2, pick.$3);
    _snack('Asked the party for: ${pick.$1}. Their rolls show in the roll log.');
  }

  Future<void> _sendHandout() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SEND A HANDOUT'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: ctrl,
            maxLines: 8,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'A letter, a riddle, what they see in the room...'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('SEND TO PARTY')),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.trim().isEmpty) return;
    host?.handout(text.trim());
    _snack('Handout sent.');
  }

  Future<void> _load() async {
    final data = await CampaignStorage.load();
    final chars = await Storage.loadAll();
    if (!mounted) return;
    setState(() {
      campaign = Campaign.fromJson(data);
      characters = chars;
    });
  }

  void _save() {
    final c = campaign;
    if (c != null) CampaignStorage.save(c.toJson());
  }

  void _update(VoidCallback f) {
    setState(f);
    _save();
  }

  List<Character> get party => [
        ...characters.where((c) => campaign!.partyIds.contains(c.id)),
        ...?host?.players.values.map((p) => p.character),
      ];

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<int?> _askNumber(String title, {String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (t) => Navigator.pop(ctx, int.tryParse(t)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)), child: const Text('OK')),
        ],
      ),
    );
    ctrl.dispose();
    return v;
  }

  @override
  Widget build(BuildContext context) {
    final camp = campaign;
    if (camp == null) {
      return const GameScaffold(title: 'Dungeon Master', body: Center(child: CircularProgressIndicator()));
    }
    return DefaultTabController(
      length: 4,
      child: GameScaffold(
        title: 'Dungeon Master',
        actions: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '2014', label: Text('2014')),
              ButtonSegment(value: '2024', label: Text('2024')),
            ],
            selected: {camp.rules},
            onSelectionChanged: (v) => _update(() => camp.rules = v.first),
          ),
          const SizedBox(width: 8),
          if (host == null)
            FilledButton.icon(
              onPressed: _startHost,
              icon: const Icon(Icons.wifi_tethering),
              label: const Text('HOST ON WI-FI'),
            )
          else
            TextButton.icon(
              onPressed: _stopHost,
              icon: const Icon(Icons.wifi_tethering, color: RK.red),
              label: Text('LIVE ${addresses.isEmpty ? '' : addresses.first}:${host!.port} · '
                  '${host!.players.length} PLAYERS · STOP'),
            ),
          IconButton(tooltip: 'Reload heroes', onPressed: _load, icon: const Icon(Icons.refresh)),
          const SizedBox(width: 8),
        ],
        bottom: const TabBar(tabs: [
          Tab(text: 'PARTY'),
          Tab(text: 'INITIATIVE'),
          Tab(text: 'MONSTERS'),
          Tab(text: 'NOTES'),
        ]),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: TabBarView(children: [
                _partyTab(),
                _initiativeTab(),
                _monstersTab(),
                _notesTab(),
              ]),
            ),
            const VerticalDivider(width: 1),
            const SizedBox(width: 290, child: RollLogPanel()),
          ],
        ),
      ),
    );
  }

  // ---------- Party ----------

  Widget _partyTab() {
    final camp = campaign!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GamePanel(
          title: 'Who is playing?',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                host == null
                    ? 'Tick the heroes on this PC that are in tonight\'s party, or click HOST ON WI-FI so '
                        'players can join from their own PCs.'
                    : 'Hosting. Players join from their dashboard with the Wi-Fi button '
                        '(address ${addresses.join(' or ')} port ${host!.port}). Joined: '
                        '${host!.players.values.map((p) => p.character.name).join(', ').isEmpty ? 'nobody yet' : host!.players.values.map((p) => p.character.name).join(', ')}',
                style: const TextStyle(color: RK.grey)),
            if (host != null) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                FilledButton.icon(onPressed: _askForRoll, icon: const Icon(Icons.casino), label: const Text('ASK FOR A ROLL')),
                OutlinedButton.icon(onPressed: _sendHandout, icon: const Icon(Icons.mail), label: const Text('SEND HANDOUT')),
              ]),
            ],
            const SizedBox(height: 8),
            if (characters.isEmpty) const Text('No heroes on this PC yet.'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final ch in characters)
                FilterChip(
                  label: Text('${ch.name} (${ch.rules})'),
                  selected: camp.partyIds.contains(ch.id),
                  onSelected: (on) => _update(() {
                    if (on) {
                      camp.partyIds.add(ch.id);
                    } else {
                      camp.partyIds.remove(ch.id);
                    }
                  }),
                ),
            ]),
          ]),
        ),
        Wrap(spacing: 12, runSpacing: 12, children: [for (final ch in party) _partyCard(ch)]),
      ],
    );
  }

  Widget _partyCard(Character ch) {
    final s = Sheet(ch);
    final theme = Theme.of(context);
    Future<void> changeHp(bool damage) async {
      final v = await _askNumber(damage ? 'Damage to ${ch.name}' : 'Heal ${ch.name}');
      if (v == null || v <= 0) return;
      setState(() {
        if (damage) {
          var left = v;
          if (ch.hpTemp > 0) {
            final used = left < ch.hpTemp ? left : ch.hpTemp;
            ch.hpTemp -= used;
            left -= used;
          }
          final hp = s.hpCurrent - left;
          ch.hpCurrent = hp < 0 ? 0 : hp;
        } else {
          final hp = s.hpCurrent + v;
          ch.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
        }
      });
      if (_isRemote(ch)) {
        host!.setHp(ch.id, ch.hpCurrent!);
      } else {
        await Storage.save(ch);
      }
    }

    return SizedBox(
      width: 330,
      child: GamePanel(
        highlight: s.hpCurrent == 0,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ch.name, style: theme.textTheme.titleLarge),
          Text('Level ${ch.level} ${s.species?.name ?? ''} ${s.charClass?.name ?? ''}',
              style: const TextStyle(color: RK.grey)),
          const SizedBox(height: 8),
          HealthBar(current: s.hpCurrent, max: s.maxHp, temp: ch.hpTemp),
          const SizedBox(height: 8),
          Wrap(spacing: 14, children: [
            Text('AC ${s.armorClass}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('Passive Perception ${s.passivePerception}'),
            Text('Speed ${s.speed}'),
            if (s.isCaster) Text('Spell DC ${s.spellSaveDc}'),
          ]),
          if (ch.conditions.isNotEmpty)
            Text('Conditions: ${ch.conditions.join(', ')}', style: const TextStyle(color: Color(0xFFFF8A8A))),
          if (ch.concentration != null)
            Text('Concentrating: ${s.content.spellById(ch.concentration!)?.name ?? 'a spell'}',
                style: const TextStyle(color: Color(0xFFFFC107))),
          if (s.isCaster)
            Text('Slots: ${[for (var i = 0; i < s.spellSlots.length; i++) if (s.spellSlots[i] > 0) 'L${i + 1} ${s.slotsLeft(i + 1)}/${s.spellSlots[i]}'].join('  ')}',
                style: const TextStyle(fontSize: 12, color: RK.grey)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            FilledButton.tonal(onPressed: () => changeHp(true), child: const Text('DAMAGE')),
            FilledButton.tonal(onPressed: () => changeHp(false), child: const Text('HEAL')),
            IconButton(
              tooltip: 'Print character sheet',
              icon: const Icon(Icons.print),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SheetScreen(character: ch))),
            ),
          ]),
        ]),
      ),
    );
  }

  // ---------- Initiative ----------

  void _addParty() {
    final camp = campaign!;
    _update(() {
      for (final ch in party) {
        if (camp.combatants.any((c) => c.characterId == ch.id)) continue;
        final s = Sheet(ch);
        camp.combatants.add(Combatant(
          name: ch.name,
          kind: 'pc',
          characterId: ch.id,
          initMod: s.initiative,
          hp: s.hpCurrent,
          maxHp: s.maxHp,
          ac: s.armorClass,
        ));
      }
    });
  }

  void addMonster(Monster m, int count) {
    final camp = campaign!;
    _update(() {
      final existing = camp.combatants.where((c) => c.monsterId == m.id).length;
      for (var i = 0; i < count; i++) {
        camp.combatants.add(Combatant(
          name: count + existing > 1 ? '${m.name} ${existing + i + 1}' : m.name,
          kind: 'monster',
          monsterId: m.id,
          initMod: m.initiativeMod,
          hp: m.hp,
          maxHp: m.hp,
          ac: m.ac,
        ));
      }
    });
    _snack('Added $count ${m.name} to the encounter.');
  }

  void _rollMonsterInitiative() {
    final camp = campaign!;
    _update(() {
      for (final c in camp.combatants) {
        if (c.kind == 'monster') c.initiative = rollDie(20) + c.initMod;
      }
      camp.sortInitiative();
      camp.turn = 0;
    });
  }

  void _nextTurn() {
    final camp = campaign!;
    if (camp.combatants.isEmpty) return;
    _update(() {
      if (camp.round == 0) {
        camp.sortInitiative();
        camp.round = 1;
        camp.turn = 0;
      } else {
        camp.turn++;
        if (camp.turn >= camp.combatants.length) {
          camp.turn = 0;
          camp.round++;
        }
      }
    });
    final now = camp.combatants[camp.turn];
    host?.announceTurn(now.name, now.characterId);
  }

  Widget _initiativeTab() {
    final camp = campaign!;
    final monsters = camp.combatants.where((c) => c.kind == 'monster').toList();
    final xp = monsters.fold<int>(0, (a, c) => a + (content.monsterById(c.monsterId)?.xp ?? 0));
    final adjusted = (xp * encounterMultiplier(monsters.length)).round();
    final thresholds = [0, 0, 0, 0];
    for (final ch in party) {
      final t = xpThresholds[ch.level] ?? xpThresholds[1]!;
      for (var i = 0; i < 4; i++) {
        thresholds[i] += t[i];
      }
    }
    String difficulty = 'Trivial';
    const names = ['Easy', 'Medium', 'Hard', 'Deadly'];
    for (var i = 0; i < 4; i++) {
      if (adjusted >= thresholds[i] && thresholds[i] > 0) difficulty = names[i];
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GamePanel(
          title: camp.round == 0 ? 'Encounter setup' : 'Round ${camp.round}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(onPressed: _addParty, icon: const Icon(Icons.group_add), label: const Text('ADD PARTY')),
              OutlinedButton.icon(
                  onPressed: _rollMonsterInitiative,
                  icon: const Icon(Icons.casino),
                  label: const Text('ROLL MONSTER INITIATIVE')),
              FilledButton.icon(
                onPressed: _nextTurn,
                icon: Icon(camp.round == 0 ? Icons.play_arrow : Icons.skip_next),
                label: Text(camp.round == 0 ? 'START COMBAT' : 'NEXT TURN'),
              ),
              TextButton.icon(
                onPressed: () => _update(() {
                  camp.combatants.clear();
                  camp.round = 0;
                  camp.turn = 0;
                }),
                icon: const Icon(Icons.delete_sweep),
                label: const Text('CLEAR'),
              ),
            ]),
            const SizedBox(height: 8),
            if (monsters.isNotEmpty && thresholds[0] == 0)
              const Text('Tick your party on the Party tab to see how hard this fight is.',
                  style: TextStyle(color: RK.grey, fontSize: 12)),
            if (monsters.isNotEmpty && thresholds[0] > 0)
              Text('Difficulty: $difficulty  ·  Monster XP $xp (adjusted $adjusted)  ·  Party thresholds '
                  'Easy ${thresholds[0]} / Medium ${thresholds[1]} / Hard ${thresholds[2]} / Deadly ${thresholds[3]} '
                  '(2014 encounter guide)',
                  style: const TextStyle(color: RK.grey, fontSize: 12)),
            const Text('Players roll their own initiative and tell you; click a number to type it in.',
                style: TextStyle(color: RK.grey, fontSize: 12)),
          ]),
        ),
        if (camp.combatants.isEmpty)
          const GamePanel(child: Text('No one in the encounter. Add the party, then add monsters from the Monsters tab.')),
        for (var i = 0; i < camp.combatants.length; i++) _combatantRow(i),
      ],
    );
  }

  Widget _combatantRow(int i) {
    final camp = campaign!;
    final c = camp.combatants[i];
    final current = camp.round > 0 && camp.turn == i;
    final m = content.monsterById(c.monsterId);
    return GamePanel(
      highlight: current,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        InkWell(
          onTap: () async {
            final v = await _askNumber('Initiative for ${c.name}', initial: '${c.initiative}');
            if (v != null) {
              _update(() {
                c.initiative = v;
                camp.sortInitiative();
              });
            }
          },
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: current ? RK.red : RK.coal,
              border: Border.all(color: RK.red),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('${c.initiative}', style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        const SizedBox(width: 12),
        Icon(c.kind == 'pc' ? Icons.shield : Icons.pest_control, color: c.kind == 'pc' ? RK.white : RK.red),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name, style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700, fontSize: 16)),
            Text('AC ${c.ac}${m != null ? ' · CR ${m.crLabel}' : ''}${c.conditions.isNotEmpty ? ' · ${c.conditions.join(', ')}' : ''}',
                style: const TextStyle(color: RK.grey, fontSize: 12)),
          ]),
        ),
        Expanded(flex: 3, child: HealthBar(current: c.hp, max: c.maxHp)),
        IconButton(
          tooltip: 'Damage',
          icon: const Icon(Icons.remove_circle, color: RK.red),
          onPressed: () async {
            final v = await _askNumber('Damage to ${c.name}');
            if (v != null && v > 0) _update(() => c.hp = (c.hp - v) < 0 ? 0 : c.hp - v);
            await _syncPc(c);
          },
        ),
        IconButton(
          tooltip: 'Heal',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () async {
            final v = await _askNumber('Heal ${c.name}');
            if (v != null && v > 0) _update(() => c.hp = (c.hp + v) > c.maxHp ? c.maxHp : c.hp + v);
            await _syncPc(c);
          },
        ),
        PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'remove') {
              _update(() {
                camp.combatants.removeAt(i);
                if (camp.turn >= camp.combatants.length) camp.turn = 0;
              });
            } else if (v == 'view' && m != null) {
              _showMonster(m);
            } else if (v.startsWith('cond:')) {
              final name = v.substring(5);
              _update(() {
                if (c.conditions.contains(name)) {
                  c.conditions.remove(name);
                } else {
                  c.conditions.add(name);
                }
              });
            }
          },
          itemBuilder: (_) => [
            if (m != null) const PopupMenuItem(value: 'view', child: Text('Stat block')),
            for (final cond in content.conditions)
              CheckedPopupMenuItem(
                  value: 'cond:${cond.name}', checked: c.conditions.contains(cond.name), child: Text(cond.name)),
            const PopupMenuItem(value: 'remove', child: Text('Remove')),
          ],
        ),
      ]),
    );
  }

  /// Keep a player's sheet in step when the DM changes their HP in the tracker.
  Future<void> _syncPc(Combatant c) async {
    if (c.characterId == null) return;
    if (host?.players.containsKey(c.characterId) ?? false) {
      host!.setHp(c.characterId!, c.hp);
      return;
    }
    for (final ch in characters) {
      if (ch.id == c.characterId) {
        ch.hpCurrent = c.hp;
        await Storage.save(ch);
      }
    }
  }

  void _showMonster(Monster m) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: SizedBox(
          width: 720,
          height: 640,
          child: MonsterView(monster: m, onAdd: (n) => addMonster(m, n)),
        ),
      ),
    );
  }

  // ---------- Monsters ----------

  Widget _monstersTab() {
    final list = content.monsters.where((m) {
      if (monsterSearch.isNotEmpty && !m.name.toLowerCase().contains(monsterSearch.toLowerCase()) &&
          !m.type.toLowerCase().contains(monsterSearch.toLowerCase())) {
        return false;
      }
      if (crFilter != 'Any' && m.crLabel != crFilter) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.cr != b.cr ? a.cr.compareTo(b.cr) : a.name.compareTo(b.name));
    final crs = {'Any', for (final m in content.monsters) m.crLabel}.toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search monsters by name or type'),
                onChanged: (v) => setState(() => monsterSearch = v),
              ),
            ),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: crFilter,
              items: [for (final cr in crs) DropdownMenuItem(value: cr, child: Text(cr == 'Any' ? 'Any CR' : 'CR $cr'))],
              onChanged: (v) => setState(() => crFilter = v ?? 'Any'),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final m = list[i];
              return ListTile(
                leading: Container(
                  width: 48,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(border: Border.all(color: RK.red), borderRadius: BorderRadius.circular(4)),
                  child: Text('CR\n${m.crLabel}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                ),
                title: Text(m.name, style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                subtitle: Text('${m.size} ${m.type} · AC ${m.ac} · HP ${m.hp} · ${m.xp} XP'),
                trailing: IconButton(
                  tooltip: 'Add to encounter',
                  icon: const Icon(Icons.add_circle, color: RK.red),
                  onPressed: () => addMonster(m, 1),
                ),
                onTap: () => _showMonster(m),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------- Notes ----------

  Widget _notesTab() {
    final camp = campaign!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GamePanel(
          title: 'Session notes',
          child: TextFormField(
            initialValue: camp.notes,
            maxLines: 22,
            decoration: const InputDecoration(hintText: 'Story beats, NPCs, plot threads, loot handed out...'),
            onChanged: (v) {
              camp.notes = v;
              _save();
            },
          ),
        ),
        GamePanel(
          title: 'Secret roll',
          child: Row(children: [
            const Expanded(child: Text('Roll behind the screen. Only you see the result.')),
            FilledButton.icon(
              icon: const Icon(Icons.visibility_off),
              label: const Text('SECRET d20'),
              onPressed: () => showRollDialog(context,
                  label: 'DM secret roll', expr: DiceExpr.parse('1d20'), realDice: false, allowAdvantage: true),
            ),
          ]),
        ),
      ],
    );
  }
}
