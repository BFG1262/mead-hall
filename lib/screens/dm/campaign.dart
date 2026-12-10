import 'dart:math';

import '../../battle/battle.dart';

String newId() => '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(99999)}';

/// A condition or effect that runs out after a number of rounds.
class EffectTimer {
  String label;

  /// Rounds left. It ticks down at the start of the creature's turn.
  int rounds;

  /// True when it's a condition (removed from the creature when it ends).
  bool condition;
  EffectTimer(this.label, this.rounds, {this.condition = false});

  Map<String, dynamic> toJson() => {'label': label, 'rounds': rounds, 'condition': condition};
  factory EffectTimer.fromJson(Map<String, dynamic> j) =>
      EffectTimer((j['label'] as String?) ?? '?', (j['rounds'] as num?)?.toInt() ?? 1,
          condition: (j['condition'] as bool?) ?? false);
}

/// One creature in the initiative order.
class Combatant {
  String id;
  String name;
  String kind; // 'pc' or 'monster'
  String? characterId;
  String? monsterId;
  int initiative;
  int initMod;
  int hp;
  int maxHp;
  int ac;
  List<String> conditions;
  List<EffectTimer> timers;

  /// Monster abilities used: recharge abilities spent, and uses of "x/Day" ones.
  Map<String, int> used;
  int legendaryUsed;

  Combatant({
    String? id,
    required this.name,
    required this.kind,
    this.characterId,
    this.monsterId,
    this.initiative = 0,
    this.initMod = 0,
    this.hp = 1,
    this.maxHp = 1,
    this.ac = 10,
    List<String>? conditions,
    List<EffectTimer>? timers,
    Map<String, int>? used,
    this.legendaryUsed = 0,
  })  : id = id ?? newId(),
        conditions = conditions ?? [],
        timers = timers ?? [],
        used = used ?? {};

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'characterId': characterId,
        'monsterId': monsterId,
        'initiative': initiative,
        'initMod': initMod,
        'hp': hp,
        'maxHp': maxHp,
        'ac': ac,
        'conditions': conditions,
        'timers': timers.map((t) => t.toJson()).toList(),
        'used': used,
        'legendaryUsed': legendaryUsed,
      };

  factory Combatant.fromJson(Map<String, dynamic> j) => Combatant(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? '?',
        kind: (j['kind'] as String?) ?? 'monster',
        characterId: j['characterId'] as String?,
        monsterId: j['monsterId'] as String?,
        initiative: (j['initiative'] as num?)?.toInt() ?? 0,
        initMod: (j['initMod'] as num?)?.toInt() ?? 0,
        hp: (j['hp'] as num?)?.toInt() ?? 1,
        maxHp: (j['maxHp'] as num?)?.toInt() ?? 1,
        ac: (j['ac'] as num?)?.toInt() ?? 10,
        conditions: (j['conditions'] as List?)?.map((e) => e as String).toList(),
        timers: (j['timers'] as List?)?.map((e) => EffectTimer.fromJson(e as Map<String, dynamic>)).toList(),
        used: (j['used'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, (v as num).toInt())),
        legendaryUsed: (j['legendaryUsed'] as num?)?.toInt() ?? 0,
      );

  /// Ticks this creature's timers at the start of its turn. Returns what ended.
  List<String> tickTimers() {
    final ended = <String>[];
    for (final t in List.of(timers)) {
      t.rounds--;
      if (t.rounds <= 0) {
        timers.remove(t);
        if (t.condition) conditions.remove(t.label);
        ended.add(t.label);
      }
    }
    return ended;
  }
}

/// A fight planned ahead of the session.
class PlannedEncounter {
  String id;
  String name;
  String notes;

  /// monsterId -> how many.
  Map<String, int> monsters;

  /// Battle map opened (with everyone placed on it) when the fight starts.
  String? battleMapId;
  PlannedEncounter({String? id, this.name = 'New encounter', this.notes = '', Map<String, int>? monsters, this.battleMapId})
      : id = id ?? newId(),
        monsters = monsters ?? {};

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'notes': notes, 'monsters': monsters, 'battleMapId': battleMapId};
  factory PlannedEncounter.fromJson(Map<String, dynamic> j) => PlannedEncounter(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Encounter',
        notes: (j['notes'] as String?) ?? '',
        monsters: (j['monsters'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num).toInt())),
        battleMapId: j['battleMapId'] as String?,
      );
}

