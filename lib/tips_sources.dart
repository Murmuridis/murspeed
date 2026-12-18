import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Совет, подтянутый с сайта-источника: заголовок, короткая выдержка и ссылка на оригинал.
class WebTip {
  WebTip(this.title, this.text, this.link, this.source);
  final String title;
  final String text;
  final String link; // страница оригинала
  final String source; // адрес источника, который добавил пользователь

  Map<String, dynamic> toJson() => {'t': title, 'x': text, 'l': link, 'u': source};
  static WebTip fromJson(Map<String, dynamic> j) =>
      WebTip('${j['t'] ?? ''}', '${j['x'] ?? ''}', '${j['l'] ?? ''}', '${j['u'] ?? ''}');
}

/// Проверенные ленты (на 18.12.2026 отдавали рабочий RSS/Atom).
const kSuggestedSources = <(String, String, String)>[
  ('https://www.securite-routiere.gouv.fr/rss.xml', 'Sécurité Routière (FR)', 'официально, советы по безопасности, выходит редко'),
  ('https://www.gov.uk/government/organisations/driver-and-vehicle-standards-agency.atom', 'DVSA (UK)', 'официально, правила и проверки авто, на английском'),
  ('https://www.autoblog.nl/feed', 'Autoblog (NL)', 'новости авто на нидерландском, каждый день'),
  ('https://www.kolesa.ru/rss', 'КОЛЕСА.ру', 'новости и тест-драйвы на русском'),
  ('https://www.5koleso.ru/rss/', '5 колесо', 'новости и обзоры на русском'),
];

class TipsSources {
  TipsSources(this.sp);
  final SharedPreferences sp;

  List<String> sources = [];
  List<WebTip> tips = [];
  DateTime? fetchedAt;
  final Map<String, String> errors = {};

  static Future<TipsSources> load() async {
    final t = TipsSources(await SharedPreferences.getInstance());
    try {
      t.sources = [...?t.sp.getStringList('fuel_tipSources')];
      final raw = t.sp.getString('fuel_tipCache');
      if (raw != null) {
        t.tips = [for (final j in jsonDecode(raw) as List) WebTip.fromJson(j as Map<String, dynamic>)];
      }
      final ts = t.sp.getInt('fuel_tipCacheTs');
      if (ts != null) t.fetchedAt = DateTime.fromMillisecondsSinceEpoch(ts);
    } catch (_) {}
    return t;
  }

  bool get stale =>
      sources.isNotEmpty && (fetchedAt == null || DateTime.now().difference(fetchedAt!).inHours >= 24);

  static String normalize(String u) {
    var s = u.trim();
    if (s.isEmpty) return '';
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return '';
    return s;
  }

  Future<void> add(String url) async {
    if (!sources.contains(url)) sources.add(url);
    await sp.setStringList('fuel_tipSources', sources);
  }

  Future<void> remove(String url) async {
    sources.remove(url);
    tips.removeWhere((t) => t.source == url);
    errors.remove(url);
    await sp.setStringList('fuel_tipSources', sources);
    await _saveCache();
  }

  Future<void> _saveCache() async {
    await sp.setString('fuel_tipCache', jsonEncode([for (final t in tips) t.toJson()]));
    await sp.setInt('fuel_tipCacheTs', (fetchedAt ?? DateTime.now()).millisecondsSinceEpoch);
  }

  /// Обновляет все источники (или один). Ошибки по каждому сайту в [errors].
  Future<void> refresh({String? only}) async {
    final list = only == null ? [...sources] : [only];
    for (final u in list) {
      try {
        final got = await fetchSource(u);
        tips.removeWhere((t) => t.source == u);
        tips.addAll(got);
        errors.remove(u);
        if (got.isEmpty) errors[u] = 'не нашёл на странице советов или статей';
      } catch (e) {
        errors[u] = 'не удалось загрузить';
      }
    }
    fetchedAt = DateTime.now();
    await _saveCache();
  }
}

const _ua = 'Mozilla/5.0 (Android) MurFuel-Tips/1.0';

Future<http.Response> _get(String u) =>
    http.get(Uri.parse(u), headers: {'User-Agent': _ua, 'Accept': 'text/html,application/xml,application/rss+xml,*/*'})
        .timeout(const Duration(seconds: 15));

