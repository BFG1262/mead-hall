import 'package:flutter/material.dart';

import '../character.dart';
import '../content.dart';
import '../rules.dart';
import '../theme.dart';
import '../widgets/game.dart';
import 'dm/monster_actions.dart';

String _crLabel(num cr) => cr == 0.125 ? '1/8' : cr == 0.25 ? '1/4' : cr == 0.5 ? '1/2' : '${cr.toInt()}';

/// Asks for a whole number.
Future<int?> askNumber(BuildContext context, String title, {String initial = ''}) async {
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

/// Picks a monster from a searchable list.
Future<Monster?> pickMonster(BuildContext context, List<Monster> list, {required String title, String hint = ''}) {
  var q = '';
  return showDialog<Monster>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      final shown = list.where((m) => q.isEmpty || m.name.toLowerCase().contains(q.toLowerCase())).take(200).toList();
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          height: 520,
          child: Column(children: [
            if (hint.isNotEmpty) Text(hint, style: const TextStyle(color: RK.grey, fontSize: 12)),
            TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'),
              onChanged: (v) => setD(() => q = v),
            ),
            Expanded(
              child: ListView(children: [
                for (final m in shown)
                  ListTile(
                    dense: true,
                    title: Text(m.name),
                    subtitle: Text('CR ${m.crLabel} · AC ${m.ac} · HP ${m.hp} · ${m.speed}'),
                    onTap: () => Navigator.pop(ctx, m),
                  ),
                if (shown.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nothing matches.')),
              ]),
            ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL'))],
      );
    }),
  );
}

// ======================================================================
// Wild Shape
// ======================================================================

class WildShapePanel extends StatelessWidget {
  final Character c;
  final Sheet sheet;
  final bool beginner;
  final void Function(VoidCallback) update;
  const WildShapePanel({super.key, required this.c, required this.sheet, required this.beginner, required this.update});

