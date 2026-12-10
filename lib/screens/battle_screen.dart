import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../battle/battle.dart';
import '../battle/battle_view.dart';
import '../character.dart';
import '../theme.dart';
import '../widgets/game.dart';

/// The battle map on a player's device. On their turn their movement range
/// lights up and they drag their token to move.
class BattleScreen extends StatefulWidget {
  final Character character;
  final ValueNotifier<BattleView?> view;
  final ValueNotifier<Uint8List?> image;
  final void Function(String tokenId, int x, int y) onMove;
  const BattleScreen({super.key, required this.character, required this.view, required this.image, required this.onMove});

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen> {
  String tool = 'move';
  String? sentFor;

  MapToken? mine(BattleView v) {
    for (final t in v.map.tokens) {
      if (t.characterId == widget.character.id) return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'Battle map',
      body: ValueListenableBuilder<BattleView?>(
        valueListenable: widget.view,
        builder: (context, v, _) {
          if (v == null) return const Center(child: Text('The DM closed the battle map.'));
          final me = mine(v);
          final myTurn = me != null && v.activeTokenId == me.id;
          final left = me == null ? 0 : ((v.speed[me.id] ?? 30) - me.movedFt).clamp(0, 999);
          final active = v.active;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: myTurn ? RK.red : RK.redDark,
              padding: const EdgeInsets.all(10),
              child: Text(
                myTurn
                    ? 'YOUR TURN: $left ft of movement left. Drag your token to a blue square.'
                        '${v.map.approveMoves ? ' The DM accepts the move.' : ''}'
                    : active != null
                        ? '${active.name}\'s turn${v.round > 0 ? ' · round ${v.round}' : ''}'
                        : 'Waiting for the fight to start.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (me == null)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('You don\'t have a token on this map yet. The DM adds it from initiative.',
                    textAlign: TextAlign.center, style: TextStyle(color: RK.grey)),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                ChoiceChip(
                    avatar: const Icon(Icons.open_with, size: 16),
                    label: const Text('Move'),
                    selected: tool == 'move',
                    onSelected: (_) => setState(() => tool = 'move')),
                ChoiceChip(
                    avatar: const Icon(Icons.straighten, size: 16),
                    label: const Text('Measure'),
                    selected: tool == 'ruler',
                    onSelected: (_) => setState(() => tool = 'ruler')),
                if (myTurn)
                  FilledButton.icon(
                      onPressed: () => Navigator.pop(context), icon: const Icon(Icons.check), label: const Text('DONE MOVING')),
              ]),
            ),
            Expanded(
              child: ValueListenableBuilder<Uint8List?>(
                valueListenable: widget.image,
                builder: (context, img, _) => InteractiveViewer(
                  maxScale: 5,
                  panEnabled: false,
                  child: BattleMapView(
                    view: v,
                    role: 'player',
                    tool: tool,
                    myTokenId: me?.id,
                    image: img == null ? null : MemoryImage(img),
                    onMoveToken: (t, x, y) {
                      widget.onMove(t.id, x, y);
                      if (v.map.approveMoves) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Asked the DM to move you there.')));
                      }
                    },
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
