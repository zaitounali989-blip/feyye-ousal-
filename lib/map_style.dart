import 'dart:convert';
import 'dart:math';

import 'trip.dart';

Map<String, Object> _rule(String color, {String? feature, String? element, String key = 'color'}) => {
      'featureType': ?feature,
      'elementType': ?element,
      'stylers': [
        {key: color},
      ],
    };

/// Bel layl bas. Bel nhar, khareetet Google metel ma hiyye.
final nightStyle = jsonEncode([
  _rule('#1E2730', element: 'geometry'),
  _rule('#C9D3DC', element: 'labels.text.fill'),
  _rule('#151C23', element: 'labels.text.stroke'),
  _rule('#20352F', feature: 'poi.park', element: 'geometry'),
  _rule('#4A5866', feature: 'road', element: 'geometry'),
  _rule('#151C23', feature: 'road', element: 'geometry.stroke'),
  _rule('#8A7443', feature: 'road.highway', element: 'geometry'),
  _rule('#151C23', feature: 'road.highway', element: 'geometry.stroke'),
  _rule('#2A343E', feature: 'transit', element: 'geometry'),
  _rule('#0E2233', feature: 'water', element: 'geometry'),
]);

/// Wein n7ott l map la yetla3 l tari2 kello bel matra7 l fade ([top] la [bottom]).
/// [covered]: l padding li ta7et l map, yaani "nosa" mesh nos l shashe.
({Spot at, double zoom}) fitRoute(List<List<double>> route,
    {required double width, required double height, required double top, required double bottom, required double side, double covered = 0}) {
  // Mercator, l denye kella = 1.
  double x(double lng) => (lng + 180) / 360;
  double y(double lat) => (1 - log(tan(pi / 4 + lat * pi / 360)) / pi) / 2;
  final xs = [for (final p in route) x(p[1])], ys = [for (final p in route) y(p[0])];
  final left = xs.reduce(min), right = xs.reduce(max), up = ys.reduce(min), down = ys.reduce(max);
  double zoomFor(double room, double span) => log(max(room, 80) / 256 / max(span, 1e-9)) / ln2;
  final zoom = min(zoomFor(width - 2 * side, right - left), zoomFor(height - top - bottom, down - up)).clamp(6.0, 17.0);
  final scale = 256 * pow(2, zoom);
  final middle = (top + height - bottom) / 2, center = (height - covered) / 2;
  final cy = (up + down) / 2 + (center - middle) / scale;
  return (at: (lat: (2 * atan(exp(pi * (1 - 2 * cy))) - pi / 2) * 180 / pi, lng: (left + right) / 2 * 360 - 180), zoom: zoom);
}
