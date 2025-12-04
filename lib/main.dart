import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'core/state/player_state.dart';
import 'core/services/audio_player_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 初始化音频播放服务
  final audioPlayerService = AudioPlayerService();
  
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => PlayerState(audioPlayerService),
        ),
      ],
      child: const CrossMusicApp(),
    ),
  );
}

