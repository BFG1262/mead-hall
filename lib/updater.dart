import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// This build's version, set by the GitHub build (e.g. "0.3.12").
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0-dev');

const _repo = 'BFG1262/mead-hall';
const installerName = 'MeadHall-Setup.exe';

class UpdateInfo {
  final String version;
  final String notes;
  final String downloadUrl;
  final int size;
  UpdateInfo(this.version, this.notes, this.downloadUrl, this.size);
}

/// Compares "0.3.12" style versions. Returns >0 when [a] is newer.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .replaceFirst(RegExp(r'^v'), '')
      .split(RegExp(r'[.+-]'))
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

class Updater {
  /// Set once a check has found something newer.
  static UpdateInfo? available;

  static bool get supported => Platform.isWindows && !appVersion.endsWith('-dev');

  /// Asks GitHub for the newest release. Returns null if this build is current
  /// or the check fails (no internet is fine: the app works offline).
  static Future<UpdateInfo?> check() async {
    if (!supported) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'));
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'MeadHall/$appVersion');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      final j = jsonDecode(body) as Map<String, dynamic>;
      final tag = (j['tag_name'] as String?) ?? '';
      if (compareVersions(tag, appVersion) <= 0) return null;
      for (final a in (j['assets'] as List? ?? [])) {
        final asset = a as Map<String, dynamic>;
        if (asset['name'] == installerName) {
          available = UpdateInfo(tag.replaceFirst('v', ''), (j['body'] as String?) ?? '',
              asset['browser_download_url'] as String, (asset['size'] as num?)?.toInt() ?? 0);
          return available;
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads the installer, starts it in silent mode and closes the app.
  /// The installer replaces the app and opens the new version.
  static Future<void> downloadAndInstall(UpdateInfo info, void Function(double progress) onProgress) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(info.downloadUrl));
      req.headers.set('User-Agent', 'MeadHall/$appVersion');
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('Download failed (${res.statusCode})');
      final total = res.contentLength > 0 ? res.contentLength : info.size;
      final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}MeadHall-Setup-${info.version}.exe');
      final sink = file.openWrite();
      var got = 0;
      await for (final chunk in res) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
      await sink.close();
      await Process.start(
        file.path,
        ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS'],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    } finally {
      client.close(force: true);
    }
  }
}
