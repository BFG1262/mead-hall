import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../storage.dart';
import '../../theme.dart';
import 'campaign.dart';

// ---------------------------------------------------------------- side quests

/// Short stories for a hero whose player missed the session. {name} is the hero.
const sideQuestStories = [
  '{name} was called away to escort a merchant caravan through bandit country. The bandits learned to regret it.',
  '{name} spent the time hunting a beast that had been killing livestock in a nearby village, and came back with its head and the village\'s thanks.',
  '{name} answered an old friend\'s letter and helped them clear a haunted cellar. The ghost turned out to be very chatty.',
  '{name} took a job guarding a noble\'s wedding. Two assassins, one food fight and a stolen tiara later, the job was done.',
  '{name} went looking for a rumoured shrine in the hills, found it, and found out why nobody comes back from it. Almost nobody.',
  '{name} spent the time training with a retired champion, who taught some hard lessons the hard way.',
  '{name} tracked a band of smugglers to their sea cave and sank their boat with them still arguing on it.',
  '{name} was mistaken for a famous hero by a desperate town, and ended up having to actually become one for a week.',
  '{name} won a card game against the wrong people and had to fight their way out of the inn. They kept the winnings.',
  '{name} helped a lost young dragon find its way home. Its mother was grateful, mostly.',
  '{name} went into the sewers after a missing child and came out with the child, a map and a very bad smell.',
  '{name} guarded a wizard\'s tower while the wizard was away. Most of the tower is still standing.',
];

/// Small rewards for a side quest, picked at random if the DM wants.
const sideQuestRewards = [
  'Potion of Healing',
  'Potion of Healing',
  'Potion of Climbing',
  'Potion of Water Breathing',
  'Potion of Greater Healing',
  'Bag of Holding',
  'Cloak of Protection',
  'Boots of Elvenkind',
  'Goggles of Night',
  'Rope of Climbing',
  'Driftglobe',
  'Sending Stones',
  'Ring of Swimming',
  'A gem worth 100 gp',
  'A silver ring worth 50 gp',
  'A letter of thanks from a grateful noble',
];

String randomSideQuest(String name, [Random? r]) =>
    sideQuestStories[(r ?? Random()).nextInt(sideQuestStories.length)].replaceAll('{name}', name);

/// What an absent hero gets.
class SideQuest {
  bool on;
  int xp;
  int gold;
  String items;
  String story;
  SideQuest({this.on = true, this.xp = 0, this.gold = 0, this.items = '', this.story = ''});

  List<String> get itemList => items.split(RegExp(r'[;\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  Map<String, dynamic> toJson() => {'xp': xp, 'gold': gold, 'items': itemList, 'story': story};
}

/// XP each hero got this session (from SPLIT XP and level-up awards in the log).
int sessionXpEach(Campaign camp) =>
    camp.log.where((e) => e.session == camp.session && e.kind == 'xp').fold<int>(0, (a, e) => a + e.amount);

// ---------------------------------------------------------------- snapshots

Future<Directory> snapshotDir() async {
  final d = Directory('${(await Storage.base()).path}${Platform.pathSeparator}snapshots');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '-');

/// Saves a copy of the campaign. Returns the file name.
Future<String> saveSnapshot(Campaign camp, String label) async {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${now.year}-${two(now.month)}-${two(now.day)}-${two(now.hour)}${two(now.minute)}';
  final name = '${_safe(camp.name)}_${_safe(label)}_$stamp.json';
  final f = File('${(await snapshotDir()).path}${Platform.pathSeparator}$name');
  await f.writeAsString(const JsonEncoder.withIndent(' ').convert(camp.toJson()));
  return name;
}

class Snapshot {
  final File file;
  final String campaign;
  final int session;
  final DateTime saved;
  Snapshot(this.file, this.campaign, this.session, this.saved);
}

Future<List<Snapshot>> listSnapshots() async {
  final out = <Snapshot>[];
  await for (final f in (await snapshotDir()).list()) {
    if (f is! File || !f.path.endsWith('.json')) continue;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      out.add(Snapshot(f, (j['name'] as String?) ?? '?', (j['session'] as num?)?.toInt() ?? 1, await f.lastModified()));
    } catch (_) {}
  }
  out.sort((a, b) => b.saved.compareTo(a.saved));
  return out;
}

// ---------------------------------------------------------------- end of session

class EndSessionResult {
  final Set<String> present;
  final String notes;
  final Map<String, SideQuest> sideQuests;
  EndSessionResult(this.present, this.notes, this.sideQuests);
}

/// Asks who was here, what happened, and what the absent heroes did meanwhile.
class EndSessionDialog extends StatefulWidget {
  final Campaign camp;

