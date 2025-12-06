import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';
import '../services/audio_player_service.dart';

// 保留旧的枚举以兼容
enum RepeatMode { off, all, one }

// 统一的播放模式
enum PlayMode {
  sequence,   // 顺序播放
  repeatAll,  // 列表循环
  repeatOne,  // 单曲循环
  shuffle,    // 随机播放
}

class PlayerState extends ChangeNotifier {
  final AudioPlayerService _audioPlayerService;
  
  Track? _currentTrack;
  List<Track> _queue = [];
  List<Track> _originalQueue = [];  // 保存原始队列顺序
  int _currentIndex = -1;
  bool _isPlaying = false;
  PlayMode _playMode = PlayMode.sequence;
  Duration _position = Duration.zero;
  Duration? _duration;
  int? _lastPositionUpdateMs;  // 用于节流位置更新

  PlayerState(this._audioPlayerService) {
    _initListeners();
  }

  void _initListeners() {
    // 使用节流来减少位置更新的频率（每500ms更新一次）
    _audioPlayerService.positionStream.listen((position) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (_lastPositionUpdateMs == null || 
          (nowMs - _lastPositionUpdateMs!) >= 500) {
        _position = position;
        _lastPositionUpdateMs = nowMs;
        notifyListeners();
      } else {
        // 即使不通知监听者，也更新内部状态
        _position = position;
      }
    });

    _audioPlayerService.durationStream.listen((duration) {
      // 只有当时长真正改变时才更新
      if (_duration != duration) {
        _duration = duration;
        notifyListeners();
      }
    });

    _audioPlayerService.playingStream.listen((playing) {
      // 只有当播放状态真正改变时才更新，避免不必要的通知
      // 注意：这里使用 stream 的值来同步状态，但 play() 和 pause() 方法会立即更新状态
      // 这样可以确保 UI 立即响应，同时保持与底层播放器的同步
      if (_isPlaying != playing) {
        _isPlaying = playing;
        notifyListeners();
      }
    });
    
