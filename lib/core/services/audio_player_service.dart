import 'package:just_audio/just_audio.dart';
import '../models/track.dart';

class AudioPlayerService {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isLoading = false;

  AudioPlayer get player => _audioPlayer;
  bool get isLoading => _isLoading;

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
    try {
      // 先停止当前播放
      try {
        await _audioPlayer.stop();
      } catch (e) {
        // 忽略停止时的错误，继续执行
        print('停止播放时出错: $e');
      }
      
      // 设置新的音频URL
      await _audioPlayer.setUrl(track.audioUrl);
      
      // 开始播放
      await _audioPlayer.play();
    } catch (e) {
      // 忽略连接中断和加载中断错误，这是正常的切换行为
      if (e.toString().contains('Loading interrupted') ||
          e.toString().contains('Connection aborted')) {
        print('播放切换: 加载被中断');
        return;
      }
      print('播放错误: $e');
      rethrow;
    } finally {
      _isLoading = false;
    }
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
    } catch (e) {
      // 忽略连接中断错误，这通常发生在快速切换歌曲时
      if (e.toString().contains('Connection aborted') || 
          e.toString().contains('Loading interrupted')) {
        print('播放中断: $e');
        return;
      }
      print('播放错误: $e');
      rethrow;
    }
  }

  Future<void> pause() async {
    await _audioPlayer.pause();
  }

  Future<void> stop() async {
    await _audioPlayer.stop();
  }

  Future<void> seek(Duration position) async {
    await _audioPlayer.seek(position);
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
  }
}