  /// Heroes at the table right now (ticked or joined).
  final Set<String> here;
  const EndSessionDialog({super.key, required this.camp, required this.here});

  @override
  State<EndSessionDialog> createState() => _EndSessionDialogState();
}

class _EndSessionDialogState extends State<EndSessionDialog> {
  late final Set<String> present;
  final notes = TextEditingController();
  final quests = <String, SideQuest>{};
  final rng = Random();

  Campaign get camp => widget.camp;

  @override
  void initState() {
    super.initState();
    present = {...widget.here, ...camp.present}..removeWhere((id) => camp.fallen.containsKey(id));
    final xp = sessionXpEach(camp);
    for (final id in camp.roster.keys) {
      if (camp.fallen.containsKey(id)) continue;
      quests[id] = SideQuest(xp: xp, story: randomSideQuest(_name(id), rng));
    }
  }

  String _name(String id) => camp.roster[id]?.split(',').first ?? id;

  @override
  Widget build(BuildContext context) {
    final absent = camp.roster.keys.where((id) => !present.contains(id) && !camp.fallen.containsKey(id)).toList();
    return AlertDialog(
      title: Text('END SESSION ${camp.session}'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('This saves a copy of the campaign, writes a session page in the Journal with a recap, '
                'and starts the next session. Nothing is deleted.', style: TextStyle(color: RK.grey)),
            const SizedBox(height: 14),
            const Text('WHO WAS HERE TONIGHT?', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
            if (camp.roster.isEmpty) const Text('No heroes have played in this campaign yet.', style: TextStyle(color: RK.grey)),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final id in camp.roster.keys)
                if (!camp.fallen.containsKey(id))
                  FilterChip(
                    label: Text(_name(id)),
                    selected: present.contains(id),
                    onSelected: (on) => setState(() => on ? present.add(id) : present.remove(id)),
                  ),
            ]),
            const SizedBox(height: 14),
            const Text('WHAT HAPPENED (YOUR NOTES)', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 6),
            TextField(
              controller: notes,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                  hintText: 'The big moments, who the party met, what they decided, where they stopped...'),
            ),
            const SizedBox(height: 6),
            const Text('The app adds the fights, loot and XP from the log for you.', style: TextStyle(color: RK.grey, fontSize: 12)),
            if (absent.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('SIDE QUESTS FOR ABSENT HEROES', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
              const Text('Heroes whose players missed tonight go on their own adventure and still get XP and treasure. '
                  'If their player plays on another PC, it reaches them the next time they join.',
                  style: TextStyle(color: RK.grey, fontSize: 12)),
              for (final id in absent) _questCard(id),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        FilledButton(
          onPressed: () => Navigator.pop(
              context,
              EndSessionResult(present, notes.text.trim(), {
                for (final id in absent)
                  if (quests[id]!.on) id: quests[id]!,
              })),
          child: const Text('END SESSION'),
        ),
      ],
    );
  }

