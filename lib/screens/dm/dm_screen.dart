import 'package:flutter/material.dart';

import '../../character.dart';
import '../../content.dart';
import '../../dice.dart';
import '../../net/party_link.dart';
import '../../rules.dart';
import '../../starter.dart';
import '../../storage.dart';
import '../../theme.dart';
import '../../widgets/game.dart';
import '../../widgets/roll_dialog.dart';
import '../../widgets/roll_log.dart';
import '../sheet_screen.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../battle/battle.dart';
import 'battle_tab.dart';
import 'campaign.dart';
import 'encounters_tab.dart';
import 'journal_tab.dart';
import 'log_tab.dart';
import 'loot_panel.dart';
import 'maps_tab.dart';
import 'monster_actions.dart';
import 'monster_view.dart';
import 'tables_tab.dart';

/// DM mode: party overview, initiative tracker, monsters and notes.
class DmScreen extends StatefulWidget {
  const DmScreen({super.key});

  @override
  State<DmScreen> createState() => _DmScreenState();
}

class _DmScreenState extends State<DmScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 10, vsync: this);

  /// Monsters whose actions are open in the initiative list.
  final expanded = <String>{};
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
    host?.onPlayerMove = _playerMoved;
    localAddresses().then((a) {
      if (mounted) setState(() => addresses = a);
    });
  }

  @override
  void dispose() {
    host?.changes.removeListener(_hostChanged);
    tabs.dispose();
    super.dispose();
  }

  int _knownPlayers = 0;

  void _hostChanged() {
    if (mounted) setState(() {});
    // Someone joined: send them the battle map picture too.
    final n = host?.players.length ?? 0;
    if (n > _knownPlayers) _sentImageFor = null;
    _knownPlayers = n;
    _broadcastBattle();
  }

  // ---------- Battle map ----------

  String? _sentImageFor;
  Timer? _battleTimer;

  /// Sends the battle map to players over the Wi-Fi and to the TV window.
  void _broadcastBattle() {
    final camp = campaign;
    if (camp == null) return;
    final m = camp.activeBattle;
    final h = host;
    if (m == null) {
      h?.sendToAll({'type': 'battleOff'});
      return;
    }
    final view = buildBattleView(camp, m, content, party).forPlayers();
    if (h != null) {
      if (_sentImageFor != m.id) {
        _sentImageFor = m.id;
        String? img;
        try {
          if (m.imagePath != null) img = base64Encode(File(m.imagePath!).readAsBytesSync());
        } catch (_) {}
        h.sendToAll({'type': 'battleImage', 'id': m.id, 'image': img});
      }
      h.sendToAll({'type': 'battle', 'view': view.toJson()});
    }
    if (playerWindowMode == 'battle' && playerWindowOpen) writePlayerView(battle: view, battleImage: m.imagePath);
  }

  Future<void> _showBattleOnTv() async {
    final camp = campaign!;
    final m = camp.activeBattle;
    if (m == null) return;
    await writePlayerView(battle: buildBattleView(camp, m, content, party).forPlayers(), battleImage: m.imagePath);
    await openPlayerWindow(context);
  }

  /// A player dragged their token on their own device.
  void _playerMoved(String characterId, Map<String, dynamic> msg) {
    final camp = campaign;
    final m = camp?.activeBattle;
    if (camp == null || m == null) return;
    final t = m.tokenById(msg['token'] as String?);
    final x = (msg['x'] as num?)?.toInt();
    final y = (msg['y'] as num?)?.toInt();
    if (t == null || x == null || y == null) return;
    final v = buildBattleView(camp, m, content, party);
    final owner = t.characterId ?? camp.combatants.where((c) => c.id == t.combatantId).firstOrNull?.characterId;
    if (owner != characterId || v.activeTokenId != t.id) return;
    final left = (v.speed[t.id] ?? 30) - t.movedFt;
    final cost = m.reachable(t, left < 0 ? 0 : left)[cellKey(x, y)];
    if (cost == null) return;
    _update(() {
      if (m.approveMoves) {
        m.pending = {'token': t.id, 'x': x, 'y': y};
      } else {
        t.movedFt += cost;
        t.x = x;
        t.y = y;
      }
    });
    if (m.approveMoves) _snack('${t.name} wants to move. Accept it on the Battle tab.');
    _broadcastBattle();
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
    h.onPlayerMove = _playerMoved;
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
    if (camp == null) return;
    if (r.natural == 20 && !r.label.endsWith(': Initiative')) {
      final who = r.label.split(':').first;
      _update(() => camp.addLog('crit', '$who rolled a natural 20 (${r.label.split(':').skip(1).join(':').trim()}).', source: who));
    }
    if (!r.label.endsWith(': Initiative')) return;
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

  /// Loads "The Drowned Lantern" and its four heroes in place of the campaign.
  Future<void> _loadStarter() async {
    final camp = campaign;
    final hasWork = camp != null && (camp.journal.isNotEmpty || camp.encounters.isNotEmpty || camp.log.isNotEmpty);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('THE DROWNED LANTERN'),
        content: SizedBox(
          width: 460,
          child: Text('A short starter adventure for a first-time DM, with four ready-made level 10 heroes, '
              'four fights with their own battle maps, and every scene written out so you can read it out loud.\n\n'
              '${hasWork ? 'This replaces your current campaign. A backup copy of it is saved first, in the Mead Hall folder.\n\n' : ''}'
              'Your heroes are not touched. The four starter heroes are added next to them.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('LOAD IT')),
        ],
      ),
    );
    if (ok != true) return;
    final backup = await Starter.loadAdventure();
    await _load();
    if (!mounted) return;
    tabs.animateTo(6);
    _snack('The Drowned Lantern is loaded. Start with the page "0. START HERE" in the Journal.'
        '${backup == null ? '' : ' Your old campaign was saved as ${backup.split(Platform.pathSeparator).last}.'}');
  }

  void _save() {
    final c = campaign;
    if (c != null) CampaignStorage.save(c.toJson());
  }

  void _update(VoidCallback f) {
    setState(f);
    _save();
    // HP, conditions and turns show on the battle map: send it shortly after changes.
    if (campaign?.activeBattle != null) {
      _battleTimer?.cancel();
      _battleTimer = Timer(const Duration(milliseconds: 250), _broadcastBattle);
    }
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
      length: 10,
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
          TextButton.icon(onPressed: _loadStarter, icon: const Icon(Icons.auto_stories), label: const Text('STARTER ADVENTURE')),
          IconButton(tooltip: 'Reload heroes', onPressed: _load, icon: const Icon(Icons.refresh)),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(controller: tabs, isScrollable: true, tabs: const [
          Tab(text: 'PARTY'),
          Tab(text: 'ENCOUNTERS'),
          Tab(text: 'INITIATIVE'),
          Tab(text: 'BATTLE'),
          Tab(text: 'MONSTERS'),
          Tab(text: 'LOG'),
          Tab(text: 'JOURNAL'),
          Tab(text: 'TABLES'),
          Tab(text: 'MAPS'),
          Tab(text: 'NOTES'),
        ]),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: TabBarView(controller: tabs, children: [
                _partyTab(),
                EncountersTab(
                  camp: camp,
                  content: content,
                  partyLevels: [for (final ch in party) ch.level],
                  update: _update,
                  onStart: _startEncounter,
                  onShowMonster: _showMonster,
                ),
                _initiativeTab(),
                BattleTab(
                  camp: camp,
                  content: content,
                  party: party,
                  update: _update,
                  onBroadcast: _broadcastBattle,
                  onShowOnTv: _showBattleOnTv,
                ),
                _monstersTab(),
                LogTab(camp: camp, update: _update),
                JournalTab(key: ObjectKey(camp), camp: camp, update: _update, onFight: (e) => _startEncounter(e, false)),
                TablesTab(camp: camp, update: _update, onSend: host == null ? null : (t) => host!.handout(t)),
                MapsTab(camp: camp, update: _update),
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
        if (camp.journal.isEmpty && camp.encounters.isEmpty)
          GamePanel(
            title: 'Never been a DM before?',
            highlight: true,
            child: Row(children: [
              const Expanded(
                child: Text('Load the starter adventure, The Drowned Lantern. It comes with four ready-made level 10 '
                    'heroes, the fights already set up, and a step-by-step guide to running your first game.'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(onPressed: _loadStarter, icon: const Icon(Icons.auto_stories), label: const Text('LOAD THE STARTER ADVENTURE')),
            ]),
          ),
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
        const SizedBox(height: 12),
        LootPanel(camp: camp, party: party, update: _update),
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
          Text('Level ${ch.level} ${s.species?.name ?? ''} ${s.classLabel}',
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

  int _monsterHp(Monster m, bool roll) {
    if (!roll) return m.hp;
    try {
      final expr = m.hitDice.contains('(') ? m.hitDice.split('(').last.replaceAll(')', '') : m.hitDice;
      final r = appRoll('${m.name} HP', DiceExpr.parse(expr.replaceAll(' ', '')));
      return r.total < 1 ? 1 : r.total;
    } catch (_) {
      return m.hp;
    }
  }

  void _startEncounter(PlannedEncounter e, bool rollHp) {
    final camp = campaign!;
    _addParty();
    _update(() {
      e.monsters.forEach((id, n) {
        final m = content.monsterById(id);
        if (m == null) return;
        final existing = camp.combatants.where((c) => c.monsterId == m.id).length;
        for (var i = 0; i < n; i++) {
          final hp = _monsterHp(m, rollHp);
          camp.combatants.add(Combatant(
            name: n + existing > 1 ? '${m.name} ${existing + i + 1}' : m.name,
            kind: 'monster',
            monsterId: m.id,
            initMod: m.initiativeMod,
            hp: hp,
            maxHp: hp,
            ac: m.ac,
          ));
        }
      });
      camp.addLog('note', 'Encounter ready: ${e.name}.');
    });
    _rollMonsterInitiative();
    final map = camp.battleMaps.where((m) => m.id == e.battleMapId).firstOrNull;
    if (map != null) {
      _update(() {
        camp.activeBattleId = map.id;
        placeInitiativeTokens(map, camp, content);
      });
    }
    tabs.animateTo(2);
    _snack('${e.name} is in the initiative list${map == null ? '' : ' and everyone is on the "${map.name}" battle map'}. '
        'Players roll their initiative, then press START COMBAT.');
  }

  void _endCombat() {
    final camp = campaign!;
    _update(() {
      final defeated = camp.combatants.where((c) => c.kind == 'monster' && c.hp <= 0).length;
      camp.addLog('end', 'Combat ended after ${camp.round} round${camp.round == 1 ? '' : 's'}'
          '${defeated > 0 ? ', $defeated foe${defeated == 1 ? '' : 's'} down' : ''}.', amount: camp.round);
      camp.combatants.removeWhere((c) => c.kind == 'monster');
      for (final c in camp.combatants) {
        c.timers.clear();
      }
      camp.round = 0;
      camp.turn = 0;
    });
  }

  /// Damage with who did it (defaults to whoever's turn it is).
  Future<(int, String?)?> _askDamage(Combatant target) async {
    final camp = campaign!;
    final ctrl = TextEditingController();
    final current = camp.round > 0 && camp.turn < camp.combatants.length ? camp.combatants[camp.turn] : null;
    String? from = current != null && current.id != target.id ? current.name : null;
    final res = await showDialog<(int, String?)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Damage to ${target.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              onSubmitted: (t) => Navigator.pop(ctx, (int.tryParse(t) ?? 0, from)),
            ),
            const SizedBox(height: 8),
            DropdownButton<String?>(
              value: from,
              isExpanded: true,
              hint: const Text('From who? (for the log)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Not saying / a trap')),
                for (final c in camp.combatants)
                  if (c.id != target.id) DropdownMenuItem<String?>(value: c.name, child: Text(c.name)),
              ],
              onChanged: (v) => setD(() => from = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
            FilledButton(onPressed: () => Navigator.pop(ctx, (int.tryParse(ctrl.text) ?? 0, from)), child: const Text('OK')),
          ],
        ),
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _addTimer(Combatant c, {String? condition}) async {
    final label = TextEditingController(text: condition ?? '');
    int? rounds = condition == null ? 10 : null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(condition == null ? 'TIMED EFFECT ON ${c.name.toUpperCase()}' : '${condition.toUpperCase()}: HOW LONG?'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (condition == null)
                TextField(controller: label, autofocus: true, decoration: const InputDecoration(labelText: 'Effect (Bless, Hold Person...)')),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (condition != null) ChoiceChip(label: const Text('Until removed'), selected: rounds == null, onSelected: (_) => setD(() => rounds = null)),
                for (final (l, r) in const [('1 round', 1), ('2 rounds', 2), ('1 minute', 10), ('10 minutes', 100)])
                  ChoiceChip(label: Text(l), selected: rounds == r, onSelected: (_) => setD(() => rounds = r)),
              ]),
              const SizedBox(height: 6),
              const Text('It counts down at the start of each of its turns.', style: TextStyle(color: RK.grey, fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    final text = label.text.trim();
    label.dispose();
    if (ok != true) return;
    final camp = campaign!;
    _update(() {
      if (condition != null) {
        if (!c.conditions.contains(condition)) c.conditions.add(condition);
        if (rounds != null) c.timers.add(EffectTimer(condition, rounds!, condition: true));
        camp.addLog('condition', '${c.name} is ${condition.toLowerCase()}${rounds != null ? ' for ${_roundsText(rounds!)}' : ''}.',
            target: c.name);
      } else if (text.isNotEmpty && rounds != null) {
        c.timers.add(EffectTimer(text, rounds!));
        camp.addLog('condition', '$text on ${c.name} for ${_roundsText(rounds!)}.', target: c.name);
      }
    });
  }

  String _roundsText(int r) => r >= 10 && r % 10 == 0 ? '${r ~/ 10} minute${r == 10 ? '' : 's'}' : '$r round${r == 1 ? '' : 's'}';

  /// Start of a creature's turn: timers tick, recharge rolls, legendary actions come back.
  void _startOfTurn(Combatant c) {
    final camp = campaign!;
    final notes = <String>[];
    final ended = c.tickTimers();
    for (final e in ended) {
      camp.addLog('condition', '$e on ${c.name} ended.', target: c.name);
      notes.add('$e ended');
    }
    c.legendaryUsed = 0;
    for (final b in camp.battleMaps) {
      for (final t in b.tokens) {
        if (t.combatantId == c.id || (c.characterId != null && t.characterId == c.characterId)) t.movedFt = 0;
      }
      b.pending = null;
    }
    for (final name in c.used.keys.toList()) {
      final on = rechargeOn(name);
      if (on == null) continue;
      final r = rollDie(6);
      if (r >= on) {
        c.used.remove(name);
        notes.add('${name.replaceAll(RegExp(r'\s*\(.*\)'), '')} recharged (rolled $r)');
      } else {
        notes.add('${name.replaceAll(RegExp(r'\s*\(.*\)'), '')} didn\'t recharge (rolled $r)');
      }
    }
    if (c.kind == 'monster') expanded.add(c.id);
    if (notes.isNotEmpty) _snack('${c.name}: ${notes.join('; ')}.');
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
        camp.addLog('start', 'Combat started: ${camp.combatants.map((c) => c.name).join(', ')}.');
      } else {
        camp.turn++;
        if (camp.turn >= camp.combatants.length) {
          camp.turn = 0;
          camp.round++;
        }
      }
      _startOfTurn(camp.combatants[camp.turn]);
    });
    final now = camp.combatants[camp.turn];
    host?.announceTurn(now.name, now.characterId);
    _broadcastBattle();
  }

  Widget _initiativeTab() {
    final camp = campaign!;
    final monsters = camp.combatants.where((c) => c.kind == 'monster').toList();
    final rating = rateEncounter([for (final ch in party) ch.level],
        [for (final m in monsters) content.monsterById(m.monsterId)?.xp ?? 0], camp.rules);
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
              if (camp.round > 0)
                OutlinedButton.icon(onPressed: _endCombat, icon: const Icon(Icons.flag), label: const Text('END COMBAT')),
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
            if (monsters.isNotEmpty)
              Text(rating.thresholds.isEmpty
                  ? 'Tick your party on the Party tab to see how hard this fight is.'
                  : 'Difficulty: ${rating.summary}',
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
       Row(children: [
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
          child: InkWell(
            onTap: m == null
                ? null
                : () => setState(() => expanded.contains(c.id) ? expanded.remove(c.id) : expanded.add(c.id)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(c.name, style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700, fontSize: 16))),
                if (m != null) Icon(expanded.contains(c.id) ? Icons.expand_less : Icons.expand_more, size: 18, color: RK.grey),
              ]),
              Text('AC ${c.ac}${m != null ? ' · CR ${m.crLabel}' : ''}${c.conditions.isNotEmpty ? ' · ${c.conditions.join(', ')}' : ''}',
                  style: const TextStyle(color: RK.grey, fontSize: 12)),
              if (c.timers.isNotEmpty)
                Text(c.timers.map((t) => '${t.label} ${_roundsText(t.rounds)}').join(' · '),
                    style: const TextStyle(color: Color(0xFFFFC107), fontSize: 12)),
            ]),
          ),
        ),
        Expanded(flex: 3, child: HealthBar(current: c.hp, max: c.maxHp)),
        IconButton(
          tooltip: 'Damage',
          icon: const Icon(Icons.remove_circle, color: RK.red),
          onPressed: () async {
            final res = await _askDamage(c);
            if (res == null || res.$1 <= 0) return;
            final (v, from) = res;
            final wasUp = c.hp > 0;
            _update(() {
              c.hp = (c.hp - v) < 0 ? 0 : c.hp - v;
              camp.addLog('damage', '${from != null ? '$from hit ${c.name}' : '${c.name} took damage'} for $v (${c.hp} HP left).',
                  amount: v, source: from, target: c.name);
              if (wasUp && c.hp == 0) {
                camp.addLog('down', '${c.name} ${c.kind == 'pc' ? 'went down' : 'was defeated'}${from != null ? ' by $from' : ''}.',
                    source: c.kind, target: c.name);
              }
            });
            await _syncPc(c);
          },
        ),
        IconButton(
          tooltip: 'Heal',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () async {
            final v = await _askNumber('Heal ${c.name}');
            if (v != null && v > 0) {
              _update(() {
                c.hp = (c.hp + v) > c.maxHp ? c.maxHp : c.hp + v;
                camp.addLog('heal', '${c.name} healed $v (${c.hp} HP).', amount: v, target: c.name);
              });
            }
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
            } else if (v == 'timer') {
              _addTimer(c);
            } else if (v.startsWith('cond:')) {
              final name = v.substring(5);
              if (c.conditions.contains(name)) {
                _update(() {
                  c.conditions.remove(name);
                  c.timers.removeWhere((t) => t.condition && t.label == name);
                  camp.addLog('condition', '${c.name} is no longer ${name.toLowerCase()}.', target: c.name);
                });
              } else {
                _addTimer(c, condition: name);
              }
            }
          },
          itemBuilder: (_) => [
            if (m != null) const PopupMenuItem(value: 'view', child: Text('Stat block')),
            const PopupMenuItem(value: 'timer', child: Text('Add a timed effect...')),
            for (final cond in content.conditions)
              CheckedPopupMenuItem(
                  value: 'cond:${cond.name}', checked: c.conditions.contains(cond.name), child: Text(cond.name)),
            const PopupMenuItem(value: 'remove', child: Text('Remove')),
          ],
        ),
      ]),
        if (m != null && expanded.contains(c.id))
          Padding(
            padding: const EdgeInsets.only(left: 60, top: 6),
            child: MonsterActions(
              monster: m,
              combatant: c,
              name: c.name,
              onChanged: () => _update(() {}),
              onRolled: (label, r) {
                if (r.natural == 20) {
                  _update(() => camp.addLog('crit', '${c.name} rolled a critical hit ($label).', source: c.name));
                } else if (label.endsWith('attack')) {
                  _update(() => camp.addLog('attack', '${c.name}: $label ${r.total}.', source: c.name));
                }
              },
            ),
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