    // 监听播放完成事件
    _audioPlayerService.player.playerStateStream.listen((playerState) {
      // 当播放完成时（processingState 为 completed）
      if (playerState.processingState == ProcessingState.completed) {
        _handlePlaybackComplete();
      }
    });
  }
  
  // 处理播放完成
  void _handlePlaybackComplete() {
    if (_currentTrack == null || _queue.isEmpty) {
      // 如果没有当前歌曲或队列为空，停止播放
      _audioPlayerService.stop();
      _isPlaying = false;
      _position = Duration.zero;
      notifyListeners();
      return;
    }
    
    // 重置进度条位置
    _position = Duration.zero;
    _duration = null;
    
    // 使用 Future.microtask 确保在下一帧执行，避免在构建过程中调用 setState
    Future.microtask(() async {
      switch (_playMode) {
        case PlayMode.repeatOne:
          // 单曲循环：重新播放当前歌曲
          await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
          break;
        case PlayMode.repeatAll:
          // 列表循环：播放下一首（会自动循环）
          await playNext();
          break;
        case PlayMode.sequence:
          // 顺序播放：播放下一首（如果还有）
          if (_currentIndex < _queue.length - 1) {
            await playNext();
          } else {
            // 最后一首播放完成，停止播放
            _audioPlayerService.stop();
            _isPlaying = false;
            notifyListeners();
          }
          break;
        case PlayMode.shuffle:
          // 随机播放：播放下一首（会自动循环）
          await playNext();
          break;
      }
    });
  }

  Track? get currentTrack => _currentTrack;
  List<Track> get queue => _queue;
  bool get isPlaying => _isPlaying;
  PlayMode get playMode => _playMode;
  Duration get position => _position;
  Duration? get duration => _duration;
  
  // 兼容旧的 API
  bool get shuffleEnabled => _playMode == PlayMode.shuffle;
  RepeatMode get repeatMode {
    switch (_playMode) {
      case PlayMode.repeatAll:
        return RepeatMode.all;
      case PlayMode.repeatOne:
        return RepeatMode.one;
      default:
        return RepeatMode.off;
    }
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
    // 如果当前正在播放的就是这首歌曲，只更新队列（如果需要），不重新播放
    if (_currentTrack?.id == track.id) {
      if (queue != null) {
        _originalQueue = List.from(queue);
        if (_playMode == PlayMode.shuffle) {
          _queue = List.from(queue)..shuffle();
          // 将当前歌曲移到第一位
          _queue.remove(track);
          _queue.insert(0, track);
          _currentIndex = 0;
        } else {
          _queue = List.from(queue);
          _currentIndex = queue.indexWhere((t) => t.id == track.id);
          if (_currentIndex == -1) {
            _currentIndex = 0;
          }
        }
        // 确保当前歌曲引用正确（可能传入的是新的 track 对象）
        _currentTrack = track;
        notifyListeners();
      }
      // 不重新播放，直接返回
      return;
    }
    
    // 重置进度条位置，避免显示上一首的进度
    _position = Duration.zero;
    _duration = null;
    
    _currentTrack = track;
    if (queue != null) {
      _originalQueue = List.from(queue);
      if (_playMode == PlayMode.shuffle) {
        _queue = List.from(queue)..shuffle();
        // 将当前歌曲移到第一位
        _queue.remove(track);
        _queue.insert(0, track);
        _currentIndex = 0;
      } else {
        _queue = List.from(queue);
        _currentIndex = queue.indexWhere((t) => t.id == track.id);
        if (_currentIndex == -1) {
          _currentIndex = 0;
        }
      }
    } else {
      // 如果没有传入 queue，只更新当前索引（如果当前歌曲在队列中）
      if (_queue.isNotEmpty) {
        final index = _queue.indexWhere((t) => t.id == track.id);
        if (index != -1) {
          _currentIndex = index;
        }
      }
    }
    
    // 先通知监听者更新UI（包括进度条重置）
    notifyListeners();
    
    try {
      await _audioPlayerService.playTrack(track);
      // 播放成功后，确保播放状态正确
      _isPlaying = true;
      notifyListeners();
    } catch (e) {
      // 播放失败时，重置状态
      _isPlaying = false;
      notifyListeners();
      // 忽略加载中断错误
      if (!e.toString().contains('Loading interrupted')) {
        rethrow;
      }
    }
  }

  Future<void> play() async {
    // 如果没有当前歌曲，尝试播放队列中的第一首
    if (_currentTrack == null && _queue.isNotEmpty) {
      await playTrack(_queue[0], queue: _queue);
      return;
    }
    
    // 如果有当前歌曲，继续播放
    if (_currentTrack != null) {
      try {
        await _audioPlayerService.play();
        _isPlaying = true;
        notifyListeners();
      } catch (e) {
        // 如果播放失败，尝试重新加载并播放当前歌曲
        if (e.toString().contains('Connection aborted') || 
            e.toString().contains('Loading interrupted')) {
          print('播放中断，重新加载: $e');
          // 重新加载当前歌曲
          await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
        } else {
          _isPlaying = false;
          notifyListeners();
          rethrow;
        }
      }
    }
  }

  Future<void> pause() async {
    try {
      await _audioPlayerService.pause();
      // 立即更新状态，不等待 stream 更新
      _isPlaying = false;
      notifyListeners();
    } catch (e) {
      print('暂停错误: $e');
      rethrow;
    }
  }

  Future<void> seek(Duration position) async {
    await _audioPlayerService.seek(position);
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _currentIndex == -1) return;
    
    // 单曲循环：重新播放当前歌曲
    if (_playMode == PlayMode.repeatOne) {
      if (_currentTrack != null) {
        await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
      }
      return;
    }
    
    Track nextTrack;
    int nextIndex;
    
    // 随机播放：从队列中随机选择一首（排除当前歌曲）
    if (_playMode == PlayMode.shuffle) {
      if (_queue.length == 1) {
        // 如果只有一首歌，直接播放
        nextTrack = _queue[0];
        nextIndex = 0;
      } else {
        // 随机选择一首（排除当前歌曲）
        final availableIndices = List.generate(_queue.length, (i) => i)
            .where((i) => i != _currentIndex)
            .toList();
        nextIndex = availableIndices[math.Random().nextInt(availableIndices.length)];
        nextTrack = _queue[nextIndex];
      }
    } else {
      // 顺序播放或列表循环：按顺序播放下一首
      nextIndex = (_currentIndex + 1) % _queue.length;
      nextTrack = _queue[nextIndex];
    }
    
    // 更新当前索引
    _currentIndex = nextIndex;
    
    // 播放下一首，不传入 queue 参数，避免重新设置队列
    await playTrack(nextTrack);
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty || _currentIndex == -1) return;
    
    // 单曲循环：重新播放当前歌曲
    if (_playMode == PlayMode.repeatOne) {
      if (_currentTrack != null) {
        await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
      }
      return;
    }
    
    Track prevTrack;
    int prevIndex;
    
    // 随机播放：从队列中随机选择一首（排除当前歌曲）
    if (_playMode == PlayMode.shuffle) {
      if (_queue.length == 1) {
        // 如果只有一首歌，直接播放
        prevTrack = _queue[0];
        prevIndex = 0;
      } else {
        // 随机选择一首（排除当前歌曲）
        final availableIndices = List.generate(_queue.length, (i) => i)
            .where((i) => i != _currentIndex)
            .toList();
        prevIndex = availableIndices[math.Random().nextInt(availableIndices.length)];
        prevTrack = _queue[prevIndex];
      }
    } else {
      // 顺序播放或列表循环：按顺序播放上一首
      prevIndex = _currentIndex > 0 
          ? _currentIndex - 1 
          : _queue.length - 1;
      prevTrack = _queue[prevIndex];
    }
    
    // 更新当前索引
    _currentIndex = prevIndex;
    
    // 播放上一首，不传入 queue 参数，避免重新设置队列
    await playTrack(prevTrack);
  }

  void addToQueue(Track track) {
    _queue.add(track);
    _originalQueue.add(track);
    notifyListeners();
  }

  void clearQueue() {
    _queue.clear();
    _originalQueue.clear();
    _currentIndex = -1;
    notifyListeners();
  }

  // 切换播放模式：顺序 → 列表循环 → 单曲循环 → 随机 → 顺序
  void togglePlayMode() {
    switch (_playMode) {
      case PlayMode.sequence:
        _playMode = PlayMode.repeatAll;
        break;
      case PlayMode.repeatAll:
        _playMode = PlayMode.repeatOne;
        break;
      case PlayMode.repeatOne:
        _playMode = PlayMode.shuffle;
        _shuffleQueue();
        break;
      case PlayMode.shuffle:
        _playMode = PlayMode.sequence;
        _restoreQueue();
        break;
    }
    notifyListeners();
  }

  // 打乱队列
  void _shuffleQueue() {
    if (_queue.isEmpty) return;
    final currentTrack = _currentTrack;
    _queue.shuffle();
    if (currentTrack != null) {
      _queue.remove(currentTrack);
      _queue.insert(0, currentTrack);
      _currentIndex = 0;
    }
  }

  // 恢复原始队列顺序
  void _restoreQueue() {
    if (_originalQueue.isEmpty) return;
    _queue = List.from(_originalQueue);
    if (_currentTrack != null) {
      _currentIndex = _queue.indexWhere((t) => t.id == _currentTrack!.id);
    }
  }

  // 兼容旧的 API
  void toggleShuffle() {
    if (_playMode == PlayMode.shuffle) {
      _playMode = PlayMode.sequence;
      _restoreQueue();
    } else {
      _playMode = PlayMode.shuffle;
      _shuffleQueue();
    }
    notifyListeners();
  }

  void toggleRepeat() {
    switch (_playMode) {
      case PlayMode.sequence:
      case PlayMode.shuffle:
        _playMode = PlayMode.repeatAll;
        break;
      case PlayMode.repeatAll:
        _playMode = PlayMode.repeatOne;
        break;
      case PlayMode.repeatOne:
        _playMode = PlayMode.sequence;
        break;
    }
    notifyListeners();
  }
}
