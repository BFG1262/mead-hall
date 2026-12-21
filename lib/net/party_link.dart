import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../character.dart';
import '../dice.dart';
import '../rules.dart';

/// Ports used on the local Wi-Fi.
const hostPort = 47474;
const beaconPort = 47475;
const appTag = 'meadhall';
const protocolVersion = 1;

/// What other players are allowed to see of a character, following that
/// player's sharing settings.
Map<String, dynamic> publicView(Character c) {
  final s = Sheet(c);
  final share = c.sharing;
  return {
    'id': c.id,
    'name': c.name,
    'level': c.level,
    'species': s.speciesName,
    'class': s.classLabel,
    if (share['ac'] ?? false) 'ac': s.armorClass,
    if (share['hpExact'] ?? false) ...{'hp': s.hpCurrent, 'maxHp': s.maxHp},
    if (share['hpStatus'] ?? false) 'health': s.healthStatus,
    if (share['conditions'] ?? false) 'conditions': c.conditions,
    if ((share['conditions'] ?? false) && c.concentration != null)
      'concentration': s.content.spellById(c.concentration!)?.name ?? '',
    if (share['spells'] ?? false) 'spells': [...s.chosenCantrips, ...s.chosenSpells].map((x) => x.name).toList(),
    if (share['slots'] ?? false)
      'slots': [for (var i = 0; i < s.spellSlots.length; i++) if (s.spellSlots[i] > 0) 'L${i + 1} ${s.slotsLeft(i + 1)}/${s.spellSlots[i]}'],
    if (share['inventory'] ?? false) 'inventory': c.inventory,
    if (share['gold'] ?? false) 'gold': c.gold,
    if (share['notes'] ?? false) 'notes': c.notes,
  };
}

Map<String, dynamic> rollToJson(RollResult r) => {
      'label': r.label,
      'expr': r.expr,
      'sides': r.sides,
      'values': r.values,
      'modifier': r.modifier,
      'real': r.realDice,
      'pair': r.d20Pair,
    };

RollResult rollFromJson(Map<String, dynamic> j) => RollResult(
      label: (j['label'] as String?) ?? '',
      expr: (j['expr'] as String?) ?? '',
      sides: ((j['sides'] as List?) ?? []).map((e) => (e as num).toInt()).toList(),
      values: ((j['values'] as List?) ?? []).map((e) => (e as num).toInt()).toList(),
      modifier: (j['modifier'] as num?)?.toInt() ?? 0,
      realDice: (j['real'] as bool?) ?? false,
      d20Pair: ((j['pair'] as List?) ?? []).map((e) => (e as num).toInt()).toList(),
    );

/// Local IPv4 addresses, for showing the DM where they're hosting.
Future<List<String>> localAddresses() async {
  try {
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    return [for (final i in list) for (final a in i.addresses) a.address];
  } catch (_) {
    return [];
  }
}

// ======================================================================
// DM side
// ======================================================================

class RemotePlayer {
  final WebSocket socket;
  Character character;
  RemotePlayer(this.socket, this.character);
}

/// Runs on the DM's PC. Players connect to it over the Wi-Fi.
class PartyHost {
  static PartyHost? current;

  HttpServer? _server;
  RawDatagramSocket? _beacon;
  Timer? _beaconTimer;
  String sessionName;
  final players = <String, RemotePlayer>{};
  final changes = ValueNotifier<int>(0);

  /// Called for every roll a player sends (the DM screen uses it to fill in initiative).
  void Function(RollResult roll)? onPlayerRoll;

  /// A player moved (or asked to move) their token on the battle map.
  void Function(String characterId, Map<String, dynamic> msg)? onPlayerMove;

  /// The DM's heroes a player may pick when joining (the DM screen fills this in).
  List<Character> Function()? lobbyHeroes;

  /// A player joined, and a player left (with their hero as it was when they left).
  void Function(Character c)? onPlayerJoined;
  void Function(Character c)? onPlayerLeft;

