import 'package:flutter/material.dart';

import 'content.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Content.load();
  runApp(const MeadHallApp());
}

class MeadHallApp extends StatelessWidget {
  const MeadHallApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFC8922E), // mead gold
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Mead Hall',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
