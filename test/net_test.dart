import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/character.dart';
import 'package:mead_hall/content.dart';
import 'package:mead_hall/dice.dart';
import 'package:mead_hall/net/party_link.dart';
import 'package:mead_hall/screens/dm/loot_panel.dart';
import 'package:mead_hall/screens/map_view.dart';

Character _hero(String name) => Character(
      name: name,
      rules: '2014',
      speciesId: 'human',
      classId: 'fighter',
      backgroundId: 'acolyte',
      weaponIds: ['longsword'],
    );

Future<void> _until(bool Function() ok) async {
  for (var i = 0; i < 100 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Content.load();
    // The test binding blocks real network calls; this test needs them on localhost.
    HttpOverrides.global = null;
  });

  test('players join the DM, share rolls, and get HP changes and requests', () async {
    final host = PartyHost('Test table');
    await host.start(port: 0, beacon: false);

    final aria = _hero('Aria')..sharing['hpExact'] = true;
    final bram = _hero('Bram');
    final a = await PartyClient.connect('127.0.0.1', host.port, aria);
    final events = <Map<String, dynamic>>[];
    final sub = a.events.stream.listen(events.add);
    await _until(() => host.players.length == 1);

    // Second player connects; Aria should see Bram (status only), Bram sees Aria's exact HP.
    final b = await PartyClient.connect('127.0.0.1', host.port, bram);
    await _until(() => host.players.length == 2 && a.members.value.isNotEmpty && b.members.value.isNotEmpty);
    expect(host.players.length, 2);
    expect(a.members.value.single['name'], 'Bram');
    expect(a.members.value.single.containsKey('hp'), isFalse);
    expect(a.members.value.single['health'], 'Healthy');
    expect(b.members.value.single['hp'], isNotNull);

    // A roll from Aria reaches the DM's log.
    final before = rollLog.value.length;
    a.sendRoll(appRoll('Aria: test', DiceExpr.parse('1d20+3')));
    await _until(() => rollLog.value.length > before);
    expect(rollLog.value.first.label, 'Aria: test');

    // DM changes Aria's HP and asks for a roll.
    host.setHp(aria.id, 5);
    host.requestRoll('Dexterity save', 'save', 'dex');
    host.handout('A note');
    await _until(() => events.length >= 3);
    expect(events.any((e) => e['type'] == 'setHp' && e['hp'] == 5), isTrue);
    expect(events.any((e) => e['type'] == 'rollRequest' && e['key'] == 'dex'), isTrue);
    expect(events.any((e) => e['type'] == 'handout'), isTrue);

    // Loot and a map go to a player over the Wi-Fi.
    await giveLoot(host.players[aria.id]!.character, gold: 25, items: ['Rope'], xp: 100, levels: 1);
    host.sendToAll({'type': 'map', 'id': 'm1', 'name': 'Cave', 'fog': true, 'reveals': [[0, 0, 0.5, 0.5]], 'image': 'AAEC'});
    await _until(() => events.any((e) => e['type'] == 'loot') && events.any((e) => e['type'] == 'map'));
    final loot = events.firstWhere((e) => e['type'] == 'loot');
    expect(loot['gold'], 25);
    expect(loot['items'], ['Rope']);
    expect(loot['levels'], 1);
    final map = decodeSharedMap(events.firstWhere((e) => e['type'] == 'map'));
    expect(map['bytes'], [0, 1, 2]);
    final copy = _hero('Copy');
    applyLoot(copy, gold: 25, items: ['Rope'], xp: 100, levels: 1);
    expect(copy.levelsPending, 1);

    // Bram leaves; the DM sees it.
    await b.leave();
    await _until(() => host.players.length == 1);
    expect(host.players.length, 1);

    await sub.cancel();
    await a.leave();
    await host.stop();
  });
}
