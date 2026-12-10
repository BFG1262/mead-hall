import 'package:flutter/material.dart';

import '../theme.dart';
import '../updater.dart';
import '../widgets/game.dart';
import '../widgets/update_banner.dart';
import 'about_screen.dart';
import 'character_list_screen.dart';
import 'content_screen.dart';
import 'dice_screen.dart';
import 'dm/dm_screen.dart';

/// Start screen: choose Player mode or DM mode.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: GameBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const UpdateBanner(),
                const Icon(Icons.local_bar, size: 54, color: RK.red),
                const SizedBox(height: 8),
                Text(
                  'MEAD HALL',
                  style: theme.textTheme.displayLarge?.copyWith(
                    fontFamily: decoFont,
                    color: RK.white,
                    letterSpacing: 6,
                    shadows: const [Shadow(color: RK.red, blurRadius: 24)],
                  ),
                ),
                Container(
                  width: 360,
                  height: 2,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Colors.transparent, RK.red, Colors.transparent]),
                  ),
                ),
                Text('GATHER YOUR PARTY',
                    style: theme.textTheme.titleMedium?.copyWith(color: RK.grey, letterSpacing: 4)),
                const SizedBox(height: 40),
                Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  alignment: WrapAlignment.center,
                  children: [
                    MenuButton(
                      icon: Icons.shield,
                      title: 'Player',
                      subtitle: 'Build heroes and play them with guided actions and dice.',
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => const CharacterListScreen())),
                    ),
                    MenuButton(
                      icon: Icons.auto_stories,
                      title: 'Dungeon Master',
                      subtitle: 'Run the session: party, initiative, monsters and notes.',
                      onTap: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const DmScreen())),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.casino),
                      label: const Text('DICE ROLLER'),
                      onPressed: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const DiceScreen())),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.library_books),
                      label: const Text('CONTENT'),
                      onPressed: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const ContentScreen())),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.info_outline),
                      label: const Text('ABOUT'),
                      onPressed: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Text('A Runitek project  ·  v$appVersion', style: const TextStyle(color: RK.grey, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
