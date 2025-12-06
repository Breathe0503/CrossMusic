import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'core/state/player_state.dart';
import 'core/services/audio_player_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 初始化音频播放服务
  final audioPlayerService = AudioPlayerService();
  
  // 初始化音频处理器（用于 Android 状态栏控制）
  await audioPlayerService.initialize();
  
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

