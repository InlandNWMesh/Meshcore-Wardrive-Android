import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshcore_wardrive/utils/tone_wav.dart';

int _u32(Uint8List b, int o) => ByteData.sublistView(b).getUint32(o, Endian.little);

void main() {
  test('built-in sounds are valid mono 16-bit WAVs of the expected length', () {
    final sounds = {
      'ping': (ToneWav.trackingPing(), 350),
      'reply': (ToneWav.replyHeard(), 110 + 40 + 260),
      'noReply': (ToneWav.noReply(), 160 + 50 + 260),
    };
    for (final e in sounds.entries) {
      final (wav, ms) = e.value;
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF', reason: e.key);
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(_u32(wav, 24), ToneWav.sampleRate);
      final dataSize = _u32(wav, 40);
      expect(wav.length, 44 + dataSize);
      expect(dataSize ~/ 2, closeTo(ToneWav.sampleRate * ms / 1000, 3), reason: e.key);
    }
  });

  test('the reply sound differs from the ping and is not silent', () {
    final ping = ToneWav.trackingPing(), reply = ToneWav.replyHeard();
    expect(reply.length, isNot(ping.length));
    final samples = Int16List.sublistView(reply, 44);
    expect(samples.map((s) => s.abs()).reduce((a, b) => a > b ? a : b), greaterThan(10000));
  });
}
