// Проверка живых данных OpenStreetMap тем же кодом, что в приложении.
// Запускается вручную или при изменении lib/sections.dart (sections.yml).
import 'package:flutter_test/flutter_test.dart';
import 'package:murspeed/sections.dart';
import 'package:murspeed/sources.dart';

void main() {
  for (final c in ['NL', 'BE', 'FR', 'DE']) {
    test('sections $c', () async {
      final j = await Overpass.run(
          '[out:json][timeout:170];area["ISO3166-1"="$c"]["admin_level"="2"]->.a;relation(area.a)["enforcement"="average_speed"];out body geom;',
          timeoutSec: 180);
      final els = j['elements'] as List;
      var exact = 0, rough = 0, noLim = 0, badLen = 0;
      final skip = <String>[], names = <String>[];
      for (final e in els) {
        final tags = (e['tags'] as Map?) ?? {};
        final s = SpeedSection.fromRelation(e as Map);
        if (s == null) {
          skip.add('${e['id']} ${tags['name'] ?? tags['description'] ?? ''}');
          continue;
        }
        s.exact ? exact++ : rough++;
        if (s.maxspeed == null) noLim++;
        final L = double.tryParse('${tags['length']}');
        if (s.exact && L != null && (s.length / L - 1).abs() > 0.03) {
          badLen++;
          names.add('LEN ${e['id']} ${s.name}: $L / ${s.length.round()}');
        }
        if (s.conditional != null) names.add('COND ${s.name}: ${s.maxspeed} | ${s.conditional}');
        if (c == 'NL') names.add('NL ${s.name} ${s.length.round()} m max ${s.maxspeed}');
      }
      print('SECT $c total=${els.length} exact=$exact rough=$rough skipped=${skip.length} nolimit=$noLim badlen=$badLen');
      for (final n in [...skip.map((x) => 'SKIP $x').take(15), ...names.take(120)]) {
        print('SECT   $n');
      }
    }, timeout: const Timeout(Duration(minutes: 12)));
  }
}
