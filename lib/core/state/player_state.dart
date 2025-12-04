import 'package:flutter/foundation.dart';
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

  PlayerState(this._audioPlayerService) {
    _initListeners();
  }

  void _initListeners() {
    _audioPlayerService.positionStream.listen((position) {
      _position = position;
      notifyListeners();
    });

    _audioPlayerService.durationStream.listen((duration) {
      _duration = duration;
      notifyListeners();
    });

    _audioPlayerService.playingStream.listen((playing) {
      _isPlaying = playing;
      notifyListeners();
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
      }
    }
    await _audioPlayerService.playTrack(track);
    notifyListeners();
  }

  Future<void> play() async {
    await _audioPlayerService.play();
  }

  Future<void> pause() async {
    await _audioPlayerService.pause();
  }

  Future<void> seek(Duration position) async {
    await _audioPlayerService.seek(position);
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _currentIndex == -1) return;
    
    final nextIndex = (_currentIndex + 1) % _queue.length;
    await playTrack(_queue[nextIndex], queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty || _currentIndex == -1) return;
    
    final prevIndex = _currentIndex > 0 
        ? _currentIndex - 1 
        : _queue.length - 1;
    await playTrack(_queue[prevIndex], queue: _originalQueue.isNotEmpty ? _originalQueue : _queue);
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
