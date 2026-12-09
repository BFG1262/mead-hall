import 'dart:math';

import 'package:flutter/foundation.dart';

final _rng = Random.secure();

int rollDie(int sides) => _rng.nextInt(sides) + 1;

/// One group of dice, like "2d6".
class DiceGroup {
  final int count;
  final int sides;
  const DiceGroup(this.count, this.sides);
  @override
  String toString() => '${count}d$sides';
}

/// A dice expression like "1d8+3" or "2d6+1d4-1".
class DiceExpr {
  final List<DiceGroup> groups;
  final int modifier;
  const DiceExpr(this.groups, this.modifier);

  static final _part = RegExp(r'([+-]?)\s*(\d*)d(\d+)|([+-]?)\s*(\d+)');

  static DiceExpr parse(String text) {
    final groups = <DiceGroup>[];
    var mod = 0;
    for (final m in _part.allMatches(text.replaceAll(' ', '').toLowerCase())) {
      if (m.group(3) != null) {
        final count = m.group(2)!.isEmpty ? 1 : int.parse(m.group(2)!);
        final sides = int.parse(m.group(3)!);
        if (count > 0 && sides > 0) groups.add(DiceGroup(count, sides));
      } else if (m.group(5) != null) {
        final n = int.parse(m.group(5)!);
        mod += m.group(4) == '-' ? -n : n;
      }
    }
    return DiceExpr(groups, mod);
  }

  /// Same dice doubled, for critical hits.
  DiceExpr doubled() =>
      DiceExpr([for (final g in groups) DiceGroup(g.count * 2, g.sides)], modifier);

  int get dieCount => groups.fold(0, (a, g) => a + g.count);

  List<int> get sidesList => [
        for (final g in groups)
          for (var i = 0; i < g.count; i++) g.sides,
      ];

  @override
  String toString() {
    final dice = groups.map((g) => g.toString()).join(' + ');
    if (modifier == 0) return dice.isEmpty ? '0' : dice;
    if (dice.isEmpty) return '$modifier';
    return '$dice ${modifier > 0 ? '+' : '-'} ${modifier.abs()}';
  }
}

enum Advantage { none, advantage, disadvantage }

class RollResult {
  final String label;
  final String expr;
  final List<int> sides;
  final List<int> values;
  final int modifier;
  final bool realDice;
  final Advantage advantage;

  /// For advantage/disadvantage: both d20s; the kept one is in [values].
  final List<int> d20Pair;
  final DateTime time;

  RollResult({
    required this.label,
    required this.expr,
    required this.sides,
    required this.values,
    required this.modifier,
    required this.realDice,
    this.advantage = Advantage.none,
    this.d20Pair = const [],
  }) : time = DateTime.now();

  int get total => values.fold(0, (a, b) => a + b) + modifier;

  /// The d20 value, if this was a single d20 roll.
  int? get natural =>
      sides.length == 1 && sides.first == 20 ? values.first : null;

  String get breakdown {
    final dice = values.join(' + ');
    final pair = d20Pair.length == 2
        ? ' (rolled ${d20Pair[0]} and ${d20Pair[1]}, kept ${values.first})'
        : '';
    if (modifier == 0) return '$dice$pair';
    return '$dice ${modifier > 0 ? '+' : '-'} ${modifier.abs()}$pair';
  }
}

/// Every roll made this session, newest first.
final rollLog = ValueNotifier<List<RollResult>>([]);

/// Set while connected to a DM, so rolls are shared with the table.
void Function(RollResult)? onLocalRoll;

void logRoll(RollResult r, {bool share = true}) {
  rollLog.value = [r, ...rollLog.value].take(200).toList();
  if (share) onLocalRoll?.call(r);
}

/// Rolls in the app.
RollResult appRoll(String label, DiceExpr e, {Advantage adv = Advantage.none}) {
  final sides = e.sidesList;
  final values = [for (final s in sides) rollDie(s)];
  var pair = <int>[];
  if (adv != Advantage.none && sides.length == 1 && sides.first == 20) {
    final second = rollDie(20);
    pair = [values.first, second];
    values[0] = adv == Advantage.advantage
        ? max(values.first, second)
        : min(values.first, second);
  }
  return RollResult(
    label: label,
    expr: e.toString(),
    sides: sides,
    values: values,
    modifier: e.modifier,
    realDice: false,
    advantage: adv,
    d20Pair: pair,
  );
}
