import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/api_client.dart';
import '../core/app_state.dart';
import '../core/local_store.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// Plays a finished download. Uses the saved copy when present, otherwise streams from the server.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.state, required this.job});

  final AppState state;
  final DownloadJob job;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  static const _hideAfter = Duration(milliseconds: 3500);

  VideoPlayerController? _controller;
  bool _loading = true;
  bool _fullscreen = false;
  bool _fill = false;
  bool _showControls = true;
  Timer? _hideTimer;
  Orientation? _lastOrientation;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Rotating the phone to landscape enters fullscreen; rotating to portrait leaves it.
    final orientation = MediaQuery.orientationOf(context);
    if (orientation == _lastOrientation) return;
    _lastOrientation = orientation;
    final wantFullscreen = orientation == Orientation.landscape;
    if (wantFullscreen == _fullscreen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _setFullscreen(wantFullscreen);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.dispose();
    _restoreSystemUi();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final local = await LocalStore.savedFile(widget.job);
      final VideoPlayerController controller;
      if (local != null) {
        controller = VideoPlayerController.file(local);
      } else {
        final c = widget.state.client;
        if (c == null) throw StateError('Connect to your server in Settings first.');
        controller = VideoPlayerController.networkUrl(
          c.fileUrl(widget.job.id),
          httpHeaders: c.authHeaders,
        );
      }
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onPlaybackChanged);
      setState(() {
        _controller = controller;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  void _onPlaybackChanged() {
    final c = _controller;
    if (c == null || !mounted) return;
    // Show controls when playback stops, for example at the end of the video.
    if (!c.value.isPlaying && !_showControls) {
      setState(() => _showControls = true);
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _setFullscreen(bool on) async {
    setState(() => _fullscreen = on);
    _wakeControls();
    if (on) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  /// Shows the controls and restarts the 3.5-second hide timer (only hides while playing).
  void _wakeControls() {
    _hideTimer?.cancel();
    if (!_showControls) setState(() => _showControls = true);
    _hideTimer = Timer(_hideAfter, () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  void _onVideoTap() {
    if (_showControls) {
      _hideTimer?.cancel();
      setState(() => _showControls = false);
    } else {
      _wakeControls();
    }
  }

  void _togglePlay(VideoPlayerController c) {
    if (c.value.isPlaying) {
      c.pause();
      _hideTimer?.cancel();
      if (!_showControls) setState(() => _showControls = true);
    } else {
      c.play();
      _wakeControls();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Back button leaves fullscreen first, then leaves the screen.
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _setFullscreen(false);
      },
      child: _fullscreen
          ? Scaffold(backgroundColor: Colors.black, body: _body())
          : Scaffold(
              appBar: AppBar(
                title: Text(widget.job.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              body: Padding(padding: const EdgeInsets.all(16), child: _body()),
            ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorBanner(_error!);
    final c = _controller;
    if (c == null) return const SizedBox.shrink();
    return _player(c);
  }

  Widget _player(VideoPlayerController c) {
    final isAudio = widget.job.mediaType == 'audio';
    final stack = Stack(fit: StackFit.expand, children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onVideoTap,
        child: _video(c, isAudio),
      ),
      Positioned(left: 0, right: 0, bottom: 0, child: _controls(c)),
    ]);
    if (_fullscreen) return stack;

    final ratio = isAudio ? 16 / 9 : (c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9);
    return Align(
      alignment: Alignment.topCenter,
      child: AspectRatio(aspectRatio: ratio, child: stack),
    );
  }

  Widget _video(VideoPlayerController c, bool isAudio) {
    if (isAudio) {
      return Container(
        color: AppColors.panel,
        alignment: Alignment.center,
        child: const Icon(Icons.headphones_outlined, size: 72, color: AppColors.cyan),
      );
    }
    final size = c.value.size;
    if (_fullscreen && _fill && !size.isEmpty) {
      // Fill mode: scale to cover the whole screen, cropping the edges.
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(c)),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9,
        child: VideoPlayer(c),
      ),
    );
  }

  Widget _controls(VideoPlayerController c) {
    return AnimatedOpacity(
      opacity: _showControls ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      child: IgnorePointer(
        ignoring: !_showControls,
        child: Listener(
          // Any touch on the bar (including scrubbing) keeps it visible.
          onPointerDown: (_) => _wakeControls(),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 28, 12, 6),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black87],
              ),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              VideoProgressIndicator(c, allowScrubbing: true),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: c,
                builder: (context, value, _) => Row(children: [
                  IconButton(
                    iconSize: 36,
                    color: Colors.white,
                    icon: Icon(value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled),
                    onPressed: () => _togglePlay(c),
                  ),
                  Text(
                    '${formatDuration(value.position.inSeconds)} / ${formatDuration(value.duration.inSeconds)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const Spacer(),
                  if (_fullscreen)
                    IconButton(
                      tooltip: _fill ? 'Fit to screen' : 'Fill screen (crops edges)',
                      color: Colors.white,
                      icon: Icon(_fill ? Icons.fit_screen : Icons.aspect_ratio),
                      onPressed: () {
                        setState(() => _fill = !_fill);
                        _wakeControls();
                      },
                    ),
                  IconButton(
                    tooltip: _fullscreen ? 'Exit fullscreen' : 'Fullscreen',
                    color: Colors.white,
                    icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                    onPressed: () => _setFullscreen(!_fullscreen),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
