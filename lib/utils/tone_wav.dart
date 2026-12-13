import 'dart:math' as math;
import 'dart:typed_data';

/// Built-in sounds, generated in memory as 16-bit mono PCM WAV (no asset files).
///
/// - [trackingPing]: the original sonar ping, 880 Hz with an exponential decay (~350 ms).
/// - [replyHeard]: the same voice, but an "echo" rising in pitch, 880 Hz then 1320 Hz, so it
///   is recognisably related to the ping yet clearly different (INWW-57).
/// - [noReply]: two soft low falling tones, 440 Hz then 330 Hz.
class ToneWav {
  static const int sampleRate = 22050;

  static Uint8List trackingPing() => build([const Tone(880, 350, decay: 10)]);

  static Uint8List replyHeard() => build(const [
        Tone(880, 110, decay: 14),
        Tone.silence(40),
        Tone(1320, 260, decay: 9),
      ]);

  static Uint8List noReply() => build(const [
        Tone(440, 160, decay: 9, level: 0.6),
        Tone.silence(50),
        Tone(330, 260, decay: 7, level: 0.6),
      ]);

  /// Concatenate tones into one WAV.
  static Uint8List build(List<Tone> tones) {
    final total = tones.fold<int>(0, (n, t) => n + t.samples);
    final samples = Int16List(total);
    var at = 0;
    for (final t in tones) {
      for (int i = 0; i < t.samples; i++) {
        if (t.frequency > 0) {
          final s = i / sampleRate;
          // 5 ms fade-in so each tone starts without a click.
          final attack = math.min(1.0, i / (sampleRate * 0.005));
          final v = math.sin(2 * math.pi * t.frequency * s) * math.exp(-s * t.decay) * attack;
          samples[at + i] = (v * 28000 * t.level).round().clamp(-32768, 32767);
        }
      }
      at += t.samples;
    }
    return wav(samples, sampleRate);
  }

  static Uint8List wav(Int16List samples, int rate) {
    final dataSize = samples.length * 2;
    final b = ByteData(44 + dataSize);
    void fourCC(int off, String s) {
      for (int i = 0; i < 4; i++) {
        b.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    fourCC(0, 'RIFF');
    b.setUint32(4, 36 + dataSize, Endian.little);
    fourCC(8, 'WAVE');
    fourCC(12, 'fmt ');
    b.setUint32(16, 16, Endian.little); // chunk size
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little); // byte rate
    b.setUint16(32, 2, Endian.little); // block align
    b.setUint16(34, 16, Endian.little); // bits per sample
    fourCC(36, 'data');
    b.setUint32(40, dataSize, Endian.little);
    for (int i = 0; i < samples.length; i++) {
      b.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }
}

class Tone {
  final double frequency; // Hz; 0 = silence
  final int milliseconds;
  final double decay; // exponential decay per second
  final double level; // 0..1

  const Tone(this.frequency, this.milliseconds, {this.decay = 10, this.level = 1.0});
  const Tone.silence(this.milliseconds)
      : frequency = 0,
        decay = 0,
        level = 0;

  int get samples => ToneWav.sampleRate * milliseconds ~/ 1000;
}
