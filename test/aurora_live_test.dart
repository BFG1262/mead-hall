import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/packs/pack_store.dart';
import 'package:mead_hall/rules.dart';
import 'package:mead_hall/storage.dart';

/// Downloads a real Aurora content index and checks the import end to end.
/// Runs only when AURORA_TEST_INDEX is set (in CI). Nothing is stored in the
/// repo: the files go to a temporary folder and are deleted afterwards.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final url = Platform.environment['AURORA_TEST_INDEX'];

  test('imports a real content index', () async {
    HttpOverrides.global = null;
    await Content.load();
    final tmp = await Directory.systemTemp.createTemp('meadhall-live');
    Storage.overrideDir = tmp;
    try {
      await PackStore.loadAll();
      var last = '';
      final p = await PackStore.installFromIndex(url!, onProgress: (s, _) {
        if (s != last && !s.startsWith('Downloading')) {
          last = s;
          // ignore: avoid_print
          print(s);
        }
      });
      // ignore: avoid_print
      print('PACK ${p.name}: ${p.files} files, ${p.counts}');
      final set = Content.of('2014');
      // ignore: avoid_print
      print('2014 now: ${set.species.length} races, ${set.classes.length} classes, '
          '${set.classes.fold<int>(0, (a, c) => a + c.subclasses.length)} subclasses, '
          '${set.backgrounds.length} backgrounds, ${set.feats.length} feats, ${set.spells.length} spells, '
          '${set.weapons.length} weapons, ${set.armor.length} armor, ${set.items.length} items');
      for (final c in set.classes) {
        // ignore: avoid_print
        print('  ${c.name}: ${c.subclasses.map((s) => s.name).join(', ')}');
      }
      for (final sp in set.species) {
        // ignore: avoid_print
        print('  ${sp.name} (${sp.source}) speed ${sp.speed} ${sp.abilityBonus} '
            'choose ${sp.abilityChoiceCount} skills ${sp.skillChoices}: ${sp.subraces.map((s) => s.name).join(', ')}');
      }
      expect(p.files, greaterThan(5));
      expect(set.species.length, greaterThan(9));

      // Try every subclass of every class at levels 3, 7 and 20 to be sure nothing throws.
      var built = 0;
      for (final cls in set.classes) {
        for (final sub in cls.subclasses) {
          for (final lvl in [1, 3, 7, 20]) {
            final c = Character(
              name: 'Live',
              rules: '2014',
              speciesId: set.species.last.id,
              classId: cls.id,
              subclassId: sub.id,
              backgroundId: set.backgrounds.last.id,
              level: lvl,
            );
            final s = Sheet(c);
            s.maxHp;
            s.armorClass;
            s.classFeatures;
            s.resources;
            s.spellSlots;
            s.spellsAllowed;
            s.cantripsAllowed;
            s.classSpellList;
            s.problems;
            s.attacks;
            built++;
            if (lvl == 7 && s.isCaster) {
              // ignore: avoid_print
              print('  ${cls.name} / ${sub.name} 7: ${s.spellAbility} slots ${s.spellSlots.where((x) => x > 0).toList()} '
                  'cantrips ${s.cantripsAllowed} spells ${s.spellsAllowed} list ${s.classSpellList.length}');
            }
          }
        }
      }
      // ignore: avoid_print
      print('Built $built test heroes.');
    } finally {
      Storage.overrideDir = null;
      await tmp.delete(recursive: true);
    }
  },
      timeout: const Timeout(Duration(minutes: 10)),
      skip: url == null || url.isEmpty ? 'AURORA_TEST_INDEX not set' : false);
}
