import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:session11_quakes/main.dart';

class FakeHttpClient extends http.BaseClient {
  FakeHttpClient(this.handler);

  final Future<http.Response> Function(http.BaseRequest request) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}

const String feedXml = r'''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>気象庁 地震情報</title>
  <entry>
    <title>震源・震度情報 2024年1月1日 9時10分頃 令和6年能登半島地震について マグニチュード7.6 最大震度7</title>
    <link href="https://www.jma.go.jp/bosai/map.html#7/37.499/137.245/contents=hypo" />
    <id>https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml#20240101091000_0_VXSE51_000</id>
    <published>2024-01-01T00:10:00Z</published>
    <updated>2024-01-01T00:10:00Z</updated>
  </entry>
  <entry>
    <title>震源・震度情報 2024年1月2日 10時20分頃 石川県能登地方 マグニチュード6.1 最大震度5強</title>
    <link href="https://example.com/quake2" />
    <id>https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml#20240102102000_0_VXSE51_001</id>
    <published>2024-01-02T01:20:00Z</published>
    <updated>2024-01-02T01:20:00Z</updated>
  </entry>
  <entry>
    <title>震源・震度情報 2024年1月3日 11時30分頃 石川県能登地方 マグニチュード5.5 最大震度5弱</title>
    <link href="https://example.com/quake3" />
    <id>https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml#20240103113000_0_VXSE51_002</id>
    <published>2024-01-03T02:30:00Z</published>
    <updated>2024-01-03T02:30:00Z</updated>
  </entry>
  <entry>
    <title>震源・震度情報 2024年1月4日 12時40分頃 石川県能登地方 マグニチュード4.8 最大震度4</title>
    <link href="https://example.com/quake4" />
    <id>https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml#20240104124000_0_VXSE51_003</id>
    <published>2024-01-04T03:40:00Z</published>
    <updated>2024-01-04T03:40:00Z</updated>
  </entry>
  <entry>
    <title>震度速報 2024年1月5日 13時50分頃 石川県能登地方</title>
    <link href="https://example.com/quake5" />
    <id>https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml#20240105135000_0_VXSE51_004</id>
    <published>2024-01-05T04:50:00Z</published>
    <updated>2024-01-05T04:50:00Z</updated>
  </entry>
</feed>
''';

Quake makeQuake({double? magnitude, String title = '震源・震度情報 テスト'}) {
  return Quake(
    title: title,
    link: 'https://example.com/quake',
    published: '2024-01-01T00:00:00Z',
    magnitude: magnitude,
    code: 'test-code',
    updated: '2024-01-01T00:00:00Z',
  );
}
void main() {
  group('filterQuakesByMagnitude', () {
    test('returns all quakes when filter is all', () {
      final quakes = [
        makeQuake(magnitude: 7.6),
        makeQuake(magnitude: 4.8),
        makeQuake(magnitude: null),
      ];
      final result = filterQuakesByMagnitude(quakes, MagnitudeFilter.all);
      expect(result.length, 3);
    });

    test('returns only M5.0 or greater when filter is m5', () {
      final quakes = [
        makeQuake(magnitude: 7.6),
        makeQuake(magnitude: 6.1),
        makeQuake(magnitude: 5.5),
        makeQuake(magnitude: 5.0),
        makeQuake(magnitude: 4.8),
        makeQuake(magnitude: null),
      ];
      final result = filterQuakesByMagnitude(quakes, MagnitudeFilter.m5);
      expect(result.length, 4);
      expect(result.every((q) => q.magnitude! >= 5.0), isTrue);
    });

    test('returns only M6.0 or greater when filter is m6', () {
      final quakes = [
        makeQuake(magnitude: 7.6),
        makeQuake(magnitude: 6.1),
        makeQuake(magnitude: 6.0),
        makeQuake(magnitude: 5.5),
        makeQuake(magnitude: null),
      ];
      final result = filterQuakesByMagnitude(quakes, MagnitudeFilter.m6);
      expect(result.length, 3);
      expect(result.every((q) => q.magnitude! >= 6.0), isTrue);
    });

    test('returns only M7.0 or greater when filter is m7', () {
      final quakes = [
        makeQuake(magnitude: 7.6),
        makeQuake(magnitude: 7.0),
        makeQuake(magnitude: 6.1),
        makeQuake(magnitude: null),
      ];
      final result = filterQuakesByMagnitude(quakes, MagnitudeFilter.m7);
      expect(result.length, 2);
      expect(result.every((q) => q.magnitude! >= 7.0), isTrue);
    });

    test('excludes quakes with null magnitude when filter is not all', () {
      final quakes = [
        makeQuake(magnitude: null),
        makeQuake(magnitude: null),
        makeQuake(magnitude: 7.6),
      ];
      expect(
        filterQuakesByMagnitude(quakes, MagnitudeFilter.m5).length,
        1,
      );
      expect(
        filterQuakesByMagnitude(quakes, MagnitudeFilter.m6).length,
        1,
      );
      expect(
        filterQuakesByMagnitude(quakes, MagnitudeFilter.m7).length,
        1,
      );
    });
  });
  group('regression', () {
    test('extractMagnitude returns magnitude from title', () {
      expect(
        extractMagnitude('震源・震度情報 マグニチュード6.1 最大震度5強'),
        6.1,
      );
      expect(extractMagnitude('震度速報'), isNull);
    });

    test('parseQuakes parses feed entries', () {
      final quakes = parseQuakes(feedXml);
      expect(quakes.length, 5);
      expect(quakes[0].magnitude, 7.6);
      expect(quakes[0].code, '20240101091000_0_VXSE51_000');
      expect(quakes[4].magnitude, isNull);
    });

    test('fetchQuakes returns quakes from feed', () async {
      final client = FakeHttpClient(
        (request) async => http.Response(feedXml, 200),
      );
      final quakes = await fetchQuakes(client: client);
      expect(quakes.length, 5);
      expect(quakes[0].magnitude, 7.6);
      expect(quakes[0].code, '20240101091000_0_VXSE51_000');
    });

    test('fetchQuakes throws on non-200 response', () async {
      final client = FakeHttpClient(
        (request) async => http.Response('Not Found', 404),
      );
      expect(() => fetchQuakes(client: client), throwsException);
    });
  });
  testWidgets('shows ChoiceChip filters', (tester) async {
    final client = FakeHttpClient(
      (request) async => http.Response(feedXml, 200),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: QuakeListPage(client: client),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(find.text('全件'), findsOneWidget);
    expect(find.text('M5.0以上'), findsOneWidget);
    expect(find.text('M6.0以上'), findsOneWidget);
    expect(find.text('M7.0以上'), findsOneWidget);
    await tester.tap(find.text('M7.0以上'));
    await tester.pump();
    expect(find.textContaining('マグニチュード7.6'), findsOneWidget);
    expect(find.textContaining('マグニチュード6.1'), findsNothing);
  });
}

// END SESSION11 TEST
