import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Тест по ПДД: знаки и правила в Европе (NL, BE, DE, FR) и в России.
/// region: 0 — общее, 1 — Европа, 2 — Россия. В a первый ответ — правильный (порядок перемешивается).
class Q {
  const Q(this.region, this.sign, this.q, this.a, this.why);
  final int region;
  final String? sign;
  final String q;
  final List<String> a;
  final String why;
}

const _what = 'Что означает этот знак?';

const kQuiz = <Q>[
  // ---- знаки (общие для Европы и России) ----
  Q(0, 'stop', _what, ['Движение без остановки запрещено: остановитесь и уступите дорогу', 'Притормозите и проезжайте, если нет помех', 'Впереди остановка общественного транспорта', 'Въезд запрещён'], 'STOP — остановка перед линией или знаком обязательна, затем нужно уступить всем на пересекаемой дороге.'),
  Q(0, 'yield', _what, ['Уступите дорогу', 'Главная дорога', 'Въезд запрещён', 'Опасный поворот'], 'Перевёрнутый треугольник с красной каймой — «Уступите дорогу». Остановка не обязательна, но помехи создавать нельзя.'),
  Q(0, 'noentry', _what, ['Въезд запрещён', 'Движение запрещено', 'Остановка запрещена', 'Тупик'], 'Красный круг с белой полосой — въезд запрещён (обычно ставят у встречного конца односторонней улицы).'),
  Q(0, 'priority', _what, ['Главная дорога', 'Уступите дорогу', 'Дорога для автомобилей', 'Выезд на дорогу с односторонним движением'], 'Жёлтый ромб — вы на главной дороге, пока знак не отменён (перечёркнутый ромб).'),
  Q(0, 'speed:30', _what, ['Максимальная скорость 30 км/ч', 'Минимальная скорость 30 км/ч', 'Рекомендуемая скорость 30 км/ч', 'Конец зоны с ограничением 30 км/ч'], 'Число в красном круге — максимально разрешённая скорость.'),
  Q(0, 'nopark', _what, ['Стоянка запрещена', 'Остановка запрещена', 'Парковка платная', 'Парковка для инвалидов'], 'Синий круг с красной каймой и одной косой чертой — стоять нельзя, но кратковременная остановка допускается.'),
  Q(0, 'nostop', _what, ['Остановка запрещена', 'Стоянка запрещена', 'Движение запрещено', 'Въезд запрещён'], 'Синий круг с красным крестом — остановка (и стоянка) запрещены.'),
  Q(0, 'round', _what, ['Круговое движение', 'Разворот запрещён', 'Движение по кругу запрещено', 'Площадь с одним выездом'], 'Три стрелки по кругу против часовой стрелки — при правостороннем движении так едут на перекрёстке с круговым движением.'),
  Q(0, 'cross', _what, ['Пешеходный переход', 'Подземный переход', 'Место отдыха', 'Дорожка для пешеходов'], 'Синий квадрат с пешеходом — пешеходный переход. Пешеходам нужно уступить.'),
  Q(0, 'oneway', _what, ['Дорога с односторонним движением', 'Движение прямо', 'Разворот', 'Въезд только для автомобилей'], 'Стрелка на синем фоне показывает единственное разрешённое направление.'),
  Q(0, 'warn:child', _what, ['Осторожно, дети', 'Детская площадка', 'Школа, остановка автобуса', 'Пешеходная зона'], 'Опасность: возможны дети на проезжей части. Снизьте скорость.'),
  Q(0, 'warn:works', _what, ['Дорожные работы', 'Ремонт автомобиля рядом', 'Объезд', 'Уступите дорогу'], 'Треугольник с рабочим — дорожные работы. Возможны сужение и ограничение скорости.'),
  Q(0, 'warn:rail', _what, ['Железнодорожный переезд', 'Трамвайные пути', 'Остановка поезда', 'Вокзал'], 'Знак предупреждает о железнодорожном переезде. Особая внимательность к сигналам и шлагбауму.'),
  // ---- общие правила ----
  Q(0, null, 'Когда нужно пристёгиваться ремнём безопасности?', ['Всем в машине, на любом сиденье, всегда в движении', 'Только водителю', 'Только водителю и переднему пассажиру', 'Только вне города'], 'Ремни обязательны для водителя и всех пассажиров во всех рассматриваемых странах.'),
  Q(0, null, 'Можно ли разговаривать по телефону, держа его в руке, за рулём?', ['Нет', 'Да, если скорость ниже 30 км/ч', 'Да, на красный сигнал светофора', 'Да, в городе'], 'Держать телефон в руке за рулём запрещено. Нужна громкая связь или гарнитура, и лучше не отвлекаться совсем.'),
  Q(0, null, 'Как поступить, если пешеход переходит дорогу по пешеходному переходу?', ['Остановиться и уступить', 'Посигналить и проехать', 'Проехать, если он далеко', 'Объехать сзади'], 'Пешеходу на переходе нужно уступить дорогу.'),
  Q(0, null, 'Можно ли обгонять на пешеходном переходе?', ['Нет', 'Да, если нет пешеходов', 'Да, на скорости ниже 20 км/ч', 'Да, при желтом сигнале'], 'Обгон на пешеходных переходах запрещён: вы не видите пешеходов за обгоняемой машиной.'),
  Q(0, null, 'Что делать, если вы залили в бензиновую машину дизельное топливо?', ['Не заводить двигатель, вызвать эвакуатор и слить бак', 'Доехать до дома на малой скорости', 'Разбавить бензином из канистры', 'Завести и прогреть двигатель'], 'Пока двигатель не запущен, топливо не попадает в систему — это резко снижает ремонт.'),
  Q(0, null, 'Что означает красная лампа давления масла на приборной панели?', ['Остановиться и заглушить двигатель', 'Через 100 км заглянуть в сервис', 'Скоро надо менять масло', 'Нужно залить омывайку'], 'Красная масленка — давление масла упало. Продолжать ехать нельзя.'),
  // ---- Европа ----
  Q(1, null, 'Равнозначный перекрёсток во Франции, Бельгии или Нидерландах без знаков. Кто проезжает первым?', ['Тот, кто справа', 'Тот, кто слева', 'Кто едет быстрее', 'Кто ближе к центру'], 'Приоритет справа: уступайте тому, кто приближается справа, если знаки не говорят иного.'),
  Q(1, null, 'Какова допустимая концентрация алкоголя у обычного водителя в Нидерландах, Бельгии, Германии и Франции?', ['0,5‰ (0,5 г/л) в крови', '0,0‰', '1,0‰', '0,8‰ в выдыхаемом воздухе'], 'Общий предел — 0,5‰. В Нидерландах и ряде стран ниже для начинающих. Безопаснее вообще не пить.'),
  Q(1, null, 'Какая минимальная глубина протектора разрешена в Нидерландах, Бельгии, Германии и Франции?', ['1,6 мм', '0,5 мм', '3 мм', '4 мм'], 'Законный минимум — 1,6 мм, но уже при 3–4 мм тормозные свойства на мокрой дороге заметно хуже.'),
  Q(1, null, 'Какой общий лимит скорости на автомагистралях Германии?', ['Общего лимита нет, рекомендуемая скорость 130 км/ч', '120 км/ч', '100 км/ч', '150 км/ч'], 'В Германии на многих участках автобана нет ограничения, но действуют знаки и рекомендуемые 130 км/ч.'),
  Q(1, null, 'Какая скорость обычно разрешена на автомагистрали во Франции в сухую погоду и в дождь?', ['130 км/ч сухо, 110 км/ч в дождь', '120 км/ч всегда', '100 км/ч всегда', '150 км/ч сухо, 130 км/ч в дождь'], 'Во Франции лимит ниже при дожде на 20 км/ч.'),
  Q(1, null, 'Нидерланды: какая обычная скорость на автомагистрали днём (с 6 до 19 часов)?', ['100 км/ч', '130 км/ч', '90 км/ч', '120 км/ч'], 'С 2020 года днём обычно 100, вечером и ночью — 130, но действуют знаки.'),
  Q(1, null, 'Какая скорость по умолчанию в населённом пункте в Германии, Франции и Нидерландах?', ['Обычно 50 км/ч', 'Обычно 70 км/ч', 'Обычно 60 км/ч', 'Обычно 40 км/ч'], 'Базовый городской лимит — 50 км/ч, во многих зонах снижен до 30.'),
  Q(1, null, 'На круговом перекрёстке стоит знак «Уступите дорогу». Кому нужно уступать?', ['Тем, кто уже движется по кругу', 'Тем, кто въезжает справа', 'Никому', 'Тем, кто выезжает с круга'], 'Приоритет у находящихся на кругу, когда у въезда знак уступки.'),
  Q(1, null, 'Что должно быть в машине во Франции и Германии по закону?', ['Знак аварийной остановки и светоотражающий жилет', 'Только запасное колесо', 'Только огнетушитель', 'Ничего, это рекомендации'], 'Во Франции и Германии нужны знак аварийной остановки и жилет, в Германии ещё и аптечка. В Бельгии — огнетушитель.'),
  Q(1, null, 'Что такое наклейка Crit’Air?', ['Экологическая наклейка для въезда в зоны ограничений во Франции', 'Страховка для поездок', 'Разрешение на буксировку', 'Пропуск на платную дорогу'], 'Во многих французских городах без Crit’Air въезд в низкоэмиссионные зоны запрещён.'),
  Q(1, null, 'Как в Германии положено перевозить ребёнка ростом ниже 150 см и младше 12 лет?', ['В детском кресле', 'На переднем сиденье с ремнём взрослого', 'Без кресла, если сидит сзади', 'Только на руках'], 'В Германии нужна подходящая детская удерживающая система до 12 лет или 150 см роста.'),
  Q(1, null, 'Какие автомагистрали платные для легковых?', ['Во Франции', 'В Нидерландах', 'В Германии', 'В Бельгии'], 'Автобаны Франции — платные (péage); в Нидерландах, Бельгии и Германии они для легковых бесплатны.'),
  // ---- Россия ----
  Q(2, null, 'Нужно ли включать ближний свет днём в России?', ['Да, при движении всегда', 'Нет, только в тоннелях', 'Только за городом', 'Только в дождь'], 'В России ближний свет или дневные ходовые огни нужны при любом движении.'),
  Q(2, null, 'Какая максимальная скорость разрешена легковым в населённом пункте в России?', ['60 км/ч', '40 км/ч', '70 км/ч', '50 км/ч'], 'В городах и сёлах — 60 км/ч, если знаки не ограничивают её.'),
  Q(2, null, 'Какая максимальная скорость разрешена легковым вне населённых пунктов на обычных дорогах в России?', ['90 км/ч', '70 км/ч', '100 км/ч', '110 км/ч'], 'Вне населённых пунктов — 90 км/ч; на автомагистралях выше, до 110, а на отдельных участках знаками до 130.'),
  Q(2, null, 'Допустимо ли управлять автомобилем после алкоголя в России?', ['Нет, допустима лишь погрешность прибора — 0,16 мг/л выдыхаемого воздуха', 'Да, не более 0,5‰', 'Да, пока нет признаков опьянения', 'Да, если выпил бокал вина'], 'Запрещено, а порог 0,16 мг/л — лишь погрешность измерения.'),
  Q(2, null, 'На каком расстоянии от машины в населённом пункте нужно выставить знак аварийной остановки?', ['Не менее 15 м', 'Не менее 5 м', 'Не менее 50 м', 'Не менее 100 м'], 'В населённом пункте — 15 м, вне его — 30 м.'),
  Q(2, null, 'На каком расстоянии от пешеходного перехода остановка запрещена?', ['Ближе 5 м до него', 'Ближе 15 м', 'Ближе 1 м', 'Ограничений нет'], 'Остановка на пешеходных переходах и ближе 5 м перед ними запрещена.'),
  Q(2, null, 'Что означает мигающий зелёный сигнал светофора?', ['Движение разрешено, но скоро включится запрещающий сигнал', 'Движение запрещено', 'Нужно остановиться немедленно', 'Светофор неисправен'], 'Зелёный мигающий сигнал — разрешение с предупреждением о скором переключении.'),
  Q(2, null, 'На круговом перекрёстке стоят знаки «Круговое движение» и «Уступите дорогу». Кому уступать?', ['Тем, кто движется по кругу', 'Тем, кто справа от въезда', 'Никому', 'Только трамваям'], 'С такими знаками приоритет у едущих по кругу.'),
  Q(2, null, 'Как возить ребёнка до 7 лет?', ['В детском удерживающем устройстве', 'С обычным ремнём на заднем сиденье', 'На руках у взрослого', 'Без ограничений'], 'До 7 лет нужно детское удерживающее устройство, соответствующее росту и весу.'),
  Q(2, null, 'С какого расстояния от шлагбаума нужно остановиться на железнодорожном переезде при запрещающем сигнале?', ['Не ближе 5 м от шлагбаума', 'Вплотную', 'Не ближе 1 м', 'Не ближе 20 м'], 'Остановка — не ближе 5 м от шлагбаума, а при его отсутствии — 10 м от ближайшего рельса.'),
];

