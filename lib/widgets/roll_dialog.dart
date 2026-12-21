import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../fx/fx.dart';
import 'cinematic_roll.dart';
import 'package:flutter/services.dart';

import '../dice.dart';
import '../theme.dart';

/// Shows a roll with app dice or real dice, logs it, and returns the result.
Future<RollResult?> showRollDialog(
  BuildContext context, {
  required String label,
  required DiceExpr expr,
  required bool realDice,
  bool allowAdvantage = false,
  bool beginner = true,
  String? help,
}) {
  return showDialog<RollResult>(
    context: context,
    builder: (_) => _RollDialog(
      label: label,
      expr: expr,
      realDice: realDice,
      allowAdvantage: allowAdvantage && expr.sidesList.length == 1 && expr.sidesList.first == 20,
      beginner: beginner,
      help: help,
    ),
  );
}

class _RollDialog extends StatefulWidget {
  final String label;
  final DiceExpr expr;
  final bool realDice;
  final bool allowAdvantage;
  final bool beginner;
  final String? help;
  const _RollDialog({
    required this.label,
    required this.expr,
    required this.realDice,
    required this.allowAdvantage,
    required this.beginner,
    this.help,
  });

  @override
  State<_RollDialog> createState() => _RollDialogState();
}

class _RollDialogState extends State<_RollDialog> {
  Advantage adv = Advantage.none;
  RollResult? result;
  late bool realDice = widget.realDice;
  Timer? _anim;
  int? _flicker;
  double _turns = 0;
  final controllers = <TextEditingController>[];
  String? error;

  List<int> get _sidesToEnter {
    final s = widget.expr.sidesList;
    if (adv != Advantage.none) return [20, 20];
    return s;
  }

