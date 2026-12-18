import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'fuel_api.dart';
import 'fuel_nav.dart';
import 'fuel_state.dart';
import 'updater.dart';

const kFuelGreen = Color(0xFF0F3D2E);
const kFuelAmber = Color(0xFFF2A900);
const kFuelGood = Color(0xFF128A4A);
const kFuelMid = Color(0xFFC98A00);
const kFuelBad = Color(0xFFC2412D);
const kFuelApprox = Color(0xFF6B5BD6);

/// Цена для показа: точная — числом, неточная (NL, BE) — только € / €€ / €€€ по оценке.
String priceLabel(FuelState st, Station s, [int Function(double?)? fn]) {
  if (s.price == null) return '—';
  if (s.exact) return fmtPrice(s.price);
  final t = st.tierOf(s, fn);
  return t < 0 ? '≈' : '€' * (t + 1);
}

String bandWord(int t) => const ['норма', 'средне', 'дорого'][t.clamp(0, 2)];

Color tierColor(BuildContext context, int t) {
  final night = Theme.of(context).brightness == Brightness.dark;
  return switch (t) {
    0 => night ? const Color(0xFF2FD37A) : const Color(0xFF1F9D55),
    1 => night ? const Color(0xFFE7B53B) : const Color(0xFFC98A00),
    2 => night ? const Color(0xFFEF5B5B) : const Color(0xFFD64545),
    _ => Theme.of(context).hintColor,
  };
}

// ---------------- общие элементы ----------------

class ControlsBar extends StatelessWidget {
  const ControlsBar({super.key, required this.st});
  final FuelState st;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in FuelState.radii)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$r км'),
                      selected: st.radius == r,
                      onSelected: (_) => st.setRadius(r),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ApproxBadge extends StatelessWidget {
  const ApproxBadge({super.key, this.text = '≈'});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: kFuelApprox.withAlpha(36),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text,
            style: const TextStyle(
                color: kFuelApprox, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

class StationTile extends StatelessWidget {
  const StationTile({super.key, required this.st, required this.s});
  final FuelState st;
  final Station s;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    final sub = [
      s.addr,
      if (s.price != null) kFuelNames[s.fuel] ?? '',
      if (s.upd != null) ago(s.upd),
    ].where((x) => x.isNotEmpty).join(' · ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showStationSheet(context, st, s),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 74,
                child: Text(priceLabel(st, s),
                    style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: tierColor(context, st.tierOf(s)))),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      if (!s.exact && s.price != null) ...[
                        const SizedBox(width: 6),
                        const ApproxBadge(),
                      ],
                      if (s.open == false) ...[
                        const SizedBox(width: 6),
                        const Text('закрыто',
                            style: TextStyle(color: kFuelBad, fontSize: 12)),
                      ],
                    ]),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: hint, fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(s.flag, style: const TextStyle(fontSize: 18)),
                  Text(fmtKm(s.dist),
                      style: TextStyle(color: hint, fontSize: 13)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Страницы ANWB открываем во вкладке браузера внутри приложения (Custom Tabs):
/// так ссылка не перехватывается приложением ANWB и карта открывается ровно в указанной точке.
Future<void> openCheckLink(String url) async {
  final u = Uri.parse(url);
  if (u.host.endsWith('anwb.nl')) {
    try {
      if (await launchUrl(u, mode: LaunchMode.inAppBrowserView)) return;
    } catch (_) {}
  }
  await launchUrl(u, mode: LaunchMode.externalApplication);
}

Future<void> showStationSheet(BuildContext context, FuelState st, Station s) {
  final hint = Theme.of(context).hintColor;
  final checkUrl = switch (s.c) {
    'NL' || 'BE' =>
      'https://www.anwb.nl/verkeer/routeplanner?types=FUEL_STATION&latitude=${s.lat.toStringAsFixed(6)}&longitude=${s.lng.toStringAsFixed(6)}&zoom=16&expoints=rp_map',
    'DE' => 'https://www.clever-tanken.de/',
    _ => 'https://www.prix-carburants.gouv.fr/',
  };
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${s.flag} ${s.name}',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('${s.addr} · ${fmtKm(s.dist)}',
                style: TextStyle(color: hint)),
            const SizedBox(height: 8),
            if (s.exact || s.price == null)
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: fmtPrice(s.price),
                    style: const TextStyle(
                        fontSize: 36, fontWeight: FontWeight.w800)),
                const TextSpan(text: ' €/л', style: TextStyle(fontSize: 16)),
              ]))
            else
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: priceLabel(st, s),
                    style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: tierColor(context, st.tierOf(s)))),
                TextSpan(
                    text: st.tierOf(s) < 0 ? '' : '  ${bandWord(st.tierOf(s))}',
                    style: const TextStyle(fontSize: 18)),
              ])),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (s.price != null) Text(kFuelNames[s.fuel] ?? ''),
                if (s.exact)
                  const Text('официальная цена',
                      style:
                          TextStyle(color: kFuelGood, fontWeight: FontWeight.w700))
                else if (s.price != null)
                  const ApproxBadge(
                      text:
                          'точной цены нет: оценка по средней по стране и данным ANWB')
                else
                  const ApproxBadge(text: 'цены нет'),
                if (s.upd != null) Text(ago(s.upd), style: TextStyle(color: hint)),
                if (s.open == false)
                  const Text('сейчас закрыто', style: TextStyle(color: kFuelBad)),
              ],
            ),
            const SizedBox(height: 4),
            Row(children: [
              Text('Источник: ${kSourceNames[s.src] ?? s.src}',
                  style: TextStyle(color: hint, fontSize: 13)),
            ]),
            if (!s.exact)
              Wrap(spacing: 4, children: [
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Проверить цену:', style: TextStyle(fontSize: 13)),
                ),
                for (final l in [
                  (s.c == 'NL' || s.c == 'BE' ? 'карта ANWB' : 'сайт', checkUrl),
                  if (s.c == 'BE') ('Petromap', 'https://petromap.eu/country/be'),
                  if (s.c == 'BE') ('FuelRadar', 'https://fuelradar.be/'),
                  ('цена в Google Maps',
                      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([s.name, s.addr].where((e) => e.isNotEmpty).join(', '))}'),
                ])
                  TextButton(
                    style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6)),
                    onPressed: () => openCheckLink(l.$2),
                    child: Text(l.$1),
                  ),
              ]),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF33CCFF),
                foregroundColor: const Color(0xFF062B38),
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Nav.waze(context, s);
              },
              icon: const Icon(Icons.directions_car),
              label: const Text('Ехать через Waze',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1A73E8),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Nav.google(context, s);
              },
              icon: const Icon(Icons.navigation),
              label: const Text('Ехать через Google Maps',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Nav.other(context, s);
                  },
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Навигатор', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: '${s.name}, ${s.addr}'));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Адрес скопирован')));
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Адрес', maxLines: 1),
                ),
              ),
            ]),
          ],
        ),
      ),
    ),
  );
}

