import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mead_hall/fx/fx.dart';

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
}