  /// Any other message from a player (attacks, spell areas...), with the sender's hero id.
  void Function(String characterId, Map<String, dynamic> msg)? onPlayerMessage;
  int get port => _server?.port ?? 0;
  bool get running => _server != null;

  PartyHost(this.sessionName);

  Future<void> start({int port = hostPort, bool beacon = true}) async {
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(_onRequest, onError: (_) {});
    if (beacon) await _startBeacon();
    current = this;
    _changed();
  }

  Future<void> _startBeacon() async {
    try {
      _beacon = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _beacon!.broadcastEnabled = true;
      void send() {
        final msg = utf8.encode(jsonEncode(
            {'app': appTag, 'v': protocolVersion, 'name': sessionName, 'port': port}));
        try {
          _beacon?.send(msg, InternetAddress('255.255.255.255'), beaconPort);
        } catch (_) {}
      }

      send();
      _beaconTimer = Timer.periodic(const Duration(seconds: 2), (_) => send());
    } catch (_) {
      // Broadcast not allowed on this network: players can still type the address.
    }
  }

  Future<void> stop() async {
    _beaconTimer?.cancel();
    _beacon?.close();
    final all = players.values.toList();
    players.clear();
    for (final p in all) {
      await p.socket.close();
    }
    await _server?.close(force: true);
    _server = null;
    if (current == this) current = null;
    _changed();
  }

  void _changed() => changes.value++;

  Future<void> _onRequest(HttpRequest req) async {
    if (!WebSocketTransformer.isUpgradeRequest(req)) {
      req.response
        ..statusCode = 200
        ..write('Mead Hall session: $sessionName');
      await req.response.close();
      return;
    }
    final ws = await WebSocketTransformer.upgrade(req);
    String? playerId;
    ws.listen((data) {
      try {
        final msg = jsonDecode(data as String) as Map<String, dynamic>;
        switch (msg['type']) {
          case 'lobby':
            final taken = players.keys.toSet();
            final heroes = [
              for (final h in lobbyHeroes?.call() ?? <Character>[])
                if (!taken.contains(h.id)) h.toJson(),
            ];
            _send(ws, {'type': 'lobby', 'session': sessionName, 'heroes': heroes});
          case 'hello':
          case 'update':
            final ch = Character.fromJson(msg['character'] as Map<String, dynamic>);
            final existing = players[ch.id];
            if (existing != null && existing.socket != ws) {
              // Someone else is already playing this hero.
              _send(ws, {'type': 'taken', 'name': ch.name});
              return;
            }
            playerId = ch.id;
            if (existing == null) {
              players[ch.id] = RemotePlayer(ws, ch);
              _send(ws, {'type': 'welcome', 'session': sessionName});
              onPlayerJoined?.call(ch);
            } else {
              existing.character = ch;
            }
            _broadcastParty();
            _changed();
          case 'roll':
            final r = rollFromJson(msg['roll'] as Map<String, dynamic>);
            addRemoteRoll(r);
            onPlayerRoll?.call(r);
          case 'move':
            if (playerId != null) onPlayerMove?.call(playerId!, msg);
          default:
            if (playerId != null) onPlayerMessage?.call(playerId!, msg);
        }
      } catch (_) {}
    }, onDone: () {
      if (playerId != null && players[playerId]?.socket == ws) {
        final p = players.remove(playerId)!;
        onPlayerLeft?.call(p.character);
        _broadcastParty();
        _changed();
      }
    }, onError: (_) {});
  }

  void _send(WebSocket ws, Map<String, dynamic> msg) {
    try {
      ws.add(jsonEncode(msg));
    } catch (_) {}
  }

  void _broadcastParty() {
    for (final p in players.values) {
      final others = [
        for (final o in players.values)
          if (o.character.id != p.character.id) publicView(o.character),
      ];
      _send(p.socket, {'type': 'party', 'members': others});
    }
  }

  void sendToAll(Map<String, dynamic> msg) {
    for (final p in players.values) {
      _send(p.socket, msg);
    }
  }

  void sendTo(String characterId, Map<String, dynamic> msg) {
    final p = players[characterId];
    if (p != null) _send(p.socket, msg);
  }

