import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

const journalKinds = {
  'adventure': ('Adventure', Icons.auto_stories),
  'session': ('Sessions', Icons.event_note),
  'npc': ('NPCs', Icons.person),
  'location': ('Locations', Icons.place),
  'quest': ('Quests', Icons.flag),
  'item': ('Items', Icons.diamond),
  'other': ('Other', Icons.notes),
};

/// The campaign journal: sessions, NPCs, locations and quests, linked together.
class JournalTab extends StatefulWidget {
  final Campaign camp;
  final void Function(VoidCallback) update;

  /// Sets up a planned encounter (from a SET UP THIS FIGHT button).
  final void Function(PlannedEncounter)? onFight;
  const JournalTab({super.key, required this.camp, required this.update, this.onFight});

  @override
  State<JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends State<JournalTab> {
  String? selectedId;
  String filter = 'all';
  String search = '';
  int version = 0;

  /// Adventure pages being edited instead of read.
  final editing = <String>{};

  Campaign get camp => widget.camp;

  /// Kind first; adventure pages in their running order (pages never moved sort by title).
  static int _compare(JournalEntry a, JournalEntry b) {
    if (a.kind != b.kind) return a.kind.compareTo(b.kind);
    if (a.kind == 'adventure' && (a.order != 0 || b.order != 0)) {
      final x = a.order == 0 ? 1 << 20 : a.order, y = b.order == 0 ? 1 << 20 : b.order;
      if (x != y) return x.compareTo(y);
    }
    return a.title.compareTo(b.title);
  }

  /// Moves an adventure page up or down the running order.
  void _move(JournalEntry e, int dir) {
    final pages = camp.journal.where((x) => x.kind == 'adventure').toList()..sort(_compare);
    final i = pages.indexOf(e);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= pages.length) return;
    widget.update(() {
      pages.removeAt(i);
      pages.insert(j, e);
      for (var k = 0; k < pages.length; k++) {
        pages[k].order = k + 1;
      }
    });
  }

  // The page body being edited, so toolbar buttons can insert at the cursor.
  TextEditingController? _body;
  String? _bodyFor;

  void _insert(JournalEntry e, String snippet) {
    final c = _body;
    if (c == null) return;
    final sel = c.selection;
    final at = sel.isValid ? sel.start : c.text.length;
    final end = sel.isValid ? sel.end : c.text.length;
    final before = c.text.substring(0, at);
    final pre = before.isEmpty || before.endsWith('\n\n') ? '' : (before.endsWith('\n') ? '\n' : '\n\n');
    final text = '$pre$snippet\n';
    c.value = TextEditingValue(
      text: c.text.replaceRange(at, end, text),
      selection: TextSelection.collapsed(offset: at + text.length),
    );
    widget.update(() => e.body = c.text);
  }

