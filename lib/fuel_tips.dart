import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'tips_sources.dart';

/// Интересные факты и советы для автомобилиста (работает без интернета).
class Tip {
  const Tip(this.cat, this.title, this.text, {this.src = '', this.mine = false, this.web = false});
  final int cat; // индекс в kTipCats
  final String title;
  final String text;
  final String src; // источник: ссылка или название
  final bool mine; // добавлено пользователем
  final bool web; // подтянуто с сайта-источника

  Map<String, dynamic> toJson() => {'c': cat, 't': title, 'x': text, 's': src};
  static Tip fromJson(Map<String, dynamic> j) => Tip(
      (j['c'] as num?)?.toInt() ?? 5, '${j['t'] ?? ''}', '${j['x'] ?? ''}',
      src: '${j['s'] ?? ''}', mine: true);
}

bool _isUrl(String s) => RegExp(r'^(https?://|www\.)', caseSensitive: false).hasMatch(s.trim()) ||
    RegExp(r'^[\w-]+(\.[\w-]+)+(/\S*)?$').hasMatch(s.trim());

Future<void> _openSrc(String s) async {
  var u = s.trim();
  if (!u.startsWith('http')) u = 'https://$u';
  try {
    await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

const kTipCats = ['Все', 'Экономия', 'Безопасность', 'Зима', 'Европа', 'Факты', 'Из источников'];

const kTips = <Tip>[
  Tip(1, 'Скорость решает', 'Расход растёт с квадратом сопротивления воздуха: на 130 км/ч машина съедает заметно больше, чем на 110 — часто на 15–20%. Разница во времени на 100 км при этом всего около 8 минут.'),
  Tip(1, 'Давление в шинах', 'Недокачанные шины увеличивают расход и изнашиваются быстрее. Проверяйте давление раз в месяц на холодных шинах по табличке в проёме двери или в крышке бака.'),
  Tip(1, 'Багажник на крыше', 'Пустой багажник или бокс на крыше ухудшает аэродинамику и повышает расход, особенно на трассе. Не нужен — снимите.'),
  Tip(1, 'Плавность вместо рывков', 'Смотрите вперёд и отпускайте газ заранее: накат с включённой передачей на современных машинах почти не расходует топливо. Резкие разгоны и торможения — главный источник перерасхода.'),
  Tip(1, 'Лишний груз', 'Каждые лишние 50–100 кг в багажнике чуть повышают расход, особенно в городе. Выложите то, что возите «на всякий случай» годами.'),
  Tip(1, 'Кондиционер и окна', 'В городе открытые окна экономичнее кондиционера, на скорости выше 80–90 км/ч сопротивление воздуха от окон обычно съедает выгоду — тогда лучше включить климат.'),
  Tip(1, 'Е10 и расход', 'Бензин E10 содержит меньше энергии, чем E5, поэтому расход может быть чуть выше (на 1–2%). Если машина допускает E10 — разница в цене обычно это окупает. Допуск смотрите в инструкции или на крышке бака.'),
  Tip(1, 'Заправка у границы', 'Цены в Нидерландах, Бельгии, Германии и Франции заметно отличаются и меняются каждый день. Если едете через границу, сравните их на карте приложения до заправки.'),
  Tip(2, 'Дистанция', 'Правило трёх секунд: выберите ориентир, когда машина впереди его проезжает, — вы должны проехать его не раньше чем через 3 секунды. В дождь — 4–6 секунд.'),
  Tip(2, 'Мокрая дорога', 'На мокром асфальте тормозной путь заметно длиннее. Первые минуты дождя особенно скользкие: пыль и масло смешиваются с водой.'),
  Tip(2, 'Протектор', 'Минимальная глубина протектора в NL, BE, DE и FR — 1,6 мм, но уже при 3–4 мм тормозные свойства на мокрой дороге заметно хуже. Для зимних шин рекомендуют не меньше 4 мм.'),
  Tip(2, 'Возраст шин', 'На боковине шины есть код DOT: последние четыре цифры — неделя и год выпуска (например, 2320 — 23-я неделя 2020). Шины старше 6–10 лет лучше заменить, даже если протектор ещё хороший.'),
  Tip(2, 'Не ездите «на нуле»', 'Бензонасос охлаждается топливом, а при пустом баке в него легче попадает осадок. Старайтесь не опускаться ниже четверти бака.'),
  Tip(2, 'Не тот бензин', 'Залили дизель в бензиновую машину (или наоборот) — не заводите двигатель и даже не включайте зажигание, вызывайте эвакуатор: так ремонт обычно ограничивается сливом бака.'),
  Tip(2, 'Усталость', 'Делайте перерыв на 15 минут каждые 2 часа. Открытое окно и кофе помогают недолго, настоящее лекарство — сон.'),
  Tip(2, 'Дети и животные', 'Никогда не оставляйте детей и животных в закрытой машине: за несколько минут на солнце салон нагревается до опасной температуры.'),
  Tip(3, 'Зимние шины', 'Ниже примерно +7 °C летние шины твердеют и тормозят хуже, поэтому зимние (или всесезонные с маркировкой 3PMSF) выгодны не только по снегу, но и в холодную сырую погоду.'),
  Tip(3, 'Не лейте кипяток', 'Не поливайте замёрзшее лобовое стекло горячей водой: оно может треснуть. Используйте размораживатель или скребок.'),
  Tip(3, 'Аккумулятор на холоде', 'В мороз ёмкость аккумулятора падает, а запуск требует больше тока. Старую батарею (4–5 лет) лучше проверить до зимы, а не в день, когда она села.'),
  Tip(3, 'Омывайка', 'Зимой заливайте незамерзающую жидкость, рассчитанную минимум на −20 °C. Летняя — просто замёрзнет в бачке и форсунках.'),
  Tip(3, 'Снег на крыше', 'Сметайте снег и лёд с крыши и капота: слетевший на ходу пласт опасен для едущих сзади, а в ряде стран за это штрафуют.'),
  Tip(3, 'Плавность на льду', 'На скользкой дороге все действия — руль, газ, тормоз — делайте мягко и заранее. Резкое движение — и машину уже несёт.'),
  Tip(4, 'Помеха справа', 'Во Франции, Бельгии и Нидерландах на равнозначных перекрёстках без знаков уступайте тому, кто справа. В Бельгии это правило особенно часто застаёт врасплох.'),
  Tip(4, 'Лимиты на автобанах', 'Обычно: Франция 130 км/ч (110 в дождь), Бельгия 120, Нидерланды 100 днём (6–19 ч) и 130 ночью, Германия — рекомендованные 130 без общего ограничения на многих участках. Всегда следуйте знакам.'),
  Tip(4, 'Экологические зоны', 'Во многих городах Германии нужна наклейка Umweltplakette, во Франции — Crit’Air, в Брюсселе, Антверпене и Генте действуют зоны низких выбросов. Проверяйте до поездки.'),
  Tip(4, 'Обязательное оборудование', 'В Германии и Франции в машине должны быть знак аварийной остановки и светоотражающий жилет, в Германии — ещё и аптечка. В Бельгии обязателен огнетушитель. Лучше возить всё сразу.'),
  Tip(4, 'Платные дороги', 'Во Франции платные автобаны (péage), в Нидерландах, Бельгии и Германии для легковых они бесплатны, но платные тоннели в Нидерландах и Бельгии встречаются.'),
  Tip(4, 'Камеры средней скорости', 'В Нидерландах и Бельгии работают камеры, измеряющие среднюю скорость на участке. Притормозить только у знака камеры недостаточно.'),
  Tip(5, 'Первая дальняя поездка', 'В 1888 году Берта Бенц без ведома мужа проехала на его автомобиле около 100 км, а топливо (лигроин) покупала в аптеках — это считается первой дальней поездкой на автомобиле и рождением АЗС.'),
  Tip(5, 'Сколько стоит литр', 'В цене бензина в Европе большую часть составляют налоги и акцизы, поэтому разница цен между странами — прежде всего разница налогов.'),
  Tip(5, 'Что значит 95', '95 в названии бензина — октановое число: стойкость топлива к детонации. Заливать «98» в машину, рассчитанную на 95, обычно не даёт выигрыша.'),
  Tip(5, 'Ближайший ремонт', 'Жёлтая лампа «check engine» — это повод проверить машину в ближайшее время, красная — остановиться и не ехать дальше, пока не выяснили причину.'),
  Tip(5, 'Лампа давления масла', 'Красная «масленка» означает падение давления масла. Продолжать ехать нельзя: двигатель может выйти из строя за минуты. Остановитесь и заглушите мотор.'),
  Tip(5, 'Холодный старт', 'Современным двигателям не нужен долгий прогрев на месте. Заведите, пристегнитесь и поезжайте спокойно первые минуты — так двигатель прогревается быстрее и меньше изнашивается.'),
];

class TipsPage extends StatefulWidget {
  const TipsPage({super.key});

  @override
  State<TipsPage> createState() => _TipsPageState();
}

class _TipsPageState extends State<TipsPage> {
  int _cat = 0;
  late int _daily;
  List<Tip> _user = [];
  TipsSources? _ts;
  bool _refreshing = false;
  SharedPreferences? _sp;

  Future<void> _loadUser() async {
    _sp = await SharedPreferences.getInstance();
    _ts = await TipsSources.load();
    if (_ts!.stale) _refresh();
    try {
      final raw = _sp!.getString('fuel_userTips');
      if (raw != null) {
        _user = [for (final j in jsonDecode(raw) as List) Tip.fromJson(j as Map<String, dynamic>)];
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _refresh({String? only}) async {
    final ts = _ts;
    if (ts == null || _refreshing) return;
    setState(() => _refreshing = true);
    await ts.refresh(only: only);
    if (mounted) setState(() => _refreshing = false);
  }

  List<Tip> get _webTips => [
        for (final t in _ts?.tips ?? const <WebTip>[])
          Tip(6, t.title, t.text, src: t.link, web: true)
      ];

  Future<void> _sources() async {
    final ts = _ts;
    if (ts == null) return;
    final c = TextEditingController();
    String? err;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Источники советов', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Вставьте адрес сайта или ленты RSS. Приложение само берёт оттуда заголовки и короткие выдержки со ссылкой на оригинал и обновляет раз в сутки.',
                style: TextStyle(fontSize: 13, color: Theme.of(ctx).hintColor)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: c,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(hintText: 'anwb.nl/…, example.com/feed', errorText: err, isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  final u = TipsSources.normalize(c.text);
                  if (u.isEmpty) {
                    set(() => err = 'Нужен адрес сайта');
                    return;
                  }
                  set(() => err = null);
                  c.clear();
                  await ts.add(u);
                  set(() {});
                  await _refresh(only: u);
                  set(() {});
                },
                child: const Text('Добавить'),
              ),
            ]),
            const SizedBox(height: 8),
            if (_refreshing) const LinearProgressIndicator(),
            if (kSuggestedSources.any((e) => !ts.sources.contains(e.$1))) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Expanded(child: Text('Рекомендуемые', style: TextStyle(fontWeight: FontWeight.w600))),
                TextButton(
                  onPressed: _refreshing
                      ? null
                      : () async {
                          for (final e in kSuggestedSources) {
                            await ts.add(e.$1);
                          }
                          set(() {});
                          await _refresh();
                          set(() {});
                        },
                  child: const Text('Добавить все'),
                ),
              ]),
              for (final e in kSuggestedSources)
                if (!ts.sources.contains(e.$1))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(e.$2),
                    subtitle: Text(e.$3),
                    trailing: IconButton(
                      tooltip: 'Добавить',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () async {
                        await ts.add(e.$1);
                        set(() {});
                        await _refresh(only: e.$1);
                        set(() {});
                      },
                    ),
                  ),
              const Divider(),
            ],
            for (final u in ts.sources)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(u, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    ts.errors[u] ?? 'советов: ${ts.tips.where((t) => t.source == u).length}',
                    style: TextStyle(color: ts.errors.containsKey(u) ? Theme.of(ctx).colorScheme.error : null)),
                trailing: IconButton(
                  tooltip: 'Убрать',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await ts.remove(u);
                    set(() {});
                    if (mounted) setState(() {});
                  },
                ),
              ),
            if (ts.sources.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _refreshing
                      ? null
                      : () async {
                          await _refresh();
                          set(() {});
                        },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Обновить сейчас'),
                ),
              ),
          ]),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _saveUser() {
    _sp?.setString('fuel_userTips', jsonEncode([for (final t in _user) t.toJson()]));
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final text = TextEditingController();
    final src = TextEditingController();
    var cat = _cat == 0 ? 5 : _cat;
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Свой совет'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<int>(
                value: cat,
                decoration: const InputDecoration(labelText: 'Рубрика'),
                items: [for (var i = 1; i < kTipCats.length; i++) DropdownMenuItem(value: i, child: Text(kTipCats[i]))],
                onChanged: (v) => set(() => cat = v ?? cat),
              ),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Заголовок')),
              TextField(
                  controller: text,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Текст')),
              TextField(
                  controller: src,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                      labelText: 'Источник', hintText: 'Ссылка или название', helperText: 'Сайт, книга, ПДД и т. п.')),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty || text.text.trim().isEmpty) {
                  set(() => err = 'Заполните заголовок и текст');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() => _user.insert(0, Tip(cat, title.text.trim(), text.text.trim(), src: src.text.trim(), mine: true)));
      _saveUser();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadUser();
    final now = DateTime.now();
    _daily = now.difference(DateTime(now.year)).inDays % kTips.length;
  }

  static const _icons = [
    Icons.lightbulb_outline,
    Icons.savings_outlined,
    Icons.health_and_safety_outlined,
    Icons.ac_unit,
    Icons.public,
    Icons.auto_awesome_outlined,
    Icons.rss_feed,
  ];

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final t in [..._user, ..._webTips, ...kTips])
        if (_cat == 0 || t.cat == _cat) t
    ];
    final daily = kTips[_daily];
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.wb_sunny_outlined, size: 18),
                  const SizedBox(width: 6),
                  const Text('Совет дня',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Другой совет',
                    icon: const Icon(Icons.shuffle),
                    onPressed: () =>
                        setState(() => _daily = (_daily + 7) % kTips.length),
                  ),
                ]),
                Text(daily.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 4),
                Text(daily.text, style: const TextStyle(height: 1.35)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < kTipCats.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(kTipCats[i]),
                  selected: _cat == i,
                  onSelected: (_) => setState(() => _cat = i),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(children: [
          TextButton.icon(
            onPressed: _sources,
            icon: const Icon(Icons.rss_feed),
            label: Text(_refreshing ? 'Обновляю…' : 'Источники (сайты)'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Свой совет'),
          ),
        ]),
        for (final t in list)
          Card(
            child: ListTile(
              leading: Icon(_icons[t.cat.clamp(0, 6)]),
              title: Text(t.title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: t.mine
                  ? IconButton(
                      tooltip: 'Удалить',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        setState(() => _user.remove(t));
                        _saveUser();
                      },
                    )
                  : null,
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.text, style: const TextStyle(height: 1.3)),
                  if (t.src.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: InkWell(
                        onTap: _isUrl(t.src) ? () => _openSrc(t.src) : null,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(_isUrl(t.src) ? Icons.link : Icons.menu_book_outlined,
                              size: 15, color: cs.primary),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text('Источник: ${t.web ? Uri.tryParse(t.src)?.host ?? t.src : t.src}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: cs.primary)),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
              isThreeLine: true,
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
              'Встроенные советы написаны по общим сведениям и без ссылок на источники: проверяйте их. Правила и лимиты меняются — сверяйтесь с дорожными знаками и официальными сайтами.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        ),
      ],
    );
  }
}