/// One line in the combat log.
class LogEntry {
  final int session;
  final int round;
  final String kind; // start, end, damage, heal, down, attack, crit, condition, loot, xp, note
  final String text;
  final String time;

  /// Numbers for the recap: damage amount, who did it, who took it.
  final int amount;
  final String? source, target;
  LogEntry({
    required this.session,
    this.round = 0,
    required this.kind,
    required this.text,
    String? time,
    this.amount = 0,
    this.source,
    this.target,
  }) : time = time ?? DateTime.now().toIso8601String().substring(0, 16);

  Map<String, dynamic> toJson() => {
        'session': session,
        'round': round,
        'kind': kind,
        'text': text,
        'time': time,
        'amount': amount,
        'source': source,
        'target': target,
      };
  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        session: (j['session'] as num?)?.toInt() ?? 1,
        round: (j['round'] as num?)?.toInt() ?? 0,
        kind: (j['kind'] as String?) ?? 'note',
        text: (j['text'] as String?) ?? '',
        time: j['time'] as String?,
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        source: j['source'] as String?,
        target: j['target'] as String?,
      );
}

/// A page in the campaign journal: a session, NPC, location, quest...
class JournalEntry {
  String id;
  String kind; // session, npc, location, quest, item, other
  String title;
  String body;
  String status; // quests: open / done
  List<String> links;
  String created;

  /// NPC cheat sheet: voice, knows, wants, attitude (friendly / neutral / hostile).
  Map<String, String> fields;

  /// Position of an adventure page in the running order (0 = sort by title).
  int order;
  JournalEntry({
    String? id,
    this.kind = 'npc',
    this.title = '',
    this.body = '',
    this.status = 'open',
    List<String>? links,
    String? created,
    Map<String, String>? fields,
    this.order = 0,
  })  : id = id ?? newId(),
        links = links ?? [],
        fields = fields ?? {},
        created = created ?? DateTime.now().toIso8601String().substring(0, 10);

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'body': body,
        'status': status,
        'links': links,
        'created': created,
        if (fields.isNotEmpty) 'fields': fields,
        if (order != 0) 'order': order,
      };
  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        id: j['id'] as String?,
        kind: (j['kind'] as String?) ?? 'other',
        title: (j['title'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        status: (j['status'] as String?) ?? 'open',
        links: (j['links'] as List?)?.map((e) => e.toString()).toList(),
        created: j['created'] as String?,
        fields: (j['fields'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())),
        order: (j['order'] as num?)?.toInt() ?? 0,
      );
}

/// A table to roll on (names, rumours, loot...).
class RandomTable {
  String id;
  String name;
  String category;
  List<String> entries;
  RandomTable({String? id, required this.name, this.category = 'Custom', List<String>? entries})
      : id = id ?? newId(),
        entries = entries ?? [];

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'category': category, 'entries': entries};
  factory RandomTable.fromJson(Map<String, dynamic> j) => RandomTable(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Table',
        category: (j['category'] as String?) ?? 'Custom',
        entries: (j['entries'] as List?)?.map((e) => e.toString()).toList(),
      );

  /// Picks an entry. Lines can start with a weight like "3x " to come up more often.
  String roll([Random? rng]) {
    final r = rng ?? Random();
    final weighted = <String>[];
    for (final e in entries) {
      final m = RegExp(r'^(\d+)x\s+(.+)$').firstMatch(e.trim());
      final n = m == null ? 1 : int.parse(m.group(1)!).clamp(1, 100);
      final text = m == null ? e.trim() : m.group(2)!;
      for (var i = 0; i < n; i++) {
        weighted.add(text);
      }
    }
    if (weighted.isEmpty) return '(empty table)';
    final pick = weighted[r.nextInt(weighted.length)];
    // "{Table name}" inside an entry rolls on that table too (handled by the caller).
    return pick;
  }

  /// Reads a table from a text file: one entry per line, or "number,entry" lines (CSV).
  static RandomTable fromText(String name, String text) {
    final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty && !l.startsWith('#'));
    final entries = <String>[];
    for (final l in lines) {
      final csv = RegExp(r'^\d+(?:\s*-\s*\d+)?\s*[,;|\t]\s*(.+)$').firstMatch(l);
      entries.add(csv == null ? l : csv.group(1)!.replaceAll(RegExp(r'^"|"$'), ''));
    }
    return RandomTable(name: name, entries: entries);
  }
}

