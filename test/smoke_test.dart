// Opens the dashboard and the builder for every class in both rulesets at
// several levels, to catch crashes and layout overflows.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/screens/builder_screen.dart';
import 'package:mead_hall/screens/dashboard_screen.dart';
import 'package:mead_hall/sheet_pdf.dart';
import 'package:mead_hall/storage.dart';
import 'package:mead_hall/theme.dart';

Character hero(String rules, CharClass cls, int level) {
  final set = Content.of(rules);
  final sp = set.species.first;
  final c = Character(
    name: '${cls.name} $level',
    rules: rules,
    speciesId: sp.id,
    subraceId: sp.subraces.isEmpty ? null : sp.subraces.first.id,
    classId: cls.id,
    subclassId: cls.subclasses.first.id,
    backgroundId: set.backgrounds.first.id,
    level: level,
    classSkills: cls.skillOptions.take(cls.skillCount).toList(),
    fightingStyleId: cls.fightingStyles.isEmpty ? null : cls.fightingStyles.first.id,
    weaponIds: ['dagger', 'longsword', 'longbow'],
    armorId: 'leather-armor',
  );
  final s = Sheet(c);
  final list = s.classSpellList;
  c.cantrips = list.where((x) => x.level == 0).take(s.cantripsAllowed).map((x) => x.id).toList();
  c.spells = list
      .where((x) => x.level > 0 && x.level <= s.maxSpellLevel)
      .take(s.spellsAllowed)
      .map((x) => x.id)
      .toList();
  c.conditions = ['Poisoned'];
  return c;
}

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
    Storage.overrideDir = Directory.systemTemp.createTempSync('meadhall-smoke');
  });

  for (final rules in ['2014', '2024']) {
    for (final level in [1, 5, 20]) {
      testWidgets('every class $rules level $level', (tester) async {
        tester.view.physicalSize = const Size(1600, 1000);
        tester.view.devicePixelRatio = 1;
        for (final cls in Content.of(rules).classes) {
          final c = hero(rules, cls, level);
          final pdf = await tester.runAsync(() => buildSheetPdf(c, includeReference: true));
          expect(pdf, isNotNull, reason: '${cls.name} sheet');
          expect(pdf!.length, greaterThan(1000), reason: '${cls.name} sheet');
          await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: DashboardScreen(character: c)));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '${cls.name} dashboard');
          if (Sheet(c).isCaster) {
            await tester.tap(find.text('SPELLS').first);
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull, reason: '${cls.name} spells tab');
          }
          await tester.tap(find.text('FEATURES').first);
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: '${cls.name} features tab');

          await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: BuilderScreen(existing: c)));
          await tester.pump();
          for (final step in ['SPECIES', 'CLASS', 'BACKGROUND', 'ABILITIES', 'EQUIPMENT', 'REVIEW']) {
            await tester.tap(find.text(step).first);
            await tester.pump(const Duration(milliseconds: 200));
            expect(tester.takeException(), isNull, reason: '${cls.name} builder $step');
          }
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }
}
