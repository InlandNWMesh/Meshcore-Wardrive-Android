import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:meshcore_wardrive/models/models.dart';
import 'package:meshcore_wardrive/services/aggregation_service.dart';
import 'package:meshcore_wardrive/utils/square_info_format.dart';

const LatLng _pos = LatLng(47.6588, -117.4260);
final DateTime _t0 = DateTime(2026, 12, 12, 10);

Sample _sample(String id, {bool? ok = true, String? path, List<Map<String, dynamic>> heard = const [], int minutes = 0, int? snr, int? rssi}) =>
    Sample(
      id: id,
      position: _pos,
      timestamp: _t0.add(Duration(minutes: minutes)),
      path: path,
      geohash: 'c2kx8pw8',
      pingSuccess: ok,
      repeaters: heard,
      snr: snr,
      rssi: rssi,
    );

Coverage _onlySquare(List<Sample> samples, [List<Repeater> repeaters = const []]) {
  final result = AggregationService.buildIndexes(samples, repeaters);
  expect(result.coverages, hasLength(1));
  return result.coverages.first;
}

void main() {
  test('a square lists every repeater that answered, newest first, with best signal', () {
    final cov = _onlySquare([
      _sample('a', path: 'C3A262AA', heard: [
        {'nodeId': 'C3A262AA', 'name': 'Mica Peak', 'snr': 5, 'rssi': -100},
        {'nodeId': '7f10bb00', 'snr': -3, 'rssi': -112},
      ]),
      _sample('b', path: 'C3A262AA', minutes: 10, heard: [
        {'nodeId': 'C3A262AA', 'snr': 8, 'rssi': -95},
      ]),
    ]);
    final rows = squareHeardRows(cov);
    expect(rows.map((r) => r.id), ['C3A262', '7F10BB']);
    expect(rows[0].name, 'Mica Peak');
    expect(rows[0].bestSnr, 8);
    expect(rows[0].bestRssi, -95);
    expect(rows[0].count, 2);
    expect(rows[1].count, 1);
    expect(heardDetail(rows[0]), 'SNR 8 · RSSI -95 · 2 pings');
  });

  test('older samples without a list fall back to the best responder; names come from known repeaters', () {
    final cov = _onlySquare(
      [_sample('a', path: 'ab12cd34', snr: 4, rssi: -101)],
      [Repeater(id: 'AB12CD34EF', position: _pos, name: 'Tower Mtn')],
    );
    final rows = squareHeardRows(cov);
    expect(rows.single.id, 'AB12CD');
    expect(rows.single.name, 'Tower Mtn');
    expect(rows.single.bestSnr, 4);
  });

  test('failed and GPS-only pings add no repeaters', () {
    final cov = _onlySquare([
      _sample('a', ok: false, path: 'C3A262AA'),
      _sample('b', ok: null, path: 'Unknown', minutes: 1),
    ]);
    expect(squareHeardRows(cov), isEmpty);
  });

  test('heardAgo', () {
    final now = _t0;
    expect(heardAgo(now.subtract(const Duration(seconds: 20)), now: now), 'just now');
    expect(heardAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
    expect(heardAgo(now.subtract(const Duration(hours: 3)), now: now), '3 h ago');
    expect(heardAgo(now.subtract(const Duration(days: 1, hours: 2)), now: now), '1 day ago');
    expect(heardAgo(now.subtract(const Duration(days: 4)), now: now), '4 days ago');
  });
}