Future<void> showPlacePicker(BuildContext context, FuelState st) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _PlacePicker(st: st),
    ),
  );
}

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({required this.st});
  final FuelState st;
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  Timer? _t;
  List<Place> _res = [];
  bool _busy = false;
  String? _err;

  void _search(String q) {
    _t?.cancel();
    if (q.trim().length < 2) {
      setState(() => _res = []);
      return;
    }
    _t = Timer(const Duration(milliseconds: 450), () async {
      setState(() => _busy = true);
      try {
        final r = await Api.geocode(q.trim());
        if (mounted) {
          setState(() {
            _res = r;
            _err = null;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _err = 'Поиск недоступен');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Где искать',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: () {
                Navigator.pop(context);
                widget.st.setPlace(null);
              },
              icon: const Icon(Icons.my_location),
              label: const Text('Моё местоположение'),
            ),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Город или адрес: Veghel, Reims, Aachen…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : null,
                border: const OutlineInputBorder(),
              ),
              onChanged: _search,
            ),
            if (_err != null)
              Padding(
                  padding: const EdgeInsets.all(12), child: Text(_err!)),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in _res)
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(p.name,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () {
                        Navigator.pop(context);
                        widget.st.setPlace(Place(p.lat, p.lng, p.shortName));
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _stateBody(BuildContext context, FuelState st, Widget Function() ok) {
  if (st.loading && st.data == null) {
    return const Center(child: CircularProgressIndicator());
  }
  if (st.error != null && st.data == null) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 8),
          Text('Не удалось загрузить цены\n${st.error}',
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: st.load, child: const Text('Повторить')),
        ]),
      ),
    );
  }
  return ok();
}