/// A map or picture for the players, with the parts revealed so far.
class MapItem {
  String id;
  String name;

  /// The image file (copied into Mead Hall's folder).
  String path;

  /// Use fog of war (black until revealed).
  bool fog;

  /// Revealed areas as fractions of the image: [left, top, right, bottom].
  List<List<double>> reveals;
  MapItem({String? id, required this.name, required this.path, this.fog = true, List<List<double>>? reveals})
      : id = id ?? newId(),
        reveals = reveals ?? [];

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'path': path, 'fog': fog, 'reveals': reveals};
  factory MapItem.fromJson(Map<String, dynamic> j) => MapItem(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Map',
        path: (j['path'] as String?) ?? '',
        fog: (j['fog'] as bool?) ?? true,
        reveals: (j['reveals'] as List?)
            ?.map((r) => (r as List).map((e) => (e as num).toDouble()).toList())
            .toList(),
      );
}

/// A countdown or progress clock: "The spring tide", 6 segments, 2 filled.
class StoryClock {
  String id;
  String name;
  int size;
  int filled;
  StoryClock({String? id, this.name = 'Clock', this.size = 6, this.filled = 0}) : id = id ?? newId();
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'size': size, 'filled': filled};
  factory StoryClock.fromJson(Map<String, dynamic> j) => StoryClock(
        id: j['id'] as String?,
        name: (j['name'] as String?) ?? 'Clock',
        size: (j['size'] as num?)?.toInt() ?? 6,
        filled: (j['filled'] as num?)?.toInt() ?? 0,
      );

  /// "The spring tide: 2 of 6" with boxes, for the TV and players.
  String get display {
    final left = size - filled < 0 ? 0 : size - filled;
    return '$name: ${'#' * filled}${'-' * left} ($filled of $size)';
  }
}

/// Something the players can find out. Ticked when they do.
class Clue {
  String id;
  String text;
  bool found;
  Clue({String? id, this.text = '', this.found = false}) : id = id ?? newId();
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'found': found};
  factory Clue.fromJson(Map<String, dynamic> j) =>
      Clue(id: j['id'] as String?, text: (j['text'] as String?) ?? '', found: (j['found'] as bool?) ?? false);
}

class Campaign {
  String name;
  String rules;
  List<String> partyIds;
  List<Combatant> combatants;
  int round;
  int turn;
  String notes;
  List<PlannedEncounter> encounters;
  List<LogEntry> log;
  int session;
  List<JournalEntry> journal;
  List<RandomTable> tables;
  List<MapItem> maps;
  List<BattleMap> battleMaps;
  String? activeBattleId;

  /// Gold and items waiting to be handed out.
  int lootGold;
  List<String> lootItems;
  int lootXp;

  /// Treasure buttons in adventure pages already pressed ("pageId:line").
  List<String> claimed;

  /// Every hero who has played in this campaign: id -> "Name, level 10 Dwarf Fighter".
  Map<String, String> roster;

  /// Heroes who were killed off: id -> how they died. Revive takes them out again.
  Map<String, String> fallen;

  /// Side quest rewards waiting for a hero whose player wasn't here: id -> {gold, xp, items, story}.
  Map<String, Map<String, dynamic>> pending;

  /// Heroes who have been at the table this session.
  List<String> present;

  /// When the last session was ended (for the "previously on" recap).
  String? lastEnded;

  List<StoryClock> clocks;
  List<Clue> clues;

  Campaign({
    this.name = 'My campaign',
    this.rules = '2014',
    List<String>? partyIds,
    List<Combatant>? combatants,
    this.round = 0,
    this.turn = 0,
    this.notes = '',
    List<PlannedEncounter>? encounters,
    List<LogEntry>? log,
    this.session = 1,
    List<JournalEntry>? journal,
    List<RandomTable>? tables,
    List<MapItem>? maps,
    List<BattleMap>? battleMaps,
    this.activeBattleId,
    this.lootGold = 0,
    List<String>? lootItems,
    this.lootXp = 0,
    List<String>? claimed,
    Map<String, String>? roster,
    Map<String, String>? fallen,
    Map<String, Map<String, dynamic>>? pending,
    List<String>? present,
    this.lastEnded,
    List<StoryClock>? clocks,
    List<Clue>? clues,
  })  : partyIds = partyIds ?? [],
        clocks = clocks ?? [],
        clues = clues ?? [],
        claimed = claimed ?? [],
        roster = roster ?? {},
        fallen = fallen ?? {},
        pending = pending ?? {},
        present = present ?? [],
        combatants = combatants ?? [],
        encounters = encounters ?? [],
        log = log ?? [],
        journal = journal ?? [],
        tables = tables ?? [],
        maps = maps ?? [],
        battleMaps = battleMaps ?? [],
        lootItems = lootItems ?? [];