  void _syncControllers() {
    final need = _sidesToEnter.length;
    while (controllers.length < need) {
      controllers.add(TextEditingController());
    }
    while (controllers.length > need) {
      controllers.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    _anim?.cancel();
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _rollApp() async {
    if (_anim != null) return;
    // The big full-screen roll.
    if (FxCenter.cinematicOn) {
      final r = appRoll(widget.label, widget.expr, adv: adv);
      setState(() => _flicker = 0);
      await playCinematicRoll(context, r);
      if (mounted) {
        setState(() {
          _flicker = null;
          result = r;
        });
      }
      return;
    }
    // No animations: straight to the answer.
    if (!FxCenter.animationsOn) {
      FxCenter.sound('dice');
      setState(() => result = appRoll(widget.label, widget.expr, adv: adv));
      return;
    }
    final rng = Random();
    final maxFace = widget.expr.sidesList.isEmpty ? 6 : widget.expr.sidesList.reduce(max);
    var ticks = 0;
    FxCenter.sound('dice');
    _anim = Timer.periodic(const Duration(milliseconds: 55), (t) {
      ticks++;
      if (ticks >= 13) {
        t.cancel();
        _anim = null;
        setState(() {
          _flicker = null;
          result = appRoll(widget.label, widget.expr, adv: adv);
        });
        return;
      }
      setState(() {
        _flicker = rng.nextInt(maxFace) + 1;
        _turns += 0.17;
      });
    });
  }

  void _addUpReal() {
    final sides = _sidesToEnter;
    final values = <int>[];
    for (var i = 0; i < sides.length; i++) {
      final v = int.tryParse(controllers[i].text.trim());
      if (v == null || v < 1 || v > sides[i]) {
        setState(() => error = 'Die ${i + 1} must be a number from 1 to ${sides[i]}.');
        return;
      }
      values.add(v);
    }
    var pair = <int>[];
    var kept = values;
    if (adv != Advantage.none) {
      pair = values;
      kept = [adv == Advantage.advantage ? max(values[0], values[1]) : min(values[0], values[1])];
    }
    final r = RollResult(
        label: widget.label,
        expr: widget.expr.toString(),
        sides: widget.expr.sidesList,
        values: kept,
        modifier: widget.expr.modifier,
        realDice: true,
        advantage: adv,
        d20Pair: pair);
    setState(() => error = null);
    if (FxCenter.cinematicOn) playCinematicRoll(context, r, tumble: false);
    setState(() => result = r);
  }

  String _diceToPickUp() {
    if (adv != Advantage.none) return '2d20';
    return widget.expr.groups.map((g) => g.toString()).join(' + ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    _syncControllers();
    return AlertDialog(
      title: Text(widget.label),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Roll ${widget.expr}', style: theme.textTheme.titleLarge),
              if (widget.help != null && widget.beginner) ...[
                const SizedBox(height: 8),
                Text(widget.help!, style: theme.textTheme.bodyMedium),
              ],
              const SizedBox(height: 12),
              if (r == null && _flicker != null)
                Center(
                  child: Column(children: [
                    AnimatedRotation(
                      turns: _turns,
                      duration: const Duration(milliseconds: 55),
                      child: const Icon(Icons.casino, size: 64, color: RK.red),
                    ),
                    Text(_flicker == 0 ? '...' : '$_flicker', style: theme.textTheme.displayMedium?.copyWith(color: RK.grey)),
                  ]),
                )
              else if (r == null) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.casino), label: Text('App dice')),
                    ButtonSegment(value: true, icon: Icon(Icons.back_hand), label: Text('Real dice')),
                  ],
                  selected: {realDice},
                  onSelectionChanged: (s) => setState(() => realDice = s.first),
                ),
                if (widget.allowAdvantage) ...[
                  const SizedBox(height: 12),
                  SegmentedButton<Advantage>(
                    segments: const [
                      ButtonSegment(value: Advantage.none, label: Text('Normal')),
                      ButtonSegment(value: Advantage.advantage, label: Text('Advantage')),
                      ButtonSegment(value: Advantage.disadvantage, label: Text('Disadvantage')),
                    ],
                    selected: {adv},
                    onSelectionChanged: (s) => setState(() => adv = s.first),
                  ),
                  if (widget.beginner && adv != Advantage.none)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(adv == Advantage.advantage
                          ? 'Advantage: roll two d20s and keep the higher one.'
                          : 'Disadvantage: roll two d20s and keep the lower one.'),
                    ),
                ],
                if (realDice) ...[
                  const SizedBox(height: 16),
                  Text('Pick up ${_diceToPickUp()} and roll. Type what each die shows:'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _sidesToEnter.length; i++)
                        SizedBox(
                          width: 80,
                          child: TextField(
                            controller: controllers[i],
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: InputDecoration(
                              labelText: 'd${_sidesToEnter[i]}',
                              border: const OutlineInputBorder(),
                            ),
                            onSubmitted: (_) => _addUpReal(),
                          ),
                        ),
                    ],
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!, style: TextStyle(color: theme.colorScheme.error)),
                    ),
                ],
              ] else ...[
                Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.4, end: 1),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.elasticOut,
                    builder: (context, v, child) => Transform.scale(scale: v, child: child),
                    child: Text('${r.total}',
                        style: theme.textTheme.displayLarge?.copyWith(
                            color: RK.white,
                            shadows: const [Shadow(color: RK.red, blurRadius: 20)])),
                  ),
                ),
                Center(child: Text(r.breakdown)),
                if (r.natural == 20)
                  const Center(
                      child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Natural 20!', style: TextStyle(fontWeight: FontWeight.bold)),
                  )),
                if (r.natural == 1)
                  const Center(
                      child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Natural 1', style: TextStyle(fontWeight: FontWeight.bold)),
                  )),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (r == null) ...[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton.icon(
            icon: Icon(realDice ? Icons.calculate : Icons.casino),
            label: Text(realDice ? 'Add it up' : 'Roll'),
            onPressed: realDice ? _addUpReal : _rollApp,
          ),
        ] else
          FilledButton(
            onPressed: () {
              logRoll(r);
              Navigator.pop(context, r);
            },
            child: const Text('Done'),
          ),
      ],
    );
  }
}