// ---------------- Лучшая цена ----------------

class BestPage extends StatelessWidget {
  const BestPage({super.key, required this.st});
  final FuelState st;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: st.load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ControlsBar(st: st),
          if (st.loading && st.data != null) const LinearProgressIndicator(),
          _stateBody(context, st, () => _content(context)),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final p = st.priced;
    final exact = p.where((s) => s.exact).toList();
    final top = exact.isNotEmpty ? exact.first : (p.isNotEmpty ? p.first : null);
    final hint = Theme.of(context).hintColor;
    final children = <Widget>[];

    if (top != null) {
      final prices = p.map((s) => s.price!).toList()..sort();
      final med = prices[prices.length ~/ 2];
      final save = top.exact ? (med - top.price!) * 50 : 0.0;
      final night = Theme.of(context).brightness == Brightness.dark;
      children.add(Card(
        margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
        color: night ? const Color(0xFF0F2A30) : const Color(0xFF1F9D55),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('Дешевле всего в радиусе ${st.radius} км',
                      style: const TextStyle(color: Colors.white70)),
                  if (!top.exact) ...[
                    const SizedBox(width: 6),
                    const ApproxBadge(text: 'точной цены нет'),
                  ],
                ]),
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text: top.exact
                          ? fmtPrice(top.price)
                          : '${bandWord(st.tierOf(top))} ${priceLabel(st, top)}',
                      style: TextStyle(
                          fontSize: top.exact ? 46 : 34,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  if (top.exact)
                    const TextSpan(
                        text: ' €/л',
                        style: TextStyle(fontSize: 18, color: Colors.white70)),
                ])),
                Text('${top.flag} ${top.name}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                Text(
                    [
                      top.addr,
                      fmtKm(top.dist),
                      kFuelNames[top.fuel] ?? '',
                      if (top.upd != null) ago(top.upd),
                    ].where((x) => x.isNotEmpty).join(' · '),
                    style: const TextStyle(color: Colors.white70)),
                if (save >= 0.5)
                  Text(
                      'На 50 л экономия ≈ ${save.toStringAsFixed(2).replaceAll('.', ',')} € против средней цены рядом',
                      style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: night ? const Color(0xFF22D3EE) : Colors.white,
                    foregroundColor: night ? const Color(0xFF04222A) : const Color(0xFF14663A),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => st.nav == 'ask'
                      ? showStationSheet(context, st, top)
                      : Nav.byPref(context, top, st.nav),
                  child: const Text('Поехать сюда →',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ));
      final ax = p.where((s) => !s.exact).toList();
      if (exact.isNotEmpty &&
          ax.isNotEmpty &&
          ax.first.price! < top.price! - 0.005) {
        final a = ax.first;
        children.add(Card(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: ListTile(
            leading: const ApproxBadge(),
            title: Text(
                'Возможно дешевле: ${a.flag} ${a.name}, ${fmtKm(a.dist)} — оценка «${bandWord(st.tierOf(a))}»'),
            subtitle: const Text(
                'Точной цены нет, только оценка по данным ANWB. Проверьте на месте.'),
            onTap: () => showStationSheet(context, st, a),
          ),
        ));
      }
    } else {
      children.add(Padding(
        padding: const EdgeInsets.all(28),
        child: Text(
            'В радиусе ${st.radius} км нет заправок с ценой.\nУвеличьте радиус или выберите другое место.',
            textAlign: TextAlign.center,
            style: TextStyle(color: hint)),
      ));
    }

    for (final c in ['NL', 'BE', 'DE', 'FR']) {
      final inC = p.where((s) => s.c == c).toList();
      final best = inC.isEmpty ? null : inC.first;
      final any = st.stations.any((s) => s.c == c);
      final inRange = st.data?.countries.contains(c) ?? false;
      final sub = best != null
          ? '${best.name} · ${fmtKm(best.dist)}${best.exact ? '' : ' · ≈'}'
          : any
              ? 'Заправки есть, цен нет'
              : inRange
                  ? 'В радиусе нет заправок'
                  : 'Вне радиуса';
      final ref = _refRow(context, c);
      children.add(Card(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: best == null ? null : () => showStationSheet(context, st, best),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Row(children: [
                Text(kFlags[c]!, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kCountryNames[c]!,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: hint, fontSize: 13)),
                      ]),
                ),
                Text(best == null ? '—' : priceLabel(st, best),
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: tierColor(context, best == null ? -1 : st.tierOf(best)))),
              ]),
              if (ref != null) ...[const Divider(height: 18), ref],
            ]),
          ),
        ),
      ));
    }
    children.add(Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Text(
          'Франция и Германия — официальные цены. Нидерланды и Бельгия — точных цен нет, показываем оценку цветом: € норма, €€ средне, €€€ дорого (цены ANWB сопоставлены со средней по стране и уровнем ANWB).',
          style: TextStyle(color: hint, fontSize: 12.5)),
    ));
    return Column(children: children);
  }

  Widget? _refRow(BuildContext context, String c) {
    final hint = Theme.of(context).hintColor;
    final r = st.refs?.byCountry[c];
    String dm(String? d) =>
        d == null || d.length < 10 ? '' : ' ${d.substring(8, 10)}.${d.substring(5, 7)}';
    Widget row(String l, double? p, {VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Row(children: [
            Expanded(
                child: Text(l, style: TextStyle(color: hint, fontSize: 13))),
            if (p != null)
              Text(fmtPrice(p),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        );
    if (c == 'DE') {
      return row('Цены в Германии меняются много раз в день', null);
    }
    if (r == null) return null;
    if (c == 'NL' && r.types != null && r.types!['unmanned'] != null) {
      final t = r.types!;
      final mo = (t['month'] ?? '').toString();
      final mm = mo.length >= 7 ? ' ${mo.substring(5, 7)}.${mo.substring(0, 4)}' : '';
      double? v(String k) => (t[k] as num?)?.toDouble();
      return row(
          'Средняя за месяц$mm (CBS): автомат ${fmtPrice(v('unmanned'))} · обычная ${fmtPrice(v('manned'))} · автобан ${fmtPrice(v('highway'))}',
          null);
    }
    if (c == 'NL' && r.price != null) {
      return row('Средняя по стране (CBS${dm(r.date)})', r.price);
    }
    if (c == 'BE' && r.price != null) {
      return row('Максимальная цена по закону${dm(r.date)}', r.price);
    }
    if (c == 'FR' && r.cheapest.isNotEmpty) {
      final s = r.cheapest.first;
      return row('Дешевле всего во Франции: ${s.name}', s.price,
          onTap: () => showStationSheet(context, st, s));
    }
    return null;
  }
}

// ---------------- Рядом ----------------

class NearPage extends StatelessWidget {
  const NearPage({super.key, required this.st});
  final FuelState st;

  @override
  Widget build(BuildContext context) {
    final list = st.sorted;
    return RefreshIndicator(
      onRefresh: st.load,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: list.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(children: [
              ControlsBar(st: st),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 14, 4),
                child: Row(children: [
                  Expanded(
                      child: Text('${list.length} заправок · ${st.radius} км',
                          style: TextStyle(color: Theme.of(context).hintColor))),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                        visualDensity: VisualDensity.compact),
                    segments: const [
                      ButtonSegment(value: false, label: Text('дешевле')),
                      ButtonSegment(value: true, label: Text('ближе')),
                    ],
                    selected: {st.sortByDist},
                    onSelectionChanged: (s) => st.setSort(s.first),
                  ),
                ]),
              ),
              if (st.loading && st.data != null)
                const LinearProgressIndicator(),
            ]);
          }
          if (i == 1) {
            if (st.data == null || st.error != null && list.isEmpty) {
              return SizedBox(
                  height: 300, child: _stateBody(context, st, () => const SizedBox()));
            }
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Text('Ничего не найдено в радиусе ${st.radius} км',
                    textAlign: TextAlign.center),
              );
            }
            return const SizedBox.shrink();
          }
          return StationTile(st: st, s: list[i - 2]);
        },
      ),
    );
  }
}