  void setHp(String characterId, int hp) {
    final p = players[characterId];
    if (p == null) return;
    p.character.hpCurrent = hp;
    sendTo(characterId, {'type': 'setHp', 'hp': hp});
    _broadcastParty();
    _changed();
  }

  /// Takes a hero away from the player playing it. Their device is told why.
  Future<void> kick(String characterId) async {
    final p = players.remove(characterId);
    if (p == null) return;
    _send(p.socket, {'type': 'kicked'});
    onPlayerLeft?.call(p.character);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await p.socket.close();
    _broadcastParty();
    _changed();
  }

  void requestRoll(String label, String kind, String key) =>
      sendToAll({'type': 'rollRequest', 'label': label, 'kind': kind, 'key': key});

  void handout(String text, {String? to}) {
    final msg = {'type': 'handout', 'text': text};
    if (to == null) {
      sendToAll(msg);
    } else {
      sendTo(to, msg);
    }
  }

  void announceTurn(String name, String? characterId) {
    sendToAll({'type': 'turnOf', 'name': name});
    if (characterId != null) sendTo(characterId, {'type': 'yourTurn'});
  }
}

/// Adds a roll that came from another device to this device's log.
void addRemoteRoll(RollResult r) {
  rollLog.value = [r, ...rollLog.value].take(200).toList();
}

// ======================================================================
// Player side
// ======================================================================

class FoundSession {
  final String name;
  final String address;
  final int port;
  FoundSession(this.name, this.address, this.port);
}

/// Listens for DM sessions announced on the Wi-Fi.
class SessionFinder {
  RawDatagramSocket? _socket;
  final found = ValueNotifier<List<FoundSession>>([]);
  String? error;

  Future<void> start() async {
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, beaconPort, reuseAddress: true);
      _socket!.listen((e) {
        if (e != RawSocketEvent.read) return;
        final dg = _socket?.receive();
        if (dg == null) return;
        try {
          final msg = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
          if (msg['app'] != appTag) return;
          final s = FoundSession((msg['name'] as String?) ?? 'Mead Hall', dg.address.address,
              (msg['port'] as num?)?.toInt() ?? hostPort);
          if (!found.value.any((f) => f.address == s.address && f.port == s.port)) {
            found.value = [...found.value, s];
          }
        } catch (_) {}
      });
    } catch (e) {
      error = '$e';
    }
  }

  void stop() {
    _socket?.close();
    _socket = null;
  }
}

/// A player's connection to the DM.
class PartyClient {
  static final current = ValueNotifier<PartyClient?>(null);

  final WebSocket _ws;
  final String sessionName;
  final String address;
  final members = ValueNotifier<List<Map<String, dynamic>>>([]);
  final events = StreamController<Map<String, dynamic>>.broadcast();
  bool connected = true;

  PartyClient._(this._ws, this.sessionName, this.address);

