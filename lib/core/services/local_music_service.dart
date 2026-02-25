import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_media_metadata/flutter_media_metadata.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';

/// 支持的音频文件扩展名
const Set<String> _audioExtensions = {
  'mp3', 'm4a', 'flac', 'ogg', 'wav', 'aac', 'opus',
};

/// 本地音乐服务
/// 负责扫描本地音乐文件夹、读取元数据，并持久化文件夹路径
class LocalMusicService {
  static const String _keyMusicFolderPath = 'local_music_folder_path';
  static const String _keyLocalFilePaths = 'local_music_file_paths';

  /// 获取已保存的音乐文件夹路径
  Future<String?> getMusicFolderPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyMusicFolderPath);
  }

  /// 保存音乐文件夹路径（用户选择文件夹后调用）
  Future<void> setMusicFolderPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.isEmpty) {
      await prefs.remove(_keyMusicFolderPath);
      await prefs.remove(_keyLocalFilePaths);
    } else {
      await prefs.setString(_keyMusicFolderPath, path);
      await prefs.remove(_keyLocalFilePaths);
    }
  }

  /// 保存通过「选择文件」添加的本地文件路径列表
  Future<void> setLocalFilePaths(List<String> paths) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyMusicFolderPath);
    await prefs.setStringList(_keyLocalFilePaths, paths);
  }

  /// 获取已保存的本地文件路径列表（选择文件模式）
  Future<List<String>> getLocalFilePaths() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyLocalFilePaths) ?? [];
  }

  /// 判断是否为本地文件路径（可用于播放时 setFilePath）
  static bool isLocalPath(String audioUrl) {
    if (audioUrl.isEmpty) return false;
    if (audioUrl.startsWith('http://') || audioUrl.startsWith('https://')) {
      return false;
    }
    return true;
  }

  /// 递归收集目录下所有音频文件路径（仅当 path 为可列出的文件系统路径时）
  List<String> _collectAudioPaths(String dirPath) {
    final List<String> paths = [];
    try {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) return paths;
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (ext.isNotEmpty && _audioExtensions.contains(ext.substring(1))) {
            paths.add(entity.path);
          }
        }
      }
    } catch (e) {
      debugPrint('扫描目录失败: $e');
    }
    return paths;
  }

  /// 从单个文件路径读取元数据并构建 Track
  /// 支持 file 路径；content:// 仅用文件名生成简易信息
  Future<Track?> _trackFromFile(String filePath) async {
    try {
      // Android content:// 无法用 File 读取元数据，仅用文件名
      if (filePath.startsWith('content://')) {
        final name = p.basenameWithoutExtension(filePath);
        return Track(
          id: filePath,
          title: name.isNotEmpty ? name : filePath,
          artist: '未知艺术家',
          album: null,
          coverUrl: null,
          audioUrl: filePath,
          duration: 1,
          path: filePath,
        );
      }
      final file = File(filePath);
      if (!await file.exists()) return null;
      final metadata = await MetadataRetriever.fromFile(file);
      final title = metadata.trackName?.trim().isNotEmpty == true
          ? metadata.trackName!
          : p.basenameWithoutExtension(filePath);
      final artist = (metadata.trackArtistNames != null &&
              metadata.trackArtistNames!.isNotEmpty)
          ? metadata.trackArtistNames!.join(', ')
          : '未知艺术家';
      final durationSeconds = metadata.trackDuration != null
          ? (metadata.trackDuration! / 1000).round()
          : 0;
      return Track(
        id: filePath,
        title: title,
        artist: artist,
        album: metadata.albumName,
        coverUrl: null,
        audioUrl: filePath,
        duration: durationSeconds > 0 ? durationSeconds : 1,
        bitRate: metadata.bitrate,
        path: filePath,
      );
    } catch (e) {
      debugPrint('读取元数据失败 $filePath: $e');
      return null;
    }
  }

  /// 扫描音乐文件夹或已保存的文件列表，返回 Track 列表
  Future<List<Track>> scanLocalMusic() async {
    final folderPath = await getMusicFolderPath();
    final savedPaths = await getLocalFilePaths();

    List<String> pathsToScan = [];

    if (folderPath != null && folderPath.isNotEmpty) {
      // Android 上可能返回 content://，无法用 Directory 列出，则仅依赖已保存文件列表
      if (folderPath.startsWith('content://')) {
        pathsToScan = savedPaths;
      } else {
        pathsToScan = _collectAudioPaths(folderPath);
      }
    } else if (savedPaths.isNotEmpty) {
      pathsToScan = savedPaths;
    }

    if (pathsToScan.isEmpty) return [];

    final List<Track> tracks = [];
    for (final path in pathsToScan) {
      final track = await _trackFromFile(path);
      if (track != null) tracks.add(track);
    }
    // 按标题排序
    tracks.sort((a, b) => a.title.compareTo(b.title));
    return tracks;
  }

  /// 选择文件夹：返回用户选择的文件夹路径（可能为 content://）
  Future<String?> pickFolder() async {
    try {
      final path = await FilePicker.platform.getDirectoryPath();
      return path;
    } catch (e) {
      debugPrint('选择文件夹失败: $e');
      return null;
    }
  }

  /// 选择多个音频文件：返回文件路径列表
  Future<List<String>> pickAudioFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return [];
      return result.files
          .map((f) => f.path)
          .where((p) => p != null && p.isNotEmpty)
          .cast<String>()
          .toList();
    } catch (e) {
      debugPrint('选择文件失败: $e');
      return [];
    }
  }
}
