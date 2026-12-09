import 'package:flutter/material.dart';

import '../widgets/game.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'About Mead Hall',
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          GamePanel(
            title: 'Mead Hall 0.2',
            child: Text('A same-table companion for 5e games: build characters with the 2014 or 2024 '
                'rules, play them with guided actions, and run the session as the DM. '
                'Roll with app dice or real dice.'),
          ),
          GamePanel(
            title: 'Rules content',
            child: Text('This work includes material from the System Reference Document 5.1 and 5.2 '
                '("SRD 5.1" and "SRD 5.2") by Wizards of the Coast LLC, available at '
                'https://www.dndbeyond.com/srd. The SRD 5.1 and SRD 5.2 are licensed under the '
                'Creative Commons Attribution 4.0 International License, available at '
                'https://creativecommons.org/licenses/by/4.0/legalcode.\n\n'
                'SRD data converted from the 5e-bits/5e-database project (MIT licence).\n\n'
                'Mead Hall is an unofficial fan project and is not affiliated with or endorsed by '
                'Wizards of the Coast.'),
          ),
          GamePanel(
            title: 'Fonts',
            child: Text('Cinzel and Cinzel Decorative by Natanael Gama, SIL Open Font License 1.1.'),
          ),
        ],
      ),
    );
  }
}
