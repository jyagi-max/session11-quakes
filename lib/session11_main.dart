import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// 気象庁の地震情報フィードから取得した1件分の地震を表す。
///
/// [title] はフィードに含まれる件名そのもの。
/// [link] は詳細ページへのリンク。
/// [published] は発表時刻（UTC表記）。
/// [magnitude] は件名から抽出したマグニチュード。
/// null のときは件名にマグニチュードが含まれていない。
/// [code] はフィードの entry id の末尾から抽出した識別子。
/// null のときは id から識別子を取り出せなかった。
/// [updated] はフィードの updated 値（ISO 8601 文字列）。
/// null のときはフィードに updated が含まれていない。
class Quake {
  const Quake({
    required this.title,
    required this.link,
    required this.published,
    required this.magnitude,
    required this.code,
    required this.updated,
  });

  final String title;
  final String link;
  final String published;
  final double? magnitude;
  final String? code;
  final String? updated;

  /// フィードの entry（Map）から [Quake] を作る。
  factory Quake.fromEntry(Map<String, dynamic> entry) {
    final title = entry['title'] as String? ?? '';
    final link = entry['link'] as String? ?? '';
    final published = entry['published'] as String? ?? '';
    final id = entry['id'] as String? ?? '';
    final updated = entry['updated'] as String?;
    return Quake(
      title: title,
      link: link,
      published: published,
      magnitude: extractMagnitude(title),
      code: extractCode(id),
      updated: updated,
    );
  }
}

/// フィードの Atom XML から [Quake] の一覧を作る。
///
/// パースに失敗した場合は空のリストを返す。
List<Quake> parseQuakes(String xmlText) {
  try {
    final entries = _extractEntries(xmlText);
    return entries.map(Quake.fromEntry).toList();
  } catch (_) {
    return <Quake>[];
  }
}

/// XML文字列から各 entry のフィールドを抜き出す。
///
/// Atomフィードの構造に依存し、entry 要素ごとに
/// title / link(href属性) / published / id / updated を読む。
List<Map<String, dynamic>> _extractEntries(String xmlText) {
  final entryPattern = RegExp(
    r'<entry>(.*?)</entry>',
    dotAll: true,
  );
  final titlePattern = RegExp(r'<title>(.*?)</title>', dotAll: true);
  final linkPattern = RegExp(r'''<link[^>]*href="([^"]*)"''');
  final publishedPattern = RegExp(
    r'<published>(.*?)</published>',
    dotAll: true,
  );
  final idPattern = RegExp(r'<id>(.*?)</id>', dotAll: true);
  final updatedPattern = RegExp(r'<updated>(.*?)</updated>', dotAll: true);

  final entries = <Map<String, dynamic>>[];
  for (final entryMatch in entryPattern.allMatches(xmlText)) {
    final entryXml = entryMatch.group(1) ?? '';
    final title = titlePattern.firstMatch(entryXml)?.group(1) ?? '';
    final link = linkPattern.firstMatch(entryXml)?.group(1) ?? '';
    final published = publishedPattern.firstMatch(entryXml)?.group(1) ?? '';
    final id = idPattern.firstMatch(entryXml)?.group(1) ?? '';
    final updated = updatedPattern.firstMatch(entryXml)?.group(1);
    entries.add({
      'title': _decodeXmlEntities(title),
      'link': link,
      'published': published,
      'id': id,
      'updated': updated,
    });
  }
  return entries;
}

