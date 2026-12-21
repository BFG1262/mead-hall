import 'dart:async';

import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../dice.dart';
import '../fx/fx.dart';
import '../net/party_link.dart';
import '../rules.dart';
import '../storage.dart';
import '../theme.dart';
import '../widgets/attack_card.dart';
import '../widgets/cinematic_roll.dart';
import '../widgets/game.dart';
import '../widgets/join_dialog.dart';
import '../widgets/roll_dialog.dart';
import '../widgets/roll_log.dart';
import '../widgets/spell_card.dart';
import 'dart:convert' show base64Decode;
import 'dart:typed_data';

import '../battle/battle.dart';
import 'battle_screen.dart';
import 'dm/campaign.dart' show durationRounds, levelXp;
import 'dm/loot_panel.dart' show applyLoot;
import 'level_up_screen.dart';
import 'map_view.dart';
import 'play_extras.dart';
import 'sheet_screen.dart';

/// The live sheet while playing: guided actions, spells, resources, HP and rolls.
class DashboardScreen extends StatefulWidget {
  final Character character;
  const DashboardScreen({super.key, required this.character});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Character c = widget.character;
  Sheet get s => Sheet(c);

  bool actionUsed = false;
  bool bonusUsed = false;
  bool reactionUsed = false;
  bool moved = false;
  final sharedMap = ValueNotifier<Map<String, dynamic>?>(null);
  bool mapOpen = false;
  final battleView = ValueNotifier<BattleView?>(null);
  final battleImage = ValueNotifier<Uint8List?>(null);
  bool battleOpen = false;

