import 'dart:convert';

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

  /// Adds the starter adventure as a new campaign (and opens it), plus the heroes.
  /// Other campaigns are not touched.
  static Future<void> loadAdventure() async {
    final data = await _load();
    await addHeroes();
    await CampaignStorage.create(Map<String, dynamic>.from(data['campaign'] as Map));
  }
}
