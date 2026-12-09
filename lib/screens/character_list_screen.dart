import 'package:flutter/material.dart';

import '../character.dart';
import '../rules.dart';
import '../storage.dart';
import '../theme.dart';
import '../widgets/game.dart';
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

  @override
  Widget build(BuildContext context) {
    final list = characters;
    return GameScaffold(
      title: 'Your heroes',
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
                    Text('Level ${c.level} ${s.charClass?.name ?? '?'}',
                        style: const TextStyle(color: RK.grey)),
                  ]),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit') _openBuilder(c);
                    if (v == 'print') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SheetScreen(character: c)));
                    }
                    if (v == 'delete') _delete(c);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit / level up')),
                    PopupMenuItem(value: 'print', child: Text('Print character sheet')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ]),
              const SizedBox(height: 10),
              Text(s.speciesName +
                  (s.subclass != null ? '  ·  ${s.subclass!.name}' : '')),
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
