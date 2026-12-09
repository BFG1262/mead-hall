import 'dart:math';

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
  })  : id = id ?? '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(99999)}',
        conditions = conditions ?? [];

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
      );
}

class Campaign {
  String name;
  String rules;
  List<String> partyIds;
  List<Combatant> combatants;
  int round;
  int turn;
  String notes;

  Campaign({
    this.name = 'My campaign',
    this.rules = '2014',
    List<String>? partyIds,
    List<Combatant>? combatants,
    this.round = 0,
    this.turn = 0,
    this.notes = '',
  })  : partyIds = partyIds ?? [],
        combatants = combatants ?? [];

  Map<String, dynamic> toJson() => {
        'name': name,
        'rules': rules,
        'partyIds': partyIds,
        'combatants': combatants.map((c) => c.toJson()).toList(),
        'round': round,
        'turn': turn,
        'notes': notes,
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
      );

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
