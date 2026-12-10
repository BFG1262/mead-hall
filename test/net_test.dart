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

  test('picking one of the DM\'s heroes, taken heroes, kicking, attacks and targets', () async {
    final host = PartyHost('Lobby table');
    await host.start(port: 0, beacon: false);
    final torvald = _hero('Torvald');
    final mirela = _hero('Mirela');
    host.lobbyHeroes = () => [torvald, mirela];
    final joined = <String>[];
    final left = <String>[];
    host.onPlayerJoined = (c) => joined.add(c.name);
    host.onPlayerLeft = (c) => left.add(c.name);
    host.onPlayerMessage = (id, msg) {
      if (msg['type'] == 'attack') {
        host.sendTo(id, {'type': 'reply', 'rid': msg['rid'], 'hit': (msg['total'] as int) >= 15});
      }
    };

    // Player 1 sees both heroes and picks Torvald.
    final p1 = await PartyClient.open('127.0.0.1', host.port);
    final heroes = await p1.lobby();
    expect(heroes.map((h) => h.name), ['Torvald', 'Mirela']);
    expect(await p1.joinAs(heroes.first), isTrue);
    await _until(() => joined.isNotEmpty);
    expect(joined, ['Torvald']);
    expect(host.players.containsKey(torvald.id), isTrue);

    // Player 2 only sees Mirela, and can't take Torvald.
    final p2 = await PartyClient.open('127.0.0.1', host.port);
    final left2 = await p2.lobby();
    expect(left2.map((h) => h.name), ['Mirela']);
    expect(await p2.joinAs(torvald), isFalse);
    expect(await p2.joinAs(left2.first), isTrue);
    await _until(() => host.players.length == 2);

    // Targets arrive and attacks get an answer from the DM.
    host.sendTo(torvald.id, {
      'type': 'targets',
      'list': [
        {'id': 'g1', 'name': 'Goblin 1', 'health': 'unhurt'},
      ],
    });
    await _until(() => p1.targets.value.isNotEmpty);
    p1.target.value = 'g1';
    final hit = await p1.attack(appRoll('Torvald: Greatsword attack', DiceExpr.parse('1d20+30')), label: 'Greatsword');
    expect(hit, isTrue);
    final miss = await p1.attack(appRoll('Torvald: Greatsword attack', DiceExpr.parse('1d20-30')), label: 'Greatsword');
    expect(miss, isFalse);

    // The DM kicks Mirela's player.
    final kicked = p2.events.stream.firstWhere((m) => m['type'] == 'kicked');
    await host.kick(mirela.id);
    await kicked.timeout(const Duration(seconds: 3));
    expect(left, contains('Mirela'));
    expect(host.players.containsKey(mirela.id), isFalse);

    await p1.leave();
    await host.stop();
  });
}
