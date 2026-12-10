import 'package:flutter/material.dart';

import '../character.dart';
import '../net/party_link.dart';
import '../rules.dart';
import '../storage.dart';
import '../theme.dart';

class JoinResult {
  final PartyClient client;
  final Character character;
  JoinResult(this.client, this.character);
}

/// Finds DM sessions on the Wi-Fi and joins one. With no [c], the player
/// picks a hero after connecting: one of their own or one of the DM's.
Future<JoinResult?> showJoinDialog(BuildContext context, [Character? c]) {
  return showDialog<JoinResult>(context: context, builder: (_) => _JoinDialog(character: c));
}

class _JoinDialog extends StatefulWidget {
  final Character? character;
  const _JoinDialog({this.character});

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final finder = SessionFinder();
  final addressCtrl = TextEditingController();
  String? error;
  bool busy = false;

  /// Connected, choosing a hero.
  PartyClient? open;
  List<Character> dmHeroes = [];
  List<Character> mine = [];

  @override
  void initState() {
    super.initState();
    finder.start().then((_) {
      if (mounted && finder.error != null) {
        setState(() => error = 'Couldn\'t listen for games on this network. Type the DM\'s address instead.');
      }
    });
  }

  @override
  void dispose() {
    finder.stop();
    addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _join(String address, int port, String name) async {
    setState(() {
      busy = true;
      error = null;
    });
    final PartyClient client;
    try {
      client = await PartyClient.open(address, port, name: name);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn\'t reach $address:$port. Check you\'re on the same Wi-Fi as the DM, '
              'and that Windows Firewall allows Mead Hall.';
        });
      }
      return;
    }
    final c = widget.character;
    if (c != null) {
      await _joinAs(client, c);
      return;
    }
    final heroes = await client.lobby();
    final local = await Storage.loadAll();
    if (!mounted) {
      await client.leave();
      return;
    }
    setState(() {
      busy = false;
      open = client;
      dmHeroes = heroes;
      mine = local;
    });
  }

  Future<void> _joinAs(PartyClient client, Character c, {bool fromDm = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    // A hero from the DM is saved on this PC, replacing any older copy of it.
    if (fromDm) await Storage.save(c);
    final ok = await client.joinAs(c);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, JoinResult(client, c));
    } else {
      setState(() {
        busy = false;
        error = 'Someone else is already playing ${c.name}. Pick another hero.';
      });
      if (open == null) await client.leave();
    }
  }

  @override
  void deactivate() {
    // Closed without picking a hero: hang up.
    final o = open;
    if (o != null && PartyClient.current.value != o) o.leave();
    super.deactivate();
  }

  Widget _heroTile(Character h, {required bool fromDm}) {
    final s = Sheet(h);
    return Card(
      child: ListTile(
        leading: Icon(fromDm ? Icons.castle : Icons.person, color: RK.red),
        title: Text(h.name.isEmpty ? '(no name)' : h.name),
        subtitle: Text('Level ${h.level} ${s.speciesName} ${s.classLabel}'),
        trailing: FilledButton(
          onPressed: busy ? null : () => _joinAs(open!, h, fromDm: fromDm),
          child: const Text('PLAY'),
        ),
      ),
    );
  }

  Widget _picker() {
    final dmIds = {for (final h in dmHeroes) h.id};
    final own = mine.where((h) => !dmIds.contains(h.id)).toList();
    return SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connected to ${open!.sessionName}. Who are you playing?', style: const TextStyle(color: RK.grey)),
          const SizedBox(height: 12),
          if (dmHeroes.isNotEmpty) ...[
            const Text('THE DM\'S HEROES', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 6),
            for (final h in dmHeroes) _heroTile(h, fromDm: true),
            const SizedBox(height: 12),
          ],
          if (own.isNotEmpty) ...[
            const Text('YOUR HEROES ON THIS PC', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: 6),
            for (final h in own) _heroTile(h, fromDm: false),
          ],
          if (dmHeroes.isEmpty && own.isEmpty)
            const Text('There are no heroes to pick. Make one on the Characters screen first, or ask the DM to tick '
                'their heroes on the PARTY tab.'),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(error!, style: const TextStyle(color: Color(0xFFFF8A8A))),
          ],
        ]),
      ),
    );
  }

  void _joinTyped() {
    final text = addressCtrl.text.trim();
    if (text.isEmpty) return;
    final parts = text.split(':');
    final port = parts.length > 1 ? int.tryParse(parts[1]) ?? hostPort : hostPort;
    _join(parts[0], port, parts[0]);
  }

  @override
  Widget build(BuildContext context) {
    if (open != null) {
      return AlertDialog(
        title: const Text('PICK YOUR HERO'),
        content: _picker(),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL'))],
      );
    }
    return AlertDialog(
      title: const Text('JOIN A GAME'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Games hosted by a DM on this Wi-Fi show up here.', style: TextStyle(color: RK.grey)),
            const SizedBox(height: 12),
            ValueListenableBuilder<List<FoundSession>>(
              valueListenable: finder.found,
              builder: (context, list, _) {
                if (list.isEmpty) {
                  return const Row(children: [
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 12),
                    Text('Looking for games...'),
                  ]);
                }
                return Column(children: [
                  for (final s in list)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.castle, color: RK.red),
                        title: Text(s.name),
                        subtitle: Text('${s.address}:${s.port}'),
                        trailing: FilledButton(
                          onPressed: busy ? null : () => _join(s.address, s.port, s.name),
                          child: const Text('JOIN'),
                        ),
                      ),
                    ),
                ]);
              },
            ),
            const SizedBox(height: 16),
            const Text('Or type the address shown on the DM\'s screen:'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(hintText: '192.168.1.20:47474', isDense: true),
                  onSubmitted: (_) => _joinTyped(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: busy ? null : _joinTyped, child: const Text('CONNECT')),
            ]),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Color(0xFFFF8A8A))),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL'))],
    );
  }
}
