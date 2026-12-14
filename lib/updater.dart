import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sources.dart';

/// Обновление приложения из релиза «latest» на GitHub.
class UpdateService extends ChangeNotifier {
  UpdateService(this.prefs);
  final SharedPreferences prefs;

  static const _api =
      'https://api.github.com/repos/Murmuridis/murspeed/releases/tags/latest';
  static const releasePage =
      'https://github.com/Murmuridis/murspeed/releases/tag/latest';

  String currentVersion = '';
  int currentBuild = 0;

  int? remoteBuild;
  String? remoteVersion;
  DateTime? remoteDate;
  String? apkUrl;
  int? apkSize;

  bool checking = false;
  bool downloading = false;
  double progress = 0;
  String? error;
  DateTime? lastCheck;

  /// Автоматически скачивать новую сборку и открывать установщик (при запуске).
  bool get autoInstall => prefs.getBool('upd_auto') ?? true;
  Future<void> setAutoInstall(bool v) async {
    await prefs.setBool('upd_auto', v);
    notifyListeners();
  }

  int get _offeredBuild => prefs.getInt('upd_offered') ?? 0;

  bool get available =>
      remoteBuild != null && currentBuild > 0 && remoteBuild! > currentBuild;

  Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      currentVersion = info.version;
      currentBuild = int.tryParse(info.buildNumber) ?? 0;
    } catch (_) {}
    final t = prefs.getInt('upd_last');
    if (t != null) lastCheck = DateTime.fromMillisecondsSinceEpoch(t);
    remoteBuild = prefs.getInt('upd_build');
    notifyListeners();
    // проверяем сами не чаще раза в 6 часов
    if (lastCheck == null ||
        DateTime.now().difference(lastCheck!).inHours >= 6) {
      unawaited(_autoRun());
    }
  }

  Future<void> _autoRun() async {
    await check();
    // Android всё равно спросит подтверждение установки; предлагаем одну сборку один раз.
    if (autoInstall && available && apkUrl != null && remoteBuild! > _offeredBuild) {
      await prefs.setInt('upd_offered', remoteBuild!);
      await downloadAndInstall();
    }
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    error = null;
    notifyListeners();
    try {
      final r = await http.get(Uri.parse(_api), headers: {
        'User-Agent': kUserAgent,
        'Accept': 'application/vnd.github+json',
      }).timeout(const Duration(seconds: 20));
      if (r.statusCode == 404) {
        throw 'релиз не найден (репозиторий приватный или сборки ещё нет)';
      }
      if (r.statusCode != 200) throw 'GitHub: HTTP ${r.statusCode}';
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final body = (j['body'] ?? '').toString();
      final m = RegExp(r'build=(\d+)').firstMatch(body);
      remoteBuild = m == null ? null : int.parse(m.group(1)!);
      final v = RegExp(r'версия ([\d.]+)').firstMatch(body);
      remoteVersion = v?.group(1);
      remoteDate = DateTime.tryParse((j['published_at'] ?? '').toString());
      apkUrl = null;
      for (final a in (j['assets'] as List? ?? [])) {
        final name = (a['name'] ?? '').toString();
        if (name.endsWith('.apk')) {
          apkUrl = a['browser_download_url']?.toString();
          apkSize = (a['size'] as num?)?.toInt();
          break;
        }
      }
      lastCheck = DateTime.now();
      await prefs.setInt('upd_last', lastCheck!.millisecondsSinceEpoch);
      if (remoteBuild != null) await prefs.setInt('upd_build', remoteBuild!);
    } catch (e) {
      error = Overpass.shortNetError(e);
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  /// Скачивает APK и открывает установщик Android.
  Future<void> downloadAndInstall() async {
    if (apkUrl == null || downloading) return;
    downloading = true;
    progress = 0;
    error = null;
    notifyListeners();
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(apkUrl!))
        ..headers['User-Agent'] = kUserAgent;
      final resp = await client.send(req).timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) throw 'скачивание: HTTP ${resp.statusCode}';
      final total = resp.contentLength ?? apkSize ?? 0;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/brodyachie_update.apk');
      final sink = file.openWrite();
      var got = 0;
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          notifyListeners();
        }
      }
      await sink.close();
      final res = await OpenFilex.open(file.path,
          type: 'application/vnd.android.package-archive');
      if (res.type != ResultType.done) {
        throw 'установщик: ${res.message}';
      }
    } catch (e) {
      error = e is String ? e : Overpass.shortNetError(e);
    } finally {
      client.close();
      downloading = false;
      notifyListeners();
    }
  }
}

String _date(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
}

class UpdatePage extends StatelessWidget {
  const UpdatePage({super.key, required this.upd});
  final UpdateService upd;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Обновление'),
        actions: [
          IconButton(
            tooltip: 'Проверить',
            onPressed: upd.check,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: upd,
        builder: (context, _) {
          final mb = upd.apkSize == null
              ? ''
              : ' · ${(upd.apkSize! / 1048576).toStringAsFixed(0)} МБ';
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Установлена версия ${upd.currentVersion} (сборка ${upd.currentBuild})',
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 8),
              Text(
                upd.remoteBuild == null
                    ? 'На GitHub: нет данных'
                    : 'На GitHub: сборка ${upd.remoteBuild}'
                        '${upd.remoteVersion == null ? '' : ' (${upd.remoteVersion})'}'
                        ' от ${_date(upd.remoteDate)}$mb',
                style: const TextStyle(fontSize: 16, color: Colors.white70),
              ),
              const SizedBox(height: 4),
              Text('Последняя проверка: ${_date(upd.lastCheck)}',
                  style: const TextStyle(fontSize: 13, color: Colors.white54)),
              const SizedBox(height: 24),
              if (upd.checking) const LinearProgressIndicator(),
              if (!upd.checking && upd.available && !upd.downloading)
                FilledButton.icon(
                  onPressed: upd.downloadAndInstall,
                  icon: const Icon(Icons.system_update),
                  label: const Text('Скачать и установить'),
                ),
              if (!upd.checking && !upd.available && upd.remoteBuild != null)
                const Row(children: [
                  Icon(Icons.check_circle, color: Color(0xFF4CAF50)),
                  SizedBox(width: 10),
                  Text('Установлена последняя версия',
                      style: TextStyle(fontSize: 16)),
                ]),
              if (upd.downloading) ...[
                Text('Скачиваю… ${(upd.progress * 100).round()}%'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: upd.progress),
              ],
              if (upd.error != null) ...[
                const SizedBox(height: 16),
                Text('⚠ ${upd.error}',
                    style: const TextStyle(color: Colors.orangeAccent)),
              ],
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Обновлять автоматически'),
                subtitle: const Text(
                    'При запуске приложение проверяет новую сборку, скачивает её и открывает установщик Android — останется нажать «Установить».'),
                value: upd.autoInstall,
                onChanged: upd.setAutoInstall,
              ),
              const SizedBox(height: 16),
              const Text(
                'При первой установке Android спросит разрешение '
                '«Установка из этого источника» — включи его для приложения. '
                'Данные и настройки при обновлении сохраняются.',
                style: TextStyle(fontSize: 13, color: Colors.white54, height: 1.4),
              ),
            ],
          );
        },
      ),
    );
  }
}
