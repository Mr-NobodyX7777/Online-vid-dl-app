import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_client.dart';
import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

const _allQualities = ['best', '2160p', '1440p', '1080p', '720p', '480p', '360p'];
const _audioFormats = ['mp3', 'm4a', 'wav', 'flac'];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state, required this.onQueued});

  final AppState state;
  final VoidCallback onQueued;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _url = TextEditingController();
  MediaInfo? _info;
  bool _inspecting = false;
  bool _queueing = false;
  String? _error;
  late String _mediaType;
  late String _quality;
  late String _audio;

  @override
  void initState() {
    super.initState();
    _mediaType = widget.state.defaultMediaType;
    _quality = widget.state.defaultQuality;
    _audio = widget.state.defaultAudioFormat;
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  /// Only offer qualities the source actually has.
  List<String> get _qualityOptions {
    final maxH = _info?.maxHeight;
    if (maxH == null) return _allQualities;
    return _allQualities
        .where((q) => q == 'best' || int.parse(q.replaceAll('p', '')) <= maxH)
        .toList();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && text.isNotEmpty) setState(() => _url.text = text);
  }

  Future<void> _inspect() async {
    final url = _url.text.trim();
    if (url.isEmpty) return;
    final c = widget.state.client;
    if (c == null) {
      setState(() => _error = 'Connect to your server in Settings first.');
      return;
    }
    setState(() {
      _inspecting = true;
      _error = null;
      _info = null;
    });
    try {
      final info = await c.inspect(url);
      if (!mounted) return;
      setState(() {
        _info = info;
        if (!_qualityOptions.contains(_quality)) _quality = 'best';
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _inspecting = false);
    }
  }

  Future<void> _queue() async {
    setState(() {
      _queueing = true;
      _error = null;
    });
    try {
      await widget.state.queue(
        url: _url.text,
        mediaType: _mediaType,
        quality: _quality,
        audioFormat: _audio,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to the queue.')));
      widget.onQueued();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _queueing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Your media, your way.', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            state.configured
                ? 'Paste a link, inspect it, then add it to the queue.'
                : 'Connect to your server in Settings to begin.',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onSubmitted: (_) => _inspect(),
            decoration: InputDecoration(
              hintText: 'Paste video or audio URL',
              prefixIcon: const Icon(Icons.link_rounded),
              suffixIcon: IconButton(icon: const Icon(Icons.content_paste), tooltip: 'Paste', onPressed: _paste),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _inspecting ? null : _inspect,
            icon: _inspecting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.search_rounded),
            label: const Text('Inspect link'),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
          if (_info != null) ...[const SizedBox(height: 20), _InfoCard(info: _info!)],
          const SizedBox(height: 20),
          _OptionsCard(
            mediaType: _mediaType,
            quality: _quality,
            audio: _audio,
            qualities: _qualityOptions,
            onMediaType: (v) => setState(() => _mediaType = v),
            onQuality: (v) => setState(() => _quality = v),
            onAudio: (v) => setState(() => _audio = v),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: (_queueing || !state.configured) ? null : _queue,
            icon: const Icon(Icons.download_rounded),
            label: Text(_queueing ? 'Adding…' : 'Add to queue'),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.info});

  final MediaInfo info;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: panelDecoration(),
        child: Row(children: [
          if (info.thumbnail != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                info.thumbnail!,
                width: 110,
                height: 66,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(width: 110, height: 66),
              ),
            ),
          if (info.thumbnail != null) const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(info.title ?? 'Untitled', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                '${info.uploader ?? 'Unknown uploader'} · ${formatDuration(info.duration)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ]),
          ),
        ]),
      );
}

class _OptionsCard extends StatelessWidget {
  const _OptionsCard({
    required this.mediaType,
    required this.quality,
    required this.audio,
    required this.qualities,
    required this.onMediaType,
    required this.onQuality,
    required this.onAudio,
  });

  final String mediaType;
  final String quality;
  final String audio;
  final List<String> qualities;
  final ValueChanged<String> onMediaType;
  final ValueChanged<String> onQuality;
  final ValueChanged<String> onAudio;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: panelDecoration(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'video', label: Text('Video'), icon: Icon(Icons.movie_outlined)),
              ButtonSegment(value: 'audio', label: Text('Audio'), icon: Icon(Icons.headphones_outlined)),
            ],
            selected: {mediaType},
            onSelectionChanged: (s) => onMediaType(s.first),
          ),
          const SizedBox(height: 14),
          if (mediaType == 'video')
            DropdownButtonFormField<String>(
              // Rebuild when the available qualities change so the shown value stays in sync.
              key: ValueKey('quality-${qualities.join(',')}-$quality'),
              initialValue: qualities.contains(quality) ? quality : 'best',
              decoration: const InputDecoration(labelText: 'Quality'),
              items: [
                for (final q in qualities)
                  DropdownMenuItem(value: q, child: Text(q == 'best' ? 'Best available' : q)),
              ],
              onChanged: (v) {
                if (v != null) onQuality(v);
              },
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey('audio-$audio'),
              initialValue: _audioFormats.contains(audio) ? audio : 'mp3',
              decoration: const InputDecoration(labelText: 'Audio format'),
              items: [
                for (final f in _audioFormats) DropdownMenuItem(value: f, child: Text(f.toUpperCase())),
              ],
              onChanged: (v) {
                if (v != null) onAudio(v);
              },
            ),
        ]),
      );
}
