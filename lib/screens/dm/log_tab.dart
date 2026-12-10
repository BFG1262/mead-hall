import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

/// The combat log for each session, and a recap to read out next time.
class LogTab extends StatefulWidget {
  final Campaign camp;
  final void Function(VoidCallback) update;
  const LogTab({super.key, required this.camp, required this.update});

  @override
  State<LogTab> createState() => _LogTabState();
}

class _LogTabState extends State<LogTab> {
  int? viewing;

  Campaign get camp => widget.camp;

  IconData _icon(String kind) {
    switch (kind) {
      case 'start':
        return Icons.flag;
      case 'end':
        return Icons.outlined_flag;
      case 'damage':
        return Icons.bolt;
      case 'heal':
        return Icons.favorite;
      case 'down':
        return Icons.dangerous;
      case 'crit':
        return Icons.star;
      case 'attack':
        return Icons.casino;
      case 'condition':
        return Icons.timelapse;
      case 'loot':
        return Icons.diamond;
      case 'xp':
        return Icons.trending_up;
      default:
        return Icons.notes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = viewing ?? camp.session;
    final sessions = {for (final e in camp.log) e.session, camp.session}.toList()..sort();
    final entries = camp.log.where((e) => e.session == session).toList().reversed.toList();
    final recap = sessionRecap(camp, session);
    return ListView(padding: const EdgeInsets.all(16), children: [
      GamePanel(
        title: 'Session $session',
        child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          DropdownButton<int>(
            value: session,
            items: [for (final s in sessions) DropdownMenuItem(value: s, child: Text('Session $s'))],
            onChanged: (v) => setState(() => viewing = v),
          ),
          FilledButton.icon(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('NEW SESSION'),
                  content: Text('Start session ${camp.session + 1}? Session ${camp.session} keeps its log and recap.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('START')),
                  ],
                ),
              );
              if (ok != true) return;
              widget.update(() {
                camp.session++;
                viewing = null;
              });
            },
            icon: const Icon(Icons.add),
            label: const Text('START NEXT SESSION'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final ctrl = TextEditingController();
              final t = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('ADD A NOTE TO THE LOG'),
                  content: TextField(controller: ctrl, autofocus: true, maxLines: 3),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('ADD')),
                  ],
                ),
              );
              ctrl.dispose();
              if (t == null || t.trim().isEmpty) return;
              widget.update(() => camp.log.add(LogEntry(session: session, round: camp.round, kind: 'note', text: t.trim())));
            },
            icon: const Icon(Icons.edit_note),
            label: const Text('ADD NOTE'),
          ),
        ]),
      ),
      GamePanel(
        title: 'Recap',
        highlight: true,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: recap));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recap copied.')));
            },
            icon: const Icon(Icons.copy),
            label: const Text('COPY'),
          ),
          TextButton.icon(
            onPressed: () {
              widget.update(() {
                final existing = camp.journal.where((j) => j.kind == 'session' && j.title == 'Session $session');
                if (existing.isNotEmpty) {
                  existing.first.body = recap;
                } else {
                  camp.journal.add(JournalEntry(kind: 'session', title: 'Session $session', body: recap));
                }
              });
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text('Saved to the journal as "Session $session".')));
            },
            icon: const Icon(Icons.menu_book),
            label: const Text('SAVE TO JOURNAL'),
          ),
        ]),
        child: SelectableText(recap),
      ),
      GamePanel(
        title: 'Log (${entries.length})',
        child: Column(children: [
          if (entries.isEmpty)
            const Text('Fights, damage, heroes going down, crits, loot and XP are logged here as you play.',
                style: TextStyle(color: RK.grey)),
          for (final e in entries.take(400))
            ListTile(
              dense: true,
              leading: Icon(_icon(e.kind), color: e.kind == 'down' || e.kind == 'crit' ? RK.red : RK.grey, size: 18),
              title: Text(e.text),
              subtitle: Text('${e.round > 0 ? 'Round ${e.round} · ' : ''}${e.time.replaceFirst('T', ' ')}',
                  style: const TextStyle(fontSize: 11)),
            ),
        ]),
      ),
    ]);
  }
}
