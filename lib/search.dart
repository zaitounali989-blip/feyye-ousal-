import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'net.dart';
import 'settings.dart';
import 'shops.dart';
import 'theme.dart';
import 'trip.dart';

class Place {
  Place(this.name, this.area, this.spot, this.zoom, {this.rough = false, this.shop = false});
  final String name, area;

  /// L mawke3 ta2ribe (wast l manta2a), w iza houwe ma7al aw sherke.
  final bool rough, shop;
  final Spot spot;
  final double zoom;
}

/// L manate2 li esma metel l kelme bel awwal, ba3da l ma7allet, ba3da l be2e.
List<Place> mergeFound(String text, List<Shop> shops, List<Place> streets) {
  final q = squash(text);
  // "Hamra" bi raje3 "الحمراء": l esem ma byetshebah, fa awwal manta2a btotla3 fo2,
  // illa iza fi ma7al esmo bel zabet metel jemle ktir kelme ("spinneys saida").
  final exact = text.trim().contains(' ') && shops.any((s) => s.keys.contains(q));
  final top = exact ? null : streets.take(5).where((p) => p.zoom < 16).firstOrNull;
  bool area(Place p) => p.zoom < 16 && (identical(p, top) || squash(p.name).startsWith(q));
  final mine = [for (final s in shops) Place(s.name, s.area, s.spot, 17, rough: s.rough, shop: true)];
  final out = <Place>[];
  for (final p in [...streets.where(area), ...mine, ...streets.where((p) => !area(p))]) {
    final twin = out.any((o) =>
        squash(o.name) == squash(p.name) &&
        metersBetween(o.spot.lat, o.spot.lng, p.spot.lat, p.spot.lng) < 300);
    if (!twin) out.add(p);
  }
  return out.take(14).toList();
}

/// Photon (komoot): ba7es free 3a data OpenStreetMap, la isti3mel ma32oul.
Future<List<Place>> searchPlaces(String text) async {
  final uri = Uri.https('photon.komoot.io', '/api/', {
    'q': text,
    'limit': '8',
    // Lebnen bas, w l 2arib men Beirut awwal.
    'bbox': '35.05,33.04,36.65,34.70',
    'lat': '33.87',
    'lon': '35.52',
    if (settings.lang != AppLang.ar) 'lang': 'en',
  });
  final res = await http.get(uri, headers: agent).timeout(const Duration(seconds: 12));
  if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
  return parsePlaces(utf8.decode(res.bodyBytes));
}

List<Place> parsePlaces(String body) {
  final out = <Place>[];
  final seen = <String>{};
  for (final f in (jsonDecode(body) as Map)['features'] as List? ?? []) {
    final p = (f as Map)['properties'] as Map;
    if (p['countrycode'] != 'LB') continue;
    final at = f['geometry']['coordinates'] as List;
    String? text(String key) => (p[key] as String?)?.trim();
    final name = text('name') ??
        [text('street'), text('housenumber')].whereType<String>().join(' ');
    if (name.isEmpty) continue;
    final area = {
      for (final k in ['street', 'district', 'city', 'county', 'state'])
        if (text(k) case final v? when v != name) v,
    }.take(3).join(sep);
    if (!seen.add('$name|$area')) continue;
    out.add(Place(
      name,
      area,
      (lat: (at[1] as num).toDouble(), lng: (at[0] as num).toDouble()),
      switch (p['type']) { 'city' || 'county' || 'state' => 13.5, 'district' || 'locality' => 15, _ => 16.5 },
    ));
  }
  return out;
}

class PlaceSearch extends StatefulWidget {
  const PlaceSearch({super.key, required this.hint, required this.onPick, this.near, this.idle = const []});
  final Spot? Function()? near;
  final String hint;
  final ValueChanged<Place> onPick;

  /// Shu byotla3 abel ma yektob shi.
  final List<Widget> idle;