  List<Monster> _forms() {
    final lim = sheet.wildShapeLimits;
    if (lim == null) return [];
    final (cr, swim, fly) = lim;
    return sheet.content.monsters.where((m) {
      if (!m.type.toLowerCase().contains('beast')) return false;
      if (m.cr > cr) return false;
      final sp = m.speed.toLowerCase();
      if (!fly && sp.contains('fly')) return false;
      if (!swim && sp.contains('swim')) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.cr != b.cr ? b.cr.compareTo(a.cr) : a.name.compareTo(b.name));
  }

  Future<void> _shift(BuildContext context) async {
    if (sheet.resources.containsKey('Wild Shape') && sheet.resourceLeft('Wild Shape') <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No Wild Shape uses left. They come back on a rest.')));
      return;
    }
    final lim = sheet.wildShapeLimits!;
    final m = await pickMonster(context, _forms(),
        title: 'WILD SHAPE',
        hint: 'Beasts up to CR ${_crLabel(lim.$1)}${lim.$3 ? '' : ', no flying'}${lim.$2 ? '' : ', no swimming'}.');
    if (m == null) return;
    update(() {
      c.wildShapeId = m.id;
      c.wildShapeHp = m.hp;
      if (sheet.resources.containsKey('Wild Shape')) {
        c.resourcesUsed['Wild Shape'] = (c.resourcesUsed['Wild Shape'] ?? 0) + 1;
      }
      if (sheet.is2024) {
        final t = sheet.levelIn('druid');
        if (t > c.hpTemp) c.hpTemp = t;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final form = sheet.wildShape;
    if (form == null) {
      return GamePanel(
        title: 'Wild Shape',
        child: Row(children: [
          Expanded(
            child: Text(beginner
                ? 'Turn into a beast you have seen. You use its body (and its attacks) but keep your mind.'
                : 'Not shifted.'),
          ),
          FilledButton.icon(onPressed: () => _shift(context), icon: const Icon(Icons.pets), label: const Text('WILD SHAPE')),
        ]),
      );
    }
    return GamePanel(
      highlight: true,
      title: 'Wild Shape: ${form.name}',
      trailing: TextButton.icon(
        onPressed: () => update(() {
          c.wildShapeId = null;
          c.wildShapeHp = 0;
        }),
        icon: const Icon(Icons.undo),
        label: const Text('CHANGE BACK'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('AC ${form.ac} · Speed ${form.speed} · STR ${form.scores['str']} DEX ${form.scores['dex']} CON ${form.scores['con']}'),
        const SizedBox(height: 6),
        if (!sheet.is2024) ...[
          HealthBar(current: c.wildShapeHp, max: form.hp),
          if (beginner)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Damage comes off the beast\'s HP first. At 0 you change back and the rest carries over to you.',
                  style: TextStyle(color: RK.grey, fontSize: 12)),
            ),
        ] else if (beginner)
          const Text('You keep your own HP and got temporary HP for the shift. Use the beast\'s AC, speed and attacks.',
              style: TextStyle(color: RK.grey, fontSize: 12)),
        const SizedBox(height: 6),
        MonsterActions(monster: form, name: '${c.name} (${form.name})'),
      ]),
    );
  }
}

// ======================================================================
// Companions
// ======================================================================

class CompanionsPanel extends StatelessWidget {
  final Character c;
  final Sheet sheet;
  final void Function(VoidCallback) update;
  const CompanionsPanel({super.key, required this.c, required this.sheet, required this.update});

  Future<void> _add(BuildContext context) async {
    final kind = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('ADD A COMPANION'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'monster'), child: const Text('From the monster list (a beast, familiar or mount)')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'custom'), child: const Text('Make my own')),
      ]),
    );
    if (kind == null || !context.mounted) return;
    if (kind == 'monster') {
      final m = await pickMonster(context, sheet.content.monsters, title: 'PICK A COMPANION');
      if (m == null) return;
      update(() => c.companions.add(Companion(name: m.name, monsterId: m.id, hp: m.hp, maxHp: m.hp, ac: m.ac)));
      return;
    }
    final name = TextEditingController();
    final hp = TextEditingController(text: '10');
    final ac = TextEditingController(text: '12');
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('NEW COMPANION'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: hp, decoration: const InputDecoration(labelText: 'Hit points'), keyboardType: TextInputType.number),
            TextField(controller: ac, decoration: const InputDecoration(labelText: 'Armor class'), keyboardType: TextInputType.number),
            TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Attacks and notes')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ADD')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final h = int.tryParse(hp.text) ?? 10;
      update(() => c.companions.add(Companion(
          name: name.text.trim(), hp: h, maxHp: h, ac: int.tryParse(ac.text) ?? 12, notes: notes.text.trim())));
    }
    for (final x in [name, hp, ac, notes]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      title: 'Companions',
      trailing: TextButton.icon(onPressed: () => _add(context), icon: const Icon(Icons.add), label: const Text('ADD')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (c.companions.isEmpty)
          const Text('A familiar, an animal companion or a mount gets its own card here with HP and attacks.',
              style: TextStyle(color: RK.grey)),
        for (final x in c.companions) _card(context, x),
      ]),
    );
  }

  Widget _card(BuildContext context, Companion x) {
    final m = sheet.content.monsterById(x.monsterId);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(border: Border.all(color: RK.grey.withValues(alpha: 0.4)), borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${x.name}${m != null && m.name != x.name ? ' (${m.name})' : ''}',
                style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
          ),
          Text('AC ${x.ac}'),
          IconButton(
            tooltip: 'Rename',
            icon: const Icon(Icons.edit, size: 18),
            onPressed: () async {
              final ctrl = TextEditingController(text: x.name);
              final n = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('NAME'),
                  content: TextField(controller: ctrl, autofocus: true),
                  actions: [FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('OK'))],
                ),
              );
              ctrl.dispose();
              if (n != null && n.trim().isNotEmpty) update(() => x.name = n.trim());
            },
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => update(() => c.companions.remove(x)),
          ),
        ]),
        Row(children: [
          Expanded(child: HealthBar(current: x.hp, max: x.maxHp)),
          IconButton(
            tooltip: 'Damage',
            icon: const Icon(Icons.remove_circle, color: RK.red),
            onPressed: () async {
              final v = await askNumber(context, 'Damage to ${x.name}');
              if (v != null && v > 0) update(() => x.hp = (x.hp - v).clamp(0, x.maxHp));
            },
          ),
          IconButton(
            tooltip: 'Heal',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () async {
              final v = await askNumber(context, 'Heal ${x.name}');
              if (v != null && v > 0) update(() => x.hp = (x.hp + v).clamp(0, x.maxHp));
            },
          ),
        ]),
        if (x.notes.isNotEmpty) Text(x.notes, style: const TextStyle(color: RK.grey, fontSize: 12)),
        if (m != null) MonsterActions(monster: m, name: x.name),
      ]),
    );
  }
}

