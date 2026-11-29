import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/ui/player_chrome.dart';

void main() {
  testWidgets('PlayerHudPill renders text and optional icon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayerHudPill(text: '音量 40%', icon: Icons.volume_up),
        ),
      ),
    );
    expect(find.text('音量 40%'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up), findsOneWidget);
  });

  testWidgets('PlayerLiveBadge shows label', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PlayerLiveBadge(label: '直播')),
      ),
    );
    expect(find.text('直播'), findsOneWidget);
  });

  testWidgets('PlayerGlassErrorCard renders message and triggers action',
      (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerGlassErrorCard(
            message: '流地址暂时不可用',
            actions: [
              FilledButton(
                onPressed: () => retried = true,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('流地址暂时不可用'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, isTrue);
  });
}
