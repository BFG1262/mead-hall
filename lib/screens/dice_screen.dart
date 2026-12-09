import 'package:flutter/material.dart';

import '../dice.dart';
import '../widgets/game.dart';
import '../widgets/roll_dialog.dart';
import '../widgets/roll_log.dart';

/// Free dice roller for any dice, plus the session's roll log.
class DiceScreen extends StatefulWidget {
  const DiceScreen({super.key});

  @override
  State<DiceScreen> createState() => _DiceScreenState();
}

class _DiceScreenState extends State<DiceScreen> {
  final exprCtrl = TextEditingController(text: '1d20');
  bool realDice = false;

  @override
  void dispose() {
    exprCtrl.dispose();
    super.dispose();
  }

  void _add(String part) {
    final current = exprCtrl.text.trim();
    exprCtrl.text = current.isEmpty ? part : '$current + $part';
  }

  Future<void> _roll() async {
    final e = DiceExpr.parse(exprCtrl.text);
    if (e.groups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Type some dice first, like 1d20 or 2d6 + 3.')));
      return;
    }
    await showRollDialog(context,
        label: 'Free roll', expr: e, realDice: realDice, allowAdvantage: true);
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'Dice Roller',
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text('Tap dice to add them, or type an expression like 4d6, 2d8 + 3 or 1d20 - 1.'),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in [4, 6, 8, 10, 12, 20, 100])
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => _add('1d$s'),
                          child: Text('d$s', style: const TextStyle(fontSize: 18)),
                        ),
                      ),
                    ActionChip(label: const Text('+1'), onPressed: () => _add('1')),
                    ActionChip(
                        avatar: const Icon(Icons.clear, size: 18),
                        label: const Text('Clear'),
                        onPressed: () => exprCtrl.clear()),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: exprCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Dice to roll', border: OutlineInputBorder()),
                  onSubmitted: (_) => _roll(),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('I\'m using real dice'),
                  subtitle: const Text('Type in what your dice show and the app adds it up.'),
                  value: realDice,
                  onChanged: (v) => setState(() => realDice = v),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                    icon: const Icon(Icons.casino), label: const Text('Roll'), onPressed: _roll),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          const Expanded(flex: 2, child: RollLogPanel()),
        ],
      ),
    );
  }
}
