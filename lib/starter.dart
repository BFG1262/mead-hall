import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import 'character.dart';
import 'storage.dart';

/// The starter adventure that ships with the app: four level 10 heroes and
/// "The Drowned Lantern", a short adventure written for a first-time DM.
class Starter {
  static const asset = 'assets/starter/starter.json';

  static Future<Map<String, dynamic>> _load() async =>
      jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;

  static Future<List<Character>> heroes() async =>
      [for (final h in (await _load())['heroes'] as List) Character.fromJson(h as Map<String, dynamic>)];

  /// Saves the starter heroes on this PC. Heroes already here (same id) are
  /// left alone so nobody loses their hit points or notes. Returns how many
  /// were added.
  static Future<int> addHeroes() async {
    final have = {for (final c in await Storage.loadAll()) c.id};
    var added = 0;
    for (final h in await heroes()) {
      if (have.contains(h.id)) continue;
      await Storage.save(h);
      added++;
    }
    return added;
  }

  /// Replaces the DM's campaign with the starter adventure and adds the
  /// heroes. The old campaign is copied to campaign-backup-<date>.json first.
  /// Returns the backup file's path, or null if there was nothing to back up.
  static Future<String?> loadAdventure() async {
    String? backup;
    final dir = await Storage.base();
    final current = File('${dir.path}${Platform.pathSeparator}campaign.json');
    if (await current.exists()) {
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp = '${now.year}-${two(now.month)}-${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
      backup = '${dir.path}${Platform.pathSeparator}campaign-backup-$stamp.json';
      await current.copy(backup);
    }
    final data = await _load();
    await addHeroes();
    await CampaignStorage.save(data['campaign'] as Map<String, dynamic>);
    return backup;
  }
}
