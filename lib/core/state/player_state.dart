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
  
  // 防止并发调用 playTrack
  bool _isPlayingTrack = false;
  String? _loadingTrackId;  // 当前正在加载的歌曲ID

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
      // 保存当前队列，确保自动切换时使用正确的队列
      final currentQueue = _originalQueue.isNotEmpty ? _originalQueue : _queue;
      
      switch (_playMode) {
        case PlayMode.repeatOne:
          // 单曲循环：重新播放当前歌曲
          await playTrack(_currentTrack!, queue: currentQueue);
          break;
        case PlayMode.repeatAll:
          // 列表循环：播放下一首（会自动循环）
          await playNext(queue: currentQueue);
          break;
        case PlayMode.sequence:
          // 顺序播放：播放下一首（如果还有）
          if (_currentIndex < _queue.length - 1) {
            await playNext(queue: currentQueue);
          } else {
            // 最后一首播放完成，停止播放
            _audioPlayerService.stop();
            _isPlaying = false;
            notifyListeners();
          }
          break;
        case PlayMode.shuffle:
          // 随机播放：播放下一首（会自动循环）
          await playNext(queue: currentQueue);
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
    // 防止并发调用：如果正在播放其他歌曲，等待完成
    while (_isPlayingTrack && _loadingTrackId != track.id) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    
    // 如果当前正在播放的就是这首歌曲，只更新队列（如果需要），不重新播放
    if (_currentTrack?.id == track.id && !_isPlayingTrack) {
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
    
    // 设置加载标志
    _isPlayingTrack = true;
    _loadingTrackId = track.id;
    
    // 保存之前的歌曲，用于错误回滚（必须在 try 块外定义）
    final previousTrack = _currentTrack;
    
    try {
      // 更新队列信息（在播放前更新，这样UI可以立即显示新歌曲信息）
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
      
      // 重置进度条位置，避免显示上一首的进度
      _position = Duration.zero;
      _duration = null;
      
      // 只有在开始播放前才更新当前歌曲（这样UI可以立即显示）
      // 但我们需要验证播放器实际加载的是正确的歌曲
      _currentTrack = track;
      
      // 先通知监听者更新UI（包括进度条重置和新歌曲信息）
      notifyListeners();
      
      // 调用播放器服务加载并播放
      await _audioPlayerService.playTrack(track);
      
      // 检查是否被新的播放请求中断
      if (_loadingTrackId != track.id) {
        // 如果加载的歌曲ID已经改变，说明被新的播放请求中断
        // 不更新状态，让新的播放请求处理
        return;
      }
      
      // 验证播放器实际加载的歌曲是否匹配
      // 通过检查播放器的 duration 是否已更新来判断
      await Future.delayed(const Duration(milliseconds: 200));
      final actualDuration = _audioPlayerService.duration;
      
      // 如果播放器成功加载，确保状态正确
      if (actualDuration != null && actualDuration > Duration.zero) {
        // 播放成功，确保播放状态正确
        _isPlaying = true;
        _loadingTrackId = null;
        notifyListeners();
      } else {
        // 如果播放器没有正确加载，可能是加载失败
        // 检查是否被中断
        if (_loadingTrackId != track.id) {
          // 被新请求中断，不处理
          return;
        }
        // 否则说明加载失败，回滚状态
        _isPlaying = false;
        _currentTrack = previousTrack;
        _loadingTrackId = null;
        notifyListeners();
        throw Exception('音频加载失败：无法获取时长信息');
      }
    } catch (e) {
      // 播放失败时，检查是否应该回滚状态
      final isInterrupted = e.toString().contains('Loading interrupted') ||
          e.toString().contains('Connection aborted');
      
      // 检查是否被新的播放请求中断
      if (_loadingTrackId != track.id) {
        // 被新请求中断，不处理，让新请求处理
        return;
      }
      
      // 只有当前加载的歌曲失败时才处理
      if (isInterrupted) {
        // 如果是加载中断，可能是被新请求中断或快速切换导致
        // 不更新状态，保持原状
        _isPlaying = false;
        _currentTrack = previousTrack;
        _loadingTrackId = null;
        notifyListeners();
        // 加载中断不抛出异常，这是正常行为
      } else {
        // 其他错误，回滚状态
        _isPlaying = false;
        _currentTrack = previousTrack;
        _loadingTrackId = null;
        notifyListeners();
        // 非中断错误需要抛出
        rethrow;
      }
    } finally {
      // 只有在没有被新请求中断时才重置标志
      if (_loadingTrackId == track.id || _loadingTrackId == null) {
        _isPlayingTrack = false;
      }
    }
  }

  // 防止重复调用 play
  bool _isPlayingMethod = false;

  Future<void> play() async {
    // 防止重复调用，但如果正在加载其他歌曲，允许继续
    if (_isPlayingMethod && !_isPlayingTrack) return;
    
    _isPlayingMethod = true;
    try {
      // 如果没有当前歌曲，尝试播放队列中的第一首
      if (_currentTrack == null && _queue.isNotEmpty) {
        await playTrack(_queue[0], queue: _queue);
        return;
      }
      
      // 如果有当前歌曲，继续播放
      if (_currentTrack != null) {
        // 检查播放器是否已加载音频
        final duration = _audioPlayerService.duration;
        if (duration == null || duration == Duration.zero) {
          // 如果没有加载音频，重新加载并播放
          await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
          return;
        }
        
        try {
          await _audioPlayerService.play();
          _isPlaying = true;
          notifyListeners();
        } catch (e) {
          // 如果播放失败，尝试重新加载并播放当前歌曲
          if (e.toString().contains('Connection aborted') || 
              e.toString().contains('Loading interrupted')) {
            // 这是快速切换歌曲时的正常行为，重新加载当前歌曲
            await playTrack(_currentTrack!, queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
          } else {
            _isPlaying = false;
            notifyListeners();
            rethrow;
          }
        }
      }
    } finally {
      _isPlayingMethod = false;
    }
  }

  Future<void> pause() async {
    try {
      await _audioPlayerService.pause();
      // 立即更新状态，不等待 stream 更新
      _isPlaying = false;
      notifyListeners();
    } catch (e) {
      // 忽略加载中断错误，这是快速切换歌曲时的正常行为
      if (e.toString().contains('Loading interrupted') ||
          e.toString().contains('Connection aborted')) {
        // 即使暂停失败，也更新状态为暂停
        _isPlaying = false;
        notifyListeners();
        return;
      }
      print('暂停错误: $e');
      // 其他错误仍然抛出
      rethrow;
    }
  }

  Future<void> seek(Duration position) async {
    await _audioPlayerService.seek(position);
  }

  // 防止重复调用 playNext
  bool _isPlayingNext = false;

  Future<void> playNext({List<Track>? queue}) async {
    // 防止重复调用，但如果正在播放其他歌曲，允许切换
    if (_isPlayingNext && !_isPlayingTrack) return;
    
    _isPlayingNext = true;
    try {
      // 使用传入的队列或当前队列
      final targetQueue = queue ?? (_originalQueue.isNotEmpty ? _originalQueue : _queue);
      
      if (targetQueue.isEmpty) return;
      
      // 如果当前索引无效，尝试从当前歌曲查找
      if (_currentIndex == -1) {
        if (_currentTrack != null) {
          final index = targetQueue.indexWhere((t) => t.id == _currentTrack!.id);
          if (index != -1) {
            _currentIndex = index;
          } else if (targetQueue.isNotEmpty) {
            _currentIndex = 0;
          }
        } else if (targetQueue.isNotEmpty) {
          _currentIndex = 0;
        }
      }
      
      // 单曲循环：重新播放当前歌曲
      if (_playMode == PlayMode.repeatOne) {
        if (_currentTrack != null) {
          await playTrack(_currentTrack!, queue: targetQueue);
        }
        return;
      }
      
      Track nextTrack;
      int nextIndex;
      
      // 随机播放：从队列中随机选择一首（排除当前歌曲）
      if (_playMode == PlayMode.shuffle) {
        if (targetQueue.length == 1) {
          // 如果只有一首歌，直接播放
          nextTrack = targetQueue[0];
          nextIndex = 0;
        } else {
          // 随机选择一首（排除当前歌曲）
          final availableIndices = List.generate(targetQueue.length, (i) => i)
              .where((i) => i != _currentIndex)
              .toList();
          if (availableIndices.isEmpty) {
            // 如果没有可用索引，使用第一个
            nextIndex = 0;
          } else {
            nextIndex = availableIndices[math.Random().nextInt(availableIndices.length)];
          }
          nextTrack = targetQueue[nextIndex];
        }
      } else {
        // 顺序播放或列表循环：按顺序播放下一首
        nextIndex = (_currentIndex + 1) % targetQueue.length;
        nextTrack = targetQueue[nextIndex];
      }
      
      // 播放下一首，传入 queue 参数确保状态同步
      // 这确保自动切换时队列和索引都正确更新
      await playTrack(nextTrack, queue: targetQueue);
    } finally {
      _isPlayingNext = false;
    }
  }

  // 防止重复调用 playPrevious
  bool _isPlayingPrevious = false;

  Future<void> playPrevious() async {
    // 防止重复调用，但如果正在播放其他歌曲，允许切换
    if (_isPlayingPrevious && !_isPlayingTrack) return;
    
    _isPlayingPrevious = true;
    try {
      // 使用原始队列或当前队列
      final targetQueue = _originalQueue.isNotEmpty ? _originalQueue : _queue;
      
      if (targetQueue.isEmpty) return;
      
      // 如果当前索引无效，尝试从当前歌曲查找
      if (_currentIndex == -1) {
        if (_currentTrack != null) {
          final index = targetQueue.indexWhere((t) => t.id == _currentTrack!.id);
          if (index != -1) {
            _currentIndex = index;
          } else if (targetQueue.isNotEmpty) {
            _currentIndex = 0;
          }
        } else if (targetQueue.isNotEmpty) {
          _currentIndex = 0;
        }
      }
      
      if (_currentIndex == -1) return;
      
      // 单曲循环：重新播放当前歌曲
      if (_playMode == PlayMode.repeatOne) {
        if (_currentTrack != null) {
          await playTrack(_currentTrack!, queue: targetQueue);
        }
        return;
      }
      
      Track prevTrack;
      int prevIndex;
      
      // 随机播放：从队列中随机选择一首（排除当前歌曲）
      if (_playMode == PlayMode.shuffle) {
        if (targetQueue.length == 1) {
          // 如果只有一首歌，直接播放
          prevTrack = targetQueue[0];
          prevIndex = 0;
        } else {
          // 随机选择一首（排除当前歌曲）
          final availableIndices = List.generate(targetQueue.length, (i) => i)
              .where((i) => i != _currentIndex)
              .toList();
          if (availableIndices.isEmpty) {
            prevIndex = 0;
          } else {
            prevIndex = availableIndices[math.Random().nextInt(availableIndices.length)];
          }
          prevTrack = targetQueue[prevIndex];
        }
      } else {
        // 顺序播放或列表循环：按顺序播放上一首
        prevIndex = _currentIndex > 0 
            ? _currentIndex - 1 
            : targetQueue.length - 1;
        prevTrack = targetQueue[prevIndex];
      }
      
      // 播放上一首，传入 queue 参数确保状态同步
      await playTrack(prevTrack, queue: targetQueue);
    } finally {
      _isPlayingPrevious = false;
    }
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
