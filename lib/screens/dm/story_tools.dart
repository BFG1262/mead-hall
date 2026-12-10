import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/game.dart';
import 'campaign.dart';

/// Countdown clocks and the clue list, for planning and running a story.
class StoryPanels extends StatefulWidget {
  final Campaign camp;
  final void Function(VoidCallback) update;

  /// Shows a line on the TV.
  final void Function(String text) onTv;

  /// Sends a line to every player (null when nobody is connected).
  final void Function(String text)? onSend;
  const StoryPanels({super.key, required this.camp, required this.update, required this.onTv, this.onSend});

  @override
  State<StoryPanels> createState() => _StoryPanelsState();
}

class _StoryPanelsState extends State<StoryPanels> {
  final clueCtrl = TextEditingController();

  Campaign get camp => widget.camp;

  @override
  void dispose() {
    clueCtrl.dispose();
    super.dispose();
  }

  Future<void> _newClock() async {
    final name = TextEditingController();
    var size = 6;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('NEW CLOCK'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('A clock counts towards something: the spring tide, the ritual finishing, the guards '
                  'noticing. Fill a segment when time passes or the heroes make noise.', style: TextStyle(color: RK.grey)),
              const SizedBox(height: 8),
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'What is it counting to?')),
              const SizedBox(height: 8),
              Row(children: [
                const Text('Segments'),
                const SizedBox(width: 8),
                for (final n in const [4, 6, 8, 10])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text('$n'), selected: size == n, onSelected: (_) => setD(() => size = n)),
                  ),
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
    if (ok != true || name.text.trim().isEmpty) return;
    widget.update(() => camp.clocks.add(StoryClock(name: name.text.trim(), size: size)));
  }

  Widget _clock(StoryClock c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Row(children: [
              for (var i = 0; i < c.size; i++)
                GestureDetector(
                  onTap: () => widget.update(() => c.filled = i < c.filled ? i : i + 1),
                  child: Container(
                    width: 26,
                    height: 18,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: i < c.filled ? RK.red : Colors.transparent,
                      border: Border.all(color: i < c.filled ? RK.red : RK.line),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              Text(c.filled >= c.size ? 'FULL!' : '${c.filled} of ${c.size}',
                  style: TextStyle(color: c.filled >= c.size ? RK.red : RK.grey, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
        IconButton(
          tooltip: 'Fill one',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: c.filled >= c.size ? null : () => widget.update(() => c.filled++),
        ),
        IconButton(tooltip: 'Show on the TV', icon: const Icon(Icons.tv), onPressed: () => widget.onTv(c.display)),
        if (widget.onSend != null)
          IconButton(tooltip: 'Tell the players', icon: const Icon(Icons.send), onPressed: () => widget.onSend!(c.display)),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => widget.update(() => camp.clocks.remove(c)),
        ),
      ]),
    );
  }

  void _addClue() {
    final t = clueCtrl.text.trim();
    if (t.isEmpty) return;
    widget.update(() => camp.clues.add(Clue(text: t)));
    clueCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final found = camp.clues.where((c) => c.found).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GamePanel(
        title: 'Countdown clocks',
        trailing: TextButton.icon(onPressed: _newClock, icon: const Icon(Icons.add), label: const Text('NEW CLOCK')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (camp.clocks.isEmpty)
            const Text('No clocks. Use one when something bad happens if the heroes take too long, '
                'like "The spring tide" or "The cult finishes the ritual". Click a box to fill it.',
                style: TextStyle(color: RK.grey)),
          for (final c in camp.clocks) _clock(c),
        ]),
      ),
      GamePanel(
        title: 'Clues ($found of ${camp.clues.length} found)',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Write down what the players need to find out. Tick each one when they do, so you know '
              'what to remind them of, and what they still don\'t know.', style: TextStyle(color: RK.grey, fontSize: 12)),
          for (final c in camp.clues)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: c.found,
              title: Text(c.text, style: TextStyle(decoration: c.found ? TextDecoration.lineThrough : null)),
              onChanged: (v) => widget.update(() => c.found = v ?? false),
              secondary: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.onSend != null)
                  IconButton(
                    tooltip: 'Send to the players as a handout',
                    icon: const Icon(Icons.send, size: 18),
                    onPressed: () {
                      widget.onSend!(c.text);
                      widget.update(() => c.found = true);
                    },
                  ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => widget.update(() => camp.clues.remove(c)),
                ),
              ]),
            ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: clueCtrl,
                decoration: const InputDecoration(hintText: 'A new clue, e.g. "Brother Calder wrote the wreckers\' letter"'),
                onSubmitted: (_) => _addClue(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _addClue, child: const Text('ADD')),
          ]),
        ]),
      ),
    ]);
  }
}
