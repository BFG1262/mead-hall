import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/game.dart';
import 'builtin_tables.dart';
import 'campaign.dart';

/// Rolls an entry and fills in "{Other table}" references and dice like "2d6".
String rollOnTable(RandomTable t, List<RandomTable> all, [Random? rng, int depth = 0]) {
  final r = rng ?? Random();
  var text = t.roll(r);
  if (depth < 4) {
    text = text.replaceAllMapped(RegExp(r'\{([^}]+)\}'), (m) {
      final name = m.group(1)!.toLowerCase();
      for (final x in all) {
        if (x.name.toLowerCase() == name) return rollOnTable(x, all, r, depth + 1);
      }
      return m.group(0)!;
    });
  }
  // Roll simple dice in the result: "2d6 x 10 gold" -> "7 (2d6) x 10 gold".
  return text.replaceAllMapped(RegExp(r'\b(\d+)d(\d+)\b'), (m) {
    final n = int.parse(m.group(1)!);
    final d = int.parse(m.group(2)!);
    if (n < 1 || n > 50 || d < 2 || d > 100) return m.group(0)!;
    var total = 0;
    for (var i = 0; i < n; i++) {
      total += r.nextInt(d) + 1;
    }
    return '$total (${m.group(0)})';
  });
}

/// Random tables: names, rumours, loot, weather, and your own.
class TablesTab extends StatefulWidget {
  final Campaign camp;
  final void Function(VoidCallback) update;

  /// Sends a result to the players as a handout (null when not hosting).
  final void Function(String text)? onSend;
  const TablesTab({super.key, required this.camp, required this.update, this.onSend});

  @override
  State<TablesTab> createState() => _TablesTabState();
}

class _TablesTabState extends State<TablesTab> {
  final results = <(String, String)>[];
  String category = 'All';

  Campaign get camp => widget.camp;

  List<RandomTable> get all => [...builtinTables(), ...camp.tables];

  void _roll(RandomTable t) {
    final r = rollOnTable(t, all);
    setState(() => results.insert(0, (t.name, r)));
  }

  Future<void> _edit([RandomTable? t]) async {
    final name = TextEditingController(text: t?.name ?? '');
    final cat = TextEditingController(text: t?.category ?? 'Custom');
    final body = TextEditingController(text: t?.entries.join('\n') ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t == null ? 'NEW TABLE' : 'EDIT TABLE'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category')),
            const SizedBox(height: 8),
            TextField(
              controller: body,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: 'One entry per line.\n"3x Goblins" comes up three times as often.\n'
                    '"{Tavern names}" rolls on another table. Dice like 2d6 are rolled for you.',
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('SAVE')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final entries = body.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
      widget.update(() {
        if (t == null) {
          camp.tables.add(RandomTable(name: name.text.trim(), category: cat.text.trim(), entries: entries));
        } else {
          t
            ..name = name.text.trim()
            ..category = cat.text.trim()
            ..entries = entries;
        }
      });
    }
    name.dispose();
    cat.dispose();
    body.dispose();
  }

  Future<void> _import() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Pick table files (.txt or .csv, one entry per line)',
      type: FileType.custom,
      allowedExtensions: ['txt', 'csv'],
      allowMultiple: true,
    );
    if (res == null) return;
    var n = 0;
    for (final f in res.files) {
      if (f.path == null) continue;
      try {
        final t = RandomTable.fromText(f.name.replaceAll(RegExp(r'\.(txt|csv)$', caseSensitive: false), ''),
            await File(f.path!).readAsString());
        if (t.entries.isEmpty) continue;
        widget.update(() => camp.tables.add(t..category = 'Imported'));
        n++;
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported $n table${n == 1 ? '' : 's'}.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tables = all;
    final cats = ['All', ...{for (final t in tables) t.category}];
    final shown = tables.where((t) => category == 'All' || t.category == category).toList();
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 3,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          GamePanel(
            title: 'Random tables',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('NEW TABLE')),
                OutlinedButton.icon(onPressed: _import, icon: const Icon(Icons.file_open), label: const Text('IMPORT TXT / CSV')),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in cats)
                  ChoiceChip(label: Text(c), selected: category == c, onSelected: (_) => setState(() => category = c)),
              ]),
            ]),
          ),
          for (final t in shown)
            GamePanel(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
                    Text('${t.category} · ${t.entries.length} entries', style: const TextStyle(color: RK.grey, fontSize: 12)),
                  ]),
                ),
                if (camp.tables.contains(t)) ...[
                  IconButton(tooltip: 'Edit', onPressed: () => _edit(t), icon: const Icon(Icons.edit)),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () => widget.update(() => camp.tables.remove(t)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
                FilledButton.icon(onPressed: () => _roll(t), icon: const Icon(Icons.casino), label: const Text('ROLL')),
              ]),
            ),
        ]),
      ),
      const VerticalDivider(width: 1),
      Expanded(
        flex: 2,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('RESULTS', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (results.isEmpty) const Text('Roll on a table and the result shows here.', style: TextStyle(color: RK.grey)),
          for (final (name, text) in results)
            GamePanel(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(color: RK.grey, fontSize: 12)),
                SelectableText(text, style: const TextStyle(fontSize: 16)),
                Wrap(children: [
                  if (widget.onSend != null)
                    TextButton.icon(
                      onPressed: () => widget.onSend!(text),
                      icon: const Icon(Icons.send),
                      label: const Text('SEND TO PLAYERS'),
                    ),
                  TextButton.icon(
                    onPressed: () {
                      widget.update(() => camp.addLog('note', '$name: $text'));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to the session log.')));
                    },
                    icon: const Icon(Icons.edit_note),
                    label: const Text('ADD TO LOG'),
                  ),
                ]),
              ]),
            ),
        ]),
      ),
    ]);
  }
}