  Map<String, dynamic> toJson() => {
        'name': name,
        'rules': rules,
        'partyIds': partyIds,
        'combatants': combatants.map((c) => c.toJson()).toList(),
        'round': round,
        'turn': turn,
        'notes': notes,
        'encounters': encounters.map((e) => e.toJson()).toList(),
        'log': log.map((e) => e.toJson()).toList(),
        'session': session,
        'journal': journal.map((e) => e.toJson()).toList(),
        'tables': tables.map((e) => e.toJson()).toList(),
        'maps': maps.map((e) => e.toJson()).toList(),
        'battleMaps': battleMaps.map((e) => e.toJson()).toList(),
        'activeBattleId': activeBattleId,
        'lootGold': lootGold,
        'lootItems': lootItems,
        'lootXp': lootXp,
        'claimed': claimed,
        'roster': roster,
        'fallen': fallen,
        'pending': pending,
        'present': present,
        'lastEnded': lastEnded,
        'clocks': clocks.map((e) => e.toJson()).toList(),
        'clues': clues.map((e) => e.toJson()).toList(),
      };

  factory Campaign.fromJson(Map<String, dynamic> j) => Campaign(
        name: (j['name'] as String?) ?? 'My campaign',
        rules: (j['rules'] as String?) ?? '2014',
        partyIds: (j['partyIds'] as List?)?.map((e) => e as String).toList(),
        combatants: (j['combatants'] as List?)
            ?.map((e) => Combatant.fromJson(e as Map<String, dynamic>))
            .toList(),
        round: (j['round'] as num?)?.toInt() ?? 0,
        turn: (j['turn'] as num?)?.toInt() ?? 0,
        notes: (j['notes'] as String?) ?? '',
        encounters: _list(j['encounters'], PlannedEncounter.fromJson),
        log: _list(j['log'], LogEntry.fromJson),
        session: (j['session'] as num?)?.toInt() ?? 1,
        journal: _list(j['journal'], JournalEntry.fromJson),
        tables: _list(j['tables'], RandomTable.fromJson),
        maps: _list(j['maps'], MapItem.fromJson),
        battleMaps: _list(j['battleMaps'], BattleMap.fromJson),
        activeBattleId: j['activeBattleId'] as String?,
        lootGold: (j['lootGold'] as num?)?.toInt() ?? 0,
        lootItems: (j['lootItems'] as List?)?.map((e) => e.toString()).toList(),
        lootXp: (j['lootXp'] as num?)?.toInt() ?? 0,
        claimed: (j['claimed'] as List?)?.map((e) => e.toString()).toList(),
        roster: (j['roster'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())),
        fallen: (j['fallen'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v.toString())),
        pending: (j['pending'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map))),
        present: (j['present'] as List?)?.map((e) => e.toString()).toList(),
        lastEnded: j['lastEnded'] as String?,
        clocks: _list(j['clocks'], StoryClock.fromJson),
        clues: _list(j['clues'], Clue.fromJson),
      );

  static List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
      v == null ? <T>[] : (v as List).map((e) => f(e as Map<String, dynamic>)).toList();

  void addLog(String kind, String text, {int amount = 0, String? source, String? target}) {
    log.add(LogEntry(
        session: session, round: round, kind: kind, text: text, amount: amount, source: source, target: target));
    if (log.length > 3000) log.removeRange(0, log.length - 3000);
  }

  BattleMap? get activeBattle {
    for (final b in battleMaps) {
      if (b.id == activeBattleId) return b;
    }
    return null;
  }

  JournalEntry? journalById(String id) {
    for (final e in journal) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Entries that link to this one.
  List<JournalEntry> backlinks(String id) => journal.where((e) => e.links.contains(id)).toList();

  void sortInitiative() {
    combatants.sort((a, b) {
      final c = b.initiative.compareTo(a.initiative);
      return c != 0 ? c : b.initMod.compareTo(a.initMod);
    });
  }
}

