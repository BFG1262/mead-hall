import 'package:flutter/material.dart';

import '../dice.dart';

/// List of this session's rolls, newest first.
class RollLogPanel extends StatelessWidget {
  const RollLogPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<List<RollResult>>(
      valueListenable: rollLog,
      builder: (context, rolls, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Roll log', style: theme.textTheme.titleMedium),
            ),
            Expanded(
              child: rolls.isEmpty
                  ? const Center(child: Text('No rolls yet.'))
                  : ListView.builder(
                      itemCount: rolls.length,
                      itemBuilder: (context, i) {
                        final r = rolls[i];
                        final t = r.time;
                        final time =
                            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          dense: true,
                          leading: Tooltip(
                            message: r.realDice ? 'Real dice' : 'App dice',
                            child: Icon(r.realDice ? Icons.back_hand : Icons.casino),
                          ),
                          title: Text('${r.label}: ${r.total}'),
                          subtitle: Text('${r.expr}  ·  ${r.breakdown}'),
                          trailing: Text(time),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
