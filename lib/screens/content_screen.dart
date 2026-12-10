import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../content.dart';
import '../packs/pack_store.dart';
import '../theme.dart';
import '../widgets/game.dart';

/// Manage imported content packs (Aurora element files).
class ContentScreen extends StatefulWidget {
  const ContentScreen({super.key});

  @override
  State<ContentScreen> createState() => _ContentScreenState();
}

class _ContentScreenState extends State<ContentScreen> {
  bool busy = false;

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _addUrl() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ADD CONTENT FROM AN INDEX URL'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Paste the link to an Aurora content index file (it ends in .index). '
                'Mead Hall downloads everything it lists and keeps a copy on this PC.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'https://.../something.index'),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
            const SizedBox(height: 12),
            const Text('Only add content from books you own. Imported content stays on this PC.',
                style: TextStyle(color: RK.grey, fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('DOWNLOAD')),
        ],
      ),
    );
    ctrl.dispose();
    if (url == null || url.isEmpty) return;
    if (!url.toLowerCase().startsWith('http')) {
      _snack('That doesn\'t look like a web link.');
      return;
    }
    await _download(url);
  }

  Future<void> _download(String url, {PackInfo? existing}) async {
    final status = ValueNotifier<(String, double?)>(('Starting...', null));
    setState(() => busy = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'DOWNLOADING CONTENT' : 'UPDATING ${existing.name.toUpperCase()}'),
        content: SizedBox(
          width: 440,
          child: ValueListenableBuilder<(String, double?)>(
            valueListenable: status,
            builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: v.$2),
              const SizedBox(height: 10),
              Text(v.$1),
            ]),
          ),
        ),
      ),
    );
    try {
      final p = await PackStore.installFromIndex(url, existing: existing, onProgress: (s, prog) => status.value = (s, prog));
      if (!mounted) return;
      Navigator.pop(context);
      _snack('${p.name}: ${_summary(p)}');
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      _snack('Couldn\'t download that content: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _addFolder() async {
    final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Pick a folder of Aurora .xml files');
    if (dir == null) return;
    setState(() => busy = true);
    try {
      final p = await PackStore.installFromFolder(dir);
      _snack('${p.name}: ${_summary(p)}');
    } catch (e) {
      _snack('Couldn\'t import that folder: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _summary(PackInfo p) {
    final parts = [
      for (final e in p.counts.entries)
        if (e.value > 0) '${e.value} ${e.key}',
    ];
    return parts.isEmpty ? 'nothing Mead Hall can use was found' : parts.join(', ');
  }

  Future<void> _remove(PackInfo p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${p.name}?'),
        content: const Text('This deletes the downloaded files from this PC. Heroes built with its content '
            'keep their choices, but those parts show as missing until you add the pack again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('REMOVE')),
        ],
      ),
    );
    if (ok != true) return;
    await PackStore.remove(p);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s14 = Content.of('2014');
    final s24 = Content.of('2024');
    return GameScaffold(
      title: 'Content',
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          GamePanel(
            title: 'Built in',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('The free System Reference Document (SRD 5.1 and 5.2) is always included.'),
              const SizedBox(height: 8),
              Text('2014 rules now: ${s14.species.length} races, ${s14.classes.length} classes, '
                  '${s14.classes.fold<int>(0, (a, c) => a + c.subclasses.length)} subclasses, '
                  '${s14.backgrounds.length} backgrounds, ${s14.feats.length} feats, ${s14.spells.length} spells, '
                  '${s14.items.length} items', style: const TextStyle(color: RK.grey)),
              Text('2024 rules now: ${s24.species.length} species, ${s24.classes.length} classes, '
                  '${s24.classes.fold<int>(0, (a, c) => a + c.subclasses.length)} subclasses, '
                  '${s24.backgrounds.length} backgrounds, ${s24.feats.length} feats, ${s24.spells.length} spells, '
                  '${s24.items.length} items', style: const TextStyle(color: RK.grey)),
            ]),
          ),
          GamePanel(
            title: 'Add content',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Import Aurora Builder content files: races, subraces, classes and subclasses, backgrounds, '
                  'feats, spells, weapons, armor and items. Most of the rules come across automatically; '
                  'special one-off rules show as text you apply yourself.'),
              const SizedBox(height: 4),
              const Text('Only add content from books you own. Packs stay on this PC and are never uploaded.',
                  style: TextStyle(color: RK.grey, fontSize: 12)),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  onPressed: busy ? null : _addUrl,
                  icon: const Icon(Icons.link),
                  label: const Text('ADD FROM INDEX URL'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _addFolder,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('ADD A FOLDER OF FILES'),
                ),
              ]),
            ]),
          ),
          if (PackStore.packs.isEmpty)
            const GamePanel(child: Text('No packs added yet.')),
          for (final p in PackStore.packs) _packCard(p),
        ],
      ),
    );
  }

  Widget _packCard(PackInfo p) {
    return GamePanel(
      highlight: p.enabled,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleLarge)),
          Switch(
            value: p.enabled,
            onChanged: busy
                ? null
                : (v) async {
                    await PackStore.setEnabled(p, v);
                    setState(() {});
                  },
          ),
        ]),
        Text(p.url ?? p.folder ?? '', style: const TextStyle(color: RK.grey, fontSize: 12)),
        const SizedBox(height: 6),
        Text('${p.files} files · updated ${p.updated} · ${_summary(p)}'),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('Use with'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '2014', label: Text('2014 RULES')),
              ButtonSegment(value: '2024', label: Text('2024 RULES')),
            ],
            selected: {p.rules},
            onSelectionChanged: (v) async {
              await PackStore.setRules(p, v.first);
              setState(() {});
            },
          ),
          if (p.url != null)
            OutlinedButton.icon(
              onPressed: busy ? null : () => _download(p.url!, existing: p),
              icon: const Icon(Icons.sync),
              label: const Text('UPDATE'),
            ),
          TextButton.icon(
            onPressed: busy ? null : () => _remove(p),
            icon: const Icon(Icons.delete_outline),
            label: const Text('REMOVE'),
          ),
        ]),
      ]),
    );
  }
}
