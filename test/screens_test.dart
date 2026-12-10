// Screenshot tests: render the main screens to PNG files so they can be
// checked without a Windows PC. Run with:
//   flutter test --update-goldens test/screens_test.dart
// The images land in test/goldens/.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/screens/builder_screen.dart';
import 'package:mead_hall/screens/dashboard_screen.dart';
import 'package:mead_hall/screens/dm/dm_screen.dart';
import 'package:mead_hall/screens/home_screen.dart';
import 'package:mead_hall/sheet_pdf.dart';
import 'package:mead_hall/storage.dart';
import 'package:mead_hall/theme.dart';

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var any = false;
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) {
      loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
      any = true;
    }
  }
  if (any) await loader.load();
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: home,
    );

Character _wizard() => Character(
      name: 'Elowen',
      rules: '2024',
      speciesId: 'elf',
      subraceId: 'elven-lineage-high-elf',
      classId: 'wizard',
      level: 5,
      backgroundId: 'sage',
      backgroundBonus: {'int': 2, 'con': 1},
      baseScores: {'str': 8, 'dex': 14, 'con': 13, 'int': 15, 'wis': 12, 'cha': 10},
      classSkills: ['investigation', 'insight'],
      cantrips: ['fire-bolt', 'light', 'mage-hand'],
      spells: ['magic-missile', 'shield', 'fireball', 'misty-step'],
      weaponIds: ['quarterstaff', 'dagger'],
      asi: {'4': AsiChoice(kind: 'asi', bonus: {'int': 2})},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final mat = '$root/bin/cache/artifacts/material_fonts';
    await _loadFont('Roboto', ['$mat/Roboto-Regular.ttf', '$mat/Roboto-Medium.ttf', '$mat/Roboto-Bold.ttf']);
    await _loadFont('MaterialIcons', ['$mat/MaterialIcons-Regular.otf']);
    await _loadFont('Cinzel', ['assets/fonts/Cinzel.ttf']);
    await _loadFont('CinzelDecorative', ['assets/fonts/CinzelDecorative-Bold.ttf']);
    await Content.load();
    final tmp = Directory.systemTemp.createTempSync('meadhall');
    Storage.overrideDir = tmp;
    await Storage.save(_wizard());
    final w = _wizard();
    await CampaignStorage.save({
      'name': 'Test',
      'rules': '2024',
      'partyIds': [w.id],
      'round': 2,
      'turn': 1,
      'combatants': [
        {'name': 'Elowen', 'kind': 'pc', 'characterId': w.id, 'initiative': 18, 'hp': 20, 'maxHp': 32, 'ac': 12},
        {'name': 'Goblin Warrior 1', 'kind': 'monster', 'monsterId': 'goblin-warrior', 'initiative': 14, 'hp': 4, 'maxHp': 10, 'ac': 15, 'conditions': ['Prone']},
        {'name': 'Goblin Warrior 2', 'kind': 'monster', 'monsterId': 'goblin-warrior', 'initiative': 9, 'hp': 10, 'maxHp': 10, 'ac': 15},
      ],
    });
  });

  Future<void> shot(WidgetTester tester, Widget w, String name, {String? tap, String? tap2}) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(w));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump(const Duration(milliseconds: 500));
    for (final t in [tap, tap2]) {
      if (t == null) continue;
      await tester.tap(find.text(t).first);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('sheets', (t) async {
    await t.runAsync(() async {
      Directory('test/goldens').createSync(recursive: true);
      final fighter = Character(
        name: 'Brandr Ironhand',
        rules: '2014',
        speciesId: 'dwarf',
        subraceId: 'hill-dwarf',
        classId: 'fighter',
        backgroundId: 'acolyte',
        level: 5,
        baseScores: {'str': 15, 'dex': 12, 'con': 14, 'int': 10, 'wis': 13, 'cha': 8},
        classSkills: ['athletics', 'intimidation'],
        fightingStyleId: 'fighter-fighting-style-defense',
        armorId: 'chain-mail',
        shield: true,
        weaponIds: ['longsword', 'handaxe', 'light-crossbow'],
        asi: {'4': AsiChoice(kind: 'asi', bonus: {'str': 2})},
        gold: 35,
        inventory: "Explorer's pack, holy symbol, 50 ft rope, 10 torches",
      );
      File('test/goldens/sheet-fighter.pdf').writeAsBytesSync(await buildSheetPdf(fighter));
      File('test/goldens/sheet-wizard.pdf').writeAsBytesSync(await buildSheetPdf(_wizard()));
      File('test/goldens/sheet-wizard-ref.pdf').writeAsBytesSync(await buildSheetPdf(_wizard(), includeReference: true));
    });
  });
  testWidgets('home', (t) => shot(t, const HomeScreen(), 'home'));
  testWidgets('builder', (t) => shot(t, BuilderScreen(existing: _wizard()), 'builder'));
  testWidgets('dashboard', (t) => shot(t, DashboardScreen(character: _wizard()), 'dashboard'));
  testWidgets('dm', (t) => shot(t, const DmScreen(), 'dm'));
  testWidgets('builder-class', (t) => shot(t, BuilderScreen(existing: _wizard()), 'builder-class', tap: 'CLASS'));
  testWidgets('builder-spells', (t) => shot(t, BuilderScreen(existing: _wizard()), 'builder-spells', tap: 'SPELLS'));
  testWidgets('dashboard-spells', (t) => shot(t, DashboardScreen(character: _wizard()), 'dashboard-spells', tap: 'SPELLS'));
  testWidgets('dm-initiative', (t) => shot(t, const DmScreen(), 'dm-initiative', tap: 'INITIATIVE'));
  testWidgets('dm-monsters', (t) => shot(t, const DmScreen(), 'dm-monsters', tap: 'MONSTERS'));
}
