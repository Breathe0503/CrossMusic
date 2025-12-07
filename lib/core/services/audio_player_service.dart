import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import '../models/track.dart';
import 'audio_handler_service.dart';

class AudioPlayerService {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isLoading = false;
  AudioHandler? _audioHandler;

  AudioPlayer get player => _audioPlayer;
  bool get isLoading => _isLoading;

  /// 初始化音频处理器
  Future<void> initialize({
    Future<void> Function()? onSkipToNext,
    Future<void> Function()? onSkipToPrevious,
  }) async {
    _audioHandler = await AudioHandlerService.getInstance();
    // 将播放器实例传递给音频处理器
    if (_audioHandler is CrossMusicAudioHandler) {
      final handler = _audioHandler as CrossMusicAudioHandler;
      handler.setPlayer(_audioPlayer);
      // 设置上一曲/下一曲回调
      handler.setSkipCallbacks(
        onSkipToNext: onSkipToNext,
        onSkipToPrevious: onSkipToPrevious,
      );
    }
  }

  /// 获取音频处理器
  AudioHandler? get audioHandler => _audioHandler;

  Future<void> playTrack(Track track) async {
    // 如果正在加载，先停止
    if (_isLoading) {
      try {
        await _audioPlayer.stop();
      } catch (e) {
        // 忽略停止时的错误
        print('停止播放时出错: $e');
      }
    }
    
    _isLoading = true;
    int retryCount = 0;
    const maxRetries = 2;
    
    while (retryCount <= maxRetries) {
      try {
        // 先停止当前播放
        try {
          await _audioPlayer.stop();
        } catch (e) {
          // 忽略停止时的错误，继续执行
        }
        
        // 设置新的音频URL
        await _audioPlayer.setUrl(track.audioUrl);
        
        // 更新音频处理器（用于状态栏显示）
        if (_audioHandler != null && _audioHandler is CrossMusicAudioHandler) {
          await (_audioHandler as CrossMusicAudioHandler).playTrack(track);
        }
        
        // 等待播放器加载音频（这样时长信息才能正确获取）
        // 使用循环等待，最多等待1.5秒
        int waitCount = 0;
        while (waitCount < 15) {
          final playerState = _audioPlayer.playerState;
          // 如果播放器已经准备好或正在播放，说明已加载完成
          if (playerState.processingState == ProcessingState.ready ||
              playerState.processingState == ProcessingState.buffering ||
              playerState.processingState == ProcessingState.completed) {
            // 播放器已加载完成
            break;
          }
          // 如果还在加载中，继续等待
          if (playerState.processingState == ProcessingState.loading) {
            await Future.delayed(const Duration(milliseconds: 100));
            waitCount++;
            continue;
          }
          // 如果是空闲状态，说明可能加载失败，等待一下再检查
          if (playerState.processingState == ProcessingState.idle) {
            await Future.delayed(const Duration(milliseconds: 100));
            waitCount++;
            continue;
          }
          break;
        }
        
        // 开始播放
        await _audioPlayer.play();
        
        // 如果成功，退出重试循环
        break;
      } catch (e) {
        // 如果是加载中断或连接中断，且还有重试次数，则重试
        if ((e.toString().contains('Loading interrupted') ||
            e.toString().contains('Connection aborted')) &&
            retryCount < maxRetries) {
          retryCount++;
          // 等待一小段时间后重试
          await Future.delayed(const Duration(milliseconds: 200));
          continue;
        }
        
        // 如果是最后一次重试仍然失败，或者是其他错误，则处理
        if (e.toString().contains('Loading interrupted') ||
            e.toString().contains('Connection aborted')) {
          // 最后一次重试仍然失败，但这是快速切换时的正常行为
          // 尝试确保播放器至少加载了音频（即使播放失败）
          try {
            // 检查播放器状态，如果已经加载了音频，尝试播放
            final playerState = _audioPlayer.playerState;
            if (playerState.processingState != ProcessingState.idle) {
              await _audioPlayer.play();
            }
          } catch (_) {
            // 如果还是失败，忽略错误
          }
          break;
        }
        
        print('播放错误: $e');
        rethrow;
      }
    }
    
    _isLoading = false;
  }

  Future<void> play() async {
    try {
      // 检查播放器状态，如果还没有加载音频，不执行播放
      final playerState = _audioPlayer.playerState;
      if (playerState.processingState == ProcessingState.idle) {
        // 播放器处于空闲状态，没有加载音频
        return;
      }
      await _audioPlayer.play();
      // 同步到音频处理器
      await _audioHandler?.play();
    } catch (e) {
      // 忽略连接中断错误，这通常发生在快速切换歌曲时
      if (e.toString().contains('Connection aborted') || 
          e.toString().contains('Loading interrupted')) {
        // 这是快速切换歌曲时的正常行为，不需要记录日志
        return;
      }
      print('播放错误: $e');
      rethrow;
    }
  }

  Future<void> pause() async {
    await _audioPlayer.pause();
    // 同步到音频处理器
    await _audioHandler?.pause();
  }

  Future<void> stop() async {
    await _audioPlayer.stop();
    // 同步到音频处理器
    await _audioHandler?.stop();
  }

  Future<void> seek(Duration position) async {
    await _audioPlayer.seek(position);
    // 同步到音频处理器
    await _audioHandler?.seek(position);
  }

  Future<void> setVolume(double volume) async {
    await _audioPlayer.setVolume(volume.clamp(0.0, 1.0));
  }

  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;
  Stream<bool> get playingStream => _audioPlayer.playingStream;

  Duration get position => _audioPlayer.position;
  Duration? get duration => _audioPlayer.duration;
  bool get playing => _audioPlayer.playing;

  void dispose() {
    _audioPlayer.dispose();
    // 注意：audio_handler 会在应用关闭时自动处理
  }
}

