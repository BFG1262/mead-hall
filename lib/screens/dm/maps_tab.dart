import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../battle/battle.dart';
import '../../net/party_link.dart';
import '../../storage.dart';
import '../../theme.dart';
import '../map_view.dart';
import 'campaign.dart';

/// File the player-view window watches.
Future<File> playerViewFile() async =>
    File('${(await Storage.base()).path}${Platform.pathSeparator}player-view.json');

/// What the TV window is showing: 'map' (a picture) or 'battle'.
String playerWindowMode = 'map';
Process? _viewer;
bool get playerWindowOpen => _viewer != null;

/// Updates what the player-view window shows.
Future<void> writePlayerView({MapItem? map, String? text, bool close = false, BattleView? battle, String? battleImage}) async {
  playerWindowMode = battle != null ? 'battle' : 'map';
  final f = await playerViewFile();
  await f.writeAsString(jsonEncode({
    'path': map?.path,
    'fog': map?.fog ?? true,
    'reveals': map?.reveals ?? const [],
    'text': text,
    'close': close,
    if (battle != null) 'battle': battle.toJson(),
    if (battle != null) 'battleImage': battleImage,
  }));
  if (close) _viewer = null;
}

/// Opens the players' window (for the TV or projector) if it isn't open yet.
Future<void> openPlayerWindow(BuildContext context) async {
  if (_viewer != null) return;
  try {
    _viewer = await Process.start(Platform.resolvedExecutable, ['--player-view', (await playerViewFile()).path],
        mode: ProcessStartMode.detached);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The player view opened in its own window. Drag it to the TV or projector and maximise it '
              '(Windows key + Shift + arrow moves it between screens).')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t open the player view: $e')));
    }
  }
}

/// Maps and pictures for the players, with fog of war.
class MapsTab extends StatefulWidget {
  final Campaign camp;
  final void Function(VoidCallback) update;
  const MapsTab({super.key, required this.camp, required this.update});

  @override
  State<MapsTab> createState() => _MapsTabState();
}

class _MapsTabState extends State<MapsTab> {
  String? selectedId;

  /// The map the second screen and players are seeing.
  static String? showingId;

  Campaign get camp => widget.camp;

  MapItem? get selected {
    for (final m in camp.maps) {
      if (m.id == selectedId) return m;
    }
    return camp.maps.isEmpty ? null : camp.maps.first;
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _add() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Pick a map or picture',
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
      allowMultiple: true,
    );
    if (res == null) return;
    final dir = Directory('${(await Storage.base()).path}${Platform.pathSeparator}maps');
    if (!await dir.exists()) await dir.create(recursive: true);
    for (final f in res.files) {
      if (f.path == null) continue;
      final name = f.name.replaceAll(RegExp(r'\.[A-Za-z]+$'), '');
      final target = '${dir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}-${f.name}';
      await File(f.path!).copy(target);
      final m = MapItem(name: name, path: target);
      widget.update(() => camp.maps.add(m));
      selectedId = m.id;
    }
  }

  /// Pushes the current state to the second screen and connected players.
  Future<void> _sync(MapItem m, {bool sendImage = false}) async {
    if (showingId != m.id) return;
    await writePlayerView(map: m);
    final host = PartyHost.current;
    if (host == null) return;
    if (sendImage) {
      final bytes = await File(m.path).readAsBytes();
      host.sendToAll({'type': 'map', 'id': m.id, 'name': m.name, 'fog': m.fog, 'reveals': m.reveals, 'image': base64Encode(bytes)});
    } else {
      host.sendToAll({'type': 'mapReveal', 'id': m.id, 'fog': m.fog, 'reveals': m.reveals});
    }
  }

  Future<void> _show(MapItem m) async {
    showingId = m.id;
    setState(() {});
    await writePlayerView(map: m);
    if (mounted) await openPlayerWindow(context);
    if (PartyHost.current != null) {
      final size = await File(m.path).length();
      if (size > 20 * 1024 * 1024) {
        _snack('That picture is over 20 MB, so it wasn\'t sent to players over the Wi-Fi.');
      } else {
        await _sync(m, sendImage: true);
        _snack('Sent ${m.name} to the players\' screens.');
      }
    }
  }

  Future<void> _hide() async {
    showingId = null;
    setState(() {});
    await writePlayerView(text: '');
    PartyHost.current?.sendToAll({'type': 'mapHide'});
  }

  Future<void> _closeViewer() async {
    await writePlayerView(close: true);
    showingId = null;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final m = selected;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 260,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_photo_alternate), label: const Text('ADD A MAP OR PICTURE')),
          const SizedBox(height: 8),
          if (camp.maps.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Add a battle map, a dungeon map or a picture of a character or place. Show it on a second '
                  'screen or TV, or send it to the players\' devices, and reveal it bit by bit.',
                  style: TextStyle(color: RK.grey)),
            ),
          for (final x in camp.maps)
            ListTile(
              selected: x.id == m?.id,
              selectedTileColor: RK.redDark,
              leading: Icon(showingId == x.id ? Icons.cast_connected : Icons.map),
              title: Text(x.name),
              subtitle: Text(showingId == x.id ? 'Showing to players' : (x.fog ? '${x.reveals.length} areas revealed' : 'No fog')),
              onTap: () => setState(() => selectedId = x.id),
            ),
        ]),
      ),
      const VerticalDivider(width: 1),
      Expanded(
        child: m == null
            ? const Center(child: Text('No maps yet.', style: TextStyle(color: RK.grey)))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (showingId == m.id)
                      OutlinedButton.icon(onPressed: _hide, icon: const Icon(Icons.cancel_presentation), label: const Text('STOP SHOWING'))
                    else
                      FilledButton.icon(onPressed: () => _show(m), icon: const Icon(Icons.cast), label: const Text('SHOW TO PLAYERS')),
                    FilterChip(
                      label: const Text('Fog of war'),
                      selected: m.fog,
                      onSelected: (v) {
                        widget.update(() => m.fog = v);
                        _sync(m);
                      },
                    ),
                    TextButton.icon(
                      onPressed: m.reveals.isEmpty
                          ? null
                          : () {
                              widget.update(() => m.reveals.removeLast());
                              _sync(m);
                            },
                      icon: const Icon(Icons.undo),
                      label: const Text('UNDO REVEAL'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        widget.update(() => m.reveals.clear());
                        _sync(m);
                      },
                      icon: const Icon(Icons.blur_on),
                      label: const Text('RESET FOG'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        widget.update(() => m.reveals = [
                              [0, 0, 1, 1]
                            ]);
                        _sync(m);
                      },
                      icon: const Icon(Icons.visibility),
                      label: const Text('REVEAL ALL'),
                    ),
                    if (playerWindowOpen)
                      TextButton.icon(onPressed: _closeViewer, icon: const Icon(Icons.close), label: const Text('CLOSE PLAYER WINDOW')),
                    TextButton.icon(
                      onPressed: () {
                        if (showingId == m.id) _hide();
                        widget.update(() => camp.maps.remove(m));
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('DELETE'),
                    ),
                  ]),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Drag on the map to reveal an area. You see the fog as a shadow; players see black.',
                      style: TextStyle(color: RK.grey, fontSize: 12)),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(border: Border.all(color: RK.red)),
                      child: FoggedMap(
                        image: FileImage(File(m.path)),
                        reveals: m.reveals,
                        fog: m.fog,
                        fogOpacity: 0.6,
                        onReveal: (r) {
                          widget.update(() => m.reveals.add(r));
                          _sync(m);
                        },
                      ),
                    ),
                  ),
                ),
              ]),
      ),
    ]);
  }
}
