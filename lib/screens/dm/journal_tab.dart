import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

const journalKinds = {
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
  const JournalTab({super.key, required this.camp, required this.update});

  @override
  State<JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends State<JournalTab> {
  String? selectedId;
  String filter = 'all';
  String search = '';
  int version = 0;

  Campaign get camp => widget.camp;

  void _new(String kind) {
    final e = JournalEntry(kind: kind, title: kind == 'session' ? 'Session ${camp.session}' : '');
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
      ..sort((a, b) => a.kind != b.kind ? a.kind.compareTo(b.kind) : a.title.compareTo(b.title));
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
                  subtitle: Text(x.body.split('\n').first, maxLines: 1, overflow: TextOverflow.ellipsis),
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
      GamePanel(
        trailing: TextButton.icon(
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
          TextFormField(
            key: ValueKey('jb-${e.id}-$version'),
            initialValue: e.body,
            maxLines: 16,
            minLines: 8,
            decoration: const InputDecoration(hintText: 'Who they are, what happened, what the party knows...'),
            onChanged: (v) => widget.update(() => e.body = v),
          ),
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
}