/// XP thresholds per character level (easy, medium, hard, deadly), 2014 rules.
const xpThresholds = <int, List<int>>{
  1: [25, 50, 75, 100], 2: [50, 100, 150, 200], 3: [75, 150, 225, 400], 4: [125, 250, 375, 500],
  5: [250, 500, 750, 1100], 6: [300, 600, 900, 1400], 7: [350, 750, 1100, 1700], 8: [450, 900, 1400, 2100],
  9: [550, 1100, 1600, 2400], 10: [600, 1200, 1900, 2800], 11: [800, 1600, 2400, 3600],
  12: [1000, 2000, 3000, 4500], 13: [1100, 2200, 3400, 5100], 14: [1250, 2500, 3800, 5700],
  15: [1400, 2800, 4300, 6400], 16: [1600, 3200, 4800, 7200], 17: [2000, 3900, 5900, 8800],
  18: [2100, 4200, 6300, 9500], 19: [2400, 4900, 7300, 10900], 20: [2800, 5700, 8500, 12700],
};

double encounterMultiplier(int monsters) {
  if (monsters <= 1) return 1;
  if (monsters == 2) return 1.5;
  if (monsters <= 6) return 2;
  if (monsters <= 10) return 2.5;
  if (monsters <= 14) return 3;
  return 4;
}


/// 2024 XP budget per character (low, moderate, high).
const xpBudget2024 = <int, List<int>>{
  1: [50, 75, 100], 2: [100, 150, 200], 3: [150, 225, 400], 4: [250, 375, 500], 5: [500, 750, 1100],
  6: [600, 1000, 1400], 7: [750, 1300, 1700], 8: [1000, 1700, 2100], 9: [1300, 2000, 2600],
  10: [1600, 2300, 3100], 11: [1900, 2900, 4100], 12: [2200, 3700, 4700], 13: [2600, 4200, 5400],
  14: [2900, 4900, 6200], 15: [3300, 5400, 7800], 16: [3800, 6100, 9800], 17: [4500, 7200, 11700],
  18: [5000, 8700, 14200], 19: [5500, 10700, 17200], 20: [6400, 13200, 22000],
};

/// How hard a fight is for a party.
class EncounterRating {
  final String difficulty;
  final int xp, adjusted;

  /// (label, threshold) pairs for the ruleset.
  final List<(String, int)> thresholds;
  EncounterRating(this.difficulty, this.xp, this.adjusted, this.thresholds);

  String get summary => thresholds.isEmpty
      ? 'Add heroes to the party to see how hard this is.'
      : '$difficulty  ·  ${adjusted == xp ? '$xp XP' : '$xp XP (counts as $adjusted with the group size)'}  ·  '
          '${thresholds.map((t) => '${t.$1} ${t.$2}').join(' / ')}';
}

/// [monsterXp] has one entry per monster.
EncounterRating rateEncounter(List<int> partyLevels, List<int> monsterXp, String rules) {
  final xp = monsterXp.fold<int>(0, (a, b) => a + b);
  if (partyLevels.isEmpty) return EncounterRating('Unknown', xp, xp, []);
  if (rules == '2024') {
    final t = [0, 0, 0];
    for (final l in partyLevels) {
      final b = xpBudget2024[l.clamp(1, 20)]!;
      for (var i = 0; i < 3; i++) {
        t[i] += b[i];
      }
    }
    var d = xp == 0 ? 'None' : 'Below low';
    const names = ['Low', 'Moderate', 'High'];
    for (var i = 0; i < 3; i++) {
      if (xp >= t[i]) d = names[i];
    }
    if (xp > t[2]) d = 'Beyond high';
    return EncounterRating(d, xp, xp, [for (var i = 0; i < 3; i++) (names[i], t[i])]);
  }
  final adjusted = (xp * encounterMultiplier(monsterXp.length)).round();
  final t = [0, 0, 0, 0];
  for (final l in partyLevels) {
    final x = xpThresholds[l.clamp(1, 20)]!;
    for (var i = 0; i < 4; i++) {
      t[i] += x[i];
    }
  }
  var d = xp == 0 ? 'None' : 'Trivial';
  const names = ['Easy', 'Medium', 'Hard', 'Deadly'];
  for (var i = 0; i < 4; i++) {
    if (adjusted >= t[i]) d = names[i];
  }
  return EncounterRating(d, xp, adjusted, [for (var i = 0; i < 4; i++) (names[i], t[i])]);
}

