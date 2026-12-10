import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:xml/xml.dart';

import '../content.dart';
import '../storage.dart';
import 'aurora.dart';

/// An imported content pack: Aurora element files downloaded from an index
/// URL or copied from a folder. Packs live only on this PC.
class PackInfo {
  final String id;
  String name;
  String? url;
  String? folder;
  String rules;
  bool enabled;
  int files;
  String updated;
  Map<String, int> counts;

  PackInfo({
    required this.id,
    required this.name,
    this.url,
    this.folder,
    this.rules = '2014',
    this.enabled = true,
    this.files = 0,
    this.updated = '',
    Map<String, int>? counts,
  }) : counts = counts ?? {};

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'folder': folder,
        'rules': rules,
        'enabled': enabled,
        'files': files,
        'updated': updated,
        'counts': counts,
      };

  factory PackInfo.fromJson(Map<String, dynamic> j) => PackInfo(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? 'Pack',
        url: j['url'] as String?,
        folder: j['folder'] as String?,
        rules: (j['rules'] as String?) ?? '2014',
        enabled: (j['enabled'] as bool?) ?? true,
        files: (j['files'] as num?)?.toInt() ?? 0,
        updated: (j['updated'] as String?) ?? '',
        counts: (j['counts'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num).toInt())),
      );
}

class PackStore {
  static final List<PackInfo> packs = [];
  static final Map<String, PackContent> _parsed = {};

  static Future<Directory> _root() async {
    final base = await Storage.base();
    final d = Directory('${base.path}${Platform.pathSeparator}content');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<Directory> _dir(String id) async {
    final d = Directory('${(await _root()).path}${Platform.pathSeparator}$id');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<File> _manifest() async => File('${(await _root()).path}${Platform.pathSeparator}packs.json');

  static Future<void> _saveManifest() async {
    await (await _manifest()).writeAsString(const JsonEncoder.withIndent('  ').convert(packs.map((p) => p.toJson()).toList()));
  }

  /// Loads the pack list and parses every enabled pack. Call before Content.load().
  static Future<void> loadAll() async {
    packs.clear();
    _parsed.clear();
    try {
      final f = await _manifest();
      if (await f.exists()) {
        final list = jsonDecode(await f.readAsString()) as List;
        packs.addAll(list.map((e) => PackInfo.fromJson(e as Map<String, dynamic>)));
      }
    } catch (_) {}
    await Future.wait([
      for (final p in packs.where((p) => p.enabled))
        _parse(p).then((c) => _parsed[p.id] = c).catchError((Object _) => PackContent(p.name)),
    ]);
    Content.packMerger = merge;
  }

  /// Adds every enabled pack for this ruleset into a fresh SRD ruleset.
  static void merge(RuleSet set) {
    for (final p in packs.where((p) => p.enabled && p.rules == set.rules)) {
      final c = _parsed[p.id];
      if (c != null) mergePack(set, c);
    }
  }

  /// Reads a pack's files on a background thread so the app stays responsive.
  static Future<PackContent> _parse(PackInfo p) async {
    final path = (await _dir(p.id)).path;
    final name = p.name;
    return Isolate.run(() => _parseFolder(path, name));
  }

  static PackContent _parseFolder(String path, String name) {
    final elements = <AuroraElement>[];
    for (final f in Directory(path).listSync(recursive: true)) {
      if (f is File && f.path.toLowerCase().endsWith('.xml')) {
        try {
          elements.addAll(parseAuroraFile(f.readAsStringSync()));
        } catch (_) {}
      }
    }
    return AuroraConverter(elements, name).convert();
  }

  static Future<void> _refresh(PackInfo p) async {
    final c = await _parse(p);
    _parsed[p.id] = c;
    p.counts = c.counts;
    await _saveManifest();
    Content.rebuild();
  }

  static String _newId() => 'pack-${DateTime.now().millisecondsSinceEpoch}';

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);

  // ---------------------------------------------------------------- download

  static Future<String> _get(HttpClient client, String url) async {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('User-Agent', 'MeadHall');
    final res = await req.close().timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode} for $url');
    return res.transform(utf8.decoder).join();
  }

