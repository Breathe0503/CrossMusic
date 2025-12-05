import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';
import '../models/playlist.dart';

class ApiService {
  late Dio _dio;
  
  // Navidrome 服务器配置（可通过SharedPreferences保存）
  String _serverUrl = '';
  String _username = '';
  String _password = '';
  final String _clientName = 'CrossMusic';
  
  // 配置加载状态
  bool _isConfigLoaded = false;
  Future<void>? _configLoadingFuture;
  
  ApiService() {
    _dio = Dio();
    _configLoadingFuture = _loadConfig();
  }
  
  // 确保配置已加载
  Future<void> ensureInitialized() async {
    if (!_isConfigLoaded && _configLoadingFuture != null) {
      await _configLoadingFuture;
    }
  }
  
  // 从SharedPreferences加载配置
  Future<void> _loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    _serverUrl = prefs.getString('navidrome_server_url') ?? '';
    _username = prefs.getString('navidrome_username') ?? '';
    _password = prefs.getString('navidrome_password') ?? '';
    _updateBaseUrl();
    _isConfigLoaded = true;
  }
  
  // 设置Navidrome服务器配置
  Future<void> setServerConfig({
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    _serverUrl = serverUrl;
    _username = username;
    _password = password;
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('navidrome_server_url', serverUrl);
    await prefs.setString('navidrome_username', username);
    await prefs.setString('navidrome_password', password);
    
    _updateBaseUrl();
  }
  
  void _updateBaseUrl() {
    if (_serverUrl.isNotEmpty) {
      // 确保URL以/结尾，并移除rest路径（我们会在请求中添加）
      String baseUrl = _serverUrl.replaceAll(RegExp(r'/+$'), '');
      _dio.options.baseUrl = baseUrl;
    }
  }
  
  // 生成Subsonic API认证参数
  Map<String, dynamic> _buildAuthParams() {
    final salt = DateTime.now().millisecondsSinceEpoch.toString();
    final token = _generateToken(_password, salt);
    
    return {
      'u': _username,
      't': token,
      's': salt,
      'c': _clientName,
      'v': '1.16.1', // Subsonic API版本
      'f': 'json', // 返回JSON格式
    };
  }
  
  // 生成认证token（MD5(password + salt)）
  String _generateToken(String password, String salt) {
    final bytes = utf8.encode(password + salt);
    final digest = md5.convert(bytes);
    return digest.toString();
  }
  
  // 构建完整的API URL
  String _buildApiUrl(String endpoint, {Map<String, dynamic>? additionalParams}) {
    final params = _buildAuthParams();
    if (additionalParams != null) {
      params.addAll(additionalParams);
    }
    
    final queryString = params.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value.toString())}')
        .join('&');
    
    return '/rest/$endpoint?$queryString';
  }
  
  // 发送API请求
  Future<Map<String, dynamic>> _request(String endpoint, {Map<String, dynamic>? params}) async {
    // 确保配置已加载
    await ensureInitialized();
    
    if (_serverUrl.isEmpty || _username.isEmpty || _password.isEmpty) {
      throw Exception('请先配置Navidrome服务器信息');
    }
    
    try {
      final url = _buildApiUrl(endpoint, additionalParams: params);
      final response = await _dio.get(url);
      
      if (response.statusCode == 200) {
        final data = response.data;
        if (data is Map<String, dynamic>) {
          final subsonicResponse = data['subsonic-response'];
          if (subsonicResponse != null) {
            if (subsonicResponse['status'] == 'ok') {
              return subsonicResponse;
            } else {
              final error = subsonicResponse['error'];
              throw Exception('API错误: ${error?['message'] ?? '未知错误'}');
            }
          }
        }
        throw Exception('无效的API响应格式');
      } else {
        throw Exception('HTTP错误: ${response.statusCode}');
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        throw Exception('连接超时，请检查服务器地址');
      } else if (e.type == DioExceptionType.connectionError) {
        throw Exception('无法连接到服务器，请检查网络和服务器地址');
      }
      throw Exception('网络错误: ${e.message}');
    }
  }
  
  // 将Subsonic的歌曲对象转换为Track
  Track _subsonicSongToTrack(Map<String, dynamic> song) {
    final id = song['id']?.toString() ?? '';
    final title = song['title'] ?? '未知标题';
    final artist = song['artist'] ?? '未知艺术家';
    final album = song['album'];
    final duration = (song['duration'] as num?)?.toInt() ?? 0;
    
    // 音频技术信息
    final bitRate = (song['bitRate'] as num?)?.toInt();
    final bitDepth = (song['bitDepth'] as num?)?.toInt();
    final samplingRate = (song['samplingRate'] as num?)?.toInt();
    final channelCount = (song['channelCount'] as num?)?.toInt();
    final suffix = song['suffix'] as String?;
    final size = (song['size'] as num?)?.toInt();
    
    // 构建流媒体URL
    final streamUrl = _buildStreamUrl(id);
    
    // 构建封面URL
    String? coverUrl;
    if (song['coverArt'] != null) {
      coverUrl = _buildCoverArtUrl(song['coverArt'].toString());
    }
    
    return Track(
      id: id,
      title: title,
      artist: artist,
      album: album,
      coverUrl: coverUrl,
      audioUrl: streamUrl,
      duration: duration,
      bitRate: bitRate,
      bitDepth: bitDepth,
      samplingRate: samplingRate,
      channelCount: channelCount,
      suffix: suffix,
      size: size,
    );
  }
  
  // 构建流媒体URL
  String _buildStreamUrl(String songId) {
    final params = _buildAuthParams();
    params['id'] = songId;
    final queryString = params.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value.toString())}')
        .join('&');
    return '${_dio.options.baseUrl}/rest/stream?$queryString';
  }
  
  // 构建封面URL
  String _buildCoverArtUrl(String coverArtId) {
    final params = _buildAuthParams();
    params['id'] = coverArtId;
    final queryString = params.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value.toString())}')
        .join('&');
    return '${_dio.options.baseUrl}/rest/getCoverArt?$queryString';
  }

  // 测试连接
  Future<bool> ping() async {
    try {
      final response = await _request('ping');
      return response['status'] == 'ok';
    } catch (e) {
      return false;
    }
  }
  
  // 获取推荐歌单（使用播放列表）
  Future<List<Playlist>> getFeaturedPlaylists() async {
    try {
      final response = await _request('getPlaylists');
      final playlistsData = response['playlists'];
      
      if (playlistsData == null || playlistsData['playlist'] == null) {
        return [];
      }
      
      final playlistsList = playlistsData['playlist'];
      // 处理单个播放列表或列表
      final List<dynamic> playlists = playlistsList is List 
          ? playlistsList 
          : [playlistsList];
      
      return playlists.map((p) {
        final id = p['id']?.toString() ?? '';
        final name = p['name'] ?? '未命名播放列表';
        final comment = p['comment'];
        final coverArt = p['coverArt'];
        final songCount = (p['songCount'] as num?)?.toInt() ?? 0;
        
        String? coverUrl;
        if (coverArt != null) {
          coverUrl = _buildCoverArtUrl(coverArt.toString());
        }
        
        return Playlist(
          id: id,
          name: name,
          description: comment,
          coverUrl: coverUrl,
          ownerName: p['owner'] ?? '未知',
          trackCount: songCount,
          tracks: [], // 需要调用getPlaylist获取详情
        );
      }).toList();
    } catch (e) {
      // 如果获取失败，返回空列表或使用专辑作为备选
      return await _getFeaturedAlbums();
    }
  }
  
  // 获取推荐专辑（作为播放列表的备选）
  Future<List<Playlist>> _getFeaturedAlbums() async {
    try {
      final response = await _request('getAlbumList', params: {
        'type': 'random',
        'size': 10,
      });
      
      final albumsData = response['albumList'];
      if (albumsData == null || albumsData['album'] == null) {
        return [];
      }
      
      final albumsList = albumsData['album'];
      final List<dynamic> albums = albumsList is List 
          ? albumsList 
          : [albumsList];
      
      return albums.map((a) {
        final id = a['id']?.toString() ?? '';
        final name = a['name'] ?? '未命名专辑';
        final artist = a['artist'] ?? '未知艺术家';
        final coverArt = a['coverArt'];
        final songCount = (a['songCount'] as num?)?.toInt() ?? 0;
        
        String? coverUrl;
        if (coverArt != null) {
          coverUrl = _buildCoverArtUrl(coverArt.toString());
        }
        
        return Playlist(
          id: id,
          name: name,
          description: '专辑 - $artist',
          coverUrl: coverUrl,
          ownerName: artist,
          trackCount: songCount,
          tracks: [],
        );
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // 获取专辑列表（支持分页）
  Future<List<Playlist>> getAlbumList({
    String type = 'newest',
    int offset = 0,
    int size = 20,
  }) async {
    try {
      final response = await _request('getAlbumList', params: {
        'type': type,
        'offset': offset,
        'size': size,
      });
      
      final albumsData = response['albumList'];
      if (albumsData == null || albumsData['album'] == null) {
        return [];
      }
      
      final albumsList = albumsData['album'];
      final List<dynamic> albums = albumsList is List 
          ? albumsList 
          : [albumsList];
      
      return albums.map((a) {
        final id = a['id']?.toString() ?? '';
        final name = a['name'] ?? '未命名专辑';
        final artist = a['artist'] ?? '未知艺术家';
        final coverArt = a['coverArt'];
        final songCount = (a['songCount'] as num?)?.toInt() ?? 0;
        
        String? coverUrl;
        if (coverArt != null) {
          coverUrl = _buildCoverArtUrl(coverArt.toString());
        }
        
        return Playlist(
          id: id,
          name: name,
          description: '专辑 - $artist',
          coverUrl: coverUrl,
          ownerName: artist,
          trackCount: songCount,
          tracks: [],
        );
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // 获取歌单详情（支持播放列表和专辑）
  Future<Playlist> getPlaylist(String id) async {
    // 先尝试作为播放列表获取
    try {
      final response = await _request('getPlaylist', params: {'id': id});
      final playlistData = response['playlist'];
      
      if (playlistData != null) {
        final name = playlistData['name'] ?? '未命名播放列表';
        final comment = playlistData['comment'];
        final coverArt = playlistData['coverArt'];
        final owner = playlistData['owner'] ?? '未知';
        
        // 获取歌曲列表
        List<Track> tracks = [];
        if (playlistData['entry'] != null) {
          final entries = playlistData['entry'];
          final List<dynamic> entryList = entries is List ? entries : [entries];
          tracks = entryList.map((e) => _subsonicSongToTrack(e)).toList();
        }
        
        String? coverUrl;
        if (coverArt != null) {
          coverUrl = _buildCoverArtUrl(coverArt.toString());
        }
        
        return Playlist(
          id: id,
          name: name,
          description: comment,
          coverUrl: coverUrl,
          ownerName: owner,
          trackCount: tracks.length,
          tracks: tracks,
        );
      }
    } catch (e) {
      // 如果获取播放列表失败，尝试作为专辑获取
    }
    
    // 如果播放列表获取失败，尝试作为专辑获取
    return await getAlbum(id);
  }
  
  // 获取专辑详情（也可以作为播放列表使用）
  Future<Playlist> getAlbum(String id) async {
    try {
      final response = await _request('getAlbum', params: {'id': id});
      final albumData = response['album'];
      
      if (albumData == null) {
        throw Exception('专辑不存在');
      }
      
      final name = albumData['name'] ?? '未命名专辑';
      final artist = albumData['artist'] ?? '未知艺术家';
      final coverArt = albumData['coverArt'];
      
      // 获取歌曲列表
      List<Track> tracks = [];
      if (albumData['song'] != null) {
        final songs = albumData['song'];
        final List<dynamic> songList = songs is List ? songs : [songs];
        tracks = songList.map((s) => _subsonicSongToTrack(s)).toList();
      }
      
      String? coverUrl;
      if (coverArt != null) {
        coverUrl = _buildCoverArtUrl(coverArt.toString());
      }
      
      return Playlist(
        id: id,
        name: name,
        description: '专辑 - $artist',
        coverUrl: coverUrl,
        ownerName: artist,
        trackCount: tracks.length,
        tracks: tracks,
      );
    } catch (e) {
      throw Exception('获取专辑失败: $e');
    }
  }

  // 搜索歌曲
  Future<List<Track>> searchTracks(String query) async {
    try {
      final response = await _request('search2', params: {
        'query': query,
        'songCount': 50,
      });
      
      final searchResult = response['searchResult2'];
      if (searchResult == null || searchResult['song'] == null) {
        return [];
      }
      
      final songs = searchResult['song'];
      final List<dynamic> songList = songs is List ? songs : [songs];
      
      return songList.map((s) => _subsonicSongToTrack(s)).toList();
    } catch (e) {
      throw Exception('搜索失败: $e');
    }
  }

  // 获取最近播放
  Future<List<Track>> getRecentTracks() async {
    try {
      final response = await _request('getAlbumList', params: {
        'type': 'recent',
        'size': 20,
      });
      
      final albumsData = response['albumList'];
      if (albumsData == null || albumsData['album'] == null) {
        return [];
      }
      
      final albumsList = albumsData['album'];
      final List<dynamic> albums = albumsList is List 
          ? albumsList 
          : [albumsList];
      
      // 获取第一个专辑的歌曲作为最近播放
      if (albums.isNotEmpty) {
        final firstAlbum = albums.first;
        final albumId = firstAlbum['id']?.toString();
        if (albumId != null) {
          final album = await getAlbum(albumId);
          return album.tracks.take(10).toList();
        }
      }
      
      return [];
    } catch (e) {
      // 如果失败，尝试使用随机专辑
      try {
        final response = await _request('getAlbumList', params: {
          'type': 'random',
          'size': 1,
        });
        final albumsData = response['albumList'];
        if (albumsData != null && albumsData['album'] != null) {
          final album = albumsData['album'];
          final albumId = album is List ? album.first['id'] : album['id'];
          if (albumId != null) {
            final albumPlaylist = await getAlbum(albumId.toString());
            return albumPlaylist.tracks.take(10).toList();
          }
        }
      } catch (_) {}
      return [];
    }
  }

  // 获取所有歌曲（通过 search3 API）
  Future<List<Track>> getAllSongs({
    int offset = 0,
    int size = 50,
    String? query,
  }) async {
    try {
      final response = await _request('search3', params: {
        'query': query ?? '',
        'songCount': size,
        'songOffset': offset,
        'artistCount': 0,
        'albumCount': 0,
      });
      
      final searchResult = response['searchResult3'];
      if (searchResult == null || searchResult['song'] == null) {
        return [];
      }
      
      final songs = searchResult['song'];
      final List<dynamic> songList = songs is List ? songs : [songs];
      
      return songList.map((s) => _subsonicSongToTrack(s)).toList();
    } catch (e) {
      throw Exception('获取歌曲列表失败: $e');
    }
  }

  // 获取随机歌曲
  Future<List<Track>> getRandomSongs({int size = 50}) async {
    try {
      final response = await _request('getRandomSongs', params: {
        'size': size,
      });
      
      final randomSongs = response['randomSongs'];
      if (randomSongs == null || randomSongs['song'] == null) {
        return [];
      }
      
      final songs = randomSongs['song'];
      final List<dynamic> songList = songs is List ? songs : [songs];
      
      return songList.map((s) => _subsonicSongToTrack(s)).toList();
    } catch (e) {
      throw Exception('获取随机歌曲失败: $e');
    }
  }

  // 获取媒体库统计信息
  Future<Map<String, int>> getLibraryStats() async {
    try {
      final response = await _request('getScanStatus');
      final scanStatus = response['scanStatus'];
      
      return {
        'songCount': (scanStatus?['count'] as num?)?.toInt() ?? 0,
        'folderCount': (scanStatus?['folderCount'] as num?)?.toInt() ?? 0,
      };
    } catch (e) {
      // 如果获取失败，返回默认值
      return {'songCount': 0, 'folderCount': 0};
    }
  }

  // 创建新歌单
  Future<Playlist> createPlaylist({
    required String name,
    String? description,
  }) async {
    try {
      final params = {'name': name};
      if (description != null && description.isNotEmpty) {
        params['comment'] = description;
      }
      
      final response = await _request('createPlaylist', params: params);
      final playlistId = response['id']?.toString();
      
      if (playlistId == null) {
        throw Exception('创建播放列表失败');
      }
      
      // 返回新创建的播放列表
      return Playlist(
        id: playlistId,
        name: name,
        description: description,
        coverUrl: null,
        ownerName: _username,
        trackCount: 0,
        tracks: [],
      );
    } catch (e) {
      throw Exception('创建播放列表失败: $e');
    }
  }

  // 获取歌词（从服务器）
  Future<String?> getLyrics({
    required String artist,
    required String title,
  }) async {
    try {
      final response = await _request('getLyrics', params: {
        'artist': artist,
        'title': title,
      });
      
      final lyricsData = response['lyrics'];
      if (lyricsData == null) {
        return null;
      }
      
      // Subsonic API 返回的歌词可能是对象或字符串
      if (lyricsData is Map) {
        return lyricsData['value'] as String?;
      } else if (lyricsData is String) {
        return lyricsData;
      }
      
      return null;
    } catch (e) {
      // 如果获取失败，返回 null
      return null;
    }
  }

  // 从网易云音乐搜索歌词
  Future<String?> searchLyricsFromNetease({
    required String artist,
    required String title,
  }) async {
    try {
      // 搜索歌曲获取 ID
      final searchUrl = 'https://music.163.com/api/search/get/web?csrf_token=&type=1&s=${Uri.encodeComponent('$title $artist')}&limit=1';
      final searchResponse = await _dio.get(searchUrl);
      
      if (searchResponse.statusCode != 200) return null;
      
      final searchData = searchResponse.data;
      if (searchData == null || searchData['result'] == null) return null;
      
      final songs = searchData['result']['songs'];
      if (songs == null || songs.isEmpty) return null;
      
      final songId = songs[0]['id'];
      if (songId == null) return null;
      
      // 获取歌词
      final lyricsUrl = 'https://music.163.com/api/song/lyric?id=$songId&lv=1';
      final lyricsResponse = await _dio.get(lyricsUrl);
      
      if (lyricsResponse.statusCode != 200) return null;
      
      final lyricsData = lyricsResponse.data;
      if (lyricsData == null || lyricsData['lrc'] == null) return null;
      
      final lyric = lyricsData['lrc']['lyric'] as String?;
      if (lyric == null || lyric.isEmpty) return null;
      
      // 清理歌词格式（移除时间标签）
      return _cleanLyrics(lyric);
    } catch (e) {
      return null;
    }
  }

  // 从 QQ 音乐搜索歌词
  Future<String?> searchLyricsFromQQ({
    required String artist,
    required String title,
  }) async {
    try {
      // QQ 音乐搜索 API
      final searchUrl = 'https://c.y.qq.com/soso/fcgi-bin/client_search_cp?w=${Uri.encodeComponent('$title $artist')}&format=json&n=1';
      final searchResponse = await _dio.get(searchUrl);
      
      if (searchResponse.statusCode != 200) return null;
      
      final searchData = searchResponse.data;
      if (searchData == null || searchData['data'] == null) return null;
      
      final songs = searchData['data']['song']?['list'];
      if (songs == null || songs.isEmpty) return null;
      
      final songMid = songs[0]['songmid'];
      if (songMid == null) return null;
      
      // 获取歌词
      final lyricsUrl = 'https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=$songMid&format=json&nobase64=1';
      final lyricsResponse = await _dio.get(
        lyricsUrl,
        options: Options(headers: {'Referer': 'https://y.qq.com/'}),
      );
      
      if (lyricsResponse.statusCode != 200) return null;
      
      final lyricsData = lyricsResponse.data;
      if (lyricsData == null || lyricsData['lyric'] == null) return null;
      
      final lyric = lyricsData['lyric'] as String?;
      if (lyric == null || lyric.isEmpty) return null;
      
      return _cleanLyrics(lyric);
    } catch (e) {
      return null;
    }
  }

  // 清理歌词格式（移除时间标签）
  String _cleanLyrics(String lyrics) {
    // 移除时间标签 [00:00.00]
    final cleanedLyrics = lyrics
        .replaceAll(RegExp(r'\[\d{2}:\d{2}\.\d{2,3}\]'), '')
        .replaceAll(RegExp(r'\[\d{2}:\d{2}\]'), '')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .where((line) => !line.startsWith('['))  // 移除其他标签行
        .join('\n');
    return cleanedLyrics.trim();
  }

}

