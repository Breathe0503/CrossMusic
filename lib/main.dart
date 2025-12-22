import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'core/state/player_state.dart';
import 'core/state/download_state.dart';
import 'core/services/audio_player_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 初始化音频播放服务
  final audioPlayerService = AudioPlayerService();
  
  // 创建状态实例
  final playerState = PlayerState(audioPlayerService);
  final downloadState = DownloadState();
  
  // 先运行应用，确保 FlutterEngine 已准备好
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: playerState,
        ),
        ChangeNotifierProvider.value(
          value: downloadState,
        ),
      ],
      child: const CrossMusicApp(),
    ),
  );
  
  // 延迟初始化音频处理器（确保 FlutterEngine 已完全初始化）
  // 使用 Future.delayed 确保在应用启动后初始化
  Future.delayed(const Duration(milliseconds: 500), () async {
    try {
      await audioPlayerService.initialize(
        onSkipToNext: () => playerState.playNext(),
        onSkipToPrevious: () => playerState.playPrevious(),
      );
      print('音频处理器初始化成功');
    } catch (e) {
      print('音频处理器初始化失败: $e');
      // 即使初始化失败，应用仍可继续运行（只是没有状态栏控制）
    }
  });
}