// ---------------- Карта ----------------

class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.st});
  final FuelState st;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final _ctl = MapController();
  Timer? _debounce;
  double? _cLat, _cLng;
  LatLng? _me; // моё реальное положение (живое)
  double _acc = 0;
  StreamSubscription<Position>? _posSub;

  FuelState get st => widget.st;

  @override
  void initState() {
    super.initState();
    _startLocation();
  }

  Future<void> _startLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() {
          _me = LatLng(last.latitude, last.longitude);
          _acc = last.accuracy;
        });
      }
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
      ).listen((p) {
        if (!mounted) return;
        setState(() {
          _me = LatLng(p.latitude, p.longitude);
          _acc = p.accuracy;
        });
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _goMe() async {
    var m = _me;
    if (m == null) {
      try {
        final p = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)));
        m = LatLng(p.latitude, p.longitude);
        if (mounted) setState(() => _me = m);
      } catch (_) {}
    }
    if (m == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось определить место. Включите геолокацию и разрешите доступ.')));
      }
      return;
    }
    try {
      _ctl.move(m, math.max(_ctl.camera.zoom, 15));
    } catch (_) {}
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  double _zoomFor(int radiusKm) => 14 - math.log(radiusKm / 2.5) / math.ln2;

  @override
  void didUpdateWidget(MapPage old) {
    super.didUpdateWidget(old);
    _followCenter();
  }

  /// Карта едет к новому месту только когда пользователь выбрал его сам
  /// (кнопка «Рядом со мной», выбор места, смена радиуса), а не при прокрутке.
  void _followCenter() {
    final c = st.center;
    if (c == null || (c.lat == _cLat && c.lng == _cLng)) return;
    final first = _cLat == null;
    _cLat = c.lat;
    _cLng = c.lng;
    if (first) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _ctl.move(LatLng(c.lat, c.lng), _zoomFor(st.radius));
      } catch (_) {}
    });
  }

  void _onMoved(MapCamera cam, bool byGesture) {
    if (!byGesture) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      final c = cam.center;
      final ne = cam.visibleBounds.northEast;
      final km = const Distance().as(LengthUnit.Kilometer, c, ne);
      final r = (km * 0.9).ceil().clamp(3, 25);
      st.loadArea(c.latitude, c.longitude, r);
      st.loadParking(c.latitude, c.longitude, r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = st.center ?? kDefaultPlace;
    if (_cLat == null) {
      _cLat = c.lat;
      _cLng = c.lng;
    }
    final center = LatLng(c.lat, c.lng);
    final all = st.mapStations;
    final tfn = st.tierFor(all.where((s) => s.price != null).toList());
    int tierOfS(Station s) => st.tierOf(s, tfn);
    final counts = [0, 0, 0];
    for (final s in all) {
      if (s.price == null) continue;
      final t = tierOfS(s);
      if (t >= 0 && t < 3) counts[t]++;
    }
    final sel = st.mapTier;
    final list = all
        .where((s) => sel == null || (s.price != null && tierOfS(s) == sel))
        .toList()
        .reversed
        .toList(); // дешёвые рисуются сверху
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget legend(String label, Color color, int idx) {
      final on = sel == idx;
      final dim = sel != null && !on;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => st.setMapTier(on ? null : idx),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: dim ? 0.4 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: on ? color.withOpacity(0.18) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? color : Colors.transparent, width: 1.5),
            ),
            child: Text('● $label ${counts[idx]}',
                style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ),
        ),
      );
    }

    return Stack(children: [
      FlutterMap(
        mapController: _ctl,
        options: MapOptions(
          initialCenter: center,
          initialZoom: _zoomFor(st.radius),
          onPositionChanged: (cam, byGesture) => _onMoved(cam, byGesture),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.murmuridis.murfuel',
            tileBuilder: dark ? darkModeTileBuilder : null,
          ),
          CircleLayer(circles: [
            CircleMarker(
              point: center,
              radius: st.radius * 1000.0,
              useRadiusInMeter: true,
              color: const Color(0x140F3D2E),
              borderColor: kFuelGreen,
              borderStrokeWidth: 1,
            ),
            if (_me != null && _acc > 15)
              CircleMarker(
                point: _me!,
                radius: _acc.clamp(15, 500).toDouble(),
                useRadiusInMeter: true,
                color: const Color(0x222A7BF6),
                borderColor: const Color(0x552A7BF6),
                borderStrokeWidth: 1,
              ),
          ]),
          if (st.showParking)
            MarkerLayer(markers: [
              for (final p in st.parkings)
                Marker(
                  point: LatLng(p.lat, p.lng),
                  width: 28,
                  height: 28,
                  child: GestureDetector(
                    onTap: () => _showParking(context, p),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1565C0),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Text('P',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              height: 1)),
                    ),
                  ),
                ),
            ]),
          MarkerLayer(markers: [
            for (final s in list)
              Marker(
                point: LatLng(s.lat, s.lng),
                width: 62,
                height: 26,
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => showStationSheet(context, st, s),
                  child: _Pin(s: s, color: tierColor(context, tierOfS(s)), tier: tierOfS(s), dark: dark),
                ),
              ),
            if (_me != null || (st.center?.gps ?? false))
              Marker(
                point: _me ?? center,
                width: 22,
                height: 22,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A7BF6),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 5)],
                  ),
                ),
              ),
          ]),
          const RichAttributionWidget(attributions: [
            TextSourceAttribution('OpenStreetMap contributors'),
          ]),
        ],
      ),
      if (st.loading || st.areaLoading || st.parkingLoading) const LinearProgressIndicator(),
      Positioned(
        right: 10,
        top: 64,
        child: FilterChip(
          avatar: const Icon(Icons.local_parking, size: 18),
          label: Text(st.showParking ? 'Парковки ${st.parkings.length}' : 'Парковки'),
          selected: st.showParking,
          onSelected: (v) {
            final cam = _ctl.camera;
            final ne = cam.visibleBounds.northEast;
            final km = const Distance().as(LengthUnit.Kilometer, cam.center, ne);
            st.setShowParking(v,
                lat: cam.center.latitude,
                lng: cam.center.longitude,
                r: (km * 0.9).ceil().clamp(1, 4));
          },
        ),
      ),
      Positioned(
        right: 10,
        bottom: 24,
        child: FloatingActionButton(
          heroTag: 'fuelMyLoc',
          onPressed: _goMe,
          child: const Icon(Icons.my_location),
        ),
      ),
      Positioned(
        left: 10,
        right: 10,
        top: 10,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                legend('норма', tierColor(context, 0), 0),
                legend('средне', tierColor(context, 1), 1),
                legend('дорого', tierColor(context, 2), 2),
              ],
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.s, required this.color, required this.tier, required this.dark});
  final Station s;
  final Color color;
  final int tier;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final label = s.price == null
        ? '⛽'
        : s.exact
            ? fmtPrice(s.price).substring(0, 4)
            : (tier < 0 ? '≈' : '€' * (tier + 1));
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF18201D) : Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
              color: s.exact ? color : kFuelApprox, width: s.exact ? 2 : 1.5),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w800, fontSize: 12.5)),
      ),
    );
  }
}