  /// Follows an Aurora .index file (and the index files it lists) and returns
  /// the pack name and every element file URL.
  static Future<(String, List<String>)> _collect(HttpClient client, String indexUrl,
      void Function(String) onStatus) async {
    final seen = <String>{};
    final files = <String>{};
    String? name;
    Future<void> visit(String url, int depth) async {
      if (depth > 6 || !seen.add(url) || seen.length > 400) return;
      onStatus('Reading ${url.split('/').last}...');
      final XmlDocument doc;
      try {
        final text = await _get(client, url);
        doc = XmlDocument.parse(text.startsWith('\uFEFF') ? text.substring(1) : text);
      } catch (_) {
        return;
      }
      name ??= doc.rootElement.getElement('info')?.getElement('name')?.innerText.trim();
      for (final f in doc.rootElement.getElement('files')?.findElements('file') ?? const <XmlElement>[]) {
        final u = f.getAttribute('url');
        if (u == null) continue;
        if (u.toLowerCase().endsWith('.index')) {
          await visit(u, depth + 1);
        } else if (u.toLowerCase().endsWith('.xml')) {
          files.add(u);
        }
      }
    }

    await visit(indexUrl, 0);
    return (name ?? indexUrl.split('/').last.replaceAll('.index', ''), files.toList());
  }

  static String _fileName(String url) {
    final u = Uri.tryParse(url);
    final path = (u?.path ?? url).replaceAll(RegExp(r'^/+'), '');
    return path.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  }

  /// Downloads a pack from an Aurora index URL. [existing] updates that pack.
  static Future<PackInfo> installFromIndex(String indexUrl,
      {PackInfo? existing, required void Function(String status, double? progress) onProgress}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final (name, urls) = await _collect(client, indexUrl, (s) => onProgress(s, null));
      if (urls.isEmpty) throw const FormatException('That index lists no element files.');
      final p = existing ?? PackInfo(id: _newId(), name: name, url: indexUrl);
      final dir = await _dir(p.id);
      var done = 0;
      final queue = List.of(urls);
      final failed = <String>[];
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final u = queue.removeLast();
          try {
            final text = await _get(client, u);
            await File('${dir.path}${Platform.pathSeparator}${_fileName(u)}').writeAsString(text);
          } catch (_) {
            failed.add(u);
          }
          done++;
          onProgress('Downloading files ($done of ${urls.length})', done / urls.length);
        }
      }

      await Future.wait([for (var i = 0; i < 6; i++) worker()]);
      onProgress('Reading the content...', null);
      p
        ..files = urls.length - failed.length
        ..updated = _today();
      if (existing == null) packs.add(p);
      await _refresh(p);
      return p;
    } finally {
      client.close(force: true);
    }
  }

  /// Copies every .xml file from a folder (and its subfolders) into a new pack.
  static Future<PackInfo> installFromFolder(String folder) async {
    final p = PackInfo(id: _newId(), name: folder.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty).last, folder: folder);
    final dir = await _dir(p.id);
    var n = 0;
    await for (final f in Directory(folder).list(recursive: true)) {
      if (f is File && f.path.toLowerCase().endsWith('.xml')) {
        final rel = f.path.substring(folder.length).replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
        await f.copy('${dir.path}${Platform.pathSeparator}$rel');
        n++;
      }
    }
    if (n == 0) throw const FormatException('No .xml element files in that folder.');
    p
      ..files = n
      ..updated = _today();
    packs.add(p);
    await _refresh(p);
    return p;
  }

  static Future<void> setEnabled(PackInfo p, bool on) async {
    p.enabled = on;
    if (on && !_parsed.containsKey(p.id)) _parsed[p.id] = await _parse(p);
    await _saveManifest();
    Content.rebuild();
  }

  static Future<void> setRules(PackInfo p, String rules) async {
    p.rules = rules;
    await _saveManifest();
    Content.rebuild();
  }

  static Future<void> rename(PackInfo p, String name) async {
    p.name = name;
    await _saveManifest();
  }

  static Future<void> remove(PackInfo p) async {
    packs.remove(p);
    _parsed.remove(p.id);
    final d = await _dir(p.id);
    if (await d.exists()) await d.delete(recursive: true);
    await _saveManifest();
    Content.rebuild();
  }
}
