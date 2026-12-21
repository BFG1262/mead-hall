import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/dice.dart';
import 'package:mead_hall/fx/fx.dart';
import 'package:mead_hall/widgets/cinematic_roll.dart';

void main() {
  Future<void> frame(WidgetTester t, String name, Fx fx, double at) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF16161A),
        body: Stack(children: [
          const Center(child: Text('Mead Hall', style: TextStyle(color: Colors.white24, fontSize: 40))),
          Positioned.fill(child: CustomPaint(painter: FxPainter.single(fx, at))),
        ]),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/fx-$name.png'));
  }

  testWidgets('claws', (t) => frame(t, 'claws', Fx('hit', type: 'slashing', amount: 9, seed: 3), 0.3));
  testWidgets('critical', (t) => frame(t, 'crit', Fx('crit', type: 'slashing', amount: 22, seed: 5), 0.25));
  testWidgets('heal', (t) => frame(t, 'heal', Fx('heal', amount: 12, seed: 4), 0.35));
  testWidgets('fire', (t) => frame(t, 'fire', Fx('hit', type: 'fire', amount: 28, seed: 6), 0.35));
  testWidgets('cold', (t) => frame(t, 'cold', Fx('hit', type: 'cold', amount: 14, seed: 6), 0.35));
  testWidgets('lightning', (t) => frame(t, 'lightning', Fx('hit', type: 'lightning', amount: 18, seed: 2), 0.15));
  testWidgets('bludgeoning', (t) => frame(t, 'bludgeoning', Fx('hit', type: 'bludgeoning', amount: 11, seed: 8), 0.3));
  testWidgets('miss', (t) => frame(t, 'miss', Fx('miss', seed: 1), 0.25));
  testWidgets('down', (t) => frame(t, 'down', Fx('down', amount: 15, seed: 1), 0.25));

  test('damage types and sounds', () {
    expect(Fx.typeOf('2d6+3 slashing'), 'slashing');
    expect(Fx.typeOf('Fire Bolt'), 'fire');
    expect(FxCenter.soundFor(Fx('hit', type: 'fire')), 'fire');
    expect(FxCenter.soundFor(Fx('heal')), 'heal');
    expect(FxCenter.soundFor(Fx('hit', type: 'slashing')), 'claws');
    final again = Fx.fromJson(Fx('crit', type: 'cold', amount: 7, seed: 9).toJson());
    expect((again.kind, again.type, again.amount, again.seed), ('crit', 'cold', 7, 9));
  });

  Future<void> roll(WidgetTester t, String name, RollResult r, double at, {bool tumble = true}) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF16161A),
        body: Stack(children: [
          const Center(child: Text('Mead Hall', style: TextStyle(color: Colors.white24, fontSize: 40))),
          Positioned.fill(child: CinematicRoll(result: r, tumble: tumble, frozenAt: at)),
        ]),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dice-$name.png'));
  }

  RollResult d20(int v, {List<int> pair = const [], int mod = 5}) => RollResult(
      label: 'Torvald: Greatsword attack',
      expr: '1d20+$mod',
      sides: const [20],
      values: [v],
      modifier: mod,
      realDice: false,
      advantage: pair.isEmpty ? Advantage.none : Advantage.advantage,
      d20Pair: pair);

  testWidgets('dice tumbling', (t) => roll(t, 'tumbling', d20(14), 0.25));
  testWidgets('dice landed', (t) => roll(t, 'landed', d20(14), 0.6));
  testWidgets('natural 20', (t) => roll(t, 'nat20', d20(20), 0.6));
  testWidgets('natural 1', (t) => roll(t, 'nat1', d20(1), 0.6));
  testWidgets('advantage', (t) => roll(t, 'advantage', d20(17, pair: [6, 17]), 0.65));
  testWidgets('fireball', (t) => roll(
      t,
      'fireball',
      RollResult(
          label: 'Ithrael: Fireball damage',
          expr: '8d6',
          sides: const [6, 6, 6, 6, 6, 6, 6, 6],
          values: const [3, 6, 2, 5, 4, 6, 1, 5],
          modifier: 0,
          realDice: false),
      0.6));
  testWidgets('fireball in flight', (t) => roll(
      t,
      'fireball-flight',
      RollResult(
          label: 'Ithrael: Fireball damage',
          expr: '8d6',
          sides: const [6, 6, 6, 6, 6, 6, 6, 6],
          values: const [3, 6, 2, 5, 4, 6, 1, 5],
          modifier: 0,
          realDice: false),
      0.3));

  testWidgets('multiattack all at once', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    RollResult r(int v, int mod) => RollResult(
        label: 'x', expr: '1d20+$mod', sides: const [20], values: [v], modifier: mod, realDice: false);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF16161A),
        body: MultiRoll(title: 'Aboleth: Multiattack', frozenAt: 0.75, entries: [
          RollEntry(r(14, 9), label: 'Tentacle at Torvald', verdict: 'HIT', detail: '12 bludgeoning damage'),
          RollEntry(r(3, 9), label: 'Tentacle at Torvald', verdict: 'MISS', detail: 'needed 19'),
          RollEntry(r(20, 9), label: 'Tentacle at Pip', verdict: 'CRIT', detail: '24 bludgeoning damage'),
        ]),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/dice-multiattack.png'));
  });
}