class QuizPage extends StatefulWidget {
  const QuizPage({super.key});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  static const _regions = ['Европа', 'Россия', 'Всё вместе'];
  static const _perRound = 10;

  final _rnd = math.Random();
  int _region = 2;
  int _phase = 0; // 0 — меню, 1 — вопрос, 2 — итог
  List<Q> _round = [];
  List<String> _opts = [];
  int _i = 0;
  int _score = 0;
  int? _picked;
  int _best = 0;

  void _start() {
    final pool = [
      for (final q in kQuiz)
        if (_region == 2 || q.region == 0 || q.region == _region + 1) q
    ]..shuffle(_rnd);
    _round = pool.take(_perRound).toList();
    _i = 0;
    _score = 0;
    _prepare();
    setState(() => _phase = 1);
  }

  void _prepare() {
    _picked = null;
    _opts = [..._round[_i].a]..shuffle(_rnd);
  }

  void _pick(int k) {
    if (_picked != null) return;
    setState(() {
      _picked = k;
      if (_opts[k] == _round[_i].a.first) _score++;
    });
  }

  void _next() {
    if (_i + 1 >= _round.length) {
      setState(() {
        _best = math.max(_best, _score);
        _phase = 2;
      });
    } else {
      setState(() {
        _i++;
        _prepare();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case 1:
        return _question(context);
      case 2:
        return _result(context);
      default:
        return _menu(context);
    }
  }

  Widget _menu(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('Проверьте знания ПДД',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
            '10 случайных вопросов: знаки и правила. Европа — Нидерланды, Бельгия, Германия, Франция. Всего вопросов: ${kQuiz.length}.',
            style: const TextStyle(height: 1.35)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, children: [
          for (var i = 0; i < _regions.length; i++)
            ChoiceChip(
              label: Text(_regions[i]),
              selected: _region == i,
              onSelected: (_) => setState(() => _region = i),
            ),
        ]),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: _start,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Начать тест'),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 14, children: [
          for (final k in ['stop', 'yield', 'priority', 'noentry'])
            SignView(k, size: 64),
        ]),
        const SizedBox(height: 14),
        Text(
            'Знаки нарисованы упрощённо. Тест учебный: за точными правилами обращайтесь к официальным источникам.',
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
      ],
    );
  }

  Widget _question(BuildContext context) {
    final q = _round[_i];
    final answered = _picked != null;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(children: [
          Text('Вопрос ${_i + 1} из ${_round.length}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          Text('Верно: $_score'),
        ]),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: (_i + (answered ? 1 : 0)) / _round.length),
        const SizedBox(height: 14),
        if (q.sign != null) Center(child: SignView(q.sign!, size: 130)),
        if (q.sign != null) const SizedBox(height: 10),
        Text(q.q,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (var k = 0; k < _opts.length; k++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                backgroundColor: !answered
                    ? null
                    : _opts[k] == q.a.first
                        ? Colors.green.withAlpha(60)
                        : k == _picked
                            ? Colors.red.withAlpha(60)
                            : null,
              ),
              onPressed: answered ? null : () => _pick(k),
              child: Text(_opts[k],
                  style: TextStyle(
                      color: answered && _opts[k] != q.a.first && k != _picked
                          ? Theme.of(context).hintColor
                          : cs.onSurface)),
            ),
          ),
        if (answered) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                  '${_opts[_picked!] == q.a.first ? 'Верно. ' : 'Неверно. Правильно: ${q.a.first}. '}${q.why}',
                  style: const TextStyle(height: 1.35)),
            ),
          ),
          const SizedBox(height: 6),
          FilledButton(
              onPressed: _next,
              child: Text(_i + 1 >= _round.length ? 'Результат' : 'Дальше')),
        ],
      ],
    );
  }

  Widget _result(BuildContext context) {
    final pct = _score * 100 ~/ _round.length;
    final msg = pct >= 90
        ? 'Отлично!'
        : pct >= 70
            ? 'Хорошо, но есть что повторить'
            : 'Стоит освежить правила';
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const SizedBox(height: 20),
        Center(
            child: Text('$_score из ${_round.length}',
                style:
                    const TextStyle(fontSize: 44, fontWeight: FontWeight.w800))),
        Center(child: Text(msg, style: const TextStyle(fontSize: 18))),
        const SizedBox(height: 6),
        Center(child: Text('Лучший результат в этом запуске: $_best')),
        const SizedBox(height: 20),
        FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _start,
            icon: const Icon(Icons.refresh),
            label: const Text('Ещё раз')),
        const SizedBox(height: 8),
        OutlinedButton(
            onPressed: () => setState(() => _phase = 0),
            child: const Text('Выбрать раздел')),
      ],
    );
  }
}

