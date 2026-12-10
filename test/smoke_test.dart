// Opens the dashboard and the builder for every class in both rulesets at
// several levels, to catch crashes and layout overflows.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/packs/pack_store.dart';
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
    // The made-up test pack adds a class (Geomancer) and a casting fighter subclass to 2014.
    await PackStore.loadAll();
    await PackStore.installFromFolder(Directory('test/fixtures/pack').absolute.path);
  });

  testWidgets('multiclass heroes', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    for (final rules in ['2014', '2024']) {
      final set = Content.of(rules);
      for (final combo in [
        ['fighter', 'wizard'],
        ['warlock', 'sorcerer'],
        ['paladin', 'cleric', 'rogue'],
        ['monk', 'barbarian'],
      ]) {
        for (final level in [6, 20]) {
          final first = set.classById(combo.first)!;
          final c = hero(rules, first, level);
          c.extraClasses = [
            for (final id in combo.skip(1))
              ExtraClass(
                classId: id,
                level: 2,
                skills: set.classById(id)!.multiclassSkills > 0 ? ['stealth'] : [],
              ),
          ];
          final s = Sheet(c);
          expect(s.primaryLevel, level - 2 * (combo.length - 1));
          final list = s.classSpellList;
          c.cantrips = list.where((x) => x.level == 0).take(s.cantripsAllowed).map((x) => x.id).toList();
          c.spells = list.where((x) => x.level > 0).take(s.spellsAllowed).map((x) => x.id).toList();
          final pdf = await tester.runAsync(() => buildSheetPdf(c, includeReference: true));
          expect(pdf!.length, greaterThan(1000));
          await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: DashboardScreen(character: c)));
          await tester.pump();
          for (final tab in ['SPELLS', 'FEATURES', 'GEAR']) {
            if (tab == 'SPELLS' && !Sheet(c).isCaster) continue;
            await tester.tap(find.text(tab).first);
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull, reason: '${s.classLabel} $tab');
          }
          await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: BuilderScreen(existing: c)));
          await tester.pump();
          for (final step in ['CLASS', 'ABILITIES', 'REVIEW']) {
            await tester.tap(find.text(step).first);
            await tester.pump(const Duration(milliseconds: 200));
            expect(tester.takeException(), isNull, reason: '${s.classLabel} builder $step');
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
  });

  testWidgets('imported class and subclass casters', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    final set = Content.of('2014');
    final geo = set.classById('geomancer')!;
    final fighter = set.classById('fighter')!;
    final carver = fighter.subclasses.firstWhere((x) => x.name == 'Rune Carver');
    for (final level in [3, 7, 20]) {
      for (final make in [
        () => hero('2014', geo, level),
        () => hero('2014', fighter, level)..subclassId = carver.id,
      ]) {
        final c = make();
        final s = Sheet(c);
        c.cantrips = s.classSpellList.where((x) => x.level == 0).take(s.cantripsAllowed).map((x) => x.id).toList();
        c.spells = s.classSpellList
            .where((x) => x.level > 0 && x.level <= s.maxSpellLevel)
            .take(s.spellsAllowed)
            .map((x) => x.id)
            .toList();
        expect(Sheet(c).isCaster, isTrue, reason: '${c.name} casts');
        final pdf = await tester.runAsync(() => buildSheetPdf(c));
        expect(pdf!.length, greaterThan(1000));
        await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: DashboardScreen(character: c)));
        await tester.pump();
        await tester.tap(find.text('SPELLS').first);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: '${c.name} spells tab');
        await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: BuilderScreen(existing: c)));
        await tester.pump();
        for (final step in ['SPECIES', 'CLASS', 'SPELLS', 'DETAILS', 'REVIEW']) {
          await tester.tap(find.text(step).first);
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull, reason: '${c.name} builder $step');
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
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
          await tester.tap(find.text('GEAR').first);
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: '${cls.name} gear tab');

          await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: BuilderScreen(existing: c)));
          await tester.pump();
          for (final step in ['SPECIES', 'CLASS', 'BACKGROUND', 'ABILITIES', 'EQUIPMENT', 'DETAILS', 'REVIEW']) {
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
