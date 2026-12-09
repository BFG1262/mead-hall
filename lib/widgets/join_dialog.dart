import 'package:flutter/material.dart';

import '../character.dart';
import '../net/party_link.dart';
import '../theme.dart';

/// Finds DM sessions on the Wi-Fi and joins one.
Future<PartyClient?> showJoinDialog(BuildContext context, Character c) {
  return showDialog<PartyClient>(context: context, builder: (_) => _JoinDialog(character: c));
}

class _JoinDialog extends StatefulWidget {
  final Character character;
  const _JoinDialog({required this.character});

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final finder = SessionFinder();
  final addressCtrl = TextEditingController();
  String? error;
  bool busy = false;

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
    try {
      final client = await PartyClient.connect(address, port, widget.character, name: name);
      if (mounted) Navigator.pop(context, client);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn\'t reach $address:$port. Check you\'re on the same Wi-Fi as the DM, '
              'and that Windows Firewall allows Mead Hall.';
        });
      }
    }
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
