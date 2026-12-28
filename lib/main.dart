import 'package:flutter/material.dart';

import 'core/api_client.dart';
import 'core/app_state.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/settings_screen.dart';
import 'services/share_intake.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();
  runApp(YouTubeDlApp(state: state));
}

class YouTubeDlApp extends StatelessWidget {
  const YouTubeDlApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'YouTube DL Mobile',
        theme: buildTheme(),
        home: Shell(state: state),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.state});

  final AppState state;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const _homeTab = 0;
  static const _queueTab = 1;
  static const _settingsTab = 3;

  int _index = _homeTab;
  late final ShareIntake _share;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _share = ShareIntake(widget.state.receiveSharedUrl);
    _share.start();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _share.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (widget.state.sharedUrl != null) _handleShared();
  }

  Future<void> _handleShared() async {
    final url = widget.state.takeSharedUrl();
    if (url == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!widget.state.configured) {
      setState(() => _index = _settingsTab);
      messenger.showSnackBar(const SnackBar(content: Text('Connect to your server first, then share again.')));
      return;
    }
    try {
      await widget.state.queue(url: url);
      if (!mounted) return;
      setState(() => _index = _queueTab);
      messenger.showSnackBar(const SnackBar(content: Text('Shared link added to the queue.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.play_circle_fill_rounded, color: AppColors.accent),
          SizedBox(width: 10),
          Text('YouTube DL', style: TextStyle(fontWeight: FontWeight.w800)),
          Text(' Mobile', style: TextStyle(color: AppColors.muted)),
        ]),
        actions: [
          ListenableBuilder(
            listenable: state,
            builder: (context, _) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Tooltip(
                message: state.connected ? 'Connected' : 'Not connected',
                child: Icon(Icons.circle, size: 11, color: state.connected ? AppColors.ok : AppColors.danger),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(index: _index, children: [
          HomeScreen(state: state, onQueued: () => setState(() => _index = _queueTab)),
          QueueScreen(state: state),
          LibraryScreen(state: state),
          SettingsScreen(state: state),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.downloading_outlined), selectedIcon: Icon(Icons.downloading), label: 'Queue'),
          NavigationDestination(icon: Icon(Icons.video_library_outlined), selectedIcon: Icon(Icons.video_library), label: 'Library'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