/// Упрощённый рисунок дорожного знака.
class SignView extends StatelessWidget {
  const SignView(this.kind, {super.key, this.size = 120});
  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = kind.split(':');
    final k = parts.first;
    final arg = parts.length > 1 ? parts[1] : '';
    Widget? child;
    switch (k) {
      case 'stop':
        child = Text('STOP',
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.26));
        break;
      case 'speed':
        child = Text(arg,
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                fontSize: size * 0.4));
        break;
      case 'cross':
        child = Padding(
          padding: EdgeInsets.only(top: size * 0.1),
          child: Icon(Icons.directions_walk, color: Colors.black, size: size * 0.4),
        );
        break;
      case 'oneway':
        child = Icon(Icons.arrow_upward, color: Colors.white, size: size * 0.6);
        break;
      case 'warn':
        final ic = arg == 'child'
            ? Icons.child_care
            : arg == 'works'
                ? Icons.construction
                : Icons.train;
        child = Padding(
          padding: EdgeInsets.only(top: size * 0.22),
          child: Icon(ic, color: Colors.black, size: size * 0.4),
        );
        break;
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: Size(size, size), painter: _SignPainter(k)),
        if (child != null) child,
      ]),
    );
  }
}

class _SignPainter extends CustomPainter {
  _SignPainter(this.k);
  final String k;