/// Rounds in a duration like "Concentration, up to 1 minute" (null when it
/// isn't counted in rounds, e.g. "Instantaneous" or "Until dispelled").
int? durationRounds(String duration) {
  final d = duration.toLowerCase();
  final m = RegExp(r'(\d+)\s*(round|minute|hour)').firstMatch(d);
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  switch (m.group(2)) {
    case 'round':
      return n;
    case 'minute':
      return n * 10;
    default:
      return n * 600;
  }
}

/// "Fire Breath (Recharge 5-6)" -> 5. "(Recharge 6)" -> 6.
int? rechargeOn(String name) {
  final m = RegExp(r'recharge\s*(\d)', caseSensitive: false).firstMatch(name);
  return m == null ? null : int.parse(m.group(1)!);
}

/// "Fireball (3/Day)" -> 3.
int? usesPerDay(String name) {
  final m = RegExp(r'(\d+)\s*/\s*day', caseSensitive: false).firstMatch(name);
  return m == null ? null : int.parse(m.group(1)!);
}

/// "can take 3 legendary actions" in a monster's legendary text, else 3.
int legendaryCount(String text) {
  final m = RegExp(r'(\d+)\s+legendary actions', caseSensitive: false).firstMatch(text);
  return m == null ? 3 : int.parse(m.group(1)!);
}

/// Total XP needed to reach each character level.
const levelXp = [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000, 120000, 140000, 165000, 195000, 225000, 265000, 305000, 355000];

/// The level a character with [xp] has reached.
int levelForXp(int xp) {
  var l = 1;
  for (var i = 0; i < levelXp.length; i++) {
    if (xp >= levelXp[i]) l = i + 1;
  }
  return l;
}

/// A short summary of a session from its log, to read out next time.
String sessionRecap(Campaign camp, [int? session]) {
  final n = session ?? camp.session;
  final log = camp.log.where((e) => e.session == n).toList();
  if (log.isEmpty) return 'Nothing was logged in session $n yet.';
  final b = StringBuffer('Session $n recap\n');
  final fights = log.where((e) => e.kind == 'start').length;
  final rounds = log.where((e) => e.kind == 'end').fold<int>(0, (a, e) => a + e.amount);
  if (fights > 0) b.writeln('- ${fights == 1 ? 'One fight' : '$fights fights'}${rounds > 0 ? ', $rounds rounds in all' : ''}.');
  final defeated = log.where((e) => e.kind == 'down' && e.source == 'monster').map((e) => e.target).whereType<String>().toList();
  if (defeated.isNotEmpty) b.writeln('- Defeated: ${_countNames(defeated)}.');
  final downed = log.where((e) => e.kind == 'down' && e.source == 'pc').map((e) => e.target).whereType<String>().toList();
  if (downed.isNotEmpty) b.writeln('- Went down: ${_countNames(downed)}.');
  final dmg = <String, int>{};
  for (final e in log.where((e) => e.kind == 'damage' && e.source != null)) {
    dmg[e.source!] = (dmg[e.source!] ?? 0) + e.amount;
  }
  if (dmg.isNotEmpty) {
    final top = dmg.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    b.writeln('- Most damage dealt: ${top.take(3).map((e) => '${e.key} (${e.value})').join(', ')}.');
  }
  final hits = log.where((e) => e.kind == 'damage').toList()..sort((a, b) => b.amount.compareTo(a.amount));
  if (hits.isNotEmpty && hits.first.amount > 0) {
    final h = hits.first;
    b.writeln('- Biggest hit: ${h.amount}${h.source != null ? ' by ${h.source}' : ''}${h.target != null ? ' on ${h.target}' : ''}.');
  }
  final crits = log.where((e) => e.kind == 'crit').toList();
  if (crits.isNotEmpty) b.writeln('- Critical hits: ${crits.length} (${_countNames(crits.map((e) => e.source ?? '?').toList())}).');
  for (final e in log.where((e) => e.kind == 'loot' || e.kind == 'xp' || e.kind == 'note')) {
    b.writeln('- ${e.text}');
  }
  return b.toString().trim();
}

String _countNames(List<String> names) {
  final m = <String, int>{};
  for (final n in names) {
    final base = n.replaceAll(RegExp(r'\s+\d+$'), '');
    m[base] = (m[base] ?? 0) + 1;
  }
  return m.entries.map((e) => e.value > 1 ? '${e.value} ${e.key}' : e.key).join(', ');
}