String _text(String s) {
  var t = (html_parser.parseFragment(s).text ?? '');
  if (t.contains('<') && t.contains('>')) t = html_parser.parseFragment(t).text ?? t;
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _cut(String t, int n) {
  if (t.length <= n) return t;
  var c = t.substring(0, n);
  final i = c.lastIndexOf(' ');
  if (i > n * 0.6) c = c.substring(0, i);
  return '$c…';
}

String _tag(String block, String name) {
  final m = RegExp('<$name(?:\\s[^>]*)?>(.*?)</$name>', dotAll: true, caseSensitive: false).firstMatch(block);
  if (m == null) return '';
  return m.group(1)!.replaceAll('<![CDATA[', '').replaceAll(']]>', '').trim();
}

bool _looksFeed(String body) {
  final h = body.trimLeft().toLowerCase();
  final head = h.length > 400 ? h.substring(0, 400) : h;
  return head.contains('<rss') || head.contains('<feed') || head.contains('<rdf:rdf');
}

List<WebTip> _parseFeed(String body, String src) {
  final out = <WebTip>[];
  final items = RegExp(r'<(item|entry)[\s>].*?</\1>', dotAll: true, caseSensitive: false).allMatches(body);
  for (final m in items) {
    final b = m.group(0)!;
    final title = _text(_tag(b, 'title'));
    var desc = _tag(b, 'description');
    if (desc.isEmpty) desc = _tag(b, 'summary');
    if (desc.isEmpty) desc = _tag(b, 'content:encoded');
    if (desc.isEmpty) desc = _tag(b, 'content');
    var link = _text(_tag(b, 'link'));
    if (link.isEmpty) {
      final lm = RegExp(r'<link[^>]*href="([^"]+)"', caseSensitive: false).firstMatch(b);
      link = lm?.group(1) ?? src;
    }
    final text = _cut(_text(desc), 300);
    if (title.length < 4) continue;
    out.add(WebTip(title, text, link, src));
    if (out.length >= 40) break;
  }
  return out;
}

List<WebTip> _parseHtml(String body, String src) {
  final doc = html_parser.parse(body);
  final base = Uri.parse(src);
  String abs(String? h) {
    if (h == null || h.isEmpty) return src;
    try {
      return base.resolve(h).toString();
    } catch (_) {
      return src;
    }
  }

  final out = <WebTip>[];
  for (final a in doc.querySelectorAll('article')) {
    final h = a.querySelector('h1,h2,h3,h4');
    final title = _text(h?.text ?? '');
    final p = a.querySelectorAll('p').map((e) => _text(e.text)).where((e) => e.length > 30).join(' ');
    if (title.length < 4 || p.length < 40) continue;
    out.add(WebTip(title, _cut(p, 300), abs(h?.querySelector('a')?.attributes['href']), src));
    if (out.length >= 40) return out;
  }
  if (out.isNotEmpty) return out;
  for (final h in doc.querySelectorAll('h2,h3')) {
    final title = _text(h.text);
    if (title.length < 4 || title.length > 140) continue;
    final buf = StringBuffer();
    dom.Element? n = h.nextElementSibling;
    while (n != null && !{'h1', 'h2', 'h3'}.contains(n.localName)) {
      if (n.localName == 'p' || n.localName == 'ul' || n.localName == 'ol') {
        buf.write('${_text(n.text)} ');
      }
      if (buf.length > 320) break;
      n = n.nextElementSibling;
    }
    final text = buf.toString().trim();
    if (text.length < 40) continue;
    out.add(WebTip(title, _cut(text, 300), abs(h.querySelector('a')?.attributes['href']), src));
    if (out.length >= 40) break;
  }
  return out;
}

Future<List<WebTip>> fetchSource(String url) async {
  final r = await _get(url);
  if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
  final body = utf8.decode(r.bodyBytes, allowMalformed: true);
  if (_looksFeed(body)) return _parseFeed(body, url);
  // сначала ищем ленту (RSS/Atom): надёжнее разбора вёрстки
  final doc = html_parser.parse(body);
  for (final l in doc.querySelectorAll('link')) {
    final rel = (l.attributes['rel'] ?? '').toLowerCase();
    final type = (l.attributes['type'] ?? '').toLowerCase();
    if (rel.contains('alternate') && (type.contains('rss') || type.contains('atom'))) {
      try {
        final fu = Uri.parse(url).resolve(l.attributes['href'] ?? '').toString();
        final fr = await _get(fu);
        if (fr.statusCode == 200) {
          final fb = utf8.decode(fr.bodyBytes, allowMalformed: true);
          if (_looksFeed(fb)) {
            final got = _parseFeed(fb, url);
            if (got.isNotEmpty) return got;
          }
        }
      } catch (_) {}
      break;
    }
  }
  return _parseHtml(body, url);
}