  Future<void> _insertFight(JournalEntry e) async {
    if (camp.encounters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Plan a fight on the ENCOUNTERS tab first, then add its button here.')));
      return;
    }
    final pick = await showDialog<PlannedEncounter>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('WHICH FIGHT?'),
        children: [
          for (final f in camp.encounters)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f), child: Text(f.name)),
        ],
      ),
    );
    if (pick != null) _insert(e, '@fight ${pick.id}');
  }

  Future<void> _insertLoot(JournalEntry e) async {
    final gold = TextEditingController(text: '0');
    final xp = TextEditingController(text: '0');
    final items = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('TREASURE BUTTON'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: TextField(controller: gold, decoration: const InputDecoration(labelText: 'Gold'))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: xp, decoration: const InputDecoration(labelText: 'XP (for the whole party)'))),
            ]),
            TextField(controller: items, decoration: const InputDecoration(labelText: 'Items (separate with ;)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ADD')),
        ],
      ),
    );
    if (ok != true) return;
    final g = int.tryParse(gold.text) ?? 0, x = int.tryParse(xp.text) ?? 0;
    final it = items.text.trim();
    _insert(e, '@loot${g > 0 ? ' gold=$g' : ''}${x > 0 ? ' xp=$x' : ''}${it.isEmpty ? '' : ' items=$it'}');
  }

  Future<void> _insertChoice(JournalEntry e) async {
    final label = TextEditingController();
    String? to;
    final pages = camp.journal.where((x) => x.id != e.id).toList()..sort(_compare);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('CHOICE BUTTON'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('A button that jumps to another page, for when the story can go more than one way. '
                  'Add one for each choice: "If they fight", "If they talk", "If they sneak in"...',
                  style: TextStyle(color: RK.grey)),
              const SizedBox(height: 8),
              TextField(controller: label, autofocus: true, decoration: const InputDecoration(labelText: 'If the heroes...')),
              const SizedBox(height: 8),
              DropdownButton<String>(
                isExpanded: true,
                value: to,
                hint: const Text('...go to page'),
                items: [for (final p in pages) DropdownMenuItem(value: p.id, child: Text(p.title.isEmpty ? '(untitled)' : p.title))],
                onChanged: (v) => setD(() => to = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton(onPressed: to == null ? null : () => Navigator.pop(ctx, true), child: const Text('ADD')),
          ],
        ),
      ),
    );
    if (ok != true || to == null) return;
    _insert(e, '@goto $to | ${label.text.trim().isEmpty ? 'Go on' : label.text.trim()}');
    if (!e.links.contains(to)) widget.update(() => e.links.add(to!));
  }

  Widget _toolbar(JournalEntry e) {
    Widget b(IconData icon, String label, VoidCallback f) =>
        OutlinedButton.icon(onPressed: f, icon: Icon(icon, size: 16), label: Text(label));
    return Wrap(spacing: 6, runSpacing: 6, children: [
      b(Icons.title, 'HEADING', () => _insert(e, '## New heading')),
      b(Icons.record_voice_over, 'READ-ALOUD BOX', () => _insert(e, '> What the heroes see and hear...')),
      b(Icons.lightbulb_outline, 'TIP', () => _insert(e, 'TIP: A reminder for yourself...')),
      b(Icons.format_list_bulleted, 'BULLET', () => _insert(e, '- ')),
      b(Icons.sports_martial_arts, 'FIGHT BUTTON', () => _insertFight(e)),
      b(Icons.diamond, 'TREASURE BUTTON', () => _insertLoot(e)),
      b(Icons.alt_route, 'CHOICE BUTTON', () => _insertChoice(e)),
    ]);
  }

  static const _npcFields = [
    ('voice', 'How they talk', 'A gravelly whisper, calls everyone "friend"...'),
    ('knows', 'What they know', 'Secrets, rumours, directions...'),
    ('wants', 'What they want', 'Money, revenge, to be left alone...'),
  ];

  Widget _npcSheet(JournalEntry e) {
    final attitude = e.fields['attitude'] ?? 'neutral';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Attitude to the party: '),
          for (final (id, label, colour) in const [
            ('friendly', 'Friendly', Color(0xFF66BB6A)),
            ('neutral', 'Neutral', Color(0xFFBDBDBD)),
            ('hostile', 'Hostile', Color(0xFFEF5350)),
          ])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                label: Text(label, style: TextStyle(color: attitude == id ? colour : null)),
                selected: attitude == id,
                onSelected: (_) => widget.update(() => e.fields['attitude'] = id),
              ),
            ),
        ]),
        for (final (key, label, hint) in _npcFields)
          TextFormField(
            key: ValueKey('npc-$key-${e.id}-$version'),
            initialValue: e.fields[key] ?? '',
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(labelText: label, hintText: hint),
            onChanged: (v) => widget.update(() => e.fields[key] = v),
          ),
      ]),
    );
  }

  @override
  void dispose() {
    _body?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Open on the first adventure page (the "start here" page of a starter adventure).
    final pages = camp.journal.where((e) => e.kind == 'adventure').toList()..sort(_compare);
    if (pages.isNotEmpty) selectedId = pages.first.id;
  }

  void _new(String kind) {
    final e = JournalEntry(kind: kind, title: kind == 'session' ? 'Session ${camp.session}' : '');
    // A new adventure page opens ready to write in.
    if (kind == 'adventure') editing.add(e.id);
    widget.update(() => camp.journal.add(e));
    setState(() {
      selectedId = e.id;
      version++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = search.toLowerCase();
    final list = camp.journal
        .where((e) => filter == 'all' || e.kind == filter)
        .where((e) => q.isEmpty || e.title.toLowerCase().contains(q) || e.body.toLowerCase().contains(q))
        .toList()
      ..sort(_compare);
    final e = selectedId == null ? null : camp.journalById(selectedId!);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 320,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              PopupMenuButton<String>(
                onSelected: _new,
                itemBuilder: (_) => [
                  for (final k in journalKinds.entries)
                    PopupMenuItem(value: k.key, child: Row(children: [Icon(k.value.$2, size: 18), const SizedBox(width: 8), Text('New ${k.value.$1.toLowerCase().replaceAll(RegExp(r's$'), '')}')])),
                ],
                child: const IgnorePointer(
                  child: FilledButton(onPressed: null, child: Text('NEW PAGE')),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search the journal'),
                onChanged: (v) => setState(() => search = v),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                ChoiceChip(label: const Text('All'), selected: filter == 'all', onSelected: (_) => setState(() => filter = 'all')),
                for (final k in journalKinds.entries)
                  ChoiceChip(
                      label: Text(k.value.$1), selected: filter == k.key, onSelected: (_) => setState(() => filter = k.key)),
              ]),
            ]),
          ),
          Expanded(
            child: ListView(children: [
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Keep track of sessions, people, places and quests. Link pages together so you can '
                      'jump from a quest to the NPC who gave it.', style: TextStyle(color: RK.grey)),
                ),
              for (final x in list)
                ListTile(
                  dense: true,
                  selected: x.id == selectedId,
                  selectedTileColor: RK.redDark,
                  leading: Icon(journalKinds[x.kind]?.$2 ?? Icons.notes, size: 18),
                  title: Text(x.title.isEmpty ? '(untitled)' : x.title,
                      style: TextStyle(
                          decoration: x.kind == 'quest' && x.status == 'done' ? TextDecoration.lineThrough : null)),
                  subtitle: Text(x.body.split('\n').first.replaceFirst(RegExp(r'^(##|>|-|TIP:)\s*'), ''), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: x.kind == 'adventure' && x.id == selectedId
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: 'Earlier in the story',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.arrow_upward, size: 16),
                              onPressed: () => _move(x, -1)),
                          IconButton(
                              tooltip: 'Later in the story',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.arrow_downward, size: 16),
                              onPressed: () => _move(x, 1)),
                        ])
                      : null,
                  onTap: () => setState(() {
                    selectedId = x.id;
                    version++;
                  }),
                ),
            ]),
          ),
        ]),
      ),
      const VerticalDivider(width: 1),
      Expanded(
        child: e == null
            ? const Center(child: Text('Pick a page or make a new one.', style: TextStyle(color: RK.grey)))
            : _editor(e),
      ),
    ]);
  }

  Widget _editor(JournalEntry e) {
    final links = [for (final id in e.links) camp.journalById(id)].whereType<JournalEntry>().toList();
    final back = camp.backlinks(e.id).where((b) => !e.links.contains(b.id)).toList();
    final candidates = camp.journal.where((x) => x.id != e.id && !e.links.contains(x.id)).toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    void open(JournalEntry x) => setState(() {
          selectedId = x.id;
          version++;
        });
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (e.kind == 'adventure' && !editing.contains(e.id))
        _reader(e)
      else
      GamePanel(
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (e.kind == 'adventure')
            TextButton.icon(
              onPressed: () => setState(() => editing.remove(e.id)),
              icon: const Icon(Icons.auto_stories),
              label: const Text('READ'),
            ),
          TextButton.icon(
            onPressed: () => widget.update(() {
              for (final x in camp.journal) {
                x.links.remove(e.id);
              }
              camp.journal.remove(e);
              selectedId = null;
            }),
            icon: const Icon(Icons.delete_outline),
            label: const Text('DELETE'),
          ),
        ]),
        title: journalKinds[e.kind]?.$1 ?? 'Page',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: TextFormField(
                key: ValueKey('jt-${e.id}-$version'),
                initialValue: e.title,
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(labelText: 'Title'),
                onChanged: (v) => widget.update(() => e.title = v),
              ),
            ),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: e.kind,
              items: [for (final k in journalKinds.entries) DropdownMenuItem(value: k.key, child: Text(k.value.$1))],
              onChanged: (v) => widget.update(() => e.kind = v ?? e.kind),
            ),
            if (e.kind == 'quest') ...[
              const SizedBox(width: 12),
              FilterChip(
                label: const Text('Done'),
                selected: e.status == 'done',
                onSelected: (v) => widget.update(() => e.status = v ? 'done' : 'open'),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          if (e.kind == 'npc') _npcSheet(e),
          if (e.kind == 'adventure') ...[_toolbar(e), const SizedBox(height: 8)],
          Builder(builder: (_) {
            final key = '${e.id}-$version';
            if (_bodyFor != key) {
              _body?.dispose();
              _body = TextEditingController(text: e.body);
              _bodyFor = key;
            }
            return TextField(
              controller: _body,
              maxLines: e.kind == 'adventure' ? 40 : 16,
              minLines: 8,
              decoration: const InputDecoration(hintText: 'Who they are, what happened, what the party knows...'),
              onChanged: (v) => widget.update(() => e.body = v),
            );
          }),
          if (e.kind == 'adventure') const SizedBox(height: 4),
          if (e.kind == 'adventure')
            const Text('## heading, > read-aloud box, - bullet, TIP: tip. The buttons above add them for you.',
              style: TextStyle(color: RK.grey, fontSize: 11)),
          const SizedBox(height: 6),
          Text('Made ${e.created}', style: const TextStyle(color: RK.grey, fontSize: 11)),
        ]),
      ),
      GamePanel(
        title: 'Linked pages',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final l in links)
              InputChip(
                avatar: Icon(journalKinds[l.kind]?.$2 ?? Icons.notes, size: 16),
                label: Text(l.title.isEmpty ? '(untitled)' : l.title),
                onPressed: () => open(l),
                onDeleted: () => widget.update(() => e.links.remove(l.id)),
              ),
            if (candidates.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Link another page',
                onSelected: (id) => widget.update(() => e.links.add(id)),
                itemBuilder: (_) => [
                  for (final x in candidates)
                    PopupMenuItem(value: x.id, child: Text('${journalKinds[x.kind]?.$1 ?? ''}: ${x.title.isEmpty ? '(untitled)' : x.title}')),
                ],
                child: const Chip(avatar: Icon(Icons.add_link, size: 16), label: Text('LINK A PAGE')),
              ),
          ]),
          if (back.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Mentioned on', style: TextStyle(color: RK.grey, fontSize: 12)),
            Wrap(spacing: 6, children: [
              for (final b in back) ActionChip(label: Text(b.title.isEmpty ? '(untitled)' : b.title), onPressed: () => open(b)),
            ]),
          ],
        ]),
      ),
    ]);
  }

  // ---------- Reading an adventure page ----------

  Widget _reader(JournalEntry e) {
    return GamePanel(
      title: 'Adventure',
      trailing: TextButton.icon(
        onPressed: () => setState(() {
          editing.add(e.id);
          version++;
        }),
        icon: const Icon(Icons.edit),
        label: const Text('EDIT'),
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            ..._blocks(e),
          ]),
        ),
      ),
    );
  }

  List<Widget> _blocks(JournalEntry e) {
    final out = <Widget>[];
    final lines = e.body.split('\n');
    final para = <String>[];
    final aloud = <String>[];
    void flushPara() {
      if (para.isEmpty) return;
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SelectableText(para.join(' '), style: const TextStyle(fontSize: 15, height: 1.45)),
      ));
      para.clear();
    }

    void flushAloud() {
      if (aloud.isEmpty) return;
      // Blank '>' lines split the box into paragraphs.
      final text = aloud.join('\n').split(RegExp(r'\n\s*\n')).map((p) => p.replaceAll('\n', ' ').trim()).join('\n\n');
      out.add(Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: const BoxDecoration(
          color: RK.panelHigh,
          border: Border(left: BorderSide(color: RK.red, width: 4)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.record_voice_over, size: 16, color: RK.red),
            SizedBox(width: 6),
            Text('READ THIS OUT LOUD', style: TextStyle(color: RK.red, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          SelectableText(text, style: const TextStyle(fontSize: 16, height: 1.5, fontStyle: FontStyle.italic)),
        ]),
      ));
      aloud.clear();
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final line = raw.trim();
      if (line.startsWith('>')) {
        flushPara();
        aloud.add(line.substring(1).trim());
        continue;
      }
      flushAloud();
      if (line.isEmpty) {
        flushPara();
      } else if (line.startsWith('## ')) {
        flushPara();
        out.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(line.substring(3), style: Theme.of(context).textTheme.titleLarge?.copyWith(color: RK.red)),
        ));
      } else if (line.startsWith('- ')) {
        flushPara();
        out.add(Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 7, right: 10), child: Icon(Icons.circle, size: 6, color: RK.grey)),
            Expanded(child: SelectableText(line.substring(2), style: const TextStyle(fontSize: 15, height: 1.45))),
          ]),
        ));
      } else if (line.startsWith('TIP:')) {
        flushPara();
        out.add(Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: RK.line), borderRadius: BorderRadius.circular(6)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.lightbulb_outline, size: 18, color: Color(0xFFF9A825)),
            const SizedBox(width: 10),
            Expanded(child: SelectableText(line.substring(4).trim(), style: const TextStyle(fontSize: 14, height: 1.4))),
          ]),
        ));
      } else if (line.startsWith('@fight ')) {
        flushPara();
        out.add(_fightButton(line.substring(7).trim()));
      } else if (line.startsWith('@goto ')) {
        flushPara();
        out.add(_gotoButton(line.substring(6)));
      } else if (line.startsWith('@loot ')) {
        flushPara();
        out.add(_lootButton(e, i, line.substring(6)));
      } else {
        para.add(line);
      }
    }
    flushAloud();
    flushPara();
    return out;
  }

  Widget _gotoButton(String spec) {
    final parts = spec.split('|');
    final id = parts.first.trim();
    final label = parts.length > 1 ? parts.sublist(1).join('|').trim() : 'Go on';
    final page = camp.journalById(id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        onPressed: page == null
            ? null
            : () => setState(() {
                  selectedId = page.id;
                  version++;
                }),
        icon: const Icon(Icons.alt_route),
        label: Text(page == null ? '$label (page deleted)' : '$label: go to "${page.title}"'),
      ),
    );
  }

  Widget _fightButton(String id) {
    final enc = camp.encounters.where((x) => x.id == id).firstOrNull;
    if (enc == null) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('(This fight was deleted from the Encounters tab.)', style: TextStyle(color: RK.grey)),
      );
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RK.redDark.withValues(alpha: 0.35),
        border: Border.all(color: RK.red),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(children: [
        const Icon(Icons.sports_martial_arts, color: RK.red),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(enc.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Press the button when the fight starts. It sets up initiative and the battle map for you.',
                style: const TextStyle(color: RK.grey, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: widget.onFight == null ? null : () => widget.onFight!(enc),
          icon: const Icon(Icons.play_arrow),
          label: const Text('SET UP THIS FIGHT'),
        ),
      ]),
    );
  }

  Widget _lootButton(JournalEntry e, int line, String spec) {
    var gold = 0, xp = 0;
    var items = <String>[];
    final itemsAt = spec.indexOf('items=');
    if (itemsAt >= 0) {
      items = spec.substring(itemsAt + 6).split(';').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
      spec = spec.substring(0, itemsAt);
    }
    for (final part in spec.split(RegExp(r'\s+'))) {
      if (part.startsWith('gold=')) gold = int.tryParse(part.substring(5)) ?? 0;
      if (part.startsWith('xp=')) xp = int.tryParse(part.substring(3)) ?? 0;
    }
    final key = '${e.id}:$line';
    final done = camp.claimed.contains(key);
    final what = [
      if (gold > 0) '$gold gp',
      if (xp > 0) '$xp XP',
      ...items,
    ].join(', ');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: const Color(0xFFF9A825)), borderRadius: BorderRadius.circular(6)),
      child: Row(children: [
        const Icon(Icons.diamond, color: Color(0xFFF9A825)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Treasure and experience', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(what, style: const TextStyle(color: RK.grey, fontSize: 13)),
          ]),
        ),
        const SizedBox(width: 12),
        if (done)
          const Text('ADDED TO THE LOOT', style: TextStyle(color: RK.grey))
        else
          OutlinedButton.icon(
            onPressed: () {
              widget.update(() {
                camp.lootGold += gold;
                camp.lootXp += xp;
                camp.lootItems.addAll(items);
                camp.claimed.add(key);
                camp.addLog('loot', 'Found: $what.');
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Added to the party loot. Hand it out on the PARTY tab (loot panel).')));
            },
            icon: const Icon(Icons.add),
            label: const Text('ADD THIS TREASURE TO THE PARTY LOOT'),
          ),
      ]),
    );
  }
}
