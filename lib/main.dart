import 'package:flutter/material.dart';

import 'content.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Content.load();
  runApp(const MeadHallApp());
}

class MeadHallApp extends StatelessWidget {
  const MeadHallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mead Hall',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeScreen(),
    );
  }
}