  Future<void> _openBattle() async {
    if (battleOpen || battleView.value == null) return;
    battleOpen = true;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BattleScreen(
          character: c,
          view: battleView,
          image: battleImage,
          onMove: (id, x, y) => PartyClient.current.value?.sendMove(id, x, y),
        ),
      ),
    );
    battleOpen = false;
  }
  int _invVersion = 0;

  bool get beginner => c.beginnerMode;
  bool get realDice => c.diceMode == 'real';

  StreamSubscription<Map<String, dynamic>>? _sub;
  PartyClient? get client => PartyClient.current.value;

  @override
  void initState() {
    super.initState();
    final cl = client;
    if (cl != null) _listen(cl);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _update(VoidCallback f) {
    setState(f);
    Storage.save(c);
    client?.sendUpdate(c);
  }

  void _listen(PartyClient cl) {
    _sub?.cancel();
    _sub = cl.events.stream.listen(_onEvent);
    cl.sendUpdate(c);
  }

  Future<void> _join() async {
    final res = await showJoinDialog(context, c);
    if (res == null || !mounted) return;
    final cl = res.client;
    _listen(cl);
    setState(() {});
    _snack('Joined ${cl.sessionName}. The DM can now see ${c.name}.');
  }

  Future<void> _leave() async {
    await client?.leave();
    _sub?.cancel();
    if (mounted) setState(() {});
  }

  Future<void> _onEvent(Map<String, dynamic> msg) async {
    if (!mounted) return;
    switch (msg['type']) {
      case 'setHp':
        final hp = (msg['hp'] as num?)?.toInt();
        if (hp != null) {
          setState(() => c.hpCurrent = hp);
          Storage.save(c);
        }
      case 'loot':
        final gold = (msg['gold'] as num?)?.toInt() ?? 0;
        final items = ((msg['items'] as List?) ?? []).map((e) => e.toString()).toList();
        final xp = (msg['xp'] as num?)?.toInt() ?? 0;
        final levels = (msg['levels'] as num?)?.toInt() ?? 0;
        _update(() => applyLoot(c, gold: gold, items: items, xp: xp, levels: levels));
        _invVersion++;
        final parts = [
          if (gold > 0) '$gold gp',
          ...items,
          if (xp > 0) '$xp XP',
          if (levels > 0) 'a new level',
        ];
        if (parts.isNotEmpty) _snack('The DM gave you ${parts.join(', ')}.');
      case 'map':
        sharedMap.value = decodeSharedMap(msg);
        if (!mapOpen) {
          mapOpen = true;
          await Navigator.push(context, MaterialPageRoute(builder: (_) => SharedMapScreen(map: sharedMap)));
          mapOpen = false;
        }
      case 'mapReveal':
        final m = sharedMap.value;
        if (m != null && m['id'] == msg['id']) {
          sharedMap.value = {...m, 'fog': msg['fog'], 'reveals': msg['reveals']};
        }
      case 'mapHide':
        sharedMap.value = null;
      case 'battle':
        final first = battleView.value == null;
        battleView.value = BattleView.fromJson(msg['view'] as Map<String, dynamic>);
        if (first) setState(() {});
      case 'battleImage':
        final img = msg['image'] as String?;
        battleImage.value = img == null ? null : base64Decode(img);
      case 'battleOff':
        battleView.value = null;
        setState(() {});
      case 'yourTurn':
        _newTurn();
        if (battleView.value != null) _openBattle();
        _snack('It\'s your turn, ${c.name}!');
      case 'turnOf':
        if (msg['name'] != c.name) _snack('${msg['name']}\'s turn.');
      case 'handout':
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('FROM THE DM'),
            content: SingleChildScrollView(child: Text('${msg['text']}')),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('GOT IT'))],
          ),
        );
      case 'rollRequest':
        final label = '${msg['label']}';
        final kind = '${msg['kind']}';
        final key = '${msg['key']}';
        final sh = s;
        final mod = kind == 'save'
            ? sh.save(key)
            : kind == 'skill'
                ? sh.skill(key)
                : kind == 'initiative'
                    ? sh.initiative
                    : sh.mod(key);
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('THE DM ASKS FOR A ROLL'),
            content: Text('Roll $label: ${_d20(mod)}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('LATER')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ROLL')),
            ],
          ),
        );
        if (go == true) await _roll(label, _d20(mod));
      case 'fx':
        FxCenter.play(Fx.fromJson(msg));
      case 'fxTable':
        FxCenter.applyTable(msg);
      case 'feed':
        final text = '${msg['text']}';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          duration: const Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
        ));
      case 'kicked':
        FxCenter.clearTable();
        _snack('The DM took ${c.name} back. You are no longer in the game.');
        setState(() {});
      case 'disconnected':
        FxCenter.clearTable();
        _snack('Lost the connection to the DM.');
        setState(() {});
    }
  }

  /// Extra Attack: every attack of the Attack action rolled at once (and their damage).
  Future<void> _attackAll() async {
    final sh = s;
    final weapons = sh.attacks;
    if (weapons.isEmpty) return;
    var pick = weapons.first;
    var count = sh.attacksPerAction;
    final cl = client;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('ROLL ALL YOUR ATTACKS'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('You get $count attacks when you take the Attack action. Roll them all at once, with the damage for '
                  'every one that hits.'),
              const SizedBox(height: 10),
              DropdownButton<int>(
                isExpanded: true,
                value: weapons.indexOf(pick),
                items: [
                  for (var i = 0; i < weapons.length; i++)
                    DropdownMenuItem(
                        value: i,
                        child: Text('${weapons[i].weapon.name}  (${signed(weapons[i].toHit)} to hit, '
                            '${weapons[i].damageExpr()} ${weapons[i].weapon.damageType})')),
                ],
                onChanged: (v) => setD(() => pick = weapons[v ?? 0]),
              ),
              Row(children: [
                const Text('Attacks'),
                IconButton(
                    onPressed: count <= 1 ? null : () => setD(() => count--), icon: const Icon(Icons.remove_circle_outline)),
                Text('$count'),
                IconButton(
                    onPressed: count >= 8 ? null : () => setD(() => count++), icon: const Icon(Icons.add_circle_outline)),
              ]),
              if (cl != null && cl.targetInfo != null)
                Text('At ${cl.targetInfo!['name']}. The DM tells you which ones hit.', style: const TextStyle(color: RK.grey))
              else if (cl != null && cl.targets.value.isNotEmpty)
                const Text('Tip: pick a target first (above the attacks) and the DM\'s app checks the hits for you.',
                    style: TextStyle(color: RK.grey)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.casino), label: const Text('ROLL THEM ALL')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final entries = <RollEntry>[];
    final hits = <(int, bool)>[];
    final critFrom = sh.critRange;
    for (var i = 0; i < count; i++) {
      final r = appRoll('${c.name}: ${pick.weapon.name} attack ${i + 1}', DiceExpr.parse('1d20${signed(pick.toHit)}'));
      logRoll(r);
      final nat = r.natural ?? 0;
      final crit = nat >= critFrom;
      bool? hit = nat == 1 ? false : (crit ? true : null);
      if (cl != null && cl.target.value != null && nat != 1) {
        hit = await cl.attack(r, label: pick.weapon.name, crit: crit) ?? hit;
      }
      var dmg = 0;
      if (hit != false) {
        var e = DiceExpr.parse(pick.damageExpr());
        if (crit) e = e.doubled();
        final dr = appRoll('${c.name}: ${pick.weapon.name} damage', e);
        logRoll(dr);
        dmg = dr.total;
      }
      entries.add(RollEntry(r,
          label: 'Attack ${i + 1}',
          verdict: hit == null ? null : (hit ? (crit ? 'CRIT' : 'HIT') : 'MISS'),
          detail: hit == false ? null : '${hit == null ? 'if it hits: ' : ''}$dmg ${pick.weapon.damageType}'));
      if (hit == true) hits.add((dmg, crit));
    }
    if (!mounted) return;
    if (FxCenter.cinematicOn) {
      await playMultiRoll(context, '${c.name}: ${pick.weapon.name} x$count', entries);
    } else {
      FxCenter.sound('dice');
    }
    setState(() => actionUsed = true);
    final sent = cl != null && cl.target.value != null;
    if (sent) {
      for (final (dmg, _) in hits) {
        cl.damage(dmg, label: pick.weapon.name, type: pick.weapon.damageType);
      }
    }
    final total = hits.fold<int>(0, (a, h) => a + h.$1);
    _snack(sent
        ? '${hits.length} of $count hit for $total damage. Sent to the DM.'
        : 'Rolled $count attacks. Tell the DM your totals; they say which ones hit.');
  }

  /// Who this player is attacking. Attacks and damage go straight to the DM.
  Widget _targetPanel(PartyClient cl) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: cl.targets,
      builder: (context, list, _) {
        if (list.isEmpty) return const SizedBox.shrink();
        final picked = cl.target.value;
        return GamePanel(
          title: 'Who are you attacking?',
          highlight: picked == null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (beginner)
              _hint('Pick a target. Your attack rolls go to the DM, who tells you right away if you hit, '
                  'and your damage lands on the target by itself.'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in list)
                ChoiceChip(
                  label: Text('${t['name']}${t['health'] == 'bloodied' ? ' (bloodied)' : t['health'] == 'down' ? ' (down)' : ''}'),
                  selected: picked == t['id'],
                  onSelected: (on) => setState(() => cl.target.value = on ? t['id'] as String : null),
                ),
            ]),
            if (picked != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.bolt),
                label: Text('DEAL DAMAGE TO ${(cl.targetInfo?['name'] ?? '').toString().toUpperCase()}'),
                onPressed: () async {
                  final v = await askNumber(context, 'Damage to ${cl.targetInfo?['name']} (a spell, a trap you set...)');
                  if (v == null || v <= 0) return;
                  if (cl.damage(v, label: 'damage')) _snack('Sent $v damage to ${cl.targetInfo?['name']}.');
                },
              ),
            ],
          ]),
        );
      },
    );
  }

  Future<RollResult?> _roll(String label, String expr, {bool adv = true, String? help}) {
    return showRollDialog(context,
        label: '${c.name}: $label',
        expr: DiceExpr.parse(expr),
        realDice: realDice,
        allowAdvantage: adv,
        beginner: beginner,
        help: help);
  }

  String _d20(int mod) => mod == 0 ? '1d20' : '1d20${signed(mod)}';

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ---------- HP ----------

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

  Future<void> _changeHp(bool damage) async {
    final amount = await _askNumber(damage ? 'Take damage' : 'Heal');
    if (amount == null || amount <= 0) return;
    final before = s.hpCurrent;
    final maxHp = s.maxHp;
    var overflow = 0;
    var shapeEnded = false;
    _update(() {
      if (damage) {
        var left = amount;
        if (c.hpTemp > 0) {
          final used = left < c.hpTemp ? left : c.hpTemp;
          c.hpTemp -= used;
          left -= used;
        }
        if (c.wildShapeId != null && !s.is2024 && left > 0) {
          final used = left < c.wildShapeHp ? left : c.wildShapeHp;
          c.wildShapeHp -= used;
          left -= used;
          if (c.wildShapeHp <= 0) {
            c.wildShapeId = null;
            c.wildShapeHp = 0;
            shapeEnded = true;
          }
        }
        if (before == 0 && left > 0) {
          c.deathFailures += 1;
        }
        final hp = before - left;
        if (hp < 0) overflow = -hp;
        c.hpCurrent = hp < 0 ? 0 : hp;
      } else {
        final hp = s.hpCurrent + amount;
        c.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
        if (c.hpCurrent! > 0) {
          c.deathSuccesses = 0;
          c.deathFailures = 0;
        }
      }
    });
    FxCenter.play(!damage
        ? Fx('heal', amount: amount)
        : (before > 0 && s.hpCurrent == 0 ? Fx('down', amount: amount) : Fx('hit', type: 'bludgeoning', amount: amount)));
    if (!damage || !mounted) return;
    if (shapeEnded) _snack('Your beast form drops to 0 HP and you change back.');
    if (before == 0 && c.hpTemp == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Damage while you\'re down counts as a failed death save (${c.deathFailures} of 3).'),
        action: SnackBarAction(
          label: 'IT WAS A CRITICAL HIT',
          onPressed: () => _update(() => c.deathFailures += 1),
        ),
      ));
      return;
    }
    if (before > 0 && s.hpCurrent == 0) {
      if (overflow >= maxHp) {
        _snack('Massive damage: the damage left over after 0 HP ($overflow) is at least your hit point maximum. '
            'Your hero dies outright.');
      } else {
        _snack(beginner
            ? 'You drop to 0 HP and fall unconscious. Roll a death save on each of your turns.'
            : 'Down at 0 HP.');
      }
      if (c.concentration != null) _update(() => c.concentration = null);
      return;
    }
    if (c.concentration != null && s.hpCurrent > 0) await _concentrationSave(amount);
  }

  String _spellName(String id) => s.content.spellById(id)?.name ?? 'your spell';

  Future<void> _concentrationSave(int damage) async {
    var dc = damage ~/ 2;
    if (dc < 10) dc = 10;
    if (s.is2024 && dc > 30) dc = 30;
    final name = _spellName(c.concentration!);
    final r = await _roll('Concentration (DC $dc)', _d20(s.save('con')),
        help: 'You took damage while concentrating on $name. Make a Constitution saving throw: '
            '$dc or higher keeps the spell going.');
    if (r == null || !mounted) return;
    if (r.total >= dc) {
      _snack('You keep your focus. $name continues.');
    } else {
      _update(() => c.concentration = null);
      _snack('Concentration broken. $name ends.');
    }
  }

  void _onCast(Spell sp, {bool ritual = false}) {
    final t = sp.castingTime.toLowerCase();
    setState(() {
      if (t.contains('bonus')) {
        bonusUsed = true;
      } else if (t.contains('reaction')) {
        reactionUsed = true;
      } else if (t.contains('action') && !ritual) {
        actionUsed = true;
      }
    });
    if (sp.concentration) {
      final old = c.concentration;
      _update(() {
        c.concentration = sp.id;
        c.concentrationRounds = durationRounds(sp.duration);
      });
      if (old != null && old != sp.id) {
        _snack('You stop concentrating on ${_spellName(old)} and now concentrate on ${sp.name}.');
      }
    }
  }

  Future<void> _levelUp() async {
    final saved = await Navigator.push<Character>(
        context, MaterialPageRoute(builder: (_) => LevelUpScreen(character: c)));
    if (saved == null || !mounted) return;
    setState(() => c = saved);
    PartyClient.current.value?.sendUpdate(c);
    _snack('${c.name} is now level ${c.level}!');
  }

  // ---------- Hit dice ----------

  int get _hitDiceLeft {
    final left = c.level - c.hitDiceUsed;
    return left < 0 ? 0 : left;
  }

  Future<void> _spendHitDie() async {
    if (_hitDiceLeft <= 0) {
      _snack('No Hit Dice left. They come back on a long rest.');
      return;
    }
    final con = s.mod('con');
    final die = s.nextHitDie ?? s.hitDie;
    final r = await _roll('Hit Die', '1d$die${con == 0 ? '' : signed(con)}', adv: false,
        help: 'Roll your Hit Die and add your Constitution modifier. You heal that much.');
    if (r == null) return;
    final heal = r.total < 0 ? 0 : r.total;
    _update(() {
      c.hitDiceUsed += 1;
      final hp = s.hpCurrent + heal;
      c.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
      if (c.hpCurrent! > 0) {
        c.deathSuccesses = 0;
        c.deathFailures = 0;
      }
    });
    _snack('You heal $heal. ${_hitDiceLeft} Hit ${_hitDiceLeft == 1 ? 'Die' : 'Dice'} left.');
  }

  Future<void> _offerHitDice() async {
    while (mounted && _hitDiceLeft > 0 && s.hpCurrent < s.maxHp) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('SPEND HIT DICE?'),
          content: Text('HP ${s.hpCurrent} of ${s.maxHp}. You have $_hitDiceLeft Hit '
              '${_hitDiceLeft == 1 ? 'Die' : 'Dice'} left.\n\n'
              'The next one is a d${s.nextHitDie ?? s.hitDie}: it heals that roll ${signed(s.mod('con'))}. Spent dice come back on a long rest.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('DONE')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('SPEND ONE')),
          ],
        ),
      );
      if (go != true) return;
      await _spendHitDie();
    }
  }

  Future<void> _deathSave() async {
    final r = await _roll('Death save', '1d20', adv: false,
        help: '10 or higher is a success. A natural 20 brings you back with 1 HP. A natural 1 counts as two failures.');
    if (r == null) return;
    final nat = r.natural ?? r.total;
    _update(() {
      if (nat == 20) {
        c.hpCurrent = 1;
        c.deathSuccesses = 0;
        c.deathFailures = 0;
      } else if (nat == 1) {
        c.deathFailures += 2;
      } else if (r.total >= 10) {
        c.deathSuccesses++;
      } else {
        c.deathFailures++;
      }
    });
    if (c.deathSuccesses >= 3) _snack('Three successes: you are stable at 0 HP.');
    if (c.deathFailures >= 3) _snack('Three failures... your hero has fallen.');
  }

  // ---------- Rests ----------

  void _shortRest() {
    _update(() {
      s.resources.forEach((name, r) {
        if (r.rest == 'short') {
          if (s.is2024 && (name == 'Second Wind' || name == 'Channel Divinity' || name == 'Wild Shape')) {
            final used = c.resourcesUsed[name] ?? 0;
            c.resourcesUsed[name] = used > 0 ? used - 1 : 0;
          } else {
            c.resourcesUsed[name] = 0;
          }
        }
      });
      if (s.pactMagic) c.slotsUsed = List.filled(9, 0);
      final pact = s.pactSlots;
      if (pact != null) {
        final i = pact.$1 - 1;
        final back = c.slotsUsed[i] < pact.$2 ? c.slotsUsed[i] : pact.$2;
        c.slotsUsed[i] -= back;
      }
    });
    _snack('Short rest done. Short-rest abilities recovered'
        '${s.pactMagic || s.pactSlots != null ? ' and Pact Magic slots restored' : ''}.');
    _offerHitDice();
  }

  void _longRest() {
    _update(() {
      c.hpCurrent = null;
      c.hpTemp = 0;
      c.resourcesUsed = {};
      c.slotsUsed = List.filled(9, 0);
      c.raging = false;
      c.deathSuccesses = 0;
      c.deathFailures = 0;
      c.concentration = null;
      if (s.is2024) {
        c.hitDiceUsed = 0;
      } else {
        var back = c.level ~/ 2;
        if (back < 1) back = 1;
        c.hitDiceUsed = c.hitDiceUsed - back < 0 ? 0 : c.hitDiceUsed - back;
      }
      if (s.hasTrait('Resourceful')) c.heroicInspiration = true;
    });
    if (s.preparesDaily && s.spellsAllowed > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Long rest done: HP, slots and abilities are back. You can change your prepared spells now.'),
        action: SnackBarAction(
          label: 'PREPARE',
          onPressed: () async {
            if (await showPrepareSpells(context, c)) _update(() {});
          },
        ),
      ));
      return;
    }
    _snack('Long rest done. HP, spell slots and abilities are back to full'
        '${s.is2024 ? ', and all Hit Dice.' : '. You get back half your Hit Dice.'}');
  }

  void _newTurn() {
    final ended = <String>[];
    _update(() {
      actionUsed = false;
      bonusUsed = false;
      reactionUsed = false;
      moved = false;
      for (final e in List.of(c.effects)) {
        e.rounds--;
        if (e.rounds <= 0) {
          c.effects.remove(e);
          ended.add(e.label);
        }
      }
      if (c.concentration != null && c.concentrationRounds != null) {
        c.concentrationRounds = c.concentrationRounds! - 1;
        if (c.concentrationRounds! <= 0) {
          ended.add(_spellName(c.concentration!));
          c.concentration = null;
          c.concentrationRounds = null;
        }
      }
    });
    if (ended.isNotEmpty) _snack('Ended: ${ended.join(', ')}.');
  }

  bool _spendSlot(int level) {
    if (s.slotsLeft(level) <= 0) return false;
    _update(() => c.slotsUsed[level - 1]++);
    return true;
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    final sheet = s;
    return DefaultTabController(
      length: sheet.isCaster ? 5 : 4,
      child: GameScaffold(
        title: c.name,
        actions: [
          const Text('BEGINNER', style: TextStyle(fontFamily: titleFont, fontSize: 12)),
          Switch(value: beginner, onChanged: (v) => _update(() => c.beginnerMode = v)),
          const SizedBox(width: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'app', icon: Icon(Icons.casino), label: Text('APP DICE')),
              ButtonSegment(value: 'real', icon: Icon(Icons.back_hand), label: Text('REAL DICE')),
            ],
            selected: {c.diceMode},
            onSelectionChanged: (v) => _update(() => c.diceMode = v.first),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<PartyClient?>(
            valueListenable: PartyClient.current,
            builder: (context, cl, _) => cl == null
                ? IconButton(tooltip: 'Join a game on the Wi-Fi', icon: const Icon(Icons.wifi), onPressed: _join)
                : TextButton.icon(
                    onPressed: _leave,
                    icon: const Icon(Icons.wifi, color: RK.red),
                    label: Text('IN ${cl.sessionName.toUpperCase()} · LEAVE'),
                  ),
          ),
          if (battleView.value != null)
            IconButton(tooltip: 'Battle map', icon: const Icon(Icons.grid_on), onPressed: _openBattle),
          const FxSettingsButton(),
          IconButton(
            tooltip: 'Print character sheet',
            icon: const Icon(Icons.print),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SheetScreen(character: c))),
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
        body: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 1250;
          final tabs = Column(
            children: [
              TabBar(
                isScrollable: true,
                tabs: [
                  const Tab(text: 'COMBAT'),
                  if (sheet.isCaster) const Tab(text: 'SPELLS'),
                  const Tab(text: 'FEATURES'),
                  const Tab(text: 'GEAR'),
                  const Tab(text: 'NOTES'),
                ],
              ),
              Expanded(
                child: TabBarView(children: [
                  _scroll(_combatTab()),
                  if (sheet.isCaster) _scroll(_spellsTab()),
                  _scroll(_featuresTab()),
                  _scroll(_gearTab()),
                  _scroll(_notesTab()),
                ]),
              ),
            ],
          );
          if (wide) {
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 340, child: _scroll(_statsColumn())),
              const VerticalDivider(width: 1),
              Expanded(child: tabs),
              const VerticalDivider(width: 1),
              const SizedBox(width: 300, child: RollLogPanel()),
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 320, child: _scroll(_statsColumn())),
            const VerticalDivider(width: 1),
            Expanded(child: tabs),
          ]);
        }),
      ),
    );
  }

  Widget _scroll(List<Widget> children) =>
      ListView(padding: const EdgeInsets.all(12), children: children);

  Widget _hint(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(color: RK.grey, fontSize: 13)),
      );

  // ---------- Left column ----------

  List<Widget> _statsColumn() {
    final sh = s;
    final hp = sh.hpCurrent;
    final theme = Theme.of(context);
    return [
      GamePanel(
        highlight: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Level ${c.level} ${sh.speciesName} ${sh.classLabel}',
              style: theme.textTheme.titleMedium),
          if (sh.subclassLabel.isNotEmpty) Text(sh.subclassLabel, style: const TextStyle(color: RK.grey)),
          const SizedBox(height: 10),
          if (c.xp > 0 || c.level < 20)
            Text(c.level >= 20 ? '${c.xp} XP' : '${c.xp} / ${levelXp[c.level]} XP',
                style: const TextStyle(color: RK.grey, fontSize: 12)),
          if (canLevelUp(c))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: FilledButton.icon(
                onPressed: _levelUp,
                icon: const Icon(Icons.trending_up),
                label: Text('LEVEL UP TO ${c.level + 1}'),
              ),
            ),
          HealthBar(current: hp, max: sh.maxHp, temp: c.hpTemp),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            FilledButton.tonal(onPressed: () => _changeHp(true), child: const Text('DAMAGE')),
            FilledButton.tonal(onPressed: () => _changeHp(false), child: const Text('HEAL')),
            TextButton(
                onPressed: () async {
                  final v = await _askNumber('Temporary hit points', initial: '${c.hpTemp}');
                  if (v != null && v >= 0) _update(() => c.hpTemp = v);
                },
                child: const Text('TEMP')),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Text('Hit Dice  ', style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
            Flexible(child: Text('$_hitDiceLeft/${c.level} · ${sh.hitDiceLabel}', overflow: TextOverflow.ellipsis)),
            const Spacer(),
            TextButton(
              onPressed: _hitDiceLeft > 0 ? _spendHitDie : null,
              child: const Text('SPEND'),
            ),
          ]),
          if (beginner) _hint('Spend Hit Dice during a short rest to heal.'),
          FilterChip(
            avatar: Icon(c.heroicInspiration ? Icons.star : Icons.star_border,
                size: 16, color: c.heroicInspiration ? RK.red : RK.grey),
            label: Text(sh.is2024 ? 'Heroic Inspiration' : 'Inspiration'),
            selected: c.heroicInspiration,
            showCheckmark: false,
            tooltip: sh.is2024
                ? 'Spend it to reroll any one die right after you roll it.'
                : 'The DM gives Inspiration. Spend it for Advantage on an attack, save or check.',
            onSelected: (v) => _update(() => c.heroicInspiration = v),
          ),
          if (hp == 0) ...[
            const SizedBox(height: 8),
            Text(beginner ? 'You\'re down! Roll a death save each turn.' : 'Down',
                style: const TextStyle(color: Color(0xFFFF8A8A), fontWeight: FontWeight.bold)),
            Row(children: [
              const Text('Saves '),
              Pips(left: c.deathSuccesses, max: 3),
              const SizedBox(width: 10),
              const Text('Fails '),
              Pips(left: c.deathFailures, max: 3),
            ]),
            OutlinedButton(onPressed: _deathSave, child: const Text('DEATH SAVE')),
          ],
        ]),
      ),
      if (client != null) _partyPanel(client!),
      Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
        StatBadge(label: 'AC', value: '${sh.armorClass}', accent: true),
        StatBadge(
          label: 'Initiative',
          value: signed(sh.initiative),
          onTap: () => _roll('Initiative', _d20(sh.initiative),
              help: 'Initiative sets the turn order in combat.'
                  '${sh.initiativeAdvantage ? ' You have Advantage on this roll.' : ''}'),
        ),
        StatBadge(label: 'Speed', value: '${sh.speed}'),
        StatBadge(label: 'Prof', value: signed(sh.profBonus)),
        StatBadge(label: 'Passive Per', value: '${sh.passivePerception}'),
      ]),
      GamePanel(
        title: 'Abilities',
        child: Column(children: [
          if (beginner) _hint('Click an ability for a check, or SAVE when the DM asks for a saving throw.'),
          for (final a in abilityKeys)
            InkWell(
              onTap: () => _roll('${abilityNames[a]} check', _d20(sh.mod(a))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                    width: 44,
                    child: Text(a.toUpperCase(),
                        style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                  ),
                  SizedBox(width: 30, child: Text('${sh.score(a)}')),
                  SizedBox(
                      width: 40,
                      child: Text(signed(sh.mod(a)),
                          style: const TextStyle(color: RK.red, fontWeight: FontWeight.bold))),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _roll('${abilityNames[a]} save', _d20(sh.save(a))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('SAVE ${signed(sh.save(a))}'),
                      if (sh.saveProf(a)) const Icon(Icons.star, size: 14, color: RK.red),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ),
      GamePanel(
        title: 'Skills',
        child: Column(children: [
          for (final id in skills.keys)
            InkWell(
              onTap: () => _roll('${skillName(id)} check', _d20(sh.skill(id))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Icon(
                      c.expertise.contains(id)
                          ? Icons.star
                          : sh.skillProfs.contains(id)
                              ? Icons.star_half
                              : Icons.star_border,
                      size: 16,
                      color: sh.skillProfs.contains(id) ? RK.red : RK.grey),
                  const SizedBox(width: 8),
                  Expanded(child: Text(skillName(id))),
                  Text('${skills[id]!.$2.toUpperCase()}  ', style: const TextStyle(color: RK.grey, fontSize: 11)),
                  SizedBox(width: 34, child: Text(signed(sh.skill(id)), textAlign: TextAlign.right)),
                ]),
              ),
            ),
        ]),
      ),
    ];
  }

  Widget _partyPanel(PartyClient cl) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: cl.members,
      builder: (context, members, _) => GamePanel(
        title: 'Party',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (members.isEmpty) const Text('No one else has joined yet.', style: TextStyle(color: RK.grey)),
          for (final m in members)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${m['name']}', style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                Text('Level ${m['level']} ${m['species']} ${m['class']}', style: const TextStyle(color: RK.grey, fontSize: 12)),
                if (m['hp'] != null)
                  HealthBar(current: (m['hp'] as num).toInt(), max: (m['maxHp'] as num).toInt())
                else if (m['health'] != null)
                  Text('${m['health']}',
                      style: TextStyle(
                          color: m['health'] == 'Healthy' ? RK.white : RK.red, fontWeight: FontWeight.bold)),
                Text([
                  if (m['ac'] != null) 'AC ${m['ac']}',
                  if (m['conditions'] is List && (m['conditions'] as List).isNotEmpty)
                    (m['conditions'] as List).join(', '),
                  if (m['slots'] is List) 'Slots ${(m['slots'] as List).join(' ')}',
                  if (m['gold'] != null) '${m['gold']} gp',
                ].join(' · '), style: const TextStyle(fontSize: 12)),
                if (m['spells'] is List && (m['spells'] as List).isNotEmpty)
                  Text('Spells: ${(m['spells'] as List).join(', ')}', style: const TextStyle(fontSize: 12, color: RK.grey)),
                if (m['inventory'] is String && (m['inventory'] as String).isNotEmpty)
                  Text('Gear: ${m['inventory']}', style: const TextStyle(fontSize: 12, color: RK.grey)),
              ]),
            ),
        ]),
      ),
    );
  }

  // ---------- Combat tab ----------

  List<Widget> _combatTab() {
    final sh = s;
    final conditions = sh.content.conditions;
    return [
      GamePanel(
        title: 'Your turn',
        trailing: TextButton.icon(onPressed: _newTurn, icon: const Icon(Icons.refresh), label: const Text('NEW TURN')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (beginner)
            _hint('Each turn you can move, take one Action and maybe a Bonus Action. You get one Reaction per round.'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _turnChip('Move ${sh.speed} ft', moved, (v) => setState(() => moved = v)),
            _turnChip('Action', actionUsed, (v) => setState(() => actionUsed = v)),
            _turnChip('Bonus Action', bonusUsed, (v) => setState(() => bonusUsed = v)),
            _turnChip('Reaction', reactionUsed, (v) => setState(() => reactionUsed = v)),
          ]),
        ]),
      ),
      if (c.concentration != null)
        GamePanel(
          highlight: true,
          title: c.concentrationRounds == null
              ? 'Concentrating'
              : 'Concentrating · ${c.concentrationRounds! >= 10 && c.concentrationRounds! % 10 == 0 ? '${c.concentrationRounds! ~/ 10} min' : '${c.concentrationRounds} rounds'} left',
          trailing: TextButton(
            onPressed: () => _update(() {
              c.concentration = null;
              c.concentrationRounds = null;
            }),
            child: const Text('END IT'),
          ),
          child: Text(beginner
              ? '${_spellName(c.concentration!)}. Taking damage means a Constitution save to keep it going, '
                  'and casting another concentration spell ends it.'
              : _spellName(c.concentration!)),
        ),
      if (c.conditions.isNotEmpty)
        GamePanel(
          highlight: true,
          title: 'Conditions',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final name in c.conditions)
              Text('$name: ${_conditionText(conditions, name)}', style: const TextStyle(fontSize: 13)),
          ]),
        ),
      if (sh.resources.isNotEmpty || sh.classNumbers.isNotEmpty || sh.levelIn('barbarian') > 0)
        GamePanel(
          title: 'Class abilities',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (sh.levelIn('barbarian') > 0)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Raging'),
                subtitle: Text(beginner
                    ? 'Bonus Action to start. +${sh.rageDamage} damage on Strength melee attacks, resistance to '
                        'bludgeoning, piercing and slashing damage.'
                    : '+${sh.rageDamage} melee damage'),
                value: c.raging,
                onChanged: (v) {
                  if (v && sh.resourceLeft('Rage') <= 0) {
                    _snack('No Rages left. Take a long rest.');
                    return;
                  }
                  _update(() {
                    if (v) c.resourcesUsed['Rage'] = (c.resourcesUsed['Rage'] ?? 0) + 1;
                    c.raging = v;
                  });
                  if (v) setState(() => bonusUsed = true);
                },
              ),
            for (final e in sh.resources.entries) _resourceRow(e.key, e.value),
            if (sh.classNumbers.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final n in sh.classNumbers.entries)
                  ActionChip(
                    avatar: const Icon(Icons.casino, size: 16),
                    label: Text('${n.key}: ${n.value}'),
                    onPressed: RegExp(r'\d+d\d+').hasMatch(n.value) ? () => _roll(n.key, n.value, adv: false) : null,
                  ),
              ]),
            ],
          ]),
        ),
      if (sh.wildShapeLimits != null) WildShapePanel(c: c, sheet: sh, beginner: beginner, update: _update),
      EffectsPanel(c: c, update: _update),
      if (client != null) _targetPanel(client!),
      GamePanel(
        title: 'Attacks',
        trailing: sh.attacksPerAction > 1 && sh.attacks.isNotEmpty
            ? FilledButton.tonalIcon(
                onPressed: _attackAll,
                icon: const Icon(Icons.casino),
                label: Text('ROLL ALL ${sh.attacksPerAction} ATTACKS'),
              )
            : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (beginner)
            _hint(sh.attacksPerAction > 1
                ? 'When you take the Attack action you can attack ${sh.attacksPerAction} times. Run a card for each attack, '
                    'or press ROLL ALL ${sh.attacksPerAction} ATTACKS to roll them all at once.'
                : 'Pick a weapon and follow the steps. Each card tells you exactly what to roll.'),
          if (sh.attacks.isEmpty) const Text('No weapons. Add some in Edit > Equipment.'),
          for (final (i, atk) in sh.attacks.indexed)
            AttackCard(
              key: ValueKey('${c.id}-$i-${atk.weapon.id}-${c.raging}'),
              attack: atk,
              beginner: beginner,
              realDice: realDice,
              characterName: c.name,
              critRange: sh.critRange,
              shield: c.shield,
              onAttack: () => setState(() => actionUsed = true),
              askDm: client == null
                  ? null
                  : (r, crit) => client!.attack(r, label: atk.weapon.name, crit: crit),
              onDamage: client?.target.value == null
                  ? null
                  : (r) => client!.damage(r.total, label: atk.weapon.name, type: atk.weapon.damageType),
            ),
          if (sh.martialArtsDie != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.sports_martial_arts, color: RK.red),
                title: Text('Unarmed Strike  ${signed(sh.mod(sh.mod('dex') > sh.mod('str') ? 'dex' : 'str') + sh.profBonus)} to hit'),
                subtitle: Text('${sh.martialArtsDie}${signed(sh.mod(sh.mod('dex') > sh.mod('str') ? 'dex' : 'str'))} bludgeoning · '
                    'Martial Arts lets you make one as a Bonus Action after you attack.'),
                trailing: OutlinedButton(
                  onPressed: () => _roll(
                      'Unarmed Strike',
                      _d20(sh.mod(sh.mod('dex') > sh.mod('str') ? 'dex' : 'str') + sh.profBonus)),
                  child: const Text('ROLL'),
                ),
              ),
            ),
        ]),
      ),
      if (sh.isCaster && sh.chosenCantrips.isNotEmpty)
        GamePanel(
          title: 'Cantrips',
          child: Column(children: [
            for (final sp in sh.chosenCantrips)
              SpellCard(
                key: ValueKey('cantrip-${sp.id}'),
                sheet: sh,
                spell: sp,
                beginner: beginner,
                realDice: realDice,
                spendSlot: _spendSlot,
                onCast: (ritual) => _onCast(sp, ritual: ritual),
              ),
          ]),
        ),
      CompanionsPanel(c: c, sheet: sh, update: _update),
      GamePanel(
        title: 'What can I do on my turn?',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final a in standardActions)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${a.$1}. ', style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: a.$2, style: const TextStyle(color: Color(0xFFCFCFD6))),
              ])),
            ),
        ]),
      ),
      GamePanel(
        title: 'Conditions',
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final cond in conditions)
            Tooltip(
              message: cond.text.replaceAll('**', ''),
              child: FilterChip(
                label: Text(cond.name),
                selected: c.conditions.contains(cond.name),
                onSelected: (on) => _update(() {
                  if (on) {
                    c.conditions.add(cond.name);
                  } else {
                    c.conditions.remove(cond.name);
                  }
                }),
              ),
            ),
        ]),
      ),
    ];
  }

  String _conditionText(List<Trait> conditions, String name) {
    for (final t in conditions) {
      if (t.name == name) {
        final txt = t.text.replaceAll('**', '').replaceAll('\n', ' ');
        return txt.length > 220 ? '${txt.substring(0, 220)}...' : txt;
      }
    }
    return '';
  }

  Widget _resourceRow(String name, Resource r) {
    final left = s.resourceLeft(name);
    final pool = name.contains('pool');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('Recovers on a ${r.rest} rest', style: const TextStyle(color: RK.grey, fontSize: 12)),
          ]),
        ),
        Pips(left: left, max: r.max),
        const SizedBox(width: 8),
        IconButton(
          tooltip: pool ? 'Spend from pool' : 'Use one',
          icon: const Icon(Icons.remove_circle, color: RK.red),
          onPressed: left <= 0
              ? null
              : () async {
                  var amount = 1;
                  if (pool) {
                    final v = await _askNumber('Spend how much?');
                    if (v == null || v <= 0) return;
                    amount = v > left ? left : v;
                  }
                  _update(() => c.resourcesUsed[name] = (c.resourcesUsed[name] ?? 0) + amount);
                  if (name == 'Second Wind') {
                    final r = await _roll('Second Wind', '1d10+${s.levelIn('fighter')}', adv: false,
                        help: 'Roll a d10 and add your Fighter level. You heal that much.');
                    if (r != null) {
                      _update(() {
                        final hp = s.hpCurrent + r.total;
                        c.hpCurrent = hp > s.maxHp ? s.maxHp : hp;
                      });
                    }
                  }
                  if (name == 'Action Surge') setState(() => actionUsed = false);
                },
        ),
        IconButton(
          tooltip: 'Get one back',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: (c.resourcesUsed[name] ?? 0) <= 0
              ? null
              : () => _update(() => c.resourcesUsed[name] = (c.resourcesUsed[name] ?? 0) - 1),
        ),
      ]),
    );
  }

  Widget _turnChip(String label, bool used, ValueChanged<bool> onChanged) => FilterChip(
        label: Text(label),
        selected: used,
        onSelected: onChanged,
      );

  // ---------- Spells tab ----------

  List<Widget> _spellsTab() {
    final sh = s;
    final byLevel = <int, List<Spell>>{};
    for (final sp in sh.chosenSpells) {
      byLevel.putIfAbsent(sp.level, () => []).add(sp);
    }
    return [
      GamePanel(
        title: 'Spellcasting',
        trailing: sh.preparesDaily && sh.spellsAllowed > 0
            ? TextButton.icon(
                onPressed: () async {
                  if (await showPrepareSpells(context, c)) _update(() {});
                },
                icon: const Icon(Icons.edit_note),
                label: const Text('CHANGE PREPARED'),
              )
            : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in sh.casterParts) ...[
              if (sh.casterParts.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(p.cls.name.toUpperCase(),
                      style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                ),
              StatBadge(label: 'Save DC', value: '${8 + sh.profBonus + sh.mod(p.spellAbility!)}', accent: true),
              StatBadge(label: 'Spell Atk', value: signed(sh.profBonus + sh.mod(p.spellAbility!))),
              StatBadge(label: 'Ability', value: p.spellAbility!.toUpperCase()),
            ],
          ]),
          if (sh.pactSlots != null)
            _hint('${sh.pactSlots!.$2} of your level ${sh.pactSlots!.$1} slots are Pact Magic: they come back on a short rest.'),
          const SizedBox(height: 10),
          Text(sh.pactMagic ? 'Pact Magic slots (recover on a short rest)' : 'Spell slots',
              style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (var i = 0; i < sh.spellSlots.length; i++)
            if (sh.spellSlots[i] > 0)
              Row(children: [
                SizedBox(width: 70, child: Text('Level ${i + 1}')),
                Pips(left: sh.slotsLeft(i + 1), max: sh.spellSlots[i]),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.remove_circle, color: RK.red),
                  onPressed: sh.slotsLeft(i + 1) > 0 ? () => _update(() => c.slotsUsed[i]++) : null,
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: c.slotsUsed[i] > 0 ? () => _update(() => c.slotsUsed[i]--) : null,
                ),
              ]),
          if (beginner)
            _hint('Casting a levelled spell uses a slot of that level or higher. Cantrips are free. '
                'Slots come back on a long rest.'),
        ]),
      ),
      if (sh.grantedSpells.isNotEmpty)
        GamePanel(
          title: 'Always prepared',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (beginner)
              _hint('These come from your subclass or species. They don\'t count against your spells. '
                  'Species spells are usually cast once per long rest without a slot: check the trait.'),
            for (final g in sh.grantedSpells)
              SpellCard(
                key: ValueKey('gs-${g.spell.id}'),
                sheet: sh,
                spell: g.spell,
                beginner: beginner,
                realDice: realDice,
                spendSlot: _spendSlot,
                onCast: (ritual) => _onCast(g.spell, ritual: ritual),
                note: g.prepared ? 'From ${g.from}' : 'On your list from ${g.from}',
              ),
          ]),
        ),
      if (sh.chosenCantrips.isNotEmpty)
        GamePanel(
          title: 'Cantrips',
          child: Column(children: [
            for (final sp in sh.chosenCantrips)
              SpellCard(
                key: ValueKey('sc-${sp.id}'),
                sheet: sh,
                spell: sp,
                beginner: beginner,
                realDice: realDice,
                spendSlot: _spendSlot,
                onCast: (ritual) => _onCast(sp, ritual: ritual),
              ),
          ]),
        ),
      for (final l in (byLevel.keys.toList()..sort()))
        GamePanel(
          title: 'Level $l spells',
          child: Column(children: [
            for (final sp in byLevel[l]!)
              SpellCard(
                key: ValueKey('sp-${sp.id}'),
                sheet: sh,
                spell: sp,
                beginner: beginner,
                realDice: realDice,
                spendSlot: _spendSlot,
                onCast: (ritual) => _onCast(sp, ritual: ritual),
              ),
          ]),
        ),
      if (sh.chosenSpells.isEmpty && sh.chosenCantrips.isEmpty)
        const GamePanel(child: Text('No spells picked yet. Edit your hero and open the Spells step.')),
    ];
  }

  // ---------- Features tab ----------

  List<Widget> _featuresTab() {
    final sh = s;
    Widget block(String title, List<Trait> list, {bool level = false}) => GamePanel(
          title: title,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final t in list)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(level ? '${t.name}  (level ${t.level})' : t.name,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  children: [Text(t.text.replaceAll('**', ''))],
                ),
              ),
          ]),
        );
    return [
      block(sh.multiclassed ? 'Class features' : '${sh.charClass?.name ?? 'Class'} features', sh.classFeatures, level: true),
      block('${sh.species?.name ?? 'Species'} traits', sh.allSpeciesTraits),
      if (sh.feats.isNotEmpty) block('Feats', [for (final f in sh.feats) Trait(f.name, f.text)]),
      if (sh.fightingStyleName != null)
        GamePanel(title: 'Fighting style', child: Text(sh.fightingStyleName!)),
      if (sh.background?.feature != null) block('Background', [sh.background!.feature!]),
    ];
  }

  // ---------- Gear tab ----------

  List<Widget> _gearTab() {
    final sh = s;
    return [
      GamePanel(
        title: 'Equipped',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Armor: ${sh.acNote} (AC ${sh.armorClass})'),
          if (sh.armor.stealthDis) const Text('Disadvantage on Stealth checks in this armor.'),
          Text('Weapons: ${sh.attacks.map((a) => a.weapon.name).join(', ')}'),
        ]),
      ),
      GamePanel(
        title: 'Gold',
        child: Row(children: [
          Text('${c.gold} gp', style: Theme.of(context).textTheme.headlineSmall),
          const Spacer(),
          OutlinedButton(
              onPressed: () async {
                final v = await _askNumber('Add or spend gold (use - to spend)');
                if (v != null) {
                  final g = c.gold + v;
                  _update(() => c.gold = g < 0 ? 0 : g);
                }
              },
              child: const Text('CHANGE')),
        ]),
      ),
      GamePanel(
        title: 'Inventory',
        trailing: TextButton.icon(
          onPressed: _gearCatalog,
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('ADD FROM CATALOG'),
        ),
        child: TextFormField(
          key: ValueKey('inv-$_invVersion'),
          initialValue: c.inventory,
          maxLines: 12,
          decoration: const InputDecoration(hintText: 'Rope, torches, potions, loot...'),
          onChanged: (v) {
            c.inventory = v;
            Storage.save(c);
            client?.sendUpdate(c);
          },
        ),
      ),
    ];
  }

  /// Gold value of a cost like "15 gp", "5 sp" or "2 cp" (rounded up to whole gp).
  int? _costGp(String cost) {
    final m = RegExp(r'([\d,.]+)\s*(cp|sp|ep|gp|pp)', caseSensitive: false).firstMatch(cost);
    if (m == null) return null;
    final n = double.tryParse(m.group(1)!.replaceAll(',', ''));
    if (n == null) return null;
    final per = {'cp': 0.01, 'sp': 0.1, 'ep': 0.5, 'gp': 1.0, 'pp': 10.0}[m.group(2)!.toLowerCase()]!;
    return (n * per).ceil();
  }

  Future<void> _gearCatalog() async {
    final items = s.content.items;
    var query = '';
    var pay = false;
    final picked = await showDialog<GearItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final q = query.toLowerCase();
          final shown = items
              .where((i) => q.isEmpty || i.name.toLowerCase().contains(q) || i.category.toLowerCase().contains(q))
              .take(150)
              .toList();
          return AlertDialog(
            title: const Text('ADD GEAR'),
            content: SizedBox(
              width: 560,
              height: 520,
              child: Column(children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search gear, tools, packs, magic items'),
                  onChanged: (v) => setDialog(() => query = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Pay for it from my gold (${c.gold} gp)'),
                  value: pay,
                  onChanged: (v) => setDialog(() => pay = v),
                ),
                Expanded(
                  child: ListView(children: [
                    for (final i in shown)
                      ListTile(
                        dense: true,
                        title: Text(i.name),
                        subtitle: Text([
                          i.category,
                          if (i.cost.isNotEmpty) i.cost,
                          if (i.rarity.isNotEmpty) i.rarity,
                          if (!i.source.startsWith('SRD')) i.source,
                        ].join(' · ')),
                        trailing: i.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Read about it',
                                icon: const Icon(Icons.info_outline),
                                onPressed: () => showDialog<void>(
                                  context: ctx,
                                  builder: (c2) => AlertDialog(
                                    title: Text(i.name),
                                    content: SingleChildScrollView(child: Text(i.text.replaceAll('**', ''))),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c2), child: const Text('CLOSE')),
                                    ],
                                  ),
                                ),
                              ),
                        onTap: () => Navigator.pop(ctx, i),
                      ),
                  ]),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE'))],
          );
        },
      ),
    );
    if (picked == null) return;
    final price = pay ? _costGp(picked.cost) : null;
    if (price != null && price > c.gold) {
      _snack('Not enough gold for ${picked.name} (${picked.cost}).');
      return;
    }
    _update(() {
      final inv = c.inventory.trimRight();
      c.inventory = inv.isEmpty ? picked.name : '$inv\n${picked.name}';
      if (price != null) c.gold -= price;
      _invVersion++;
    });
    _snack('Added ${picked.name}${price != null ? ' for $price gp' : ''}.');
  }

  // ---------- Notes tab ----------

  List<Widget> _notesTab() {
    return [
      GamePanel(
        title: 'Notes',
        child: TextFormField(
          initialValue: c.notes,
          maxLines: 18,
          decoration: const InputDecoration(hintText: 'Backstory, NPC names, quests, secrets...'),
          onChanged: (v) {
            c.notes = v;
            Storage.save(c);
            client?.sendUpdate(c);
          },
        ),
      ),
      GamePanel(
        title: 'What the party can see',
        child: Column(children: [
          _hint('Used when the party link is on. The DM always sees everything.'),
          for (final e in const {
            'ac': 'Armor Class',
            'hpStatus': 'Health status (Healthy / Bloodied / Down)',
            'hpExact': 'Exact hit points',
            'conditions': 'Conditions',
            'spells': 'Spells known',
            'slots': 'Spell slots left',
            'inventory': 'Inventory',
            'gold': 'Gold',
            'notes': 'Notes and backstory',
          }.entries)
            SwitchListTile(
              dense: true,
              title: Text(e.value),
              value: c.sharing[e.key] ?? false,
              onChanged: (v) => _update(() => c.sharing[e.key] = v),
            ),
        ]),
      ),
    ];
  }
}
