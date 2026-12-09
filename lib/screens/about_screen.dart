import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About Mead Hall')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          Text('Mead Hall 0.1 - first slice', style: TextStyle(fontSize: 20)),
          SizedBox(height: 12),
          Text('A same-table companion for 5e games: build characters with the 2014 or 2024 rules, '
              'play them with guided actions, and roll with app dice or real dice.'),
          SizedBox(height: 24),
          Text('Rules content', style: TextStyle(fontSize: 18)),
          SizedBox(height: 8),
          Text('This work includes material from the System Reference Document 5.1 and 5.2 '
              '("SRD 5.1" and "SRD 5.2") by Wizards of the Coast LLC, available at '
              'https://www.dndbeyond.com/srd. The SRD 5.1 and SRD 5.2 are licensed under the '
              'Creative Commons Attribution 4.0 International License, available at '
              'https://creativecommons.org/licenses/by/4.0/legalcode.'),
          SizedBox(height: 12),
          Text('Mead Hall is an unofficial fan project and is not affiliated with or endorsed by '
              'Wizards of the Coast.'),
        ],
      ),
    );
  }
}
