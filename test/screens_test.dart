// Screenshot tests: render the main screens to PNG files so they can be
// checked without a Windows PC. Run with:
//   flutter test --update-goldens test/screens_test.dart
// The images land in test/goldens/.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/packs/pack_store.dart';
import 'package:mead_hall/screens/builder_screen.dart';
import 'package:mead_hall/screens/content_screen.dart';
import 'package:mead_hall/screens/dashboard_screen.dart';
import 'package:mead_hall/screens/dm/dm_screen.dart';
import 'package:mead_hall/screens/home_screen.dart';
import 'package:mead_hall/screens/level_up_screen.dart';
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
      notes: 'Raised among the archives of a coastal city, Elowen left to find a book that was never returned.',
      details: {
        'alignment': 'Neutral Good',
        'age': '142',
        'height': '5 ft 7 in',
        'weight': '120 lb',
        'eyes': 'Silver',
        'skin': 'Pale',
        'hair': 'Black',
        'personality': 'I use long words to sound smart.\nI am always reading.',
        'ideals': 'Knowledge. The path to power is through learning.',
        'bonds': 'I am hunting a lost book.',
        'flaws': 'I overlook obvious answers.',
        'appearance': 'Tall and thin, ink on her fingers, a grey travelling cloak.',
        'allies': 'The Archive of Saltmere - the librarians still write to her.',
        'treasure': 'A silver bookmark shaped like a feather.',
      },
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
    await PackStore.loadAll();
    await PackStore.installFromFolder(Directory('test/fixtures/pack').absolute.path);
    await Storage.save(_wizard());
    final w = _wizard();
    await CampaignStorage.save({
      'name': 'Test',
      'encounters': [
        {'id': 'e1', 'name': 'Goblin ambush', 'notes': 'On the forest road', 'monsters': {'goblin-warrior': 4}},
      ],
      'journal': [
        {'id': 'j1', 'kind': 'npc', 'title': 'Old Tom the ferryman', 'body': 'Knows the river.', 'links': ['j2']},
        {'id': 'j2', 'kind': 'quest', 'title': 'Find the lost book', 'body': 'Elowen\'s quest.'},
      ],
      'log': [
        {'session': 1, 'round': 0, 'kind': 'start', 'text': 'Combat started: Elowen, Goblin Warrior 1'},
        {'session': 1, 'round': 1, 'kind': 'damage', 'text': 'Elowen hit Goblin Warrior 1 for 9', 'amount': 9, 'source': 'Elowen', 'target': 'Goblin Warrior 1'},
        {'session': 1, 'round': 1, 'kind': 'down', 'text': 'Goblin Warrior 1 was defeated', 'source': 'monster', 'target': 'Goblin Warrior 1'},
        {'session': 1, 'round': 2, 'kind': 'end', 'text': 'Combat ended after 2 rounds', 'amount': 2},
      ],
      'battleMaps': [
        {
          'id': 'b1', 'name': 'Forest road', 'cols': 20, 'rows': 12,
          'walls': ['8,3', '8,4', '8,5', '9,5'], 'difficult': ['4,6', '5,6', '4,7', '5,7'],
          'tokens': [
            {'id': 't1', 'name': 'Elowen', 'kind': 'pc', 'x': 2, 'y': 4, 'color': 0xFF1E88E5},
            {'id': 't2', 'name': 'Goblin Warrior 1', 'kind': 'monster', 'x': 12, 'y': 4, 'color': 0xFFC62828},
            {'id': 't3', 'name': 'Ogre', 'kind': 'monster', 'x': 14, 'y': 6, 'size': 2, 'color': 0xFFC62828},
          ],
          'templates': [
            {'id': 'a1', 'shape': 'circle', 'x': 13.5, 'y': 5.5, 'sizeFt': 15, 'label': 'Fireball'},
          ],
        },
      ],
      'activeBattleId': 'b1',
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
  testWidgets('dm-encounters', (t) => shot(t, const DmScreen(), 'dm-encounters', tap: 'ENCOUNTERS'));
  testWidgets('dm-battle', (t) => shot(t, const DmScreen(), 'dm-battle', tap: 'BATTLE'));
  testWidgets('dm-log', (t) => shot(t, const DmScreen(), 'dm-log', tap: 'LOG'));
  testWidgets('dm-journal', (t) => shot(t, const DmScreen(), 'dm-journal', tap: 'JOURNAL'));
  testWidgets('dm-tables', (t) => shot(t, const DmScreen(), 'dm-tables', tap: 'TABLES', tap2: 'ROLL'));
  testWidgets('dm-maps', (t) => shot(t, const DmScreen(), 'dm-maps', tap: 'MAPS'));
  testWidgets('level-up', (t) => shot(t, LevelUpScreen(character: _wizard()..levelsPending = 1), 'level-up'));
  testWidgets('dashboard-companions', (t) {
    final c = _wizard()
      ..companions = [Companion(name: 'Hoot', monsterId: 'owl', hp: 1, maxHp: 1, ac: 11)]
      ..effects = [PlayerEffect('Mage Armor', 600)];
    return shot(t, DashboardScreen(character: c), 'dashboard-companions');
  });
  testWidgets('content', (t) => shot(t, const ContentScreen(), 'content'));
  testWidgets('builder-multiclass', (t) {
    final c = Character(
      name: 'Sigrun',
      rules: '2014',
      speciesId: 'human',
      classId: 'fighter',
      subclassId: 'champion',
      backgroundId: 'acolyte',
      level: 7,
      baseScores: {'str': 15, 'dex': 13, 'con': 14, 'int': 12, 'wis': 13, 'cha': 13},
      classSkills: ['athletics', 'perception'],
      fightingStyleId: 'fighter-fighting-style-defense',
      extraClasses: [ExtraClass(classId: 'warlock', subclassId: 'fiend', level: 2)],
      choices: {'warlock:eldritch-invocations': ['eldritch-invocation-agonizing-blast']},
    );
    return shot(t, BuilderScreen(existing: c), 'builder-multiclass', tap: 'CLASS');
  });
  testWidgets('builder-details', (t) => shot(t, BuilderScreen(existing: _wizard()), 'builder-details', tap: 'DETAILS'));
  testWidgets('dashboard-gear', (t) => shot(t, DashboardScreen(character: _wizard()), 'dashboard-gear', tap: 'GEAR'));
  testWidgets('builder-species-2014-pack', (t) {
    final c = _wizard()
      ..rules = '2014'
      ..speciesId = 'pk-id_test_race_stoneborn'
      ..subraceId = 'pk-id_test_sub_race_hill_stoneborn'
      ..classId = 'geomancer'
      ..backgroundId = 'pk-id_test_background_quarry_worker';
    return shot(t, BuilderScreen(existing: c), 'builder-species-2014-pack', tap: 'SPECIES');
  });

  // The starter adventure. Runs last: it replaces the test campaign.
  testWidgets('starter adventure', (t) async {
    await t.runAsync(() async {
      final data = jsonDecode(File('assets/starter/starter.json').readAsStringSync()) as Map<String, dynamic>;
      for (final h in data['heroes'] as List) {
        await Storage.save(Character.fromJson(h as Map<String, dynamic>));
      }
      await CampaignStorage.save(data['campaign'] as Map<String, dynamic>);
    });
    await shot(t, const DmScreen(), 'starter-journal', tap: 'JOURNAL');
    await t.tap(find.text('3. Midnight on the docks (FIGHT 1)').first);
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/starter-scene.png'));
    final setUp = find.text('SET UP THIS FIGHT').first;
    await t.ensureVisible(setUp);
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/starter-fight-button.png'));
    await t.tap(setUp);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump(const Duration(milliseconds: 800));
    await t.pump(const Duration(milliseconds: 800));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/starter-initiative.png'));
    await t.tap(find.text('BATTLE').first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/starter-battle.png'));
    // Attack from the tracker: pick who the monster attacks.
    await t.tap(find.text('INITIATIVE').first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    final atk = find.textContaining('Attack +');
    if (atk.evaluate().isNotEmpty) {
      await t.ensureVisible(atk.first);
      await t.pump(const Duration(milliseconds: 200));
      await t.tap(atk.first);
      await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/live-pick-target.png'));
      await t.tap(find.text('CANCEL').last);
      await t.pump(const Duration(milliseconds: 400));
    }
    // Writing your own story: the editor toolbar.
    await t.tap(find.text('JOURNAL').first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/story-journal-again.png'));
    final edit = find.text('EDIT');
    if (edit.evaluate().isNotEmpty) {
      await t.tap(edit.first);
      await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/story-editor.png'));
    }
    // Clocks and clues.
    await t.tap(find.text('NOTES').first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/story-clocks.png'));
    // Ending the session.
    await t.tap(find.text('END SESSION').first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/end-session.png'));
  });
  testWidgets('starter party tab', (t) => shot(t, const DmScreen(), 'starter-party'));
  testWidgets('starter fighter', (t) async {
    late Character c;
    await t.runAsync(() async {
      c = (await Storage.loadAll()).firstWhere((x) => x.id == 'starter-torvald');
    });
    await shot(t, DashboardScreen(character: c), 'starter-torvald');
  });
}