// ---------------- Ещё ----------------

class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.st, this.upd});
  final FuelState st;
  final UpdateService? upd;

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    Widget note(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(t, style: TextStyle(color: hint, fontSize: 13.5)),
        );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.navigation_outlined),
              title: const Text('Навигатор по кнопке «Поехать»'),
              trailing: DropdownButton<String>(
                value: st.nav,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: 'ask', child: Text('Спрашивать')),
                  DropdownMenuItem(value: 'waze', child: Text('Waze')),
                  DropdownMenuItem(value: 'google', child: Text('Google Maps')),
                  DropdownMenuItem(value: 'other', child: Text('Другой')),
                ],
                onChanged: (v) => st.setNav(v ?? 'ask'),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Оформление'),
              subtitle: const Text('Авто: день с 7:00 до 19:00, ночью тёмное'),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'auto', label: Text('Авто')),
                  ButtonSegment(value: 'day', icon: Icon(Icons.light_mode, size: 16)),
                  ButtonSegment(value: 'night', icon: Icon(Icons.dark_mode, size: 16)),
                ],
                selected: {st.themeMode},
                onSelectionChanged: (v) => st.setThemeMode(v.first),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.emoji_events_outlined),
              title: const Text('Вкладка «Лучшая цена»'),
              subtitle: const Text('Самая дешёвая заправка в четырёх странах'),
              value: st.showBest,
              onChanged: st.setShowBest,
            ),
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Место поиска'),
              subtitle: Text(st.center?.name ?? '—'),
              onTap: () => showPlacePicker(context, st),
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('Обновить цены'),
              onTap: st.load,
            ),
            if (upd != null)
              ListenableBuilder(
                listenable: upd!,
                builder: (context, _) => ListTile(
                leading: const Icon(Icons.system_update),
                title: const Text('Обновление приложения'),
                subtitle: Text(upd!.available
                    ? 'Доступна новая сборка ${upd!.remoteBuild}'
                    : 'Версия ${upd!.currentVersion} (сборка ${upd!.currentBuild})'),
                trailing: upd!.available
                    ? const Icon(Icons.fiber_new, color: Colors.orangeAccent)
                    : const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => UpdatePage(upd: upd!))),
              ),
              ),
          ]),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Источники сейчас',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 6),
                if (st.data == null) note('ещё не загружено'),
                for (final s in st.data?.sources ?? <SourceStatus>[])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                          text: '${kSourceNames[s.name] ?? s.name}: ',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      TextSpan(
                          text: s.ok ? 'работает · ${s.n} шт.' : (s.error ?? 'ошибка'),
                          style: TextStyle(color: s.ok ? kFuelGood : kFuelBad)),
                    ])),
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('О данных',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 6),
                note('🇫🇷 Франция — prix-carburants.gouv.fr, Licence Ouverte 2.0, обновление каждые 10 минут.'),
                note('🇩🇪 Германия — Tankerkönig / MTS-K Bundeskartellamt, CC BY 4.0, в реальном времени, радиус до 25 км.'),
                note('🇳🇱🇧🇪 Нидерланды и Бельгия — открытых цен по заправкам нет. Вместо цены показываем оценку цветом (€ норма, €€ средне, €€€ дорого): данные ANWB сопоставлены со средней ценой по стране (CBS в NL) и максимальной ценой по закону (FOD Economie в BE).'),
                note('Карта и поиск мест — © OpenStreetMap.'),
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(kApiBase),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Веб-версия: murfuel.pages.dev'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


