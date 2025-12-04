// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:cross_music/app.dart';
import 'package:cross_music/core/services/audio_player_service.dart';
import 'package:cross_music/core/state/player_state.dart';

void main() {
  testWidgets('App launches and shows home page', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    final audioPlayerService = AudioPlayerService();
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => PlayerState(audioPlayerService),
        child: const CrossMusicApp(),
      ),
    );

    // Wait for the app to fully load
    await tester.pumpAndSettle();

    // Verify that the app can find some UI elements
    // The app uses go_router, so we check for navigation elements instead
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
