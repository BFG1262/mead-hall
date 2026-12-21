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
import '../../fx/fx.dart';
import '../../widgets/cinematic_roll.dart';
import 'combat_live.dart';
import 'session_tools.dart';
import 'story_tools.dart';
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
    _load(showRecap: true);
    final h = host;
    if (h != null) _wireHost(h);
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

  void _sendFxTable([String? to]) {
    final msg = {'type': 'fxTable', ...FxCenter.dmTable.value.toJson()};
    if (to != null) {
      host?.sendTo(to, msg);
    } else {
      host?.sendToAll(msg);
    }
  }

  void _wireHost(PartyHost h) {
    FxCenter.onTableChanged = (_) => _sendFxTable();
    h.changes.removeListener(_hostChanged);
    h.changes.addListener(_hostChanged);
    h.onPlayerRoll = _playerRolled;
    h.onPlayerMove = _playerMoved;
    h.onPlayerJoined = _playerJoined;
    h.onPlayerLeft = _playerLeft;
    h.onPlayerMessage = _playerMessage;
    h.lobbyHeroes = () => [
          for (final c in characters)
            if ((campaign?.partyIds.contains(c.id) ?? false) && !(campaign?.fallen.containsKey(c.id) ?? false)) c,
        ];
  }

  String _rosterLine(Character c) {
    final s = Sheet(c);
    return '${c.name}, level ${c.level} ${s.speciesName} ${s.classLabel}';
  }

  /// A player joined: they take over the DM's copy of that hero (same hero or same name).
  void _playerJoined(Character ch) {
    final camp = campaign;
    if (camp == null) return;
    _update(() {
      camp.roster[ch.id] = _rosterLine(ch);
      if (!camp.present.contains(ch.id)) camp.present.add(ch.id);
      // A copy on this PC with the same name but another id (imported earlier): point everything at the player.
      final twin = characters
          .where((c) => c.id != ch.id && c.name.trim().toLowerCase() == ch.name.trim().toLowerCase())
          .firstOrNull;
      if (twin != null) {
        for (final cb in camp.combatants) {
          if (cb.characterId == twin.id) cb.characterId = ch.id;
        }
        for (final m in camp.battleMaps) {
          for (final t in m.tokens) {
            if (t.characterId == twin.id) t.characterId = ch.id;
          }
        }
        camp.partyIds.remove(twin.id);
        camp.roster.remove(twin.id);
      }
      for (final cb in camp.combatants) {
        if (cb.characterId == ch.id) cb.name = ch.name;
      }
      camp.addLog('note', '${ch.name} joined the game.');
    });
    Future<void>.delayed(const Duration(milliseconds: 300), () => _sendFxTable(ch.id));
    // Side quest rewards that were waiting for this hero.
    final p = camp.pending.remove(ch.id);
    if (p != null) {
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        host?.sendTo(ch.id, {
          'type': 'loot',
          'gold': p['gold'] ?? 0,
          'items': p['items'] ?? [],
          'xp': p['xp'] ?? 0,
          'levels': 0,
        });
        final story = '${p['story'] ?? ''}'.trim();
        if (story.isNotEmpty) host?.handout('While you were away...\n\n$story', to: ch.id);
      });
      _save();
      _snack('${ch.name} was sent their side quest rewards.');
    } else {
      _snack('${ch.name} joined.');
    }
  }

  /// A player left (or was kicked): the hero falls back to the copy on this PC, as it was when they left.
  Future<void> _playerLeft(Character ch) async {
    final i = characters.indexWhere((c) => c.id == ch.id);
    if (i >= 0) {
      await Storage.save(ch);
      if (!mounted) return;
      setState(() => characters[i] = ch);
    }
    campaign?.addLog('note', '${ch.name} left the game.');
    _save();
  }

  // ---------- Live combat ----------

  static int _clampHp(int v, int max) => v < 0 ? 0 : (v > max ? max : v);

  /// Recent changes to hit points, newest first, for UNDO and EDIT.
  final hits = <HitRecord>[];
  String _lastTargets = '';

  /// A player's last attack was a critical hit on this creature (for the damage effect).
  final _lastCrit = <String, String>{};

  /// A line for everyone: players' screens and the TV.
  void _feed(String text, {Fx? fx}) {
    host?.sendToAll({'type': 'feed', 'text': text});
    writeFeed(text, fx: fx?.toJson());
  }

  /// Plays an effect on this screen (smaller), on the hero's own screen (full) and on the TV (with the feed line).
  void _fxFor(Combatant c, Fx fx, {bool here = true}) {
    if (here) FxCenter.play(Fx(fx.kind, type: fx.type, amount: fx.amount, text: fx.text, strength: 0.45, seed: fx.seed));
    final id = c.characterId;
    if (c.kind == 'pc' && id != null && (host?.players.containsKey(id) ?? false)) {
      host!.sendTo(id, {'type': 'fx', ...fx.toJson()});
    }
  }

  Combatant? _combatant(String? id) => campaign?.combatants.where((c) => c.id == id).firstOrNull;

  /// The creatures players can pick as a target (not hidden on the battle map).
  void _sendTargets() {
    final h = host;
    final camp = campaign;
    if (h == null || camp == null || h.players.isEmpty) return;
    final hidden = {for (final t in camp.activeBattle?.tokens ?? <MapToken>[]) if (t.hidden) t.combatantId};
    final list = [
      for (final c in camp.combatants)
        if (c.kind != 'pc' && !hidden.contains(c.id))
          {
            'id': c.id,
            'name': c.name,
            'health': c.hp <= 0 ? 'down' : (c.hp * 2 <= c.maxHp ? 'bloodied' : 'unhurt'),
          },
    ];
    final j = jsonEncode({'list': list, 'round': camp.round});
    if (j == _lastTargets) return;
    _lastTargets = j;
    h.sendToAll({'type': 'targets', 'list': list, 'round': camp.round});
  }

  /// Applies damage (or healing) straight away. The DM can undo or correct it afterwards.
  Future<HitRecord?> _hurt(Combatant c, int amount,
      {String? from,
      String what = '',
      bool heal = false,
      String? feed,
      bool snack = true,
      bool sendFeed = true,
      bool crit = false,
      bool quietHere = false,
      String type = ''}) async {
    final camp = campaign!;
    if (amount <= 0) return null;
    final before = c.hp;
    final wasUp = c.hp > 0;
    final text = heal
        ? '${c.name} healed $amount${from != null ? ' by $from' : ''}'
        : '${from ?? 'Something'} hit ${c.name}${what.isEmpty ? '' : ' with $what'} for $amount';
    _update(() {
      c.hp = heal ? _clampHp(c.hp + amount, c.maxHp) : _clampHp(c.hp - amount, 1 << 30);
      camp.addLog(heal ? 'heal' : 'damage', '$text (${c.hp} HP left).', amount: amount, source: from, target: c.name);
      if (!heal && wasUp && c.hp == 0) {
        camp.addLog('down', '${c.name} ${c.kind == 'pc' ? 'went down' : 'was defeated'}${from != null ? ' by $from' : ''}.',
            source: c.kind, target: c.name);
      }
    });
    await _syncPc(c);
    final rec = HitRecord(combatantId: c.id, targetName: c.name, before: before, amount: amount, text: text, heal: heal);
    hits.insert(0, rec);
    if (hits.length > 30) hits.removeLast();
    final down = !heal && wasUp && c.hp == 0;
    final fx = heal
        ? Fx('heal', amount: amount)
        : down && c.kind == 'pc'
            ? Fx('down', type: type, amount: amount)
            : Fx(crit ? 'crit' : 'hit', type: type.isEmpty ? Fx.typeOf(what) : type, amount: amount);
    _fxFor(c, fx, here: !quietHere);
    if (sendFeed) {
      _feed('${feed ?? '$text.'}${down ? ' ${c.name} ${c.kind == 'pc' ? 'goes down!' : 'is down!'}' : ''}', fx: fx);
    }
    if (snack && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$text. ${c.name} has ${c.hp} HP.'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'UNDO', onPressed: () => _undoHit(rec)),
      ));
    }
    return rec;
  }

  Future<void> _undoHit(HitRecord h) async {
    final c = _combatant(h.combatantId);
    if (c == null || h.undone) return;
    _update(() {
      c.hp = h.before;
      h.undone = true;
      campaign!.addLog('note', 'Undone: ${h.text}.');
    });
    await _syncPc(c);
    _feed('Correction: that ${h.heal ? 'healing' : 'hit'} on ${h.targetName} didn\'t happen.');
  }

  Future<void> _editHit(HitRecord h) async {
    final c = _combatant(h.combatantId);
    if (c == null || h.undone) return;
    final v = await _askNumber('Correct ${h.heal ? 'healing' : 'damage'} for ${h.targetName}', initial: '${h.amount}');
    if (v == null || v < 0) return;
    _update(() {
      c.hp = h.heal ? _clampHp(h.before + v, c.maxHp) : _clampHp(h.before - v, 1 << 30);
      campaign!.addLog('note', 'Corrected: ${h.targetName} ${h.heal ? 'healed' : 'took'} $v instead of ${h.amount}.');
      h.amount = v;
    });
    await _syncPc(c);
    _feed('Correction: ${h.targetName} ${h.heal ? 'was healed for' : 'took'} $v instead.');
  }

  Widget _recentHits() {
    final live = hits.where((h) => !h.undone).take(6).toList();
    if (live.isEmpty) return const SizedBox.shrink();
    return GamePanel(
      title: 'Recent hits',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Everything is applied straight away. Made a mistake? Fix it here.',
            style: TextStyle(color: RK.grey, fontSize: 12)),
        for (final h in live)
          Row(children: [
            Expanded(child: Text('${h.text}.')),
            TextButton(onPressed: () => _editHit(h), child: const Text('EDIT')),
            TextButton(onPressed: () => _undoHit(h), child: const Text('UNDO')),
          ]),
      ]),
    );
  }

  /// Who is this monster attacking?
  Future<Combatant?> _pickTarget(Combatant attacker, String what) {
    final camp = campaign!;
    final map = camp.activeBattle;
    MapToken? tokenOf(Combatant c) => map?.tokens.where((t) => t.combatantId == c.id).firstOrNull;
    final me = tokenOf(attacker);
    final options = [
      ...camp.combatants.where((c) => c.id != attacker.id && c.kind == 'pc'),
      ...camp.combatants.where((c) => c.id != attacker.id && c.kind != 'pc'),
    ];
    return showDialog<Combatant>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${attacker.name}: $what. WHO AT?'),
        content: SizedBox(
          width: 420,
          child: ListView(shrinkWrap: true, children: [
            for (final c in options)
              ListTile(
                dense: true,
                leading: Icon(c.kind == 'pc' ? Icons.shield : Icons.pest_control, color: c.kind == 'pc' ? null : RK.red),
                title: Text(c.name),
                subtitle: Text([
                  'AC ${c.ac}',
                  '${c.hp}/${c.maxHp} HP',
                  if (me != null && tokenOf(c) != null)
                    '${BattleMap.distanceFt(me.x, me.y, tokenOf(c)!.x, tokenOf(c)!.y)} ft away',
                  if (c.hp <= 0) 'down',
                ].join(' · ')),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL'))],
      ),
    );
  }

  /// A monster attacks: pick the target, roll to hit against its AC, roll and apply the damage.
  Future<void> _monsterAttack(Combatant attacker, MonsterAction a) async {
    final camp = campaign!;
    final target = await _pickTarget(attacker, a.name);
    if (target == null || !mounted) return;
    final r = await showRollDialog(context,
        label: '${attacker.name}: ${a.name} attack on ${target.name}',
        expr: DiceExpr.parse('1d20${signed(a.toHit!)}'),
        realDice: false,
        allowAdvantage: true);
    if (r == null) return;
    final res = resolveAttack(total: r.total, natural: r.natural ?? 0, ac: target.ac);
    if (!res.hit) {
      _update(() => camp.addLog('attack', '${attacker.name} missed ${target.name} with ${a.name} (${r.total}).',
          source: attacker.name, target: target.name));
      final fx = Fx('miss');
      _fxFor(target, fx);
      _feed('${attacker.name} attacks ${target.name} with ${a.name}... MISS.', fx: fx);
      _snack('${a.name}: ${r.total} against AC ${target.ac}. Miss.');
      return;
    }
    if (res.crit) _update(() => camp.addLog('crit', '${attacker.name} scored a critical hit on ${target.name}.', source: attacker.name));
    var total = 0;
    final types = <String>[];
    for (final d in a.damage) {
      final parts = d.trim().split(' ');
      var e = DiceExpr.parse(parts.first);
      if (res.crit) e = e.doubled();
      final dr = appRoll('${attacker.name}: ${a.name} damage', e);
      logRoll(dr, share: false);
      total += dr.total;
      if (parts.length > 1) types.add(parts.skip(1).join(' '));
    }
    if (a.damage.isEmpty) {
      _feed('${attacker.name} attacks ${target.name} with ${a.name}... HIT!');
      _snack('${a.name} hits ${target.name}. Read its effect in the stat block.');
      return;
    }
    await _hurt(target, total,
        from: attacker.name,
        what: a.name,
        crit: res.crit,
        type: types.isEmpty ? '' : Fx.typeOf(types.first),
        feed: '${attacker.name} attacks ${target.name} with ${a.name}... ${res.crit ? 'CRITICAL HIT' : 'HIT'} for $total'
            '${types.isEmpty ? '' : ' ${types.join(' and ')}'} damage.');
  }

  /// Multiattack: pick who each attack goes at, then roll them all at once.
  Future<void> _multiattack(Combatant attacker, Monster m) async {
    final camp = campaign!;
    final attacks = m.actions.where((a) => a.toHit != null).toList();
    if (attacks.isEmpty) return;
    final plan = multiattackPlan(m);
    final counts = {for (final a in attacks) a.name: plan[a.name] ?? 0};
    final targets = camp.combatants.where((c) => c.id != attacker.id).toList()
      ..sort((a, b) => a.kind == 'pc' && b.kind != 'pc' ? -1 : (a.kind != 'pc' && b.kind == 'pc' ? 1 : 0));
    if (targets.isEmpty) {
      _snack('There is nobody else in the fight to attack.');
      return;
    }
    // One target per attack; they all start on the nearest hero.
    final map = camp.activeBattle;
    MapToken? tokenOf(Combatant c) => map?.tokens.where((t) => t.combatantId == c.id).firstOrNull;
    final me = tokenOf(attacker);
    var first = targets.firstWhere((c) => c.kind == 'pc' && c.hp > 0, orElse: () => targets.first);
    if (me != null) {
      var best = 1 << 30;
      for (final c in targets.where((c) => c.kind == 'pc' && c.hp > 0)) {
        final tk = tokenOf(c);
        if (tk == null) continue;
        final d = BattleMap.distanceFt(me.x, me.y, tk.x, tk.y);
        if (d < best) {
          best = d;
          first = c;
        }
      }
    }
    final picks = <String, List<String>>{
      for (final a in attacks) a.name: List.filled(counts[a.name]!, first.id, growable: true),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('${attacker.name.toUpperCase()}: MULTIATTACK'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.actions.firstWhere((a) => a.name.toLowerCase() == 'multiattack').text,
                    style: const TextStyle(color: RK.grey)),
                const SizedBox(height: 10),
                for (final a in attacks) ...[
                  Row(children: [
                    Expanded(
                        child: Text('${a.name} (${signed(a.toHit!)})', style: const TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: picks[a.name]!.isEmpty ? null : () => setD(() => picks[a.name]!.removeLast()),
                    ),
                    Text('${picks[a.name]!.length}'),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: picks[a.name]!.length >= 6
                          ? null
                          : () => setD(() => picks[a.name]!
                              .add(picks[a.name]!.isEmpty ? first.id : picks[a.name]!.last)),
                    ),
                  ]),
                  for (var i = 0; i < picks[a.name]!.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(left: 16, bottom: 4),
                      child: Row(children: [
                        Text('#${i + 1} at  '),
                        DropdownButton<String>(
                          value: picks[a.name]![i],
                          items: [
                            for (final c in targets)
                              DropdownMenuItem(value: c.id, child: Text('${c.name} (AC ${c.ac})')),
                          ],
                          onChanged: (v) => setD(() => picks[a.name]![i] = v ?? picks[a.name]![i]),
                        ),
                      ]),
                    ),
                ],
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton.icon(
              onPressed: picks.values.every((l) => l.isEmpty) ? null : () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.casino),
              label: const Text('ROLL THEM ALL'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    // Roll everything first, show it, then let it land.
    final entries = <RollEntry>[];
    final outcomes = <(MonsterAction, Combatant, bool, bool, int, String)>[];
    for (final a in attacks) {
      for (final id in picks[a.name]!) {
        final target = _combatant(id);
        if (target == null) continue;
        final r = appRoll('${attacker.name}: ${a.name} at ${target.name}', DiceExpr.parse('1d20${signed(a.toHit!)}'));
        logRoll(r, share: false);
        final res = resolveAttack(total: r.total, natural: r.natural ?? 0, ac: target.ac);
        var dmg = 0;
        final types = <String>[];
        if (res.hit) {
          for (final d in a.damage) {
            final parts = d.trim().split(' ');
            var e = DiceExpr.parse(parts.first);
            if (res.crit) e = e.doubled();
            final dr = appRoll('${attacker.name}: ${a.name} damage', e);
            logRoll(dr, share: false);
            dmg += dr.total;
            if (parts.length > 1) types.add(parts.skip(1).join(' '));
          }
        }
        entries.add(RollEntry(r,
            label: '${a.name} at ${target.name}',
            verdict: res.crit ? 'CRIT' : (res.hit ? 'HIT' : 'MISS'),
            detail: res.hit ? '$dmg ${types.join(' + ')} damage' : 'needed ${target.ac}'));
        outcomes.add((a, target, res.hit, res.crit, dmg, types.isEmpty ? '' : types.first));
      }
    }
    if (FxCenter.cinematicOn) {
      await playMultiRoll(context, '${attacker.name}: Multiattack', entries);
    } else {
      FxCenter.sound('dice');
    }
    if (!mounted) return;
    final summary = <String>[];
    Fx? firstFx;
    for (final (a, target, hit, crit, dmg, type) in outcomes) {
      if (!hit) {
        _update(() => camp.addLog('attack', '${attacker.name} missed ${target.name} with ${a.name}.',
            source: attacker.name, target: target.name));
        _fxFor(target, Fx('miss'), here: false);
        summary.add('${a.name} at ${target.name}: miss');
        firstFx ??= Fx('miss');
        continue;
      }
      if (crit) _update(() => camp.addLog('crit', '${attacker.name} scored a critical hit on ${target.name}.', source: attacker.name));
      await _hurt(target, dmg,
          from: attacker.name, what: a.name, crit: crit, type: Fx.typeOf(type), snack: false, sendFeed: false);
      summary.add('${a.name} at ${target.name}: ${crit ? 'CRIT' : 'hit'} for $dmg');
      firstFx ??= Fx(crit ? 'crit' : 'hit', type: Fx.typeOf(type), amount: dmg);
    }
    _feed('${attacker.name} attacks! ${summary.join(', ')}.', fx: firstFx);
    final total = outcomes.where((o) => o.$3).fold<int>(0, (a, o) => a + o.$5);
    _snack('${attacker.name}: ${outcomes.where((o) => o.$3).length} of ${outcomes.length} hit, $total damage. '
        'Undo or fix any of it under Recent hits.');
  }

  /// Fireball and friends: everyone inside the template.
  Future<void> _areaDamage(AreaTemplate a, List<MapToken> caught) async {
    final cs = [for (final t in caught) _combatant(t.combatantId)].whereType<Combatant>().toList();
    if (cs.isEmpty) {
      _snack('Nobody in that area is in the initiative list.');
      return;
    }
    final res = await showDialog<(List<AreaHit>, String)>(
      context: context,
      builder: (_) => AreaDamageDialog(label: a.label, caught: cs, content: content, party: party),
    );
    if (res == null) return;
    final what = a.label.isEmpty ? 'the blast' : a.label;
    for (final h in res.$1) {
      await _hurt(h.target, h.damage,
          from: a.label.isEmpty ? null : a.label, what: res.$2, type: Fx.typeOf(res.$2), snack: false, sendFeed: false, quietHere: true);
    }
    final areaFx = Fx('spell', type: Fx.typeOf(res.$2).isEmpty ? 'force' : Fx.typeOf(res.$2), text: a.label.isEmpty ? null : a.label.toUpperCase());
    FxCenter.play(Fx(areaFx.kind, type: areaFx.type, text: areaFx.text, strength: 0.45, seed: areaFx.seed));
    _feed('${what[0].toUpperCase()}${what.substring(1)} hits '
        '${res.$1.map((h) => '${h.target.name} for ${h.damage}${h.saved ? ' (saved)' : ''}').join(', ')}.', fx: areaFx);
    _snack('Done. Undo or fix any of it under Recent hits on the Initiative tab.');
  }

  /// Attacks and damage that players make on their own devices.
  Future<void> _playerMessage(String characterId, Map<String, dynamic> msg) async {
    final camp = campaign;
    if (camp == null) return;
    final who = host?.players[characterId]?.character.name ?? 'A player';
    switch (msg['type']) {
      case 'attack':
        final t = _combatant(msg['target'] as String?);
        final rid = msg['rid'];
        if (t == null) {
          host?.sendTo(characterId, {'type': 'reply', 'rid': rid, 'hit': null});
          return;
        }
        final playerCrit = msg['crit'] == true;
        final res = resolveAttack(
            total: (msg['total'] as num?)?.toInt() ?? 0, natural: (msg['natural'] as num?)?.toInt() ?? 0, ac: t.ac);
        final hit = playerCrit || res.hit;
        final crit = playerCrit || res.crit;
        host?.sendTo(characterId, {'type': 'reply', 'rid': rid, 'hit': hit, 'crit': crit, 'name': t.name});
        final label = '${msg['label'] ?? 'an attack'}';
        _update(() => camp.addLog('attack', '$who ${hit ? 'hit' : 'missed'} ${t.name} with $label (${msg['total']}).',
            source: who, target: t.name));
        _feed('$who attacks ${t.name} with $label... ${hit ? (crit ? 'CRITICAL HIT!' : 'HIT!') : 'MISS.'}',
            fx: hit ? null : Fx('miss'));
        if (crit) _lastCrit[characterId] = t.id;
      case 'damage':
        final t = _combatant(msg['target'] as String?);
        final amount = (msg['amount'] as num?)?.toInt() ?? 0;
        if (t == null || amount <= 0) return;
        final label = '${msg['label'] ?? ''}';
        final wasCrit = _lastCrit.remove(characterId) == t.id;
        await _hurt(t, amount,
            from: who,
            what: label,
            crit: wasCrit,
            type: Fx.typeOf('${msg['damageType'] ?? ''}'),
            feed: '$who deals $amount damage to ${t.name}${label.isEmpty ? '' : ' ($label)'}.');
    }
  }

  void _hostChanged() {
    if (mounted) setState(() {});
    // Someone joined: send them the battle map picture too.
    final n = host?.players.length ?? 0;
    if (n > _knownPlayers) {
      _sentImageFor = null;
      _lastTargets = '';
    }
    _knownPlayers = n;
    // A player changed their own hit points: keep the tracker (and the TV) in step.
    final camp = campaign;
    var changed = false;
    if (camp != null) {
      for (final p in host?.players.values ?? <RemotePlayer>[]) {
        final sh = Sheet(p.character);
        for (final c in camp.combatants) {
          if (c.characterId != p.character.id) continue;
          if (c.hp != sh.hpCurrent || c.maxHp != sh.maxHp || c.ac != sh.armorClass) {
            c.hp = sh.hpCurrent;
            c.maxHp = sh.maxHp;
            c.ac = sh.armorClass;
            changed = true;
          }
        }
      }
    }
    if (changed) _save();
    _sendTargets();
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
    _wireHost(h);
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

  Future<void> _load({bool showRecap = false}) async {
    final data = await CampaignStorage.load();
    final chars = await Storage.loadAll();
    if (!mounted) return;
    setState(() {
      campaign = Campaign.fromJson(data);
      characters = chars;
    });
    final camp = campaign!;
    // Ticked heroes belong to the roster too.
    var changed = false;
    for (final c in chars) {
      if (camp.partyIds.contains(c.id) && !camp.roster.containsKey(c.id)) {
        camp.roster[c.id] = _rosterLine(c);
        changed = true;
      }
    }
    if (changed) _save();
    if (showRecap && lastSessionPage(camp) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showRecap();
      });
    }
  }

  // ---------- Sessions ----------

  Future<void> _showRecap() async {
    final camp = campaign!;
    await showRecapDialog(
      context,
      camp,
      onSend: host == null
          ? null
          : (text) {
              host!.handout(text);
              _snack('Recap sent to everyone who has joined.');
            },
      onTv: (text) async {
        await writePlayerView(text: text);
        if (mounted) await openPlayerWindow(context);
      },
    );
  }

  /// Ends the session: snapshot, a session page with a recap, side quests, next session.
  Future<void> _endSession() async {
    final camp = campaign!;
    final here = {for (final c in party) c.id};
    final res = await showDialog<EndSessionResult>(
      context: context,
      builder: (_) => EndSessionDialog(camp: camp, here: here),
    );
    if (res == null || !mounted) return;
    await saveSnapshot(camp, 'before end of session ${camp.session}');
    final n = camp.session;
    final now = DateTime.now();
    final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    String nameOf(String id) => camp.roster[id]?.split(',').first ?? id;
    final b = StringBuffer();
    if (res.present.isNotEmpty) b.writeln('## At the table\n${res.present.map(nameOf).join(', ')}\n');
    if (res.notes.isNotEmpty) b.writeln('## What happened\n${res.notes}\n');
    b.writeln('## Recap from the log');
    for (final line in sessionRecap(camp, n).split('\n').skip(1)) {
      b.writeln(line);
    }
    if (res.sideQuests.isNotEmpty) {
      b.writeln('\n## Side quests');
      for (final e in res.sideQuests.entries) {
        final q = e.value;
        b.writeln('- ${q.story} (${[if (q.xp > 0) '${q.xp} XP', if (q.gold > 0) '${q.gold} gp', ...q.itemList].join(', ')})');
      }
    }
    // Side quest rewards: straight onto heroes kept on this PC, or waiting for the player to join.
    for (final e in res.sideQuests.entries) {
      final q = e.value;
      final local = characters.where((c) => c.id == e.key).firstOrNull;
      if (local != null && !_isRemote(local)) {
        await giveLoot(local, gold: q.gold, items: q.itemList, xp: q.xp);
      } else if (host?.players.containsKey(e.key) ?? false) {
        host!.sendTo(e.key, {'type': 'loot', 'gold': q.gold, 'items': q.itemList, 'xp': q.xp, 'levels': 0});
        host!.handout('While you were away...\n\n${q.story}', to: e.key);
      } else {
        camp.pending[e.key] = q.toJson();
      }
    }
    _update(() {
      final page = JournalEntry(kind: 'session', title: 'Session $n ($date)', body: b.toString().trim());
      camp.journal.add(page);
      for (final e in res.sideQuests.entries) {
        camp.journal.add(JournalEntry(
          kind: 'quest',
          title: 'Side quest: ${nameOf(e.key)} (session $n)',
          body: e.value.story,
          status: 'done',
          links: [page.id],
        ));
      }
      camp.addLog('note', 'Session $n ended.');
      camp.lastEnded = date;
      camp.present = [];
      camp.session = n + 1;
    });
    _snack('Session $n saved. Its page is in the Journal, and the recap will be waiting next time.');
  }

  Future<void> _snapshots() async {
    final list = await listSnapshots();
    if (!mounted) return;
    final pick = await showDialog<Snapshot>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SAVED COPIES'),
        content: SizedBox(
          width: 520,
          height: 420,
          child: list.isEmpty
              ? const Text('No saved copies yet. One is made every time you end a session or load a campaign over this one.')
              : ListView(children: [
                  for (final sn in list)
                    ListTile(
                      leading: const Icon(Icons.history),
                      title: Text('${sn.campaign}, session ${sn.session}'),
                      subtitle: Text('Saved ${sn.saved.toString().substring(0, 16)}'),
                      trailing: OutlinedButton(onPressed: () => Navigator.pop(ctx, sn), child: const Text('RESTORE')),
                    ),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE'))],
      ),
    );
    if (pick == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('RESTORE THIS COPY?'),
        content: Text('The campaign goes back to how it was: ${pick.campaign}, session ${pick.session}. '
            'A copy of how it is right now is saved first, so you can come back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('RESTORE')),
        ],
      ),
    );
    if (ok != true) return;
    await saveSnapshot(campaign!, 'before restoring');
    final data = jsonDecode(await pick.file.readAsString()) as Map<String, dynamic>;
    await CampaignStorage.save(data);
    await _load();
    _snack('Restored ${pick.campaign}, session ${pick.session}.');
  }

  /// Takes a hero away from the player playing it.
  Future<void> _kick(Character ch) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('TAKE ${ch.name.toUpperCase()} BACK?'),
        content: Text('The player playing ${ch.name} is disconnected and the hero goes back to the DM. '
            'They can join again with another hero.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('KICK')),
        ],
      ),
    );
    if (ok == true) await host?.kick(ch.id);
  }

  Future<void> _killOff(Character ch) async {
    final ctrl = TextEditingController();
    final how = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('KILL OFF ${ch.name.toUpperCase()}?'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('The hero leaves the party and goes on the Fallen list. Nothing is deleted: you can revive '
                'them any time (Revivify, Raise Dead, a miracle...).'),
            const SizedBox(height: 10),
            TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'How did they die?')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('KILL OFF')),
        ],
      ),
    );
    if (how == null) return;
    final camp = campaign!;
    final remote = _isRemote(ch);
    _update(() {
      camp.fallen[ch.id] = how.isEmpty ? 'Fell in session ${camp.session}.' : how;
      camp.roster[ch.id] ??= _rosterLine(ch);
      camp.combatants.removeWhere((c) => c.characterId == ch.id);
      camp.addLog('down', '${ch.name} died${how.isEmpty ? '' : ': $how'}.', source: 'pc', target: ch.name);
    });
    if (remote) host!.handout('${ch.name} has fallen.${how.isEmpty ? '' : '\n\n$how'}', to: ch.id);
  }

  Future<void> _revive(String id) async {
    final camp = campaign!;
    final name = camp.roster[id]?.split(',').first ?? 'the hero';
    _update(() {
      camp.fallen.remove(id);
      camp.addLog('note', '$name was brought back to life.');
    });
    final local = characters.where((c) => c.id == id).firstOrNull;
    if (local != null) {
      local.hpCurrent = 1;
      local.deathSuccesses = 0;
      local.deathFailures = 0;
      await Storage.save(local);
    }
    if (host?.players.containsKey(id) ?? false) host!.setHp(id, 1);
    _snack('$name is back, with 1 hit point.');
  }

  /// Adds "The Drowned Lantern" as a new campaign, with its four heroes.
  Future<void> _loadStarter() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('THE DROWNED LANTERN'),
        content: const SizedBox(
          width: 460,
          child: Text('A short starter adventure for a first-time DM, with four ready-made level 10 heroes, '
              'four fights with their own battle maps, and every scene written out so you can read it out loud.\n\n'
              'It is added as a new campaign. Your other campaigns and heroes are not touched.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ADD IT')),
        ],
      ),
    );
    if (ok != true) return;
    await Starter.loadAdventure();
    await _load();
    if (!mounted) return;
    tabs.animateTo(6);
    _snack('The Drowned Lantern is loaded. Start with the page "0. START HERE" in the Journal.');
  }

  /// All the DM's campaigns: open, start a new one, rename, copy, delete.
  Future<void> _campaigns() async {
    var list = await CampaignStorage.list();
    final currentId = await CampaignStorage.currentId();
    if (!mounted) return;
    String? openId;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        Future<void> refresh() async {
          list = await CampaignStorage.list();
          setD(() {});
        }

        Future<String?> askName(String title, String initial) {
          final ctrl = TextEditingController(text: initial);
          return showDialog<String>(
            context: ctx,
            builder: (c2) => AlertDialog(
              title: Text(title),
              content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c2), child: const Text('CANCEL')),
                FilledButton(onPressed: () => Navigator.pop(c2, ctrl.text.trim()), child: const Text('OK')),
              ],
            ),
          );
        }

        return AlertDialog(
          title: const Text('CAMPAIGNS'),
          content: SizedBox(
            width: 600,
            height: 440,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Each campaign keeps its own story pages, fights, maps, loot and log. Plan as many as you like.',
                  style: TextStyle(color: RK.grey)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(children: [
                  for (final c in list)
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.castle, color: c.id == currentId ? RK.red : RK.grey),
                        title: Text(c.name + (c.id == currentId ? '  (open now)' : '')),
                        subtitle: Text('Session ${c.session} · last saved ${c.modified.toString().substring(0, 16)}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (c.id != currentId)
                            FilledButton(
                              onPressed: () {
                                openId = c.id;
                                Navigator.pop(ctx);
                              },
                              child: const Text('OPEN'),
                            ),
                          PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'rename') {
                                final n = await askName('RENAME', c.name);
                                if (n == null || n.isEmpty) return;
                                if (c.id == currentId) {
                                  _update(() => campaign!.name = n);
                                } else {
                                  final d = await CampaignStorage.read(c.id);
                                  if (d == null) return;
                                  d['name'] = n;
                                  final cur = await CampaignStorage.currentId();
                                  await CampaignStorage.open(c.id);
                                  await CampaignStorage.save(d);
                                  await CampaignStorage.open(cur);
                                }
                              } else if (v == 'copy') {
                                final d = c.id == currentId ? campaign!.toJson() : await CampaignStorage.read(c.id);
                                if (d == null) return;
                                d['name'] = '${c.name} (copy)';
                                final cur = await CampaignStorage.currentId();
                                await CampaignStorage.create(d);
                                await CampaignStorage.open(cur);
                              } else if (v == 'delete') {
                                if (c.id == currentId) {
                                  _snack('Open another campaign first, then delete this one.');
                                  return;
                                }
                                final sure = await showDialog<bool>(
                                  context: ctx,
                                  builder: (c2) => AlertDialog(
                                    title: Text('DELETE ${c.name.toUpperCase()}?'),
                                    content: const Text('A copy is kept in Saved copies, so you can still get it back.'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('CANCEL')),
                                      FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('DELETE')),
                                    ],
                                  ),
                                );
                                if (sure != true) return;
                                final d = await CampaignStorage.read(c.id);
                                if (d != null) await saveSnapshot(Campaign.fromJson(d), 'deleted');
                                await CampaignStorage.delete(c.id);
                              }
                              await refresh();
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'rename', child: Text('Rename')),
                              PopupMenuItem(value: 'copy', child: Text('Make a copy')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _loadStarter();
              },
              child: const Text('ADD THE STARTER ADVENTURE'),
            ),
            FilledButton.icon(
              onPressed: () async {
                final n = await askName('NEW CAMPAIGN', '');
                if (n == null || n.isEmpty) return;
                final id = await CampaignStorage.create(Campaign(name: n, rules: campaign?.rules ?? '2014').toJson());
                await CampaignStorage.open(currentId);
                openId = id;
                if (ctx.mounted) Navigator.pop(ctx);
              },
              icon: const Icon(Icons.add),
              label: const Text('NEW CAMPAIGN'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
          ],
        );
      }),
    );
    final id = openId;
    if (id == null || !mounted) return;
    _save();
    await CampaignStorage.open(id);
    hits.clear();
    await _load(showRecap: true);
    _snack('Opened ${campaign?.name}.');
  }

  void _save() {
    final c = campaign;
    if (c != null) CampaignStorage.save(c.toJson());
  }

  void _update(VoidCallback f) {
    setState(f);
    _save();
    _sendTargets();
    // HP, conditions and turns show on the battle map: send it shortly after changes.
    if (campaign?.activeBattle != null) {
      _battleTimer?.cancel();
      _battleTimer = Timer(const Duration(milliseconds: 250), _broadcastBattle);
    }
  }

  /// The heroes at the table. A player playing a hero replaces the DM's copy of it
  /// (same hero, or same name), so nobody shows up twice. Fallen heroes are left out.
  List<Character> get party {
    final camp = campaign!;
    final joined = [...?host?.players.values.map((p) => p.character)];
    final ids = {for (final c in joined) c.id};
    final names = {for (final c in joined) c.name.trim().toLowerCase()};
    return [
      for (final c in characters)
        if (camp.partyIds.contains(c.id) &&
            !ids.contains(c.id) &&
            !names.contains(c.name.trim().toLowerCase()) &&
            !camp.fallen.containsKey(c.id))
          c,
      for (final c in joined)
        if (!camp.fallen.containsKey(c.id)) c,
    ];
  }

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
          TextButton.icon(
            onPressed: _campaigns,
            icon: const Icon(Icons.castle),
            label: Text(camp.name.toUpperCase(), overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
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
          const FxSettingsButton(dm: true),
          FilledButton.tonalIcon(onPressed: _endSession, icon: const Icon(Icons.nightlight_round), label: const Text('END SESSION')),
          PopupMenuButton<String>(
            tooltip: 'Sessions',
            icon: const Icon(Icons.menu_book),
            onSelected: (v) {
              switch (v) {
                case 'campaigns':
                  _campaigns();
                case 'recap':
                  _showRecap();
                case 'snapshots':
                  _snapshots();
                case 'starter':
                  _loadStarter();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'campaigns', child: Text('Campaigns (open, new, rename...)')),
              PopupMenuItem(value: 'recap', child: Text('Previously on... (recap)')),
              PopupMenuItem(value: 'snapshots', child: Text('Saved copies (restore)')),
              PopupMenuItem(value: 'starter', child: Text('Load the starter adventure')),
            ],
          ),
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
                  onAreaDamage: _areaDamage,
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
                      camp.roster[ch.id] = _rosterLine(ch);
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
        _awayPanel(camp),
        LootPanel(camp: camp, party: party, update: _update),
      ],
    );
  }

  /// Heroes not at the table: absent (with side quest rewards waiting) and fallen.
  Widget _awayPanel(Campaign camp) {
    final here = {for (final c in party) c.id};
    final absent = camp.roster.keys.where((id) => !here.contains(id) && !camp.fallen.containsKey(id)).toList();
    if (absent.isEmpty && camp.fallen.isEmpty) return const SizedBox.shrink();
    String nameOf(String id) => camp.roster[id] ?? id;
    return GamePanel(
      title: 'Not at the table',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final id in absent)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.hiking),
            title: Text(nameOf(id)),
            subtitle: Text(camp.pending.containsKey(id)
                ? 'Away. Side quest rewards are waiting and arrive when their player joins.'
                : 'Away this session. When you END SESSION they can go on a side quest.'),
          ),
        for (final e in camp.fallen.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.sentiment_very_dissatisfied, color: RK.red),
            title: Text('${nameOf(e.key)} (fallen)'),
            subtitle: Text(e.value),
            trailing: OutlinedButton(onPressed: () => _revive(e.key), child: const Text('REVIVE')),
          ),
      ]),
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
          Row(children: [
            Expanded(child: Text(ch.name, style: theme.textTheme.titleLarge)),
            Chip(
              avatar: Icon(_isRemote(ch) ? Icons.wifi : Icons.computer, size: 16),
              label: Text(_isRemote(ch) ? 'PLAYER JOINED' : 'ON THIS PC', style: const TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
            ),
          ]),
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
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'kick') _kick(ch);
                if (v == 'kill') _killOff(ch);
              },
              itemBuilder: (_) => [
                if (_isRemote(ch)) const PopupMenuItem(value: 'kick', child: Text('Kick the player (take the hero back)')),
                const PopupMenuItem(value: 'kill', child: Text('Kill off this hero')),
              ],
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
    // Show the monsters' attacks straight away.
    expanded.addAll(camp.combatants.where((c) => c.kind == 'monster').map((c) => c.id));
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
        _recentHits(),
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
            await _hurt(c, v, from: from, feed: from != null ? '$from hits ${c.name} for $v damage.' : '${c.name} takes $v damage.');
          },
        ),
        IconButton(
          tooltip: 'Heal',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () async {
            final v = await _askNumber('Heal ${c.name}');
            if (v != null && v > 0) await _hurt(c, v, heal: true, feed: '${c.name} is healed for $v.');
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
              onAttack: (a) => _monsterAttack(c, a),
              onMultiattack: () => _multiattack(c, m),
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
        StoryPanels(
          camp: camp,
          update: _update,
          onTv: (text) async {
            await writeFeed(text);
            if (!playerWindowOpen && mounted) {
              await writePlayerView(text: text);
              if (mounted) await openPlayerWindow(context);
            }
          },
          onSend: host == null ? null : (text) => host!.handout(text),
        ),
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