  static const _red = Color(0xFFD32F2F);
  static const _blue = Color(0xFF1565C0);

  Path _poly(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (final o in p.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final ctr = Offset(w / 2, w / 2);
    final fill = Paint()..style = PaintingStyle.fill;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    switch (k) {
      case 'stop':
        final pts = [
          for (var i = 0; i < 8; i++)
            ctr +
                Offset(math.cos(math.pi / 8 + i * math.pi / 4),
                        math.sin(math.pi / 8 + i * math.pi / 4)) *
                    (w * 0.48)
        ];
        c.drawPath(_poly(pts), fill..color = _red);
        c.drawPath(_poly(pts), line..color = Colors.white..strokeWidth = w * 0.04);
        break;
      case 'yield':
        final t = _poly([Offset(w * .04, w * .12), Offset(w * .96, w * .12), Offset(w * .5, w * .92)]);
        c.drawPath(t, fill..color = Colors.white);
        c.drawPath(t, line..color = _red..strokeWidth = w * 0.1);
        break;
      case 'warn':
        final t = _poly([Offset(w * .5, w * .08), Offset(w * .96, w * .9), Offset(w * .04, w * .9)]);
        c.drawPath(t, fill..color = Colors.white);
        c.drawPath(t, line..color = _red..strokeWidth = w * 0.1);
        break;
      case 'priority':
        Path d(double f) => _poly([
              ctr + Offset(0, -w * f),
              ctr + Offset(w * f, 0),
              ctr + Offset(0, w * f),
              ctr + Offset(-w * f, 0),
            ]);
        c.drawPath(d(0.48), fill..color = Colors.black);
        c.drawPath(d(0.45), fill..color = Colors.white);
        c.drawPath(d(0.37), fill..color = const Color(0xFFFFC107));
        break;
      case 'cross':
        final r = RRect.fromRectAndRadius(
            Rect.fromLTWH(w * .04, w * .04, w * .92, w * .92), Radius.circular(w * .08));
        c.drawRRect(r, fill..color = _blue);
        c.drawPath(
            _poly([Offset(w * .5, w * .16), Offset(w * .86, w * .8), Offset(w * .14, w * .8)]),
            fill..color = Colors.white);
        break;
      case 'oneway':
        final r = RRect.fromRectAndRadius(
            Rect.fromLTWH(w * .1, w * .04, w * .8, w * .92), Radius.circular(w * .08));
        c.drawRRect(r, fill..color = _blue);
        break;
      case 'round':
        c.drawCircle(ctr, w * .48, fill..color = _blue);
        c.drawCircle(ctr, w * .48, line..color = Colors.white..strokeWidth = w * .03);
        final rad = w * .26;
        for (var i = 0; i < 3; i++) {
          final a0 = -math.pi / 2 + i * 2 * math.pi / 3;
          const sweep = -1.45;
          c.drawArc(Rect.fromCircle(center: ctr, radius: rad), a0, sweep, false,
              line..color = Colors.white..strokeWidth = w * .07..strokeCap = StrokeCap.butt);
          final a = a0 + sweep;
          final p = ctr + Offset(math.cos(a), math.sin(a)) * rad;
          final tan = Offset(math.sin(a), -math.cos(a));
          final nor = Offset(math.cos(a), math.sin(a));
          c.drawPath(_poly([p + tan * (w * .11), p + nor * (w * .09), p - nor * (w * .09)]),
              fill..color = Colors.white);
        }
        break;
      default:
        // круглые знаки: speed, noentry, nopark, nostop
        final blue = k == 'nopark' || k == 'nostop';
        c.drawCircle(ctr, w * .48, fill..color = blue ? _blue : Colors.white);
        c.drawCircle(ctr, w * .43, line..color = _red..strokeWidth = w * .1);
        if (k == 'noentry') {
          c.drawCircle(ctr, w * .38, fill..color = _red);
          c.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(center: ctr, width: w * .64, height: w * .14), Radius.circular(w * .02)),
              fill..color = Colors.white);
        } else if (k == 'nopark') {
          c.drawLine(ctr + Offset(-w * .33, w * .33), ctr + Offset(w * .33, -w * .33),
              line..color = _red..strokeWidth = w * .09..strokeCap = StrokeCap.round);
        } else if (k == 'nostop') {
          final p = line..color = _red..strokeWidth = w * .09..strokeCap = StrokeCap.round;
          c.drawLine(ctr + Offset(-w * .3, w * .3), ctr + Offset(w * .3, -w * .3), p);
          c.drawLine(ctr + Offset(-w * .3, -w * .3), ctr + Offset(w * .3, w * .3), p);
        }
    }
  }

  @override
  bool shouldRepaint(_SignPainter old) => old.k != k;
}
