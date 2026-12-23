import 'skins.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'camera_store.dart';
import 'drive.dart';
import 'models.dart';
import 'parsers.dart';
import 'bubble.dart';
import 'layouts.dart';
import 'settings.dart';
import 'updater.dart';

// ---------------------------------------------------------------------------
// Настройки
// ---------------------------------------------------------------------------
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.ctrl,
    required this.settings,
    required this.store,
    this.upd,
  });
  final DriveController ctrl;
  final Settings settings;
  final CameraStore store;
  final UpdateService? upd;

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t.toUpperCase(),
            style: const TextStyle(
                fontSize: 12,
                letterSpacing: 1.2,
                color: Color(0xFF39FF7A),
                fontWeight: FontWeight.w700)),
      );

  Widget _sw(String title, String key, bool value, {String? sub}) =>
      SwitchListTile(
        title: Text(title),
        subtitle: sub == null ? null : Text(sub),
        value: value,
        onChanged: (v) => settings.put(key, v),
      );

  Widget _drop(String title, String key, int value, Map<int, String> opts,
          {String? sub}) =>
      ListTile(
        title: Text(title),
        subtitle: sub == null ? null : Text(sub),
        trailing: DropdownButton<int>(
          value: opts.containsKey(value) ? value : opts.keys.first,
          underline: const SizedBox.shrink(),
          items: [
            for (final e in opts.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) settings.put(key, v);
          },
        ),
      );

  Widget _slider(String title, String key, int value, int min, int max,
          int step, String suffix) =>
      ListTile(
        title: Text('$title: $value $suffix'),
        subtitle: Slider(
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: (max - min) ~/ step,
          value: value.clamp(min, max).toDouble(),
          onChanged: (v) => settings.put(key, v.round()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, store, if (upd != null) upd!]),
        builder: (context, _) => ListView(
          children: [
            _section('Отображение'),
            _drop('Праздничное оформление', 'festive', settings.festive,
                {0: 'Выкл', 1: 'Гирлянда', 2: 'Авто (1.12–14.01)'},
                sub: 'Огоньки краснеют при превышении скорости'),
            _drop('Вид экрана', 'layout', settings.layout, kLayoutNames,
                sub: 'Двойное касание экрана переключает вид'),
            _drop('Тема экрана скорости', 'skin', settings.skin, kSkinNames,
                sub: 'Классика — цифры или аналоговый циферблат'),
            _sw('Аналоговый спидометр', 'analog', settings.analog,
                sub: 'Только в теме «Классика»'),
            _sw('Ограничение вместо скорости', 'limitbig', settings.limitBig),
            SwitchListTile(
              title: const Text('Пузырь поверх навигатора'),
              subtitle: const Text('Когда сворачиваешь приложение, знак, скорость '
                  'и ближайшая камера висят поверх Waze или Google Maps. '
                  'Пузырь можно перетаскивать'),
              value: settings.bubble,
              onChanged: (v) async {
                if (v && !await BubbleBridge.ensurePermission()) return;
                settings.put('bubble', v);
              },
            ),
            _sw('Радар: север вверху', 'northup', settings.northUp,
                sub: 'Выкл — радар поворачивается по ходу движения'),
            _sw('Компас на стоянке', 'compass', settings.compass,
                sub: 'До 8 км/ч направление берётся с датчика телефона, '
                    'в движении — с GPS'),
            _sw('Мили в час', 'mph', settings.mph,
                sub: 'Скорость и ограничения в mph'),
            _drop('Цвет цифр', 'theme', settings.theme,
                {0: 'Белый', 1: 'Янтарный (ночью)', 2: 'Зелёный'}),
            _drop('HUD на лобовое стекло', 'hud', settings.hud, {
              0: 'Выкл',
              1: 'Зеркально слева-направо',
              2: 'Зеркально сверху-вниз',
            }),
            _drop('Дальность радара', 'radar', settings.radarRange,
                {1000: '1 км', 1500: '1,5 км', 3000: '3 км'}),
            _sw('Заправки на экране', 'fuelonroad', settings.fuelOnRoad,
                sub: 'Метки с ценой E10 на радаре и плашка при приближении'),
            _sw('Данные поездки', 'showtrip', settings.showTrip,
                sub: 'Пробег, максимум, средняя. Долгое нажатие сбрасывает'),
            _section('Оповещения о камерах'),
            _sw('Голос', 'voice', settings.voice),
            _sw('Сигнал', 'beep', settings.beep),
            _sw('Вибрация', 'vibration', settings.vibration),
            ListTile(
              title: const Text('Язык голоса'),
              trailing: DropdownButton<String>(
                value: settings.lang,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'ru', child: Text('Русский')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'nl', child: Text('Nederlands')),
                  DropdownMenuItem(value: 'fr', child: Text('Français')),
                ],
                onChanged: (v) {
                  if (v != null) settings.put('lang', v);
                },
              ),
            ),
            _slider('Предупреждать за', 'warns', settings.warnSeconds, 8, 25, 1,
                'с'),
            _slider('Не ближе чем', 'warn', settings.warnMeters, 200, 1000, 100,
                'м'),
            _sw('Только по ходу движения', 'dironly', settings.directionOnly,
                sub: 'Игнорировать камеры сзади, сбоку и на встречной'),
            _sw('Режим Франции', 'france', settings.franceMode,
                sub: 'Говорить «зона опасности» вместо «камера»'),
            _section('Что показывать'),
            for (final k in HazardKind.values)
              _sw(kindName(k), 'kind_${k.name}', settings.kindOn(k)),
            _section('Скорость'),
            _sw('Сигнал при сильном превышении', 'overalert', settings.overspeedAlert,
                sub: 'Повторяется каждые 12 с, пока не снизишь скорость'),
            _slider('Лёгкое превышение (цифра красная) от +', 'tol',
                settings.tolerance, 0, 15, 1, 'км/ч'),
            _slider('Сильное превышение (красный фон, сигнал) от +', 'major',
                settings.majorOver, 5, 30, 1, 'км/ч'),
            _slider('Свой порог (0 = выкл)', 'customlimit',
                settings.customLimit, 0, 200, 10, 'км/ч'),
            if (upd != null) ...[
              _section('Приложение'),
              ListTile(
                leading: const Icon(Icons.system_update),
                title: const Text('Обновление приложения'),
                subtitle: Text(upd!.available
                    ? 'Доступна новая сборка ${upd!.remoteBuild}'
                    : 'Версия ${upd!.currentVersion} (сборка ${upd!.currentBuild})'),
                trailing: upd!.available
                    ? const Icon(Icons.fiber_new, color: Colors.orangeAccent)
                    : const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => UpdatePage(upd: upd!))),
              ),
            ],
            _section('Данные'),
            ListTile(
              leading: const Icon(Icons.storage),
              title: const Text('Источники камер'),
              subtitle: Text(
                  '${store.sources.where((s) => s.enabled).length} из ${store.sources.length} включено, '
                  '${store.all.length} камер'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      SourcesPage(store: store, settings: settings))),
            ),
            _drop('Автообновление источников', 'autodays',
                settings.autoUpdateDays, {
              0: 'Никогда',
              1: 'Раз в день',
              3: 'Раз в 3 дня',
              7: 'Раз в неделю',
              30: 'Раз в месяц',
            }),
            const SizedBox(height: 12),
            Center(
              child: FilledButton.icon(
                onPressed: ctrl.testAlert,
                icon: const Icon(Icons.volume_up),
                label: const Text('Проверить оповещение'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Данные OpenStreetMap © участники OSM (ODbL). Приложение это '
                'подсказка, а не замена внимания: соблюдай ограничения. '
                'Правила для таких приложений различаются по странам: в '
                'некоторых они ограничены или запрещены, во Франции '
                'допускаются только «зоны опасности». Проверь закон страны.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Источники камер
// ---------------------------------------------------------------------------
class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key, required this.store, required this.settings});
  final CameraStore store;
  final Settings settings;

  static const _countries = [
    'NL', 'BE', 'FR', 'DE', 'LU', 'GB', 'ES', 'IT', 'CH', 'AT', 'PL', 'CZ'
  ];

  IconData _icon(SrcType t) => switch (t) {
        SrcType.osmNear => Icons.my_location,
        SrcType.osmCountry => Icons.public,
        SrcType.url => Icons.link,
        SrcType.file => Icons.insert_drive_file,
      };

  String _typeName(CamSource s) => switch (s.type) {
        SrcType.osmNear => 'рядом с тобой',
        SrcType.osmCountry => 'страна ${s.iso}',
        SrcType.url => 'ссылка',
        SrcType.file => 'файл',
      };

  String _ago(DateTime? d) {
    if (d == null) return 'не загружено';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 2) return 'только что';
    if (diff.inHours < 1) return '${diff.inMinutes} мин назад';
    if (diff.inDays < 1) return '${diff.inHours} ч назад';
    return '${diff.inDays} дн назад';
  }

  Future<void> _snack(BuildContext c, String t) async {
    if (!c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));
  }

  void _addMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14181C),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Страна из OpenStreetMap'),
              subtitle: const Text('Все камеры страны, сохраняются на телефоне'),
              onTap: () {
                Navigator.pop(sheet);
                _addCountry(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.flag),
              title: const Text('Страна из MapAtlas'),
              subtitle: const Text('Открытый набор камер по странам (CC BY 4.0)'),
              onTap: () {
                Navigator.pop(sheet);
                _addCountry(context, mapAtlas: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Ссылка на список'),
              subtitle: const Text('GeoJSON, CSV или GPX, обновляется из сети'),
              onTap: () {
                Navigator.pop(sheet);
                _addUrl(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file),
              title: const Text('Файл с телефона'),
              subtitle: const Text('GeoJSON, CSV или GPX'),
              onTap: () {
                Navigator.pop(sheet);
                _addFile(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCountry(BuildContext context, {bool mapAtlas = false}) async {
    final iso = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Страна (код ISO)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final c in _countries)
                  ActionChip(label: Text(c), onPressed: () => iso.text = c),
              ],
            ),
            TextField(
              controller: iso,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Например NL'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Загрузить')),
        ],
      ),
    );
    final code = iso.text.trim().toUpperCase();
    if (ok != true || code.length < 2) return;
    if (mapAtlas) {
      final m = mapAtlasSource(code);
      if (store.sources.any((e) => e.id == m.id)) {
        _snack(context, 'MapAtlas: $code уже есть в списке');
        return;
      }
      await store.addSource(m);
      await store.update(m);
      _snack(context, m.error == null ? '$code: ${m.count} камер' : 'Ошибка: ${m.error}');
      return;
    }
    final s = CamSource(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: 'OSM: $code',
        type: SrcType.osmCountry,
        iso: code);
    await store.addSource(s);
    _snack(context, 'Загружаю $code, это может занять до пары минут');
    await store.update(s);
    _snack(context, s.error == null ? '$code: ${s.count} камер' : 'Ошибка: ${s.error}');
  }

  /// Общие поля: название, тип точек, порядок координат.
  Future<CamSource?> _askSource(BuildContext context,
      {required SrcType type, String name = ''}) async {
    final nameC = TextEditingController(text: name);
    final urlC = TextEditingController();
    var kind = HazardKind.camera;
    var lonFirst = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: Text(type == SrcType.url ? 'Ссылка на список' : 'Файл'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameC,
                    decoration: const InputDecoration(labelText: 'Название')),
                if (type == SrcType.url)
                  TextField(
                      controller: urlC,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(labelText: 'https://…')),
                const SizedBox(height: 8),
                DropdownButton<HazardKind>(
                  isExpanded: true,
                  value: kind,
                  items: [
                    for (final k in HazardKind.values)
                      DropdownMenuItem(value: k, child: Text('Тип: ${kindName(k)}')),
                  ],
                  onChanged: (v) => setS(() => kind = v ?? kind),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('CSV без заголовка: сначала долгота'),
                  value: lonFirst,
                  onChanged: (v) => setS(() => lonFirst = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Добавить')),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    if (type == SrcType.url && !urlC.text.trim().startsWith('http')) return null;
    return CamSource(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: nameC.text.trim().isEmpty ? 'Источник' : nameC.text.trim(),
      type: type,
      url: urlC.text.trim(),
      lonFirst: lonFirst,
      defaultKind: kind,
    );
  }

  Future<void> _addUrl(BuildContext context) async {
    final s = await _askSource(context, type: SrcType.url);
    if (s == null) return;
    await store.addSource(s);
    await store.update(s);
    _snack(context, s.error == null ? '${s.name}: ${s.count} точек' : 'Ошибка: ${s.error}');
  }

  Future<void> _addFile(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    if (res == null || res.files.isEmpty || res.files.single.bytes == null) return;
    final f = res.files.single;
    if (!context.mounted) return;
    final s = await _askSource(context, type: SrcType.file, name: f.name);
    if (s == null) return;
    final err = await store.addFile(s, f.bytes!);
    _snack(context, err ?? '${s.name}: ${s.count} точек');
  }

  Future<void> _delete(BuildContext context, CamSource s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Удалить «${s.name}»?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Нет')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok == true) await store.removeSource(s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Источники камер'),
        actions: [
          IconButton(
            tooltip: 'Обновить все',
            icon: const Icon(Icons.refresh),
            onPressed: () => store.updateAll(radiusKm: settings.nearRadiusKm),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addMenu(context),
        icon: const Icon(Icons.add),
        label: const Text('Добавить'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, settings]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final s in store.sources)
              ListTile(
                leading: Icon(_icon(s.type)),
                title: Text(s.name),
                subtitle: Text(
                  '${_typeName(s)} · ${s.count} точек · ${_ago(s.updated)}'
                  '${s.error != null ? '\n⚠ ${s.error!.split('\n').first}' : ''}',
                  style: s.error != null
                      ? const TextStyle(color: Colors.orangeAccent)
                      : null,
                ),
                isThreeLine: s.error != null,
                onTap: s.error == null
                    ? null
                    : () => showDialog<void>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: Text(s.name),
                            content: SingleChildScrollView(
                                child: SelectableText(s.error!)),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(d),
                                  child: const Text('Закрыть')),
                            ],
                          ),
                        ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (store.busy.contains(s.id))
                      const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    Switch(
                        value: s.enabled,
                        onChanged: (v) => store.setEnabled(s, v)),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'update') {
                          store.update(s, radiusKm: settings.nearRadiusKm);
                        } else if (v == 'delete') {
                          _delete(context, s);
                        }
                      },
                      itemBuilder: (_) => [
                        if (s.type != SrcType.file)
                          const PopupMenuItem(value: 'update', child: Text('Обновить')),
                        if (s.type != SrcType.osmNear)
                          const PopupMenuItem(value: 'delete', child: Text('Удалить')),
                      ],
                    ),
                  ],
                ),
              ),
            const Divider(),
            ListTile(
              title: Text('Радиус загрузки рядом: ${settings.nearRadiusKm} км'),
              subtitle: Slider(
                min: 3,
                max: 20,
                divisions: 17,
                value: settings.nearRadiusKm.toDouble(),
                onChanged: (v) => settings.put('nearkm', v.round()),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Список можно взять с любого сайта: GeoJSON (точки), CSV '
                '(lat,lon,название) или GPX (wpt). Камеры из разных '
                'источников объединяются, дубли в радиусе около 40 м '
                'считаются одной камерой. «Страна из OSM» полезна перед '
                'поездкой: данные сохраняются на телефоне и работают без '
                'интернета.\n\nДанные: © участники OpenStreetMap (ODbL), город — Nominatim; погода — Open-Meteo.com (CC BY 4.0); '
                'Open-GATSO-POI; MapAtlas / MapMetrics driver reports, '
                'mapatlas.eu/camera-index (CC BY 4.0).',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
