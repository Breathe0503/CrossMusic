import 'package:flutter/foundation.dart';
import '../models/track.dart';
import '../services/download_service.dart';

/// 下载状态
enum DownloadStatus {
  idle,      // 空闲
  downloading, // 下载中
  completed,  // 已完成
  failed,     // 失败
  cancelled,  // 已取消
}

/// 下载任务信息
class DownloadTask {
  final Track track;
  DownloadStatus status;
  int received;
  int total;
  String? error;
  
  DownloadTask({
    required this.track,
    this.status = DownloadStatus.idle,
    this.received = 0,
    this.total = 0,
    this.error,
  });
  
  double get progress {
    if (total == 0) return 0.0;
    return received / total;
  }
  
  String get progressText {
    if (total == 0) return '0%';
    return '${(progress * 100).toStringAsFixed(1)}%';
  }
}

/// 下载状态管理
class DownloadState extends ChangeNotifier {
  final DownloadService _downloadService = DownloadService();
  
  // 下载任务列表
  final Map<String, DownloadTask> _tasks = {};
  
  // 已下载的歌曲ID列表
  Set<String> _downloadedIds = {};
  
  DownloadState() {
    _loadDownloadedIds();
  }
  
  /// 加载已下载的歌曲ID列表
  Future<void> _loadDownloadedIds() async {
    try {
      final ids = await _downloadService.getDownloadedTrackIds();
      _downloadedIds = ids.toSet();
      notifyListeners();
    } catch (e) {
      print('加载已下载列表失败: $e');
    }
  }
  
  /// 检查歌曲是否已下载
  bool isDownloaded(String trackId) {
    return _downloadedIds.contains(trackId);
  }
  
  /// 检查歌曲是否正在下载
  bool isDownloading(String trackId) {
    return _tasks.containsKey(trackId) && 
           _tasks[trackId]!.status == DownloadStatus.downloading;
  }
  
  /// 获取下载任务
  DownloadTask? getTask(String trackId) {
    return _tasks[trackId];
  }
  
  /// 获取所有下载任务
  List<DownloadTask> get allTasks => _tasks.values.toList();
  
  /// 获取正在下载的任务
  List<DownloadTask> get downloadingTasks {
    return _tasks.values
        .where((task) => task.status == DownloadStatus.downloading)
        .toList();
  }
  
  /// 获取已下载的任务
  List<DownloadTask> get completedTasks {
    return _tasks.values
        .where((task) => task.status == DownloadStatus.completed)
        .toList();
  }
  
  /// 下载歌曲
  Future<void> downloadTrack(Track track) async {
    // 检查是否已下载
    if (isDownloaded(track.id)) {
      throw Exception('歌曲已下载');
    }
    
    // 检查是否正在下载
    if (isDownloading(track.id)) {
      throw Exception('歌曲正在下载中');
    }
    
    // 创建下载任务
    final task = DownloadTask(track: track, status: DownloadStatus.downloading);
    _tasks[track.id] = task;
    notifyListeners();
    
    try {
      await _downloadService.downloadTrack(
        track,
        onProgress: (received, total) {
          task.received = received;
          task.total = total;
          notifyListeners();
        },
      );
      
      // 下载完成
      task.status = DownloadStatus.completed;
      _downloadedIds.add(track.id);
      notifyListeners();
    } catch (e) {
      if (e.toString().contains('取消')) {
        task.status = DownloadStatus.cancelled;
      } else {
        task.status = DownloadStatus.failed;
        task.error = e.toString();
      }
      notifyListeners();
      rethrow;
    }
  }
  
  /// 取消下载
  Future<void> cancelDownload(String trackId) async {
    final task = _tasks[trackId];
    if (task != null && task.status == DownloadStatus.downloading) {
      try {
        await _downloadService.cancelDownload(trackId);
        task.status = DownloadStatus.cancelled;
        notifyListeners();
      } catch (e) {
        print('取消下载失败: $e');
      }
    }
  }
  
  /// 删除已下载的歌曲
  Future<void> deleteDownloadedTrack(Track track) async {
    try {
      await _downloadService.deleteDownloadedTrack(track);
      _downloadedIds.remove(track.id);
      _tasks.remove(track.id);
      notifyListeners();
    } catch (e) {
      print('删除下载失败: $e');
      rethrow;
    }
  }
  
  /// 刷新已下载列表
  Future<void> refreshDownloadedIds() async {
    await _loadDownloadedIds();
  }
}

