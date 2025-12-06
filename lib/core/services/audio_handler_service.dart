import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';

/// 音频处理服务
/// 用于在 Android 状态栏显示和控制音乐播放
class AudioHandlerService {
  static AudioHandler? _audioHandler;

  /// 获取音频处理器实例
  static Future<AudioHandler> getInstance() async {
    _audioHandler ??= await AudioService.init(
      builder: () => CrossMusicAudioHandler(),
      config: AudioServiceConfig(
        androidNotificationChannelId: 'com.example.cross_music.audio',
        androidNotificationChannelName: 'CrossMusic',
        androidNotificationChannelDescription: 'CrossMusic 音乐播放',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: false,
      ),
    );
    return _audioHandler!;
  }

  /// 释放资源
  static Future<void> dispose() async {
    await _audioHandler?.stop();
    _audioHandler = null;
  }
}

/// CrossMusic 音频处理器
class CrossMusicAudioHandler extends BaseAudioHandler with SeekHandler {
  AudioPlayer? _player;
  Track? _currentTrack;

  CrossMusicAudioHandler() {
    // 监听器将在 setPlayer 时设置
  }

  /// 设置播放器实例（由 AudioPlayerService 提供）
  void setPlayer(AudioPlayer player) {
    _player = player;
    _setupListeners();
  }

  /// 设置监听器
  void _setupListeners() {
    if (_player == null) return;

    // 监听播放状态
    _player!.playingStream.listen((playing) {
      playbackState.add(playbackState.value.copyWith(
        playing: playing,
        updatePosition: _player!.position,
        bufferedPosition: _player!.bufferedPosition,
        speed: _player!.speed,
        processingState: _getProcessingState(_player!.processingState),
      ));
    });

    // 监听播放位置
    _player!.positionStream.listen((position) {
      playbackState.add(playbackState.value.copyWith(
        updatePosition: position,
        bufferedPosition: _player!.bufferedPosition,
      ));
    });

    // 监听时长
    _player!.durationStream.listen((duration) {
      if (duration != null && _currentTrack != null) {
        // 更新 MediaItem
        mediaItem.add(MediaItem(
          id: _currentTrack!.id,
          title: _currentTrack!.title,
          artist: _currentTrack!.artist,
          album: _currentTrack!.album ?? '',
          artUri: _currentTrack!.coverUrl != null
              ? Uri.parse(_currentTrack!.coverUrl!)
              : null,
        ));
        // 更新播放状态
        playbackState.add(playbackState.value.copyWith(
          updatePosition: _player!.position,
          bufferedPosition: _player!.bufferedPosition,
        ));
      }
    });

    // 监听处理状态
    _player!.processingStateStream.listen((processingState) {
      playbackState.add(playbackState.value.copyWith(
        processingState: _getProcessingState(processingState),
      ));
    });
  }

  /// 获取处理状态
  AudioProcessingState _getProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  /// 播放曲目（仅更新媒体项，实际播放由 AudioPlayerService 控制）
  Future<void> playTrack(Track track) async {
    try {
      _currentTrack = track;

      // 更新媒体项
      mediaItem.add(MediaItem(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album ?? '',
        artUri: track.coverUrl != null ? Uri.parse(track.coverUrl!) : null,
      ));
    } catch (e) {
      print('更新媒体项错误: $e');
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    if (_player != null) {
      await _player!.play();
    }
  }

  @override
  Future<void> pause() async {
    if (_player != null) {
      await _player!.pause();
    }
  }

  @override
  Future<void> stop() async {
    if (_player != null) {
      await _player!.stop();
    }
    _currentTrack = null;
  }

  @override
  Future<void> seek(Duration position) async {
    if (_player != null) {
      await _player!.seek(position);
    }
  }

  @override
  Future<void> skipToNext() async {
    // 由 PlayerState 处理，这里只更新状态
    if (_player != null) {
      playbackState.add(playbackState.value.copyWith(
        updatePosition: _player!.position,
      ));
    }
  }

  @override
  Future<void> skipToPrevious() async {
    // 由 PlayerState 处理，这里只更新状态
    if (_player != null) {
      playbackState.add(playbackState.value.copyWith(
        updatePosition: _player!.position,
      ));
    }
  }

  /// 获取当前曲目
  Track? get currentTrack => _currentTrack;
}
