import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';
import 'api_service.dart';

/// 下载进度回调
typedef DownloadProgressCallback = void Function(int received, int total);

/// 下载服务
class DownloadService {
  final Dio _dio = Dio();
  final ApiService _apiService = ApiService();
  
  // 正在下载的任务
  final Map<String, CancelToken> _downloadingTasks = {};
  
  // 下载目录
  String? _downloadDir;
  
  /// 获取下载目录
  Future<String> getDownloadDir() async {
    if (_downloadDir != null) return _downloadDir!;
    
    final directory = await getApplicationDocumentsDirectory();
    final downloadDir = '${directory.path}/downloads';
    final dir = Directory(downloadDir);
    
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    
    _downloadDir = downloadDir;
    return downloadDir;
  }
  
  /// 获取歌曲文件路径
  Future<String> getTrackFilePath(Track track) async {
    final downloadDir = await getDownloadDir();
    // 使用歌曲ID作为文件名，保留原始格式
    final extension = track.suffix ?? 'mp3';
    final fileName = '${track.id}.$extension';
    return '$downloadDir/$fileName';
  }
  
  /// 检查歌曲是否已下载
  Future<bool> isTrackDownloaded(Track track) async {
    try {
      final filePath = await getTrackFilePath(track);
      final file = File(filePath);
      return await file.exists();
    } catch (e) {
      print('检查下载状态失败: $e');
      return false;
    }
  }
  
  /// 获取已下载的歌曲列表
  Future<List<String>> getDownloadedTrackIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final downloadedIds = prefs.getStringList('downloaded_tracks') ?? [];
      return downloadedIds;
    } catch (e) {
      print('获取已下载列表失败: $e');
      return [];
    }
  }
  
  /// 保存已下载的歌曲ID
  Future<void> _saveDownloadedTrackId(String trackId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final downloadedIds = prefs.getStringList('downloaded_tracks') ?? [];
      if (!downloadedIds.contains(trackId)) {
        downloadedIds.add(trackId);
        await prefs.setStringList('downloaded_tracks', downloadedIds);
      }
    } catch (e) {
      print('保存下载记录失败: $e');
    }
  }
  
  /// 删除已下载的歌曲ID
  Future<void> _removeDownloadedTrackId(String trackId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final downloadedIds = prefs.getStringList('downloaded_tracks') ?? [];
      downloadedIds.remove(trackId);
      await prefs.setStringList('downloaded_tracks', downloadedIds);
    } catch (e) {
      print('删除下载记录失败: $e');
    }
  }
  
  /// 下载歌曲
  Future<void> downloadTrack(
    Track track, {
    DownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    // 检查是否已下载
    if (await isTrackDownloaded(track)) {
      throw Exception('歌曲已下载');
    }
    
    // 检查是否正在下载
    if (_downloadingTasks.containsKey(track.id)) {
      throw Exception('歌曲正在下载中');
    }
    
    // 创建取消令牌
    final token = cancelToken ?? CancelToken();
    _downloadingTasks[track.id] = token;
    
    try {
      // 确保 API 服务已初始化
      await _apiService.ensureInitialized();
      
      // 获取下载目录和文件路径
      final filePath = await getTrackFilePath(track);
      final file = File(filePath);
      
      // 如果文件已存在，先删除
      if (await file.exists()) {
        await file.delete();
      }
      
      // 下载文件
      await _dio.download(
        track.audioUrl,
        filePath,
        cancelToken: token,
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            onProgress(received, total);
          }
        },
        options: Options(
          headers: {
            // 如果需要认证，从 API 服务获取
            'User-Agent': 'CrossMusic/1.0',
          },
        ),
      );
      
      // 保存下载记录
      await _saveDownloadedTrackId(track.id);
      
      print('下载完成: ${track.title}');
    } catch (e) {
      // 如果下载失败，删除不完整的文件
      try {
        final filePath = await getTrackFilePath(track);
        final file = File(filePath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // 忽略删除错误
      }
      
      if (e is DioException && e.type == DioExceptionType.cancel) {
        print('下载已取消: ${track.title}');
        throw Exception('下载已取消');
      }
      
      print('下载失败: ${track.title}, 错误: $e');
      rethrow;
    } finally {
      _downloadingTasks.remove(track.id);
    }
  }
  
  /// 取消下载
  Future<void> cancelDownload(String trackId) async {
    final token = _downloadingTasks[trackId];
    if (token != null) {
      token.cancel('用户取消下载');
      _downloadingTasks.remove(trackId);
    }
  }
  
  /// 检查是否正在下载
  bool isDownloading(String trackId) {
    return _downloadingTasks.containsKey(trackId);
  }
  
  /// 删除已下载的歌曲
  Future<void> deleteDownloadedTrack(Track track) async {
    try {
      final filePath = await getTrackFilePath(track);
      final file = File(filePath);
      
      if (await file.exists()) {
        await file.delete();
      }
      
      // 删除下载记录
      await _removeDownloadedTrackId(track.id);
      
      print('删除完成: ${track.title}');
    } catch (e) {
      print('删除失败: ${track.title}, 错误: $e');
      rethrow;
    }
  }
  
  /// 获取已下载文件的大小
  Future<int?> getDownloadedFileSize(Track track) async {
    try {
      final filePath = await getTrackFilePath(track);
      final file = File(filePath);
      
      if (await file.exists()) {
        return await file.length();
      }
      return null;
    } catch (e) {
      print('获取文件大小失败: $e');
      return null;
    }
  }
  
  /// 获取本地文件路径（如果已下载）
  Future<String?> getLocalFilePath(Track track) async {
    if (await isTrackDownloaded(track)) {
      return await getTrackFilePath(track);
    }
    return null;
  }
}