  @override
  State<PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<PlaceSearch> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _wait;
  List<Place>? _found;
  String? _error;
  bool _busy = false;
  int _turn = 0;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String value, {bool now = false}) {
    _wait?.cancel();
    final q = value.trim();
    final turn = ++_turn;
    if (q.length < 2) {
      setState(() {
        _found = null;
        _error = null;
        _busy = false;
      });
      return;
    }
    setState(() => _busy = true);
    _wait = Timer(Duration(milliseconds: now ? 0 : 500), () async {
      final shops = findShops(await loadShops(), q, near: widget.near?.call(), limit: 6);
      if (!mounted || turn != _turn) return;
      // Iza l internet bati2, bi baynou l ma7allet la7aloun. Ma mnesta3jel, la ma yetghayyar l tartib ta7et l osba3.
      final slow = Timer(const Duration(seconds: 2), () {
        if (mounted && turn == _turn && shops.isNotEmpty) setState(() => _found = mergeFound(q, shops, const []));
      });
      try {
        final found = mergeFound(q, shops, await searchPlaces(q).whenComplete(slow.cancel));
        if (!mounted || turn != _turn) return;
        setState(() {
          _found = found;
          _error = null;
          _busy = false;
        });
      } catch (e) {
        debugPrint('search: $e');
        if (!mounted || turn != _turn) return;
        if (shops.isNotEmpty) {
          return setState(() {
            _found = mergeFound(q, shops, const []);
            _error = null;
            _busy = false;
          });
        }
        setState(() {
          _found = null;
          _error = tr('تعذّر البحث. تأكد من الإنترنت، أو امسح واختر من الخريطة', 'Search failed. Check your internet, or clear and choose on the map', 'Recherche impossible. Vérifiez internet, ou effacez et choisissez sur la carte');
          _busy = false;
        });
      }
    });
  }

  void _pick(Place p) {
    _wait?.cancel();
    _turn++;
    _focus.unfocus();
    setState(() {
      _found = null;
      _error = null;
      _busy = false;
    });
    widget.onPick(p);
  }

  void _clear() {
    _text.clear();
    _changed('');
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final room = MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).top -
        190;
    return Material(
      elevation: 6,
      color: Sign.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: _text,
          focusNode: _focus,
          onChanged: _changed,
          onSubmitted: (v) => _changed(v, now: true),
          textInputAction: TextInputAction.search,
          style: TextStyle(fontSize: 17),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(color: Sign.muted),
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 16),
            prefixIcon: Icon(Icons.search, color: Sign.accent),
            suffixIcon: _busy
                ? Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                        dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
                : _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: tr('امسح', 'Clear', 'Effacer'), onPressed: _clear, icon: Icon(Icons.close)),
          ),
        ),
        if (_error != null)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Text(_error!, style: TextStyle(fontSize: 15)),
          ),
        if (found != null && found.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Text(tr('لا نتيجة. جرّب اسم الحي أو الضيعة أو معلم قريب، أو امسح واختر من الخريطة', 'No results. Try the neighbourhood, village or a nearby landmark, or clear and choose on the map', 'Aucun résultat. Essayez le quartier, le village ou un repère proche, ou effacez et choisissez sur la carte'),
                style: TextStyle(fontSize: 15, height: 1.5)),
          ),
        if (found == null && _error == null && widget.idle.isNotEmpty && _text.text.trim().length < 2)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.clamp(120, 480).toDouble()),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: widget.idle),
          ),
        if (found != null && found.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.clamp(120, 420).toDouble()),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final p in found)
                InkWell(
                  onTap: () => _pick(p),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(spacing: 12, children: [
                      Icon(p.shop ? Icons.storefront_outlined : Icons.place_outlined, color: Sign.muted),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                          if (p.area.isNotEmpty)
                            Text(p.area, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Sign.muted)),
                          if (p.rough)
                            Text(tr('الموقع تقريبي', 'Approximate location', 'Position approximative'),
                                style: TextStyle(fontSize: 13, color: Sign.muted)),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}
