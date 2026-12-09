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

/// The DM's campaign: party, encounter and notes, saved as one file.
class CampaignStorage {
  static Future<File> _file() async {
    final dir = await Storage.base();
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}campaign.json');
  }

  static Future<Map<String, dynamic>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(Map<String, dynamic> data) async {
    final f = await _file();
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  }
}