void _showParking(BuildContext context, Parking p) {
  final fee = p.fee == 'yes'
      ? 'Платная'
      : p.fee == 'no'
          ? 'Бесплатная'
          : 'Оплата не указана';
  final kind = switch (p.kind) {
    'multi-storey' => 'Многоэтажная',
    'underground' => 'Подземная',
    'surface' => 'Наземная',
    'street_side' => 'Вдоль дороги',
    'lane' => 'Вдоль дороги',
    _ => null,
  };
  final info = [fee, if (kind != null) kind, if (p.capacity != null) 'мест: ${p.capacity}'].join(' · ');
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF1565C0), borderRadius: BorderRadius.circular(8)),
            child: const Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(p.name.isEmpty ? 'Парковка' : p.name,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 10),
        Text(info),
        if (p.charge != null) _pRow(ctx, Icons.payments_outlined, 'Тариф: ${p.charge}'),
        if (p.hours != null) _pRow(ctx, Icons.schedule, p.hours!),
        if (p.maxstay != null) _pRow(ctx, Icons.timer_outlined, 'Максимум: ${p.maxstay}'),
        if (p.operator != null) _pRow(ctx, Icons.business, p.operator!),
        if (p.phone != null) _pRow(ctx, Icons.phone_outlined, p.phone!),
        const SizedBox(height: 4),
        Text('Данные OpenStreetMap: условия и тарифы проверяйте на месте.',
            style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () async {
            Navigator.pop(ctx);
            final ll = '${p.lat},${p.lng}';
            for (final u in [
              Uri.parse('google.navigation:q=$ll&mode=d'),
              Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$ll&travelmode=driving'),
            ]) {
              try {
                if (await launchUrl(u, mode: LaunchMode.externalApplication)) return;
              } catch (_) {}
            }
          },
          icon: const Icon(Icons.navigation),
          label: const Text('Ехать'),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _openUrl(
                  'https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent('${p.name.isEmpty ? 'parking' : p.name} ${p.lat},${p.lng}')}'),
              icon: const Icon(Icons.star_outline),
              label: const Text('Отзывы в Google', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (p.website != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openUrl(
                    p.website!.startsWith('http') ? p.website! : 'https://${p.website!}'),
                icon: const Icon(Icons.language),
                label: const Text('Сайт', maxLines: 1),
              ),
            ),
          ],
        ]),
      ]),
    ),
  );
}


Widget _pRow(BuildContext ctx, IconData i, String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, size: 18, color: Theme.of(ctx).hintColor),
        const SizedBox(width: 8),
        Expanded(child: Text(t)),
      ]),
    );

Future<void> _openUrl(String u) async {
  try {
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
}


