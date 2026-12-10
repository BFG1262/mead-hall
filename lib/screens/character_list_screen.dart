import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../character.dart';
import '../rules.dart';
import '../starter.dart';
import '../storage.dart';
import '../theme.dart';
import '../widgets/game.dart';
import '../widgets/join_dialog.dart';
import 'builder_screen.dart';
import 'dashboard_screen.dart';
import 'sheet_screen.dart';

class CharacterListScreen extends StatefulWidget {
  const CharacterListScreen({super.key});

  @override
  State<CharacterListScreen> createState() => _CharacterListScreenState();
}

class _CharacterListScreenState extends State<CharacterListScreen> {
  List<Character>? characters;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Storage.loadAll();
    if (mounted) setState(() => characters = list);
  }

  Future<void> _openBuilder([Character? existing]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => BuilderScreen(existing: existing)));
    await _load();
  }

  Future<void> _open(Character c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => DashboardScreen(character: c)));
    await _load();
  }

  Future<void> _delete(Character c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${c.name}?'),
        content: const Text('This removes the character from this PC. It can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await Storage.delete(c);
      await _load();
    }
  }

  /// Joins a DM's game and picks a hero: one of yours or one of the DM's.
  Future<void> _joinGame() async {
    final res = await showJoinDialog(context);
    if (res == null || !mounted) return;
    await _load();
    if (!mounted) return;
    await _open(res.character);
  }

  /// The four level 10 heroes from the starter adventure, The Drowned Lantern.
  Future<void> _addStarters() async {
    final n = await Starter.addHeroes();
    await _load();
    if (!mounted) return;
    _snack(n == 0
        ? 'The starter heroes are already here.'
        : 'Added $n starter hero${n == 1 ? '' : 'es'}: Torvald, Sister Mirela, Pip and Ithrael. They are level 10, '
            'ready for The Drowned Lantern.');
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  /// Saves a hero to a file you can copy to another PC or send to a friend.
  Future<void> _export(Character c) async {
    final safe = c.name.trim().isEmpty ? 'hero' : c.name.trim().replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '');
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save ${c.name} to a file',
      fileName: '$safe.meadhall',
      type: FileType.custom,
      allowedExtensions: ['meadhall'],
    );
    if (path == null) return;
    final out = path.toLowerCase().endsWith('.meadhall') ? path : '$path.meadhall';
    try {
      await File(out).writeAsString(const JsonEncoder.withIndent('  ').convert(c.toJson()));
      _snack('Saved ${c.name} to $out');
    } catch (e) {
      _snack('Couldn\'t save the file: $e');
    }
  }

  /// Loads heroes from .meadhall (or .json) files.
  Future<void> _import() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Pick hero files',
      type: FileType.custom,
      allowedExtensions: ['meadhall', 'json'],
      allowMultiple: true,
    );
    if (res == null) return;
    final existing = {for (final c in characters ?? <Character>[]) c.id};
    var added = 0;
    final failed = <String>[];
    for (final f in res.files) {
      final path = f.path;
      if (path == null) continue;
      try {
        final j = jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
        if (j['name'] == null || j['rules'] == null) throw const FormatException('not a hero');
        var hero = Character.fromJson(j);
        // Keep both if this hero is already here (e.g. an older copy).
        if (existing.contains(hero.id)) {
          j.remove('id');
          hero = Character.fromJson(j)..name = '${hero.name} (copy)';
        }
        await Storage.save(hero);
        added++;
      } catch (_) {
        failed.add(f.name);
      }
    }
    await _load();
    _snack([
      if (added > 0) 'Imported $added hero${added == 1 ? '' : 'es'}.',
      if (failed.isNotEmpty) 'Couldn\'t read: ${failed.join(', ')}',
    ].join(' '));
  }

  @override
  Widget build(BuildContext context) {
    final list = characters;
    return GameScaffold(
      title: 'Your heroes',
      actions: [
        FilledButton.icon(onPressed: _joinGame, icon: const Icon(Icons.wifi), label: const Text('JOIN A GAME')),
        const SizedBox(width: 8),
        TextButton.icon(onPressed: _addStarters, icon: const Icon(Icons.groups), label: const Text('ADD THE STARTER HEROES')),
        TextButton.icon(onPressed: _import, icon: const Icon(Icons.file_open), label: const Text('IMPORT HERO')),
        const SizedBox(width: 8),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: RK.red,
        foregroundColor: RK.white,
        icon: const Icon(Icons.add),
        label: const Text('NEW HERO', style: TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700)),
        onPressed: () => _openBuilder(),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
              ? Center(
                  child: GamePanel(
                    title: 'No heroes yet',
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Every legend starts somewhere. Build your first hero.'),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: () => _openBuilder(), child: const Text('NEW HERO')),
                    ]),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [for (final c in list) _heroCard(c)],
                  ),
                ),
    );
  }

  Widget _heroCard(Character c) {
    final s = Sheet(c);
    final theme = Theme.of(context);
    return SizedBox(
      width: 320,
      child: InkWell(
        onTap: () => _open(c),
        child: GamePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: RK.redDark,
                    border: Border.all(color: RK.red, width: 2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase(),
                      style: theme.textTheme.headlineSmall),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: theme.textTheme.titleLarge, overflow: TextOverflow.ellipsis),
                    Text('Level ${c.level} ${s.classLabel.isEmpty ? '?' : s.classLabel}',
                        style: const TextStyle(color: RK.grey)),
                  ]),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit') _openBuilder(c);
                    if (v == 'print') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SheetScreen(character: c)));
                    }
                    if (v == 'export') _export(c);
                    if (v == 'delete') _delete(c);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit / level up')),
                    PopupMenuItem(value: 'print', child: Text('Print character sheet')),
                    PopupMenuItem(value: 'export', child: Text('Save to a file (share / back up)')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ]),
              const SizedBox(height: 10),
              Text(s.speciesName +
                  (s.subclassLabel.isNotEmpty ? '  ·  ${s.subclassLabel}' : '')),
              Text('${c.rules} rules', style: const TextStyle(color: RK.grey, fontSize: 12)),
              const SizedBox(height: 10),
              HealthBar(current: s.hpCurrent, max: s.maxHp, temp: c.hpTemp),
            ],
          ),
        ),
      ),
    );
  }
}