/// XMLの実体参照をデコードする。
///
/// &amp; &lt; &gt; &quot; &apos; を置き換える。
/// 数値参照（&#...; / &#x...;）にも対応する。
String _decodeXmlEntities(String text) {
  var decoded = text
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");
  decoded = decoded.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!)),
  );
  decoded = decoded.replaceAllMapped(
    RegExp(r'&#x([0-9a-fA-F]+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  return decoded;
}
/// 件名からマグニチュードを抽出する。
///
/// 例: 「マグニチュード6.1」から 6.1 を返す。
/// 件名にマグニチュードが含まれていない場合は null を返す。
/// 全角数字や全角の小数点が含まれている場合も半角に正規化して抽出する。
double? extractMagnitude(String title) {
  final normalized = _toHalfWidth(title);
  final match = RegExp(r'マグニチュード\s*(\d+(?:\.\d+)?)').firstMatch(normalized);
  if (match == null) {
    return null;
  }
  return double.tryParse(match.group(1)!);
}

/// 全角数字・全角ピリオド・全角空白を半角に変換する。
///
/// マグニチュード抽出の前処理として使う。
String _toHalfWidth(String input) {
  const fullWidthDigits = '０１２３４５６７８９';
  const halfWidthDigits = '0123456789';
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final digitIndex = fullWidthDigits.indexOf(ch);
    if (digitIndex >= 0) {
      buffer.write(halfWidthDigits[digitIndex]);
    } else if (ch == '．') {
      buffer.write('.');
    } else if (ch == '　') {
      buffer.write(' ');
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

/// フィードの entry id から識別子を抽出する。
///
/// id の末尾が「/」で終わる場合や、末尾に識別子が無い場合は null を返す。
String? extractCode(String id) {
  final trimmed = id.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final parts = trimmed.split('/');
  final last = parts.isNotEmpty ? parts.last : '';
  if (last.isEmpty) {
    return null;
  }
  return last;
}

/// 「震度速報」の件名かどうかを判定する。
bool isIntensityReport(String title) => title.contains('震度速報');

/// 「震源・震度情報」の件名かどうかを判定する。
bool isHypocenterReport(String title) => title.contains('震源・震度情報');

/// 件名から震度を抽出する。
///
/// 例: 「最大震度5弱」から「5弱」を返す。
/// 件名に震度が含まれていない場合は null を返す。
String? extractIntensity(String title) {
  final match = RegExp(r'最大震度\s*([0-9０-９]+[弱強]?)').firstMatch(title);
  if (match == null) {
    return null;
  }
  final raw = match.group(1)!;
  const fullWidthDigits = '０１２３４５６７８９';
  const halfWidthDigits = '0123456789';
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final ch = String.fromCharCode(rune);
    final digitIndex = fullWidthDigits.indexOf(ch);
    if (digitIndex >= 0) {
      buffer.write(halfWidthDigits[digitIndex]);
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

/// 震度の文字列を並べ替え用の数値に変換する。
///
/// 「7」「6強」「6弱」「5強」「5弱」「4」「3」「2」「1」の順に
/// 大きい値になるよう変換する。不明な値（null や空文字）は 0 とする。
/// 震度7に弱・強の区別はない。
double intensityRank(String? intensity) {
  switch (intensity) {
    case '7':
      return 7.0;
    case '6強':
      return 6.5;
    case '6弱':
      return 6.0;
    case '5強':
      return 5.5;
    case '5弱':
      return 5.0;
    case '4':
      return 4.0;
    case '3':
      return 3.0;
    case '2':
      return 2.0;
    case '1':
      return 1.0;
    default:
      return 0.0;
  }
}

/// 震度の表示用の色を返す。
///
/// 震度7は紫、6強は赤、6弱は濃いオレンジ、5強はオレンジ、
/// 5弱は黄色、それ以外はグレー。
Color intensityColor(String? intensity) {
  switch (intensity) {
    case '7':
      return Colors.purple;
    case '6強':
      return Colors.red;
    case '6弱':
      return Colors.deepOrange;
    case '5強':
      return Colors.orange;
    case '5弱':
      return Colors.amber;
    default:
      return Colors.grey;
  }
}
/// [published]（UTC表記）を日本時間の表示用文字列に変換する。
///
/// 例: "2024-01-01T00:00:00Z" -> "2024/01/01 09:00"。
/// パースできない文字列の場合は元の文字列をそのまま返す。
String formatPublished(String published) {
  try {
    final utc = DateTime.parse(published);
    final jst = utc.toLocal().add(const Duration(hours: 9));
    final y = jst.year.toString().padLeft(4, '0');
    final m = jst.month.toString().padLeft(2, '0');
    final d = jst.day.toString().padLeft(2, '0');
    final hh = jst.hour.toString().padLeft(2, '0');
    final mm = jst.minute.toString().padLeft(2, '0');
    return '$y/$m/$d $hh:$mm';
  } catch (_) {
    return published;
  }
}

/// 発表時刻（UTC表記）から「X時間前」「X分前」などの相対表示を作る。
///
/// [now] を省略した場合は現在時刻を使う。
/// 未来の時刻の場合は「たった今」を返す。
/// パースできない文字列の場合は空文字を返す。
String relativeTime(String published, {DateTime? now}) {
  try {
    final utc = DateTime.parse(published);
    final current = now ?? DateTime.now().toUtc();
    final diff = current.difference(utc);
    if (diff.isNegative) {
      return 'たった今';
    }
    if (diff.inMinutes < 1) {
      return 'たった今';
    }
    if (diff.inHours < 1) {
      return '${diff.inMinutes}分前';
    }
    if (diff.inDays < 1) {
      return '${diff.inHours}時間前';
    }
    if (diff.inDays < 30) {
      return '${diff.inDays}日前';
    }
    final months = diff.inDays ~/ 30;
    if (months < 12) {
      return '$monthsか月前';
    }
    final years = diff.inDays ~/ 365;
    return '$years年前';
  } catch (_) {
    return '';
  }
}

/// マグニチュードによる絞り込み条件を表す。
///
/// [all] は全件表示、[m5] は M5.0以上、[m6] は M6.0以上、
/// [m7] は M7.0以上を表す。
enum MagnitudeFilter { all, m5, m6, m7 }

/// [MagnitudeFilter] に対応する表示ラベルを返す。
String magnitudeFilterLabel(MagnitudeFilter filter) {
  switch (filter) {
    case MagnitudeFilter.all:
      return '全件';
    case MagnitudeFilter.m5:
      return 'M5.0以上';
    case MagnitudeFilter.m6:
      return 'M6.0以上';
    case MagnitudeFilter.m7:
      return 'M7.0以上';
  }
}

/// [MagnitudeFilter] に対応する下限値を返す。
///
/// [MagnitudeFilter.all] の場合は null を返す。
double? magnitudeFilterThreshold(MagnitudeFilter filter) {
  switch (filter) {
    case MagnitudeFilter.all:
      return null;
    case MagnitudeFilter.m5:
      return 5.0;
    case MagnitudeFilter.m6:
      return 6.0;
    case MagnitudeFilter.m7:
      return 7.0;
  }
}

/// 地震一覧を [MagnitudeFilter] で絞り込む。
///
/// [MagnitudeFilter.all] の場合は全件をそのまま返す。
/// それ以外の場合はマグニチュードが下限値以上のものだけを返す。
/// マグニチュードが不明（null）のものは除外される。
List<Quake> filterQuakesByMagnitude(
  List<Quake> quakes,
  MagnitudeFilter filter,
) {
  final threshold = magnitudeFilterThreshold(filter);
  if (threshold == null) {
    return List<Quake>.from(quakes);
  }
  return quakes
      .where((q) => q.magnitude != null && q.magnitude! >= threshold)
      .toList();
}
/// 気象庁の地震情報フィードのURL。
const String quakeFeedUrl =
    'https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml';

/// 気象庁の地震情報フィードを取得して [Quake] の一覧を返す。
///
/// 取得やパースに失敗した場合は例外を投げる。
Future<List<Quake>> fetchQuakes({http.Client? client}) async {
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient.get(Uri.parse(quakeFeedUrl));
    if (response.statusCode != 200) {
      throw Exception('フィードの取得に失敗しました: ${response.statusCode}');
    }
    final text = utf8.decode(response.bodyBytes);
    return parseQuakes(text);
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }
}

void main() {
  runApp(const QuakeApp());
}

/// 地震情報一覧アプリのルートウィジェット。
class QuakeApp extends StatelessWidget {
  const QuakeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '地震情報',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red),
        useMaterial3: true,
      ),
      home: const QuakeListPage(),
    );
  }
}