// ======================================================================
// Timed effects
// ======================================================================

class EffectsPanel extends StatelessWidget {
  final Character c;
  final void Function(VoidCallback) update;
  const EffectsPanel({super.key, required this.c, required this.update});

  Future<void> _add(BuildContext context) async {
    final label = TextEditingController();
    var rounds = 10;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('ADD A TIMED EFFECT'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: label, autofocus: true, decoration: const InputDecoration(labelText: 'What is it? (Bless, Haste, a potion...)')),
              const SizedBox(height: 10),
              Wrap(spacing: 6, children: [
                for (final (l, r) in const [('1 round', 1), ('1 minute', 10), ('10 minutes', 100), ('1 hour', 600)])
                  ChoiceChip(label: Text(l), selected: rounds == r, onSelected: (_) => setD(() => rounds = r)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ADD')),
          ],
        ),
      ),
    );
    if (ok == true && label.text.trim().isNotEmpty) update(() => c.effects.add(PlayerEffect(label.text.trim(), rounds)));
    label.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      title: 'Timers',
      trailing: TextButton.icon(onPressed: () => _add(context), icon: const Icon(Icons.timer), label: const Text('ADD')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (c.effects.isEmpty)
          const Text('Effects counted in rounds tick down each time you press NEW TURN (or the DM gives you the turn).',
              style: TextStyle(color: RK.grey, fontSize: 12)),
        for (final e in c.effects)
          Row(children: [
            const Icon(Icons.timelapse, size: 18, color: RK.red),
            const SizedBox(width: 8),
            Expanded(child: Text(e.label)),
            Text(e.rounds >= 10 && e.rounds % 10 == 0 ? '${e.rounds ~/ 10} min' : '${e.rounds} rnd'),
            IconButton(onPressed: () => update(() => c.effects.remove(e)), icon: const Icon(Icons.close, size: 18)),
          ]),
      ]),
    );
  }
}

// ======================================================================
// Preparing spells
// ======================================================================

/// Lets a prepared caster change their spells after a long rest. Wizards
/// prepare from their spellbook; other casters from their whole list.
Future<bool> showPrepareSpells(BuildContext context, Character c) async {
  final s = Sheet(c);
  final source = s.usesSpellbook
      ? [
          ...s.spellbookSpells,
          ...s.classSpellList.where((x) => x.level > 0 && !x.classes.contains('wizard')),
        ]
      : s.classSpellList;
  final options = source.where((x) => x.level > 0 && x.level <= s.maxSpellLevel).toList()
    ..sort((a, b) => a.level != b.level ? a.level.compareTo(b.level) : a.name.compareTo(b.name));
  final picked = List<String>.of(c.spells);
  final limit = s.spellsAllowed;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('PREPARE SPELLS: ${picked.length} OF $limit'),
        content: SizedBox(
          width: 520,
          height: 520,
          child: Column(children: [
            Text(
                s.usesSpellbook
                    ? 'Pick from your spellbook. Copy new spells into it from the Spells step when you edit your hero.'
                    : 'Pick from your class list. You can change these after each long rest.',
                style: const TextStyle(color: RK.grey, fontSize: 12)),
            Expanded(
              child: ListView(children: [
                for (final sp in options)
                  CheckboxListTile(
                    dense: true,
                    value: picked.contains(sp.id),
                    title: Text('${sp.name}  ·  ${sp.levelLabel}'),
                    subtitle: Text(sp.school),
                    onChanged: (v) => setD(() {
                      if (v == true && picked.length < limit) picked.add(sp.id);
                      if (v == false) picked.remove(sp.id);
                    }),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('PREPARE')),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  if (s.usesSpellbook) {
    for (final id in c.spells) {
      if (!c.spellbook.contains(id) && (s.content.spellById(id)?.classes.contains('wizard') ?? false)) c.spellbook.add(id);
    }
  }
  c.spells = picked;
  return true;
}
