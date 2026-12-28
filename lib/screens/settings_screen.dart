import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

const _qualities = ['best', '2160p', '1440p', '1080p', '720p', '480p', '360p'];
const _audioFormats = ['mp3', 'm4a', 'wav', 'flac'];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _host;
  late final TextEditingController _key;
  bool _saving = false;
  String? _error;
  String? _saved;

  @override
  void initState() {
    super.initState();
    _host = TextEditingController(text: widget.state.host);
    _key = TextEditingController(text: widget.state.apiKey);
  }

  @override
  void dispose() {
    _host.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _saved = null;
    });
    final error = await widget.state.saveConnection(newHost: _host.text, newKey: _key.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      _saved = error == null ? 'Connected. The server answered and accepted your key.' : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Settings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          const _Section('Server connection'),
          const SizedBox(height: 10),
          TextField(
            controller: _host,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Server address',
              hintText: '192.168.1.20:8765',
              helperText: 'Your computer’s LAN address. Use 127.0.0.1 only for same-machine testing.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _key,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'API key'),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.link_rounded),
            label: const Text('Test and save'),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
          if (_saved != null) ...[
            const SizedBox(height: 12),
            Text(_saved!, style: const TextStyle(color: AppColors.ok)),
          ],
          const SizedBox(height: 28),
          const _Section('Download defaults'),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _qualities.contains(state.defaultQuality) ? state.defaultQuality : 'best',
            decoration: const InputDecoration(labelText: 'Default video quality'),
            items: [
              for (final q in _qualities) DropdownMenuItem(value: q, child: Text(q == 'best' ? 'Best available' : q)),
            ],
            onChanged: (v) {
              if (v != null) state.setDefaults(quality: v);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _audioFormats.contains(state.defaultAudioFormat) ? state.defaultAudioFormat : 'mp3',
            decoration: const InputDecoration(labelText: 'Default audio format'),
            items: [
              for (final f in _audioFormats) DropdownMenuItem(value: f, child: Text(f.toUpperCase())),
            ],
            onChanged: (v) {
              if (v != null) state.setDefaults(audioFormat: v);
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'Links shared from other apps are queued with these defaults.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          if (state.engineInfo != null) ...[
            const SizedBox(height: 28),
            const _Section('Server'),
            const SizedBox(height: 10),
            _InfoRow('Concurrent downloads', '${state.engineInfo!['max_concurrent_downloads']}'),
            _InfoRow('FFmpeg (audio, merging)', state.engineInfo!['ffmpeg_available'] == true ? 'Available' : 'Not found'),
            _InfoRow('yt-dlp', '${state.engineInfo!['yt_dlp_version']}'),
          ],
          const SizedBox(height: 28),
          const _Section('Privacy and security'),
          const SizedBox(height: 10),
          const Text(
            'Your API key is stored in the device keychain or Keystore. The connection is plain HTTP, '
            'so only use it on a Wi-Fi network you trust. Never expose the server to the internet.',
            style: TextStyle(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700));
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(color: AppColors.muted)),
        ]),
      );
}
