import 'package:flutter/material.dart';

import 'fx/fx.dart';

import 'content.dart';
import 'packs/pack_store.dart';
import 'screens/home_screen.dart';
import 'screens/map_view.dart';
import 'theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // The players' map window on a second screen (opened from the DM's Maps tab).
  final pv = args.indexOf('--player-view');
  if (pv >= 0 && pv + 1 < args.length) {
    runApp(PlayerViewApp(stateFile: args[pv + 1]));
    return;
  }
  await PackStore.loadAll();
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
      builder: (context, child) => FxOverlay(child: child ?? const SizedBox()),
      home: const HomeScreen(),
    );
  }
}