  Widget _questCard(String id) {
    final q = quests[id]!;
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(_name(id), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            const Text('Side quest'),
            Switch(value: q.on, onChanged: (v) => setState(() => q.on = v)),
          ]),
          if (q.on) ...[
            TextFormField(
              key: ValueKey('story-$id-${q.story.hashCode}'),
              initialValue: q.story,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'What they did',
                suffixIcon: IconButton(
                  tooltip: 'Another story',
                  icon: const Icon(Icons.casino),
                  onPressed: () => setState(() => q.story = randomSideQuest(_name(id), rng)),
                ),
              ),
              onChanged: (v) => q.story = v,
            ),
            const SizedBox(height: 8),
            Row(children: [
              SizedBox(
                width: 110,
                child: TextFormField(
                  initialValue: '${q.xp}',
                  decoration: const InputDecoration(labelText: 'XP'),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => q.xp = int.tryParse(v) ?? 0,
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 110,
                child: TextFormField(
                  initialValue: '${q.gold}',
                  decoration: const InputDecoration(labelText: 'Gold'),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => q.gold = int.tryParse(v) ?? 0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: ValueKey('items-$id-${q.items.hashCode}'),
                  initialValue: q.items,
                  decoration: InputDecoration(
                    labelText: 'Items (separate with ;)',
                    suffixIcon: IconButton(
                      tooltip: 'Add a random item',
                      icon: const Icon(Icons.card_giftcard),
                      onPressed: () => setState(() {
                        final pick = sideQuestRewards[rng.nextInt(sideQuestRewards.length)];
                        q.items = q.items.trim().isEmpty ? pick : '${q.items.trim()}; $pick';
                      }),
                    ),
                  ),
                  onChanged: (v) => q.items = v,
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- recap

/// The last session's page, for "previously on...".
JournalEntry? lastSessionPage(Campaign camp) {
  final pages = camp.journal.where((e) => e.kind == 'session' && e.title.startsWith('Session ')).toList();
  if (pages.isEmpty) return null;
  int num(JournalEntry e) => int.tryParse(RegExp(r'Session (\d+)').firstMatch(e.title)?.group(1) ?? '') ?? 0;
  pages.sort((a, b) => num(b).compareTo(num(a)));
  return pages.first;
}

/// Turns a session page into something to read out loud.
String previouslyOn(Campaign camp) {
  final page = lastSessionPage(camp);
  if (page == null) return '';
  final b = StringBuffer('Previously, in ${camp.name}...\n\n');
  for (final line in page.body.split('\n')) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('## Recap from the log') || t.startsWith('## Side quests')) {
      if (t.isNotEmpty) b.writeln();
      continue;
    }
    b.writeln(t.replaceFirst(RegExp(r'^##\s*'), '').replaceFirst(RegExp(r'^- '), ''));
  }
  return b.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Shows the recap with buttons to send it to the players and the TV.
Future<void> showRecapDialog(BuildContext context, Campaign camp,
    {required void Function(String text)? onSend, required void Function(String text) onTv}) {
  final text = previouslyOn(camp);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('PREVIOUSLY ON...'),
      content: SizedBox(
        width: 620,
        child: text.isEmpty
            ? const Text('No session has been ended yet. When you finish a session, press END SESSION and the '
                'recap shows up here next time.')
            : SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const Text('Read this out loud to start the session, or send it to everyone.',
                      style: TextStyle(color: RK.grey)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: RK.panelHigh,
                      border: Border(left: BorderSide(color: RK.red, width: 4)),
                    ),
                    child: SelectableText(text, style: const TextStyle(fontSize: 15, height: 1.5)),
                  ),
                ]),
              ),
      ),
      actions: [
        if (text.isNotEmpty && onSend != null)
          TextButton.icon(
            onPressed: () => onSend(text),
            icon: const Icon(Icons.send),
            label: const Text('SEND TO PLAYERS'),
          ),
        if (text.isNotEmpty)
          TextButton.icon(onPressed: () => onTv(text), icon: const Icon(Icons.tv), label: const Text('SHOW ON TV')),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
      ],
    ),
  );
}
