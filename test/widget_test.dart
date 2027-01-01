import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';

import 'package:feyye_ousal/alerts.dart';
import 'package:feyye_ousal/directions.dart';
import 'package:feyye_ousal/drive.dart' hide Step;
import 'package:feyye_ousal/drive.dart' as d show Step;
import 'package:feyye_ousal/intro.dart';
import 'package:feyye_ousal/net.dart';
import 'package:feyye_ousal/update.dart';
import 'package:feyye_ousal/history.dart';
import 'package:feyye_ousal/map_style.dart';
import 'package:feyye_ousal/models.dart';
import 'package:feyye_ousal/search.dart';
import 'package:feyye_ousal/places.dart';
import 'package:feyye_ousal/from_to.dart';
import 'package:feyye_ousal/settings.dart';
import 'package:feyye_ousal/shops.dart';
import 'package:feyye_ousal/trip.dart';
import 'package:feyye_ousal/voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 12);
  Map<String, dynamic> point(DateTime expires) => {
        'name': 'خلدة', 'lat': 33.785, 'lng': 35.476, 'status': 'closed', 'source': 'LBCI',
        'title': 't', 'url': 'u', 'publishedAt': now.toIso8601String(),
        'expiresAt': expires.toIso8601String(),
      };

  test('expired points are hidden and staleness is detected', () {
    final data = NewsData.fromJson({
      'points': [
        point(now.add(const Duration(hours: 1))),
        point(now.subtract(const Duration(minutes: 1))),
      ],
      'sources': {
        'LBCI': {'ok': true, 'lastSuccessAt': now.toIso8601String()},
      },
    }, now: now);
    expect(data.points.length, 1);
    expect(data.points.first.isClosed, isTrue);
    expect(data.isStale(now.add(const Duration(minutes: 30))), isFalse);
    expect(data.isStale(now.add(const Duration(hours: 2))), isTrue);
  });

  test('road lines and counts', () {
    final p = NewsPoint.fromJson({...point(now), 'road': [[[33.1, 35], [33.2, 35.1]]]});
    expect(p.road.first.last, [33.2, 35.1]);
    expect(closedCount(2), 'طريقان مقطوعتان');
    expect(closedCount(3), '3 طرقات مقطوعة');
  });

  test('quiet style: Arabic names, no shops, roads recoloured', () {
    final out = jsonDecode(quietStyle(jsonEncode({
      'layers': [
        {'id': 'background', 'type': 'background', 'paint': {'background-color': '#000'}},
        {'id': 'poi_r1', 'type': 'symbol'},
        {'id': 'road_motorway', 'type': 'line', 'source-layer': 'transportation', 'paint': <String, dynamic>{}},
        {'id': 'label_city', 'type': 'symbol', 'source-layer': 'place', 'layout': {'text-field': 'x'}},
      ],
    }))) as Map<String, dynamic>;
    final layers = out['layers'] as List;
    expect(layers.length, 4);
    expect(layers[2]['paint']['line-color'], '#FBDD8E');
    expect(layers[3]['layout']['text-field'][0], 'coalesce');
  });

  group('my route', () {
    // Tari2 shmel-jnoub 3a khat tool 35.50, w 0.001 daraje 3ard = 111 metr.
    final route = [[33.80, 35.50], [33.90, 35.50]];
    test('closure along the route', () => expect(
        hitOn(route, lat: 33.85, lng: 35.5001, road: [[[33.848, 35.5001], [33.852, 35.5001]]]), Hit.onRoute));
    test('a road that only crosses it is near, not on it', () => expect(
        hitOn(route, lat: 33.85, lng: 35.502, road: [[[33.85, 35.497], [33.85, 35.503]]]), Hit.near));
    test('parallel road 200 m away is near', () => expect(
        hitOn(route, lat: 33.85, lng: 35.5022, road: [[[33.848, 35.5022], [33.852, 35.5022]]]), Hit.near));
    test('far away', () => expect(hitOn(route, lat: 33.85, lng: 35.53), isNull));
    test('no road shape', () {
      expect(hitOn(route, lat: 33.85, lng: 35.5005), Hit.onRoute);
      // 3aleme b3ide ~110 metr, metel khalde.
      expect(hitOn(route, lat: 33.85, lng: 35.5012), Hit.onRoute);
      expect(hitOn(route, lat: 33.85, lng: 35.504), Hit.near);
    });
    test('a whole city is never "on" the route', () =>
        expect(hitOn(route, lat: 33.85, lng: 35.5, isArea: true), Hit.near));
    test('parses routes and survives saving', () {
      final routes = Trip.parseRoutes(
          '{"routes":[{"geometry":{"coordinates":[[35.5,33.8],[35.5,33.9]]}},{"geometry":{"coordinates":[[35.6,33.8],[35.5,33.9]]}}]}');
      expect(routes.first.first, [33.8, 35.5]);
      final t = Trip(from: (lat: 33.8, lng: 35.5), to: (lat: 33.9, lng: 35.5), routes: routes).next();
      final back = Trip.fromJson(jsonDecode(jsonEncode({
        'home': [t.from.lat, t.from.lng], 'work': [t.to.lat, t.to.lng], 'routes': t.routes, 'chosen': t.chosen,
      })) as Map<String, dynamic>);
      expect(back.chosen, 1);
      expect(back.next().chosen, 0);
    });
  });

  test('place search: Lebanon only, no duplicates, readable area', () {
    Map<String, dynamic> f(Map<String, dynamic> p) => {
          'geometry': {'coordinates': [35.48, 33.896]},
          'properties': p,
        };
    final found = parsePlaces(jsonEncode({
      'features': [
        f({'name': 'الحمرا', 'city': 'بيروت', 'countrycode': 'LB', 'type': 'district'}),
        f({'name': 'الحمرا', 'city': 'بيروت', 'countrycode': 'LB', 'type': 'district'}),
        f({'name': 'دمشق', 'countrycode': 'SY', 'type': 'city'}),
        f({'street': 'شارع بلس', 'housenumber': '5', 'city': 'بيروت', 'countrycode': 'LB', 'type': 'house'}),
      ],
    }));
    expect(found.map((p) => p.name), ['الحمرا', 'شارع بلس 5']);
    expect(found.first.area, 'بيروت');
    expect(found.first.spot.lat, 33.896);
  });

  test('archive: today, repeats and three languages', () {
    Map<String, dynamic> e(String id, DateTime closed, [DateTime? opened]) => {
          'id': id, 'name': 'سليم سلام', 'closedAt': closed.toUtc().toIso8601String(),
          'lastNewsAt': closed.toUtc().toIso8601String(), 'openedAt': opened?.toUtc().toIso8601String(),
          'source': 'لبنان24', 'title': 't', 'url': 'u',
        };
    final noon = DateTime(2026, 12, 26, 12);
    final h = History.fromJson({
      'since': null,
      'events': [
        e('khalde', noon.subtract(const Duration(hours: 1))),
        e('salim-salam', DateTime(2026, 12, 25, 23, 15), DateTime(2026, 12, 26, 2)),
        e('salim-salam', DateTime(2026, 12, 22, 21)),
        e('ring', DateTime(2026, 12, 10)),
      ],
    });
    expect(h.today(noon).length, 2);
    expect(h.times('salim-salam', 7, noon), 2);
    expect(h.lastDays(7, noon).length, 3);
    expect(todaySummary(h.today(noon)), 'طريقان في أخبار القطع اليوم. أعيد فتح: 1.');
    settings.lang = AppLang.en;
    expect(h.events[1].name, 'Salim Salam');
    expect(closedCount(3), '3 closed roads');
    settings.lang = AppLang.ar;
  });

  test('dark map style recolours land and labels', () {
    final out = jsonDecode(quietStyle(jsonEncode({
      'layers': [
        {'id': 'background', 'type': 'background'},
        {'id': 'natural_earth', 'type': 'raster'},
        {'id': 'label_city', 'type': 'symbol', 'source-layer': 'place', 'layout': <String, dynamic>{}},
      ],
    }), dark: true, lang: 'en')) as Map<String, dynamic>;
    final layers = out['layers'] as List;
    expect(layers.length, 2);
    expect(layers[0]['paint']['background-color'], '#1E2730');
    expect(layers[1]['layout']['text-field'][1], ['get', 'name:en']);
  });

  test('headlines come without the outlet name', () {
    expect(plainTitle('مراسل الجديد: مناصرو حزب الله يقطعون طريق سليم سلام'), 'مناصرو حزب الله يقطعون طريق سليم سلام');
    expect(plainTitle('"لبنان24": قطع السير تحت جسر شتورة'), 'قطع السير تحت جسر شتورة');
    expect(plainTitle('قطع طريق خلدة - القناة 23'), 'قطع طريق خلدة');
    expect(plainTitle('محتجون: قطع طريق المطار'), 'محتجون: قطع طريق المطار');
    expect(plainTitle('قطع الطريق في المدن الساحلية'), 'قطع الطريق في المدن الساحلية');
  });

  group('addresses', () {
    Address p(String id, double lat, String name) => Address(id: id, name: name, spot: (lat: lat, lng: 35.5));
    Trip t(Address a, Address b) => Trip(from: a.spot, to: b.spot, routes: [
          [[a.spot.lat, 35.5], [b.spot.lat, 35.5]],
        ]);
    final a = p('a', 33.80, 'خلدة'), b = p('b', 33.90, 'الحمرا'), c = p('c', 33.95, 'الدورة');
    Saved used(List<Address> all) => all.fold(const Saved(), (s, x) => s.use(x).$1);

    test('last used comes first and is never listed twice', () {
      final s = used([a, b, c, a]);
      expect(s.places.map((x) => x.id), ['a', 'c', 'b']);
      final (again, same) = s.use(Address(id: 'new', name: 'الحمرا', spot: (lat: 33.9001, lng: 35.5)));
      expect(same.id, 'b');
      expect(again.places.map((x) => x.id), ['b', 'a', 'c']);
    });
    test('the list stays short, but a watched route keeps its addresses', () {
      var s = used([a, b]).watch((from: 'a', to: 'b'), true, t(a, b));
      for (var i = 0; i < 30; i++) {
        s = s.use(p('x$i', 34 + i / 100, 'x$i')).$1;
      }
      expect(s.places.length, Saved.most + 2);
      expect(s.daily.length, 1);
      expect(s.inUse(a), isTrue);
      expect(s.watch((from: 'a', to: 'b'), false).trips, isEmpty);
    });
    test('deleting an address drops its route', () {
      final s = used([a, b, c]).watch((from: 'a', to: 'b'), true, t(a, b));
      expect(s.remove(c).daily.length, 1);
      expect(s.remove(a).watched, isEmpty);
    });
    test('old home and work become plain addresses, alerts kept', () {
      final old = jsonDecode(jsonEncode({
        'places': [
          {'id': 'h', 'kind': 'home', 'name': '', 'lat': 33.8, 'lng': 35.5},
          {'id': 'v', 'kind': 'home', 'name': 'الضيعة', 'lat': 34.2, 'lng': 35.5},
          {'id': 'w', 'kind': 'work', 'name': '', 'lat': 33.9, 'lng': 35.5},
        ],
        'trips': [t(a, b)],
        'home': null,
        'work': 'w',
      })) as Map<String, dynamic>;
      final s = Saved.fromJson(old, alerts: true);
      expect(s.daily.length, 1);
      expect(s.missing, isEmpty);
      expect(Saved.fromJson(old).watched, isEmpty);
      final shops = [Shop('ABC', '', 'x', 'shop', (lat: 33.8005, lng: 35.5), 1), Shop('Far', '', 'x', 'shop', (lat: 33.91, lng: 35.5), 1)];
      expect(s.named(shops).places.map((x) => x.label), ['قرب ABC', 'الضيعة', 'نقطة على الخريطة']);
      final again = Saved.fromJson(jsonDecode(jsonEncode(s)) as Map<String, dynamic>);
      expect(again.watched, s.watched);
      expect(again.daily.length, 1);
    });
    test('the preview version and the very first one are read too', () {
      final s = Saved.fromJson(jsonDecode(jsonEncode({
        'places': [{'id': 'h', 'name': 'البيت', 'lat': 33.8, 'lng': 35.5}, {'id': 'd', 'name': 'الدورة', 'lat': 33.9, 'lng': 35.5}],
        'trips': [t(a, b)], 'from': 'h', 'to': 'd', 'watched': [['h', 'd']],
      })) as Map<String, dynamic>);
      expect(s.places.map((x) => x.label), ['نقطة على الخريطة', 'الدورة']);
      expect(s.daily.length, 1);
      expect(Saved.fromOldTrip(t(a, b), alerts: true).daily.length, 1);
    });
    testWidgets('the bar and its drop-down list', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: Column(children: [
        FromToBar(from: Address.here, to: null, open: End.to, busy: false, onOpen: (e) => log.add('open ${e.name}'), onSwap: () => log.add('swap'), onClear: null),
        AddressList(end: End.to, saved: used([a]), near: () => null, onPick: (x) => log.add('pick ${x.label}'), onMap: () => log.add('map'), onRemove: (x) => log.add('remove ${x.label}')),
      ])))));
      expect(find.text('موقعي الآن'), findsNWidgets(2));
      expect(find.text('اختر العنوان'), findsOneWidget);
      expect(find.text('خلدة'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(End.from)));
      await tester.tap(find.text('اختر من الخريطة'));
      await tester.tap(find.text('خلدة'));
      await tester.tap(find.byTooltip('احذف خلدة'));
      await tester.tap(find.text('الحمرا'));
      await tester.tap(find.byTooltip('اعكس الطريق'));
      expect(log, ['open from', 'map', 'pick خلدة', 'remove خلدة', 'pick الحمرا', 'swap']);
      expect(find.textContaining('البيت'), findsNothing);
      expect(find.textContaining('العمل'), findsNothing);
    });
  });

  group('Lebanese voice', () {
    const fresh = NewsState.fresh;
    test('counts and names', () {
      expect(lebanese(state: fresh, closed: ['خلدة'], checked: const Duration(minutes: 2)),
          'في طريق وحدة مقطوعة: خلدة. آخر مرة فحصنا الأخبار من دقيقتين.');
      expect(lebanese(state: fresh, closed: ['خلدة', 'سليم سلام']), 'في طريقين مقطوعين: خلدة، وسليم سلام.');
      expect(lebanese(state: fresh, closed: ['ا', 'ب', 'ج']), startsWith('في تلات طرقات مقطوعة'));
      expect(lebanese(state: fresh, closed: [for (var i = 0; i < 12; i++) '$i']), startsWith('في 12 طريق مقطوعة'));
    });
    test('your route', () {
      expect(lebanese(state: fresh, closed: ['خلدة'], route: true, on: ['خلدة'], arrive: const Duration(minutes: 65)),
          'انتبه! الطريق مقطوعة عند خلدة. بدك تقريباً ساعة وخمس دقايق لتوصل.');
    });
    test('never says a road is clear, and says when news is old', () {
      expect(lebanese(state: fresh, closed: [], route: true), contains('ما بيعني إنها سالكة'));
      expect(lebanese(state: NewsState.offline, closed: []), contains('ما منعرف وضع الطرقات'));
      expect(lebanese(state: NewsState.failed, closed: ['خلدة']), contains('قديمة'));
    });
  });

  group('shops', () {
    final all = parseShops(File('assets/places.tsv').readAsStringSync());
    String first(String q) => findShops(all, q, near: (lat: 33.87, lng: 35.51)).first.name;
    test('the whole list reads', () => expect(all.length, greaterThan(35000)));
    test('company found however it is typed', () {
      for (final q in ['iisesolutions', 'IIS E-Solutions', 'iis e solutions', 'i.i.s e solutions']) {
        expect(first(q), startsWith('IIS E-Solutions'));
      }
    });
    test('name plus area', () => expect(first('spinneys saida'), 'Spinneys Saida'));
    test('nothing for nonsense', () => expect(findShops(all, 'zzqqxxkk'), isEmpty));
    test('only what is on screen', () {
      final f = shopsAround(all, south: 33.89, north: 33.90, west: 35.48, east: 35.49)['features'] as List;
      expect(f.length, inInclusiveRange(20, 350));
    });
    test('an area with that name comes before shops, twins once', () {
      const at = (lat: 33.896, lng: 35.482);
      final shops = [Shop('Hamra Cafe', '', '', 'cafe', at, 1), Shop('Books', '', '', 'shop', at, 1)];
      final found = mergeFound('hamra', shops, [Place('Books', '', at, 16.5), Place('Hamra', '', at, 15)]);
      expect(found.map((p) => p.name), ['Hamra', 'Hamra Cafe', 'Books']);
      final arabic = mergeFound('hamra', shops, [Place('Hamra Gardens', '', at, 16.5), Place('الحمراء', '', at, 15)]);
      expect(arabic.first.name, 'الحمراء');
      final exact = mergeFound('hamra cafe', shops, [Place('الحمراء', '', at, 15)]);
      expect(exact.first.name, 'Hamra Cafe');
    });
  });

  group('directions', () {
    const Spot a = (lat: 33.80, lng: 35.50), b = (lat: 33.90, lng: 35.50);
    RoadOption at(double lng, double seconds) => RoadOption([[33.80, lng], [33.90, lng]], seconds, 11);
    Closure closure(double lng) => (lat: 33.85, lng: lng, road: [[[33.848, lng], [33.852, lng]]]);
    Future<Directions> plan(List<Closure> closures, Ask ask) =>
        Directions.plan(a, b, 'x', closures, ask: ask, pause: Duration.zero);

    test('nothing closed: one question, usual route first', () async {
      var asked = 0;
      final d = await plan([closure(35.60)], (_, _, _) async {
        asked++;
        return [at(35.50, 600), at(35.52, 700)];
      });
      expect(asked, 1);
      expect(d.options.map((o) => o.seconds), [600, 700]);
    });
    test('closed: goes around, then around the closure on the detour too', () async {
      final sent = <int>[];
      final d = await plan([closure(35.50), closure(35.52)], (_, _, avoid) async {
        sent.add(avoid.length);
        return switch (sent.length) { 1 => [at(35.50, 600)], 2 => [at(35.52, 700)], _ => [at(35.54, 800)] };
      });
      expect(sent.first, 0);
      expect(sent[2], greaterThan(sent[1]));
      expect(d.options.map((o) => o.seconds), [800, 600]);
      expect(d.route.first[1], 35.54);
    });
    test('no way around: the closed route is still shown', () async {
      final d = await plan([closure(35.50)],
          (_, _, avoid) async => avoid.isEmpty ? [at(35.50, 600)] : throw NoRoute());
      expect(d.options.length, 1);
    });
    test('a lane right beside the closed road is avoided too', () async {
      // 0.0002 daraje = ~18 metr.
      var asked = 0;
      final d = await plan([closure(35.50)], (_, _, avoid) async {
        asked++;
        return [at(asked == 1 ? 35.50 : avoid.any((p) => p.lng == 35.5002) ? 35.52 : 35.5002, 600.0 + asked)];
      });
      expect(asked, 3);
      expect(d.route.first[1], 35.52);
    });
    test('a closure with no road shape is avoided on the road itself', () async {
      final d = await plan([(lat: 33.85, lng: 35.5012, road: const [])], (_, _, avoid) async =>
          [avoid.where((p) => p.lng == 35.50).length > 1 ? at(35.53, 900) : at(35.50, 600)]);
      expect(d.options.map((o) => o.seconds), [900, 600]);
    });
    test('points to avoid: on the road, at most 50', () {
      final few = Directions.avoidPoints([closure(35.50)]);
      expect(few.length, inInclusiveRange(4, 7));
      expect(few.every((p) => p.lng == 35.50), isTrue);
      expect(Directions.thin(Directions.avoidPoints([for (var i = 0; i < 30; i++) closure(35.5 + i / 100)])).length, 50);
    });
    test('reads the server answer', () {
      // [33.826, 35.493] w [33.827, 35.492], 6 arkam.
      expect(Directions.decodeShape('_lqo_AogiubAo}@n}@'), [[33.826, 35.493], [33.827, 35.492]]);
      final o = Directions.parse(jsonEncode({
        'trip': {'legs': [{'shape': '_lqo_AogiubAo}@n}@'}], 'summary': {'time': 942.7, 'length': 5.6}},
        'alternates': [
          {'trip': {'legs': [{'shape': '_lqo_AogiubAo}@n}@'}], 'summary': {'time': 1172, 'length': 6}}},
        ],
      }));
      expect(o.map((x) => x.km), [5.6, 6]);
      expect(duration(o.first.seconds), '16 د');
      expect(duration(4800), '1 س 20 د');
    });
  });

  group('driving', () {
    // Dghre la foo2 ~1100 m, yamin ~1000 m, w ba3da shmel ~550 m.
    final line = [[33.80, 35.50], [33.81, 35.50], [33.81, 35.511], [33.815, 35.511]];
    final steps = d.Step.parse([
      {'type': 1, 'begin_shape_index': 0},
      {'type': 10, 'begin_shape_index': 1, 'street_names': ['M51', 'شارع الجيش']},
      {'type': 8, 'begin_shape_index': 1},
      {'type': 15, 'begin_shape_index': 2, 'street_names': ['شارع 76']},
      {'type': 4, 'begin_shape_index': 3},
    ], 0);
    List<String> drive(Drive x, List<Spot> path) => [for (final p in path) ?x.update(p, speed: 12).say];
    List<Spot> along(List<List<double>> l) => [for (final p in densify(l, 12)) (lat: p[0], lng: p[1])];

    test('reads turns, skips what changes nothing, no road numbers', () {
      expect(steps.map((s) => s.turn), [Turn.right, Turn.left, Turn.arrive]);
      expect(steps.map((s) => s.street), ['شارع الجيش', '', '']);
      expect(steps.first.text, 'انعطف يميناً إلى شارع الجيش');
    });
    test('each turn is said early, then at the turn, once', () {
      expect(drive(Drive(line, steps), along(line)), [
        'بعد 250 متر، لِفّ عاليمين عَ شارع الجيش',
        'لِفّ عاليمين عَ شارع الجيش',
        'بعد 250 متر، لِفّ عالشمال',
        'لِفّ عالشمال',
        'صرت قريب. بعد 250 متر بتوصل',
        'وصلت. الحمدلله عالسلامة',
      ]);
    });
    test('progress, bearing and off the route', () {
      final x = Drive(line, steps, seconds: 300);
      final start = x.update((lat: 33.80, lng: 35.5001));
      expect(start.off, lessThan(12));
      expect(start.toNext, closeTo(1112, 5));
      expect(start.bearing, closeTo(0, 1));
      for (final p in along(line.sublist(0, 2))) {
        x.update(p, speed: 12);
      }
      final after = x.update((lat: 33.81, lng: 35.505), speed: 12);
      expect(after.bearing, closeTo(90, 1));
      expect(after.next!.turn, Turn.left);
      expect(x.secondsLeft(after.left), lessThan(200));
      expect(x.ahead.length, 3);
      expect(x.update((lat: 33.805, lng: 35.506)).off, greaterThan(400));
      expect(after.arrived, isFalse);
    });
    test('two turns close together are said together', () {
      final l = [[33.80, 35.50], [33.81, 35.50], [33.81, 35.5003], [33.815, 35.5003]];
      final said = drive(Drive(l, [const d.Step(Turn.right, 1), const d.Step(Turn.left, 2)]), along(l));
      expect(said[1], 'لِفّ عاليمين، وبعدا لِفّ عالشمال');
      expect(said.where((t) => t.contains('الشمال')).length, 1);
    });
    test('a road that comes back beside itself does not jump ahead', () {
      final l = [[33.80, 35.50], [33.82, 35.50], [33.82, 35.5002], [33.80, 35.5002]];
      final x = Drive(l, const []);
      for (final p in along(l.sublist(0, 2)).take(40)) {
        x.update(p, speed: 12);
      }
      expect(x.done, lessThan(600));
    });
    test('roundabouts', () => expect(lebaneseStep(const d.Step(Turn.roundabout, 0, exit: 2), 1500), 'بعد كيلومتر ونص، عالدوّار، خود المخرج التاني'));
  });

  test('new version: only a newer build that was not skipped', () {
    const body = '{"build": 20, "version": "0.11.0"}';
    expect(AppUpdate.parse(body, current: 19)?.version, '0.11.0');
    expect(AppUpdate.parse(body, current: 20), isNull);
    expect(AppUpdate.parse(body, current: 19, skipped: 20), isNull);
  });
  test('offline is not the same as a server error', () {
    expect(isOffline(http.ClientException('Failed host lookup')), isTrue);
    expect(isOffline(http.ClientException('HTTP 500')), isFalse);
  });
  testWidgets('intro fits a small phone and can be skipped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: IntroPage()));
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ليس الآن'));
    await tester.pumpAndSettle();
    expect(find.text('اختر طريقك'), findsOneWidget);
    await tester.tap(find.text('تخطّي'));
    expect(settings.introDone, isTrue);
  });

  testWidgets('on iPhone the location step only continues', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: IntroPage()));
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('متابعة'), findsOneWidget);
    expect(find.text('ليس الآن').hitTestable(), findsNothing);
    expect(find.text('اسمح بالموقع'), findsNothing);
    expect(await AppUpdate.check(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  group('alerts', () {
    final trip = Trip(from: (lat: 33.80, lng: 35.50), to: (lat: 33.90, lng: 35.50), routes: [
      [[33.80, 35.50], [33.90, 35.50]],
    ]);
    Map<String, dynamic> at(String id, double lng, {String status = 'closed', bool area = false}) => {
          ...point(DateTime.now().add(const Duration(hours: 2))),
          'id': id, 'lat': 33.85, 'lng': lng, 'status': status, 'area': area,
        };
    test('only sure closures on the route itself', () {
      final news = NewsData.fromJson({
        'points': [at('on', 35.50), at('near', 35.504), at('far', 35.60), at('open', 35.50, status: 'open'), at('town', 35.50, area: true)],
      });
      expect(Alerts.find(trip, news).map((c) => c.key), ['non']);
    });
    test('quiet at night', () {
      expect(Alerts.quiet(DateTime(2026, 1, 1, 4, 59)), isTrue);
      expect(Alerts.quiet(DateTime(2026, 1, 1, 5)), isFalse);
      expect(Alerts.quiet(DateTime(2026, 1, 1, 23)), isTrue);
    });
  });
}
