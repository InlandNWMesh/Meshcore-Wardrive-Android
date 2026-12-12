import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Base map tiles. OpenStreetMap needs no API key; dark mode darkens the same
/// tiles on the phone instead of using a second provider. (Carto's dark tiles,
/// used until v1.0.36, started returning "API KEY REQUIRED" images.)
const String kOsmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Sent in the User-Agent, as OpenStreetMap's tile usage policy asks.
const String kTileUserAgentPackage = 'com.inwmesh.wardrive';

const String kOsmAttribution = '© OpenStreetMap contributors';

/// Invert, then rotate hue 180°: light areas go dark while water stays blue
/// and parks stay green (the CSS `invert(1) hue-rotate(180deg)` trick).
/// Hue rotation by 180° is the matrix H below; since each row of H sums to 1,
/// H·(255 − x) = 255 − H·x, so the whole filter is −H with offset 255.
const List<double> kDarkMapColorMatrix = <double>[
  0.574, -1.430, -0.144, 0, 255,
  -0.426, -0.430, -0.144, 0, 255,
  -0.426, -1.430, 0.856, 0, 255,
  0, 0, 0, 1, 0,
];

/// Applies [kDarkMapColorMatrix] to one tile (flutter_map 7 filters per tile).
Widget darkMapTile(BuildContext context, Widget tileWidget, TileImage tile) =>
    ColorFiltered(colorFilter: const ColorFilter.matrix(kDarkMapColorMatrix), child: tileWidget);

/// The base map layer for light or dark mode.
TileLayer baseMapTileLayer({required bool dark}) => TileLayer(
      urlTemplate: kOsmTileUrl,
      userAgentPackageName: kTileUserAgentPackage,
      tileBuilder: dark ? darkMapTile : null,
    );

/// The credit OpenStreetMap's tile policy requires on the map.
Widget osmAttribution() => SimpleAttributionWidget(
      source: const Text(kOsmAttribution),
      alignment: Alignment.bottomLeft,
    );
