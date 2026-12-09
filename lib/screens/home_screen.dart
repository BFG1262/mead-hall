import 'package:flutter/material.dart';

import 'about_screen.dart';
import 'character_list_screen.dart';
import 'dice_screen.dart';

/// Start screen: choose DM mode or Player mode.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(32),
            shrinkWrap: true,
            children: [
              Text('Mead Hall',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium
                      ?.copyWith(color: theme.colorScheme.primary)),
              const SizedBox(height: 8),
              Text('Your table\'s companion for 5e adventures',
                  textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              const SizedBox(height: 40),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: [
                  _ModeCard(
                    icon: Icons.person,
                    title: 'Player mode',
                    text: 'Build characters and play them with guided actions and dice.',
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const CharacterListScreen())),
                  ),
                  _ModeCard(
                    icon: Icons.castle,
                    title: 'DM mode',
                    text: 'Run the session: party overview, initiative and monsters.',
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('DM mode is coming'),
                        content: const Text(
                            'The DM Dashboard is Phase 2 of the build. This version covers the Character Builder, Player Dashboard and Dice Roller.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('OK')),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.casino),
                    label: const Text('Dice Roller'),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const DiceScreen())),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.info_outline),
                    label: const Text('About'),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const AboutScreen())),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;
  const _ModeCard(
      {required this.icon, required this.title, required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 340,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(icon, size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(text, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
