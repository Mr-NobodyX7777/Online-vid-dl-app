import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_dl_mobile/core/theme.dart';
import 'package:youtube_dl_mobile/core/widgets.dart';

void main() {
  test('byte and duration formatting', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(2048), '2.0 KB');
    expect(formatBytes(null), '—');
    expect(formatDuration(65), '1:05');
    expect(formatDuration(3725), '1:02:05');
  });

  testWidgets('empty state and error banner render', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: const Scaffold(body: Column(children: [
        EmptyState(icon: Icons.inbox_outlined, text: 'Nothing here'),
        ErrorBanner('Cannot reach the server'),
      ])),
    ));
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Cannot reach the server'), findsOneWidget);
  });
}
