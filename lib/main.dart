import 'dart:async';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() => runApp(const MaterialApp(home: Diag()));

class Diag extends StatefulWidget {
  const Diag({super.key});
  @override
  State<Diag> createState() => _DiagState();
}

class _DiagState extends State<Diag> {
  static const names = ['raw', 'hide', 'arabic', 'bright', 'textureview', 'latin'];
  int i = 0;
  @override
  void initState() {
    super.initState();
    Timer.periodic(const Duration(seconds: 30), (t) {
      if (i < names.length - 1) setState(() => i++);
    });
  }

  @override
  Widget build(BuildContext context) {
    MapLibreMapController? c;
    final v = names[i];
    return Scaffold(
      appBar: AppBar(title: Text(v)),
      body: MapLibreMap(
        key: ValueKey(v),
        styleString: 'https://tiles.openfreemap.org/styles/${v == 'bright' ? 'bright' : 'liberty'}',
        initialCameraPosition: const CameraPosition(target: LatLng(33.872, 35.515), zoom: 12.5),
        textureMode: v == 'textureview',
        onMapCreated: (m) => c = m,
        onStyleLoadedCallback: () async {
          final m = c!;
          try {
            final ids = (await m.getLayerIds()).cast<String>();
            debugPrint('DIAG $v layers ${ids.length}: ${ids.where((x) => x.contains('label') || x.contains('name')).join(',')}');
            if (v == 'hide') {
              for (final id in ids) {
                if (id.contains('poi') || id.contains('3d')) await m.setLayerVisibility(id, false);
              }
            }
            if (v == 'arabic' || v == 'latin') {
              await m.addSymbolLayer('openmaptiles', 'my-places', SymbolLayerProperties(
                textField: ['get', v == 'arabic' ? 'name:ar' : 'name:en'],
                textFont: const ['Noto Sans Regular'],
                textSize: 15, textColor: '#222222', textHaloColor: '#ffffff', textHaloWidth: 1.5,
              ), sourceLayer: 'place');
            }
          } catch (e) {
            debugPrint('DIAG $v error $e');
          }
        },
      ),
    );
  }
}
