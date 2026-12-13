import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/sound_service.dart';

/// Settings → Sounds (INWW-57): for each sound, on/off, built-in or the user's own file,
/// volume, and a Test button. The tracking ping also has its interval here.
class SoundSettingsScreen extends StatefulWidget {
  final SoundService sounds;

  const SoundSettingsScreen({super.key, required this.sounds});

  @override
  State<SoundSettingsScreen> createState() => _SoundSettingsScreenState();
}

class _SoundSettingsScreenState extends State<SoundSettingsScreen> {
  SoundService get s => widget.sounds;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _chooseFile(AppSound sound) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio);
    final picked = result?.files.single;
    if (picked == null || picked.path == null) return;
    final err = await s.useFile(sound, picked.path!, label: picked.name);
    if (err != null) {
      _snack(err);
      return;
    }
    setState(() {});
    s.play(sound, test: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sounds')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final sound in AppSound.values) _card(sound),
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 4, 8, 24),
            child: Text(
              'Sounds briefly lower music or navigation instead of pausing it, and play even '
              'when the phone is on silent. Your own files: MP3, WAV, OGG or M4A, under 2 MB; '
              'the app keeps its own copy.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(AppSound sound) {
    final c = s.config[sound]!;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              title: Text(sound.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(sound.description),
              value: c.enabled,
              onChanged: (v) async {
                await s.setEnabled(sound, v);
                setState(() {});
              },
            ),
            if (sound == AppSound.ping)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  SizedBox(width: 110, child: Text('Every ${s.intervalSeconds} s')),
                  Expanded(
                    child: Slider(
                      value: s.intervalSeconds.toDouble(),
                      min: 5,
                      max: 60,
                      divisions: 11,
                      label: '${s.intervalSeconds}s',
                      onChanged: (v) => setState(() => s.intervalSeconds = v.round()),
                      onChangeEnd: (v) => s.setInterval(v.round()),
                    ),
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                const Icon(Icons.volume_up, size: 20, color: Colors.grey),
                Expanded(
                  child: Slider(
                    value: c.volume.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '${c.volume}%',
                    onChanged: (v) => setState(() => s.config[sound] = c.copyWith(volume: v.round())),
                    onChangeEnd: (v) async {
                      await s.setVolume(sound, v.round());
                      s.play(sound, test: true);
                    },
                  ),
                ),
                SizedBox(width: 44, child: Text('${c.volume}%', textAlign: TextAlign.right)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(children: [
                Expanded(
                  child: Text(
                    c.custom ? 'Sound: ${c.fileLabel ?? 'your file'}' : 'Sound: built-in',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Test'),
                  onPressed: () => s.play(sound, test: true),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Change sound',
                  icon: const Icon(Icons.library_music),
                  onSelected: (v) async {
                    if (v == 'file') {
                      await _chooseFile(sound);
                    } else {
                      await s.useBuiltIn(sound);
                      setState(() {});
                      s.play(sound, test: true);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'file', child: Text('Choose a sound file…')),
                    if (c.custom)
                      const PopupMenuItem(value: 'builtin', child: Text('Use the built-in sound')),
                  ],
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