/// 地震情報の一覧を表示するページ。
///
/// 起動時に気象庁のフィードを取得し、取得中はローディング表示、
/// 失敗時はエラーメッセージと再試行ボタンを表示する。
/// 一覧は発表時刻の新しい順に並べ替えて表示する。
/// マグニチュードによる絞り込み（ChoiceChip）を提供する。
class QuakeListPage extends StatefulWidget {
  const QuakeListPage({super.key});

  @override
  State<QuakeListPage> createState() => _QuakeListPageState();
}

class _QuakeListPageState extends State<QuakeListPage> {
  List<Quake> _quakes = [];
  bool _isLoading = true;
  String? _errorMessage;
  MagnitudeFilter _filter = MagnitudeFilter.all;

  @override
  void initState() {
    super.initState();
    _loadQuakes();
  }

  Future<void> _loadQuakes() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final quakes = await fetchQuakes();
      quakes.sort((a, b) => b.published.compareTo(a.published));
      setState(() {
        _quakes = quakes;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'データの取得に失敗しました。\n$e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredQuakes = filterQuakesByMagnitude(_quakes, _filter);
    return Scaffold(
      appBar: AppBar(
        title: const Text('地震情報'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_errorMessage!),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadQuakes,
                        child: const Text('再試行'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Wrap(
                        spacing: 8,
                        children: MagnitudeFilter.values.map((filter) {
                          return ChoiceChip(
                            label: Text(magnitudeFilterLabel(filter)),
                            selected: _filter == filter,
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _filter = filter;
                                });
                              }
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    Expanded(
                      child: filteredQuakes.isEmpty
                          ? const Center(child: Text('地震情報がありません'))
                          : RefreshIndicator(
                              onRefresh: _loadQuakes,
                              child: ListView.builder(
                                itemCount: filteredQuakes.length,
                                itemBuilder: (context, index) {
                                  final quake = filteredQuakes[index];
                                  final intensity = extractIntensity(
                                    quake.title,
                                  );
                                  final relative = relativeTime(
                                    quake.published,
                                  );
                                  return ListTile(
                                    leading: intensity != null
                                        ? CircleAvatar(
                                            backgroundColor:
                                                intensityColor(intensity),
                                            child: Text(
                                              intensity,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          )
                                        : const CircleAvatar(
                                            child: Icon(Icons.public),
                                          ),
                                    title: Text(quake.title),
                                    subtitle: Text(
                                      '${formatPublished(quake.published)}'
                                      '${relative.isNotEmpty ? '（$relative）' : ''}'
                                      '${quake.magnitude != null ? ' M${quake.magnitude}' : ''}',
                                    ),
                                    onTap: () {
                                      if (quake.link.isNotEmpty) {
                                        Clipboard.setData(
                                          ClipboardData(text: quake.link),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('リンクをコピーしました'),
                                          ),
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}

// END SESSION11 MAIN
