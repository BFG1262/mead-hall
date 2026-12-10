import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'character.dart';

/// Saves each character as its own JSON file on this PC.
class Storage {
  /// Used by tests instead of the real app folder.
  static Directory? overrideDir;

  static Future<Directory> base() async => overrideDir ?? await getApplicationSupportDirectory();

  static Future<Directory> _dir() async {
    final base = await Storage.base();
    final dir = Directory('${base.path}${Platform.pathSeparator}characters');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<String> folderPath() async => (await _dir()).path;

  static Future<File> _file(String id) async =>
      File('${(await _dir()).path}${Platform.pathSeparator}$id.json');

  static Future<List<Character>> loadAll() async {
    final dir = await _dir();
    final result = <Character>[];
    await for (final f in dir.list()) {
      if (f is File && f.path.endsWith('.json')) {
        try {
          final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
          result.add(Character.fromJson(j));
        } catch (_) {
          // Skip files that aren't valid characters.
        }
      }
    }
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  static Future<void> save(Character c) async {
    final f = await _file(c.id);
    const encoder = JsonEncoder.withIndent('  ');
    await f.writeAsString(encoder.convert(c.toJson()));
  }

  static Future<void> delete(Character c) async {
    final f = await _file(c.id);
    if (await f.exists()) await f.delete();
  }
}

/// Summary of a saved campaign, for the Campaigns list.
class CampaignInfo {
  final String id;
  final String name;
  final int session;
  final DateTime modified;
  CampaignInfo(this.id, this.name, this.session, this.modified);
}

/// The DM's campaigns. Each is one file in the "campaigns" folder; the DM
/// screen works on the current one. (Older versions kept a single
/// campaign.json: it is moved into the folder the first time.)
class CampaignStorage {
  static String? _current;

  static Future<Directory> _dir() async {
    final base = await Storage.base();
    final d = Directory('${base.path}${Platform.pathSeparator}campaigns');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<File> _pointer() async =>
      File('${(await Storage.base()).path}${Platform.pathSeparator}current-campaign.txt');

  static String newId() => 'c${DateTime.now().millisecondsSinceEpoch}';

  static Future<File> _fileFor(String id) async =>
      File('${(await _dir()).path}${Platform.pathSeparator}$id.json');

  /// The id of the campaign the DM screen is working on (made if there is none).
  static Future<String> currentId() async {
    final cached = _current;
    if (cached != null && await (await _fileFor(cached)).exists()) return cached;
    final ptr = await _pointer();
    if (await ptr.exists()) {
      final id = (await ptr.readAsString()).trim();
      if (id.isNotEmpty && await (await _fileFor(id)).exists()) return _current = id;
    }
    // First run of this version: move the old single campaign into the folder.
    final id = newId();
    final base = await Storage.base();
    final old = File('${base.path}${Platform.pathSeparator}campaign.json');
    final f = await _fileFor(id);
    if (await old.exists()) {
      await old.copy(f.path);
      await old.rename('${base.path}${Platform.pathSeparator}campaign-moved-to-campaigns-folder.json');
    } else {
      await f.writeAsString(jsonEncode({'id': id, 'name': 'My campaign'}));
    }
    await _setCurrent(id);
    return id;
  }

  static Future<void> _setCurrent(String id) async {
    _current = id;
    await (await _pointer()).writeAsString(id);
  }

  static Future<Map<String, dynamic>> load() async {
    try {
      final id = await currentId();
      final j = jsonDecode(await (await _fileFor(id)).readAsString()) as Map<String, dynamic>;
      j['id'] = id;
      return j;
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(Map<String, dynamic> data) async {
    final id = await currentId();
    data['id'] = id;
    await (await _fileFor(id)).writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  }

  /// Every saved campaign, most recently played first.
  static Future<List<CampaignInfo>> list() async {
    await currentId();
    final out = <CampaignInfo>[];
    await for (final f in (await _dir()).list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final id = f.uri.pathSegments.last.replaceAll('.json', '');
        out.add(CampaignInfo(id, (j['name'] as String?) ?? 'Campaign', (j['session'] as num?)?.toInt() ?? 1,
            await f.lastModified()));
      } catch (_) {}
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  /// Makes a new campaign from [data] and switches to it. Returns its id.
  static Future<String> create(Map<String, dynamic> data) async {
    final id = newId();
    data['id'] = id;
    await (await _fileFor(id)).writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    await _setCurrent(id);
    return id;
  }

  static Future<void> open(String id) async {
    if (await (await _fileFor(id)).exists()) await _setCurrent(id);
  }

  static Future<Map<String, dynamic>?> read(String id) async {
    try {
      return jsonDecode(await (await _fileFor(id)).readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Deletes a campaign file. If it was the current one, another becomes current.
  static Future<void> delete(String id) async {
    final f = await _fileFor(id);
    if (await f.exists()) await f.delete();
    if (_current == id) {
      _current = null;
      final rest = await list();
      if (rest.isNotEmpty) await _setCurrent(rest.first.id);
    }
  }
}