  /// Connects without picking a hero yet. Call [lobby] to see the DM's
  /// heroes, then [joinAs].
  static Future<PartyClient> open(String address, int port, {String name = 'Mead Hall'}) async {
    final ws = await WebSocket.connect('ws://$address:$port').timeout(const Duration(seconds: 6));
    final client = PartyClient._(ws, name, '$address:$port');
    ws.listen((data) {
      try {
        final msg = jsonDecode(data as String) as Map<String, dynamic>;
        if (msg['type'] == 'party') {
          client.members.value =
              ((msg['members'] as List?) ?? []).map((e) => e as Map<String, dynamic>).toList();
        } else if (msg['type'] == 'targets') {
          client.targets.value =
              ((msg['list'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          final t = client.target.value;
          if (t != null && !client.targets.value.any((x) => x['id'] == t)) client.target.value = null;
        } else if (msg['type'] == 'reply') {
          client._replies.remove(msg['rid'])?.complete(msg);
        } else if (msg['type'] == 'lobby') {
          final c = client._lobby;
          client._lobby = null;
          c?.complete([
            for (final h in (msg['heroes'] as List?) ?? []) Character.fromJson(h as Map<String, dynamic>),
          ]);
        } else {
          client.events.add(msg);
        }
      } catch (_) {}
    }, onDone: () {
      client.connected = false;
      client._lobby?.complete([]);
      client.events.add({'type': 'disconnected'});
      if (current.value == client) current.value = null;
    }, onError: (_) {});
    return client;
  }

  Completer<List<Character>>? _lobby;

  /// Creatures in the fight that this player can target, and the one they picked.
  final targets = ValueNotifier<List<Map<String, dynamic>>>([]);
  final target = ValueNotifier<String?>(null);

  Map<String, dynamic>? get targetInfo {
    for (final t in targets.value) {
      if (t['id'] == target.value) return t;
    }
    return null;
  }

  final _replies = <int, Completer<Map<String, dynamic>>>{};
  int _rid = 0;

  /// Sends a message and waits for the DM's answer (null if the DM doesn't answer).
  Future<Map<String, dynamic>?> request(Map<String, dynamic> msg) async {
    final id = ++_rid;
    final c = _replies[id] = Completer<Map<String, dynamic>>();
    _send({...msg, 'rid': id});
    try {
      return await c.future.timeout(const Duration(seconds: 6));
    } catch (_) {
      _replies.remove(id);
      return null;
    }
  }

  /// Asks the DM whether an attack roll hits the picked target. Null: no target or no answer.
  Future<bool?> attack(RollResult r, {required String label, bool crit = false}) async {
    final t = target.value;
    if (t == null) return null;
    final rep = await request({
      'type': 'attack',
      'target': t,
      'total': r.total,
      'natural': r.natural ?? 0,
      'crit': crit,
      'label': label,
    });
    return rep?['hit'] as bool?;
  }

  /// Deals damage to the picked target. Returns false if there's no target.
  bool damage(int amount, {String label = '', String type = ''}) {
    final t = target.value;
    if (t == null || amount <= 0) return false;
    _send({'type': 'damage', 'target': t, 'amount': amount, 'label': label, 'damageType': type});
    return true;
  }

  /// The DM's heroes nobody is playing yet.
  Future<List<Character>> lobby() {
    final c = _lobby = Completer<List<Character>>();
    _send({'type': 'lobby'});
    return c.future.timeout(const Duration(seconds: 5), onTimeout: () => []);
  }

  /// Joins the game as [c]. Completes with false if someone else already plays that hero.
  Future<bool> joinAs(Character c) async {
    final answer = events.stream
        .firstWhere((m) => m['type'] == 'welcome' || m['type'] == 'taken' || m['type'] == 'disconnected')
        .timeout(const Duration(seconds: 5), onTimeout: () => {'type': 'welcome'});
    _send({'type': 'hello', 'character': c.toJson()});
    final m = await answer;
    if (m['type'] != 'welcome') return false;
    current.value = this;
    onLocalRoll = (r) => sendRoll(r);
    return true;
  }

  static Future<PartyClient> connect(String address, int port, Character c, {String name = 'Mead Hall'}) async {
    final client = await open(address, port, name: name);
    if (!await client.joinAs(c)) {
      await client.leave();
      throw StateError('taken');
    }
    return client;
  }

  /// Sends any message to the DM.
  void send(Map<String, dynamic> msg) => _send(msg);

  void _send(Map<String, dynamic> msg) {
    if (!connected) return;
    try {
      _ws.add(jsonEncode(msg));
    } catch (_) {}
  }

  void sendUpdate(Character c) => _send({'type': 'update', 'character': c.toJson()});

  void sendRoll(RollResult r) => _send({'type': 'roll', 'roll': rollToJson(r)});

  /// Moves (or asks to move) this player's token on the battle map.
  void sendMove(String tokenId, int x, int y) => _send({'type': 'move', 'token': tokenId, 'x': x, 'y': y});

  Future<void> leave() async {
    connected = false;
    onLocalRoll = null;
    await _ws.close();
    if (current.value == this) current.value = null;
  }
}
