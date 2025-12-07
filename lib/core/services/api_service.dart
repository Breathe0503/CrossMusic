import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';
import '../models/playlist.dart';

class ApiService {
  late Dio _dio;
  late Dio _externalDio;  // 用于外部 API 请求
  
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
    _externalDio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
    ));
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
    final path = song['path'] as String?;
    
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
      path: path,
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

  // 获取缓存的歌词
  Future<String?> getCachedLyrics({required String trackId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lyrics = prefs.getString('lyrics_$trackId');
      if (lyrics != null && lyrics.isNotEmpty) {
        print('[歌词] 本地缓存: 找到歌词 (${lyrics.length} 字符)');
        return lyrics;
      }
      print('[歌词] 本地缓存: 无缓存');
      return null;
    } catch (e) {
      print('[歌词] 本地缓存: 读取错误 $e');
      return null;
    }
  }

  // 保存歌词到本地
  Future<void> saveLyrics({required String trackId, required String lyrics}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lyrics_$trackId', lyrics);
      print('[歌词] 本地缓存: 已保存 (${lyrics.length} 字符)');
    } catch (e) {
      print('[歌词] 本地缓存: 保存错误 $e');
    }
  }


  // 获取所有缓存的歌词 ID 列表
  Future<List<String>> getAllCachedLyricsIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys();
      final lyricsKeys = keys.where((key) => key.startsWith('lyrics_')).toList();
      return lyricsKeys.map((key) => key.substring(7)).toList(); // 移除 'lyrics_' 前缀
    } catch (e) {
      print('[歌词] 获取缓存列表错误: $e');
      return [];
    }
  }

  // 获取歌词（从服务器）
  Future<String?> getLyrics({
    required String artist,
    required String title,
  }) async {
    print('[歌词] 服务器: 搜索 "$title"');
    try {
      final response = await _request('getLyrics', params: {
        'title': title,
      });
      
      final lyricsData = response['lyrics'];
      if (lyricsData == null) {
        print('[歌词] 服务器: 无歌词数据');
        return null;
      }
      
      // Subsonic API 返回的歌词可能是对象或字符串
      String? rawLyrics;
      if (lyricsData is Map) {
        print('[歌词] 服务器: 歌词类型 Map, 字段: ${lyricsData.keys.toList()}');
        // 尝试多个可能的字段名
        rawLyrics = lyricsData['value'] as String? ??
                    lyricsData['text'] as String? ??
                    lyricsData['lyrics'] as String? ??
                    lyricsData['content'] as String?;
        
        // 如果所有字段都为空，打印 Map 内容用于调试
        if (rawLyrics == null || rawLyrics.isEmpty) {
          print('[歌词] 服务器: Map 中未找到歌词字段，Map 内容: $lyricsData');
        }
      } else if (lyricsData is String) {
        rawLyrics = lyricsData;
        print('[歌词] 服务器: 歌词类型 String');
      } else {
        print('[歌词] 服务器: 歌词类型未知: ${lyricsData.runtimeType}');
      }
      
      // 清理歌词格式
      if (rawLyrics != null && rawLyrics.isNotEmpty) {
        final cleaned = _cleanLyrics(rawLyrics);
        print('[歌词] 服务器: 成功获取歌词 (${cleaned.length} 字符)');
        return cleaned;
      }
      
      print('[歌词] 服务器: 歌词为空');
      return null;
    } catch (e) {
      print('[歌词] 服务器: 错误 $e');
      return null;
    }
  }

  // Genius API 配置
  static const String _geniusClientId = 'Fv0081cJRnKp4cW_EEoIhfA5Lr0PMWH3C_6MUmslLSwvZOlOPjVAg0Ri8dZJSXBR';
  static const String _geniusClientSecret = 'tEIaGRJLqkGJt6ag432e-vkApyr77JGx7DVV6hW6VErJBE2QIIV7-wjocZb0WqeD';
  
  String? _geniusAccessToken;
  DateTime? _geniusTokenExpiry;
  
  // 获取 Genius Access Token
  Future<String?> _getGeniusAccessToken() async {
    // 检查缓存的 token 是否有效
    if (_geniusAccessToken != null && _geniusTokenExpiry != null) {
      if (DateTime.now().isBefore(_geniusTokenExpiry!)) {
        print('[歌词] Genius: 使用缓存的 token');
        return _geniusAccessToken;
      }
    }
    
    // 尝试从 SharedPreferences 读取
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString('genius_access_token');
    final savedExpiry = prefs.getInt('genius_token_expiry');
    
    if (savedToken != null && savedExpiry != null) {
      final expiryTime = DateTime.fromMillisecondsSinceEpoch(savedExpiry);
      if (DateTime.now().isBefore(expiryTime)) {
        _geniusAccessToken = savedToken;
        _geniusTokenExpiry = expiryTime;
        print('[歌词] Genius: 从存储读取 token');
        return _geniusAccessToken;
      }
    }
    
    // 需要获取新 token
    print('[歌词] Genius: 获取新 token');
    try {
      final response = await _externalDio.post(
        'https://api.genius.com/oauth/token',
        data: {
          'client_id': _geniusClientId,
          'client_secret': _geniusClientSecret,
          'grant_type': 'client_credentials',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );
      
      if (response.statusCode == 200) {
        final data = response.data;
        _geniusAccessToken = data['access_token'] as String?;
        final expiresIn = data['expires_in'] as int? ?? 3600; // 默认 1 小时
        _geniusTokenExpiry = DateTime.now().add(Duration(seconds: expiresIn - 60)); // 提前 60 秒过期
        
        // 保存到 SharedPreferences
        await prefs.setString('genius_access_token', _geniusAccessToken!);
        await prefs.setInt('genius_token_expiry', _geniusTokenExpiry!.millisecondsSinceEpoch);
        
        print('[歌词] Genius: 成功获取新 token，有效期 $expiresIn 秒');
        return _geniusAccessToken;
      }
      
      print('[歌词] Genius: 获取 token 失败 HTTP ${response.statusCode}');
    } catch (e) {
      print('[歌词] Genius: 获取 token 错误 $e');
      
      // 如果 OAuth 失败，使用 Client Access Token 作为后备
      // 在 Genius 开发者控制台生成的 token 通常不会过期
      _geniusAccessToken = _geniusClientSecret;
      _geniusTokenExpiry = DateTime.now().add(const Duration(days: 365));
      print('[歌词] Genius: 使用 Client Access Token 作为后备');
      return _geniusAccessToken;
    }
    
    return null;
  }

  // 从网易云音乐搜索歌词
  // 搜索网易云歌曲列表
  Future<List<Map<String, dynamic>>> searchNeteaseSongs({
    required String title,
    int limit = 10,
    int offset = 0,
  }) async {
    print('[歌词] 网易云: 搜索 "$title" (limit: $limit, offset: $offset)');
    try {
      // 清理歌曲名称（移除 [Live] 等后缀）
      final cleanTitle = title.replaceAll(RegExp(r'\s*\[.*?\]\s*'), '').trim();
      print('[歌词] 网易云: 清理后标题 "$cleanTitle"');
      
      // 搜索歌曲
      final searchUrl = 'https://music.163.com/api/search/get';
      final searchResponse = await _externalDio.post(
        searchUrl,
        data: 's=$cleanTitle&type=1&limit=$limit&offset=$offset',
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {
            'Referer': 'https://music.163.com/',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          },
        ),
      );
      
      if (searchResponse.statusCode != 200) {
        print('[歌词] 网易云: 搜索失败 HTTP ${searchResponse.statusCode}');
        return [];
      }
      
      // 处理响应数据（可能是 String 或 Map）
      var searchData = searchResponse.data;
      if (searchData is String) {
        searchData = json.decode(searchData);
      }
      
      if (searchData == null || searchData['result'] == null) {
        print('[歌词] 网易云: 搜索无结果');
        return [];
      }
      
      final result = searchData['result'];
      if (result['songs'] == null) {
        print('[歌词] 网易云: songs 字段为空');
        return [];
      }
      
      final songs = result['songs'] as List;
      print('[歌词] 网易云: 找到 ${songs.length} 首歌曲');
      
      // 返回歌曲列表
      return songs.cast<Map<String, dynamic>>();
    } catch (e) {
      print('[歌词] 网易云: 搜索错误 $e');
      return [];
    }
  }
  
  // 根据歌曲ID获取网易云歌词
  Future<String?> getNeteaseLyricsBySongId(int songId) async {
    try {
      print('[歌词] 网易云: 获取歌词 (ID: $songId)');
      
      // 获取歌词
      final lyricsUrl = 'https://music.163.com/api/song/lyric?id=$songId&lv=1&tv=1';
      final lyricsResponse = await _externalDio.get(
        lyricsUrl,
        options: Options(
          headers: {
            'Referer': 'https://music.163.com/',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          },
        ),
      );
      
      if (lyricsResponse.statusCode != 200) {
        print('[歌词] 网易云: 获取歌词失败 HTTP ${lyricsResponse.statusCode}');
        return null;
      }
      
      // 处理响应数据（可能是 String 或 Map）
      var lyricsData = lyricsResponse.data;
      if (lyricsData is String) {
        lyricsData = json.decode(lyricsData);
      }
      
      if (lyricsData == null) {
        print('[歌词] 网易云: 歌词数据为空');
        return null;
      }
      
      // 尝试获取 lrc（歌词）和 tlyric（翻译歌词）
      String? lrcContent;
      
      // 优先使用 lrc.lyric
      if (lyricsData['lrc'] != null && lyricsData['lrc']['lyric'] != null) {
        lrcContent = lyricsData['lrc']['lyric'] as String?;
        print('[歌词] 网易云: 使用 lrc.lyric');
      }
      // 如果没有，尝试 klyric（卡拉OK歌词，通常有时间）
      else if (lyricsData['klyric'] != null && lyricsData['klyric']['lyric'] != null) {
        lrcContent = lyricsData['klyric']['lyric'] as String?;
        print('[歌词] 网易云: 使用 klyric.lyric');
      }
      // 最后尝试 tlyric（翻译歌词）
      else if (lyricsData['tlyric'] != null && lyricsData['tlyric']['lyric'] != null) {
        lrcContent = lyricsData['tlyric']['lyric'] as String?;
        print('[歌词] 网易云: 使用 tlyric.lyric');
      }
      
      if (lrcContent == null || lrcContent.isEmpty) {
        print('[歌词] 网易云: 歌词内容为空');
        return null;
      }
      
      print('[歌词] 网易云: 成功获取歌词 (${lrcContent.length} 字符)');
      
      // 检查是否包含时间标签
      final hasTimeTags = RegExp(r'\[\d{2}:\d{2}').hasMatch(lrcContent);
      print('[歌词] 网易云: 是否包含时间标签: $hasTimeTags');
      
      // 返回原始 LRC 格式
      return lrcContent.trim();
    } catch (e) {
      print('[歌词] 网易云: 获取歌词错误 $e');
      return null;
    }
  }
  
  // 兼容旧方法：自动选择结果（优先选择歌手相同的）
  Future<String?> searchLyricsFromNetease({
    required String artist,
    required String title,
  }) async {
    // 搜索更多结果以便匹配歌手
    final songs = await searchNeteaseSongs(title: title, limit: 10);
    if (songs.isEmpty) {
      return null;
    }
    
    // 解析原始艺术家名称（可能包含多个艺术家）
    final originalArtists = _parseArtists(artist);
    print('[歌词] 网易云: 原始艺术家: $originalArtists');
    
    // 优先查找歌手匹配的歌曲
    Map<String, dynamic>? selectedSong;
    
    // 精确匹配
    for (final song in songs) {
      final songArtists = _getSongArtists(song);
      if (_hasMatchingArtist(originalArtists, songArtists, exact: true)) {
        selectedSong = song;
        print('[歌词] 网易云: 找到歌手精确匹配的歌曲 "${song['name']}" - $songArtists');
        break;
      }
    }
    
    // 如果没有精确匹配，尝试模糊匹配（包含关系）
    if (selectedSong == null) {
      for (final song in songs) {
        final songArtists = _getSongArtists(song);
        if (_hasMatchingArtist(originalArtists, songArtists, exact: false)) {
          selectedSong = song;
          print('[歌词] 网易云: 找到歌手模糊匹配的歌曲 "${song['name']}" - $songArtists');
          break;
        }
      }
    }
    
    // 如果还是没有匹配，使用第一个结果
    selectedSong ??= songs[0];
    final songArtists = _getSongArtists(selectedSong);
    print('[歌词] 网易云: 使用歌曲 "${selectedSong['name']}" - $songArtists');
    
    final songId = selectedSong['id'] as int;
    return await getNeteaseLyricsBySongId(songId);
  }
  
  // 解析艺术家名称列表（处理多个艺术家的情况）
  List<String> _parseArtists(String artistStr) {
    return artistStr
        .split(RegExp(r'[&,，、/]'))
        .map((name) => _cleanArtistName(name))
        .where((name) => name.isNotEmpty)
        .toList();
  }
  
  // 获取歌曲的艺术家列表
  List<String> _getSongArtists(Map<String, dynamic> song) {
    final artists = song['artists'] as List?;
    if (artists == null || artists.isEmpty) {
      return [];
    }
    return artists
        .map((artistData) {
          final name = (artistData as Map<String, dynamic>)['name'] as String? ?? '';
          return _cleanArtistName(name);
        })
        .where((name) => name.isNotEmpty)
        .toList();
  }
  
  // 检查是否有匹配的艺术家
  bool _hasMatchingArtist(List<String> originalArtists, List<String> songArtists, {required bool exact}) {
    for (final originalArtist in originalArtists) {
      for (final songArtist in songArtists) {
        if (exact) {
          if (originalArtist == songArtist) {
            return true;
          }
        } else {
          // 模糊匹配：检查是否包含
          if (originalArtist.contains(songArtist) || songArtist.contains(originalArtist)) {
            return true;
          }
        }
      }
    }
    return false;
  }
  
  // 清理艺术家名称用于匹配（移除常见后缀和符号）
  String _cleanArtistName(String name) {
    return name
        .replaceAll(RegExp(r'\s*\(.*?\)\s*'), '')  // 移除括号内容
        .replaceAll(RegExp(r'\s*\[.*?\]\s*'), '')  // 移除方括号内容
        .trim()
        .toLowerCase();
  }

  // 从歌词迷搜索歌词（备用方案）
  Future<String?> searchLyricsFromGecimi({
    required String artist,
    required String title,
  }) async {
    print('[歌词] 歌词迷: 搜索 "$title"');
    try {
      // 清理歌曲名称
      final cleanTitle = title.replaceAll(RegExp(r'\s*\[.*?\]\s*'), '').trim();
      // 歌词迷 API - 只使用歌曲名称搜索
      final url = 'https://gecimi.com/api/lyric/$cleanTitle';
      print('[歌词] 歌词迷: 请求 $url');
      final response = await _externalDio.get(url);
      
      if (response.statusCode != 200) {
        print('[歌词] 歌词迷: HTTP ${response.statusCode}');
        return null;
      }
      
      final data = response.data;
      if (data == null || data['result'] == null) {
        print('[歌词] 歌词迷: 无结果');
        return null;
      }
      
      final results = data['result'] as List?;
      if (results == null || results.isEmpty) {
        print('[歌词] 歌词迷: 结果为空');
        return null;
      }
      
      print('[歌词] 歌词迷: 找到 ${results.length} 个结果');
      
      // 获取第一个结果的歌词
      final lrcUrl = results[0]['lrc'] as String?;
      if (lrcUrl == null) {
        print('[歌词] 歌词迷: 无 LRC 链接');
        return null;
      }
      
      print('[歌词] 歌词迷: 下载 LRC $lrcUrl');
      // 下载 LRC 文件
      final lrcResponse = await _externalDio.get(lrcUrl);
      if (lrcResponse.statusCode != 200) {
        print('[歌词] 歌词迷: LRC 下载失败 ${lrcResponse.statusCode}');
        return null;
      }
      
      final lrcContent = lrcResponse.data as String?;
      if (lrcContent == null || lrcContent.isEmpty) {
        print('[歌词] 歌词迷: LRC 内容为空');
        return null;
      }
      
      print('[歌词] 歌词迷: 成功获取歌词 (${lrcContent.length} 字符)');
      return _cleanLyrics(lrcContent);
    } catch (e) {
      print('[歌词] 歌词迷: 错误 $e');
      return null;
    }
  }

  // 从 Genius 搜索歌词
  Future<String?> searchLyricsFromGenius({
    required String artist,
    required String title,
  }) async {
    print('[歌词] Genius: 搜索 "$title"');
    try {
      // 获取有效的 access token
      final accessToken = await _getGeniusAccessToken();
      if (accessToken == null) {
        print('[歌词] Genius: 无法获取 access token');
        return null;
      }
      
      // 搜索歌曲 - 只使用歌曲名称
      final query = Uri.encodeComponent(title);
      final searchUrl = 'https://api.genius.com/search?q=$query';
      print('[歌词] Genius: 搜索 API $searchUrl');
      
      final searchResponse = await _externalDio.get(
        searchUrl,
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );
      
      if (searchResponse.statusCode != 200) {
        print('[歌词] Genius: 搜索失败 HTTP ${searchResponse.statusCode}');
        return null;
      }
      
      final searchData = searchResponse.data;
      if (searchData == null || searchData['response'] == null) {
        print('[歌词] Genius: 搜索响应为空');
        return null;
      }
      
      final hits = searchData['response']['hits'] as List?;
      if (hits == null || hits.isEmpty) {
        print('[歌词] Genius: 无搜索结果');
        return null;
      }
      
      print('[歌词] Genius: 找到 ${hits.length} 个结果');
      
      // 获取第一个结果的歌词页面 URL
      final songPath = hits[0]['result']?['path'] as String?;
      final songTitle = hits[0]['result']?['title'] as String?;
      print('[歌词] Genius: 第一个结果: $songTitle, path: $songPath');
      
      if (songPath == null) {
        print('[歌词] Genius: 无歌词页面路径');
        return null;
      }
      
      // 从 Genius 网页获取歌词
      final lyricsUrl = 'https://genius.com$songPath';
      print('[歌词] Genius: 获取歌词页面 $lyricsUrl');
      
      final pageResponse = await _externalDio.get(
        lyricsUrl,
        options: Options(
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          },
        ),
      );
      
      if (pageResponse.statusCode != 200) {
        print('[歌词] Genius: 页面获取失败 HTTP ${pageResponse.statusCode}');
        return null;
      }
      
      final html = pageResponse.data as String;
      print('[歌词] Genius: 页面大小 ${html.length} 字符');
      
      // 提取歌词内容
      final lyrics = _extractLyricsFromGeniusHtml(html);
      if (lyrics != null && lyrics.isNotEmpty) {
        print('[歌词] Genius: 成功提取歌词 (${lyrics.length} 字符)');
      } else {
        print('[歌词] Genius: 歌词提取失败');
      }
      return lyrics;
    } catch (e) {
      print('[歌词] Genius: 错误 $e');
      return null;
    }
  }

  // 从 Genius HTML 页面提取歌词
  String? _extractLyricsFromGeniusHtml(String html) {
    try {
      // 方法1: 查找 data-lyrics-container="true"
      print('[歌词] Genius 解析: 尝试方法1 (data-lyrics-container)');
      var lyricsPattern = RegExp(
        r'data-lyrics-container="true"[^>]*>([\s\S]*?)</div>',
        multiLine: true,
      );
      var matches = lyricsPattern.allMatches(html).toList();
      print('[歌词] Genius 解析: 方法1 匹配 ${matches.length} 个');
      
      if (matches.isNotEmpty) {
        final lyricsHtml = matches.map((m) => m.group(1) ?? '').join('\n');
        final cleaned = _cleanHtmlLyrics(lyricsHtml);
        if (cleaned.isNotEmpty) {
          print('[歌词] Genius 解析: 方法1 成功');
          return cleaned;
        }
      }
      
      // 方法2: 查找 Lyrics__Container 类
      print('[歌词] Genius 解析: 尝试方法2 (Lyrics__Container)');
      lyricsPattern = RegExp(
        r'class="[^"]*Lyrics__Container[^"]*"[^>]*>([\s\S]*?)</div>',
        multiLine: true,
      );
      matches = lyricsPattern.allMatches(html).toList();
      print('[歌词] Genius 解析: 方法2 匹配 ${matches.length} 个');
      
      if (matches.isNotEmpty) {
        final lyricsHtml = matches.map((m) => m.group(1) ?? '').join('\n');
        final cleaned = _cleanHtmlLyrics(lyricsHtml);
        if (cleaned.isNotEmpty) {
          print('[歌词] Genius 解析: 方法2 成功');
          return cleaned;
        }
      }
      
      // 方法3: 查找 lyrics 相关的 JSON 数据
      print('[歌词] Genius 解析: 尝试方法3 (JSON lyrics)');
      final jsonPattern = RegExp(r'"lyrics":\s*\{[^}]*"plain":\s*"([^"]+)"');
      final jsonMatch = jsonPattern.firstMatch(html);
      if (jsonMatch != null) {
        var lyrics = jsonMatch.group(1) ?? '';
        lyrics = lyrics.replaceAll('\\n', '\n').replaceAll('\\r', '');
        if (lyrics.isNotEmpty) {
          print('[歌词] Genius 解析: 方法3 成功');
          return lyrics;
        }
      }
      print('[歌词] Genius 解析: 方法3 无匹配');
      
      // 方法4: 查找歌词区域的所有文本
      print('[歌词] Genius 解析: 尝试方法4 (lyrics div)');
      final sectionPattern = RegExp(
        r'<div[^>]*class="[^"]*lyrics[^"]*"[^>]*>([\s\S]*?)</div>',
        caseSensitive: false,
        multiLine: true,
      );
      matches = sectionPattern.allMatches(html).toList();
      print('[歌词] Genius 解析: 方法4 匹配 ${matches.length} 个');
      
      if (matches.isNotEmpty) {
        final lyricsHtml = matches.map((m) => m.group(1) ?? '').join('\n');
        final cleaned = _cleanHtmlLyrics(lyricsHtml);
        if (cleaned.isNotEmpty) {
          print('[歌词] Genius 解析: 方法4 成功');
          return cleaned;
        }
      }
      
      print('[歌词] Genius 解析: 所有方法都失败');
      return null;
    } catch (e) {
      print('[歌词] Genius 解析: 错误 $e');
      return null;
    }
  }

  // 清理 HTML 歌词
  String _cleanHtmlLyrics(String html) {
    // 移除 HTML 标签，保留换行
    var text = html
        .replaceAll(RegExp(r'<br\s*/?>'), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#x27;', "'")
        .replaceAll('&nbsp;', ' ');
    
    // 清理多余空白
    final lines = text.split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    
    return lines.join('\n');
  }

  // 清理歌词格式（移除时间标签和元数据标签）
  String _cleanLyrics(String lyrics) {
    final lines = lyrics.split('\n');
    final cleanedLines = <String>[];
    
    for (var line in lines) {
      // 移除时间标签 [00:00.00] 或 [00:00]
      var cleanedLine = line
          .replaceAll(RegExp(r'\[\d{2}:\d{2}\.\d{2,3}\]'), '')
          .replaceAll(RegExp(r'\[\d{2}:\d{2}\]'), '')
          .trim();
      
      // 跳过空行
      if (cleanedLine.isEmpty) continue;
      
      // 跳过元数据标签行 [ti:] [ar:] [al:] [by:] [offset:] 等
      if (RegExp(r'^\[[\w]+:.*\]$').hasMatch(cleanedLine)) continue;
      
      // 跳过只包含标签的行
      if (cleanedLine.startsWith('[') && cleanedLine.endsWith(']')) continue;
      
      cleanedLines.add(cleanedLine);
    }
    
    return cleanedLines.join('\n').trim();
  }

}

