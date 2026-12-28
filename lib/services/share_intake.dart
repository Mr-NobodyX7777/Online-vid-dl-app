import 'dart:async';

import 'package:receive_sharing_intent/receive_sharing_intent.dart';

final _urlPattern = RegExp(r'https?://[^\s<>"]+');

/// Pulls the first http(s) link out of shared text, e.g. "Watch this https://youtu.be/xyz".
String? extractUrl(String text) => _urlPattern.firstMatch(text)?.group(0);

/// Receives links shared to the app from other apps (Android intent / iOS share extension).
class ShareIntake {
  ShareIntake(this.onUrl);

  final void Function(String url) onUrl;
  StreamSubscription<List<SharedMediaFile>>? _sub;

  Future<void> start() async {
    _sub = ReceiveSharingIntent.instance.getMediaStream().listen(_handle, onError: (_) {});
    final initial = await ReceiveSharingIntent.instance.getInitialMedia();
    _handle(initial);
    ReceiveSharingIntent.instance.reset();
  }

  void _handle(List<SharedMediaFile> files) {
    for (final file in files) {
      final url = extractUrl(file.path);
      if (url != null) {
        onUrl(url);
        return;
      }
    }
  }

  void dispose() => _sub?.cancel();
}
