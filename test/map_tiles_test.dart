import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_wardrive/utils/map_tiles.dart';

// Applies the 4x5 colour matrix the way Flutter does (offsets on 0-255).
List<double> apply(List<double> m, List<double> rgb) => List.generate(3, (r) {
      final v = m[r * 5] * rgb[0] + m[r * 5 + 1] * rgb[1] + m[r * 5 + 2] * rgb[2] + m[r * 5 + 4];
      return v.clamp(0, 255).toDouble();
    });

void main() {
  test('base map needs no API key and identifies the app', () {
    expect(kOsmTileUrl, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(kOsmTileUrl.toLowerCase(), isNot(contains('key')));
    expect(kTileUserAgentPackage, 'com.inwmesh.wardrive');
    expect(baseMapTileLayer(dark: false).tileBuilder, isNull);
    expect(baseMapTileLayer(dark: true).tileBuilder, isNotNull);
    expect(baseMapTileLayer(dark: true).urlTemplate, kOsmTileUrl);
  });

  test('dark filter: white goes black, black goes white', () {
    expect(apply(kDarkMapColorMatrix, [255, 255, 255]).every((v) => v < 1), isTrue);
    expect(apply(kDarkMapColorMatrix, [0, 0, 0]).every((v) => v > 254), isTrue);
  });

  test('dark filter keeps water blue and parks green, but darker', () {
    final water = apply(kDarkMapColorMatrix, [170, 211, 223]); // OSM water
    expect(water[2], greaterThan(water[0]));
    expect(water.reduce((a, b) => a + b), lessThan(170 + 211 + 223));
    final park = apply(kDarkMapColorMatrix, [200, 250, 204]); // OSM park
    expect(park[1], greaterThan(park[0]));
    expect(park[1], greaterThan(park[2]));
  });
}
