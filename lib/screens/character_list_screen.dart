import 'package:flutter/material.dart';

import '../character.dart';
import '../rules.dart';
import '../storage.dart';
import 'builder_screen.dart';
import 'dashboard_screen.dart';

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
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => BuilderScreen(existing: existing)));
    await _load();
  }

  Future<void> _open(Character c) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => DashboardScreen(character: c)));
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

  @override
  Widget build(BuildContext context) {
    final list = characters;
    return Scaffold(
      appBar: AppBar(title: const Text('Your characters')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('New character'),
        onPressed: () => _openBuilder(),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
              ? const Center(
                  child: Text('No characters yet. Click "New character" to build one.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    for (final c in list)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                              child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase())),
                          title: Text(c.name),
                          subtitle: Text(_summary(c)),
                          onTap: () => _open(c),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'edit') _openBuilder(c);
                              if (v == 'delete') _delete(c);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit / level up')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  String _summary(Character c) {
    final s = Sheet(c);
    return '${s.species?.name ?? '?'} ${s.charClass?.name ?? '?'} ${c.level}'
        '${s.subclass != null ? ' (${s.subclass!.name})' : ''}  ·  ${c.rules} rules';
  }
}
