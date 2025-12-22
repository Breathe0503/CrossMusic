import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/state/player_state.dart';
import '../../core/services/api_service.dart';

// 歌词行数据模型
class LyricLine {
  final Duration time;
  final String text;

  LyricLine({required this.time, required this.text});
}

class LyricsPage extends StatefulWidget {
  const LyricsPage({super.key});

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage> {
  final ApiService _apiService = ApiService();
  final ScrollController _scrollController = ScrollController();
  
  String? _lyrics;
  List<LyricLine> _parsedLyrics = [];
  int _currentLineIndex = -1;
  bool _isLoading = true;
  String? _error;
  String _lyricsSource = '服务器';
  bool _isUserScrolling = false;
  int _timeOffsetMs = 0;  // 时间偏移量（毫秒，可以是负数）
  String? _lastTrackId;  // 记录上一首歌曲的 ID，用于检测歌曲切换
  
  // 每行歌词的 GlobalKey，用于精确定位滚动
  final Map<int, GlobalKey> _lineKeys = {};

  @override
  void initState() {
    super.initState();
    
    // 初始化当前歌曲 ID
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final playerState = Provider.of<PlayerState>(context, listen: false);
      final track = playerState.currentTrack;
      if (track != null) {
        _lastTrackId = track.id;
      }
      _loadLyrics();
    });
    
    // 监听用户滚动
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // 用户手动滚动时暂停自动滚动
    if (_scrollController.position.isScrollingNotifier.value) {
      _isUserScrolling = true;
      // 3秒后恢复自动滚动
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          _isUserScrolling = false;
        }
      });
    }
  }

  // 解析 LRC 格式歌词
  List<LyricLine> _parseLyrics(String lyrics) {
    final List<LyricLine> result = [];
    final lines = lyrics.split('\n');
    
    // LRC 时间标签正则: [mm:ss.xx] 或 [mm:ss:xx] 或 [mm:ss]
    final timeRegex = RegExp(r'\[(\d{2}):(\d{2})([.:]\d{2,3})?\]');
    
    for (final line in lines) {
      final matches = timeRegex.allMatches(line);
      if (matches.isEmpty) continue;
      
      // 提取歌词文本（移除所有时间标签）
      String text = line.replaceAll(timeRegex, '').trim();
      if (text.isEmpty) continue;
      
      // 每个时间标签对应同一行歌词
      for (final match in matches) {
        final minutes = int.parse(match.group(1)!);
        final seconds = int.parse(match.group(2)!);
        int milliseconds = 0;
        
        if (match.group(3) != null) {
          final msStr = match.group(3)!.substring(1); // 移除 . 或 :
          if (msStr.length == 2) {
            milliseconds = int.parse(msStr) * 10;
          } else {
            milliseconds = int.parse(msStr);
          }
        }
        
        result.add(LyricLine(
          time: Duration(minutes: minutes, seconds: seconds, milliseconds: milliseconds),
          text: text,
        ));
      }
    }
    
    // 按时间排序
    result.sort((a, b) => a.time.compareTo(b.time));
    return result;
  }

  // 根据播放位置获取当前歌词行索引（应用时间偏移）
  int _getCurrentLineIndex(Duration position) {
    if (_parsedLyrics.isEmpty) return -1;
    
    // 应用时间偏移（毫秒数，可以是负数）
    final adjustedPositionMs = position.inMilliseconds + _timeOffsetMs;
    final adjustedPosition = Duration(milliseconds: adjustedPositionMs);
    
    for (int i = _parsedLyrics.length - 1; i >= 0; i--) {
      if (adjustedPosition >= _parsedLyrics[i].time) {
        return i;
      }
    }
    return -1;
  }
  
  // 加载时间偏移量
  Future<void> _loadTimeOffset(String trackId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final offsetMs = prefs.getInt('lyrics_offset_$trackId');
      if (offsetMs != null && mounted) {
        setState(() {
          _timeOffsetMs = offsetMs;
        });
      }
    } catch (e) {
      print('加载时间偏移失败: $e');
    }
  }
  
  // 保存时间偏移量
  Future<void> _saveTimeOffset(String trackId, int offsetMs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('lyrics_offset_$trackId', offsetMs);
    } catch (e) {
      print('保存时间偏移失败: $e');
    }
  }
  
  // 显示时间同步对话框
  void _showTimeSyncDialog(BuildContext context, PlayerState playerState) {
    final track = playerState.currentTrack;
    if (track == null) return;
    
    double offsetSeconds = _timeOffsetMs / 1000.0;
    
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('同步歌词时间'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '调整时间偏移以同步歌词与播放进度',
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
              const SizedBox(height: 16),
              // 显示当前偏移量
              Text(
                _formatOffsetMs(_timeOffsetMs),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1DB954),
                ),
              ),
              const SizedBox(height: 24),
              // 滑块
              Slider(
                value: offsetSeconds.clamp(-30.0, 30.0),
                min: -30.0,
                max: 30.0,
                divisions: 600,  // 0.1秒精度
                label: _formatOffsetMs((offsetSeconds * 1000).round()),
                onChanged: (value) {
                  setDialogState(() {
                    offsetSeconds = value;
                  });
                },
              ),
              const SizedBox(height: 16),
              // 快捷按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildOffsetButton(
                    context,
                    '-5s',
                    () {
                      setDialogState(() {
                        offsetSeconds = (offsetSeconds - 5).clamp(-30.0, 30.0);
                      });
                    },
                  ),
                  _buildOffsetButton(
                    context,
                    '-1s',
                    () {
                      setDialogState(() {
                        offsetSeconds = (offsetSeconds - 1).clamp(-30.0, 30.0);
                      });
                    },
                  ),
                  _buildOffsetButton(
                    context,
                    '重置',
                    () {
                      setDialogState(() {
                        offsetSeconds = 0.0;
                      });
                    },
                  ),
                  _buildOffsetButton(
                    context,
                    '+1s',
                    () {
                      setDialogState(() {
                        offsetSeconds = (offsetSeconds + 1).clamp(-30.0, 30.0);
                      });
                    },
                  ),
                  _buildOffsetButton(
                    context,
                    '+5s',
                    () {
                      setDialogState(() {
                        offsetSeconds = (offsetSeconds + 5).clamp(-30.0, 30.0);
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () {
                final newOffsetMs = (offsetSeconds * 1000).round();
                setState(() {
                  _timeOffsetMs = newOffsetMs;
                });
                _saveTimeOffset(track.id, newOffsetMs);
                Navigator.pop(dialogContext);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildOffsetButton(BuildContext context, String label, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(50, 36),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
  
  String _formatOffsetMs(int offsetMs) {
    if (offsetMs == 0) {
      return '0.0s';
    }
    final sign = offsetMs < 0 ? '-' : '+';
    final absMs = offsetMs.abs();
    final seconds = absMs ~/ 1000;
    final ms = absMs % 1000;
    if (ms == 0) {
      return '$sign${seconds}s';
    } else {
      return '$sign$seconds.${(ms / 100).round()}s';
    }
  }

  // 滚动到指定行（让当前行居中显示）
  void _scrollToLine(int index) {
    if (!_scrollController.hasClients || _isUserScrolling) return;
    if (index < 0 || index >= _parsedLyrics.length) return;
    
    // 获取该行的 GlobalKey
    final key = _lineKeys[index];
    if (key == null) {
      // 如果 key 不存在，延迟重试
      Future.delayed(const Duration(milliseconds: 50), () {
        if (mounted && !_isUserScrolling) {
          _scrollToLine(index);
        }
      });
      return;
    }
    
    final context = key.currentContext;
    if (context == null || !context.mounted) {
      // 如果 context 不存在或未挂载，延迟重试
      Future.delayed(const Duration(milliseconds: 50), () {
        if (mounted && !_isUserScrolling) {
          _scrollToLine(index);
        }
      });
      return;
    }
    
    // 使用 Scrollable.ensureVisible 精确定位，自动处理高度变化
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: 0.5, // 居中显示（0.0 是顶部，1.0 是底部，0.5 是中间）
    );
  }

  // 安全的 setState
  void _safeSetState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }

  // 加载歌词（先检查本地缓存，再尝试服务器）
  Future<void> _loadLyrics() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) {
      _safeSetState(() {
        _isLoading = false;
        _error = '没有正在播放的歌曲';
      });
      return;
    }

    _safeSetState(() {
      _isLoading = true;
      _error = null;
    });

    // 加载时间偏移量
    await _loadTimeOffset(track.id);

    try {
      // 先检查本地缓存
      var lyrics = await _apiService.getCachedLyrics(trackId: track.id);
      
      if (!mounted) return;
      
      if (lyrics != null && lyrics.isNotEmpty) {
        final parsed = _parseLyrics(lyrics);
        _safeSetState(() {
          _lyrics = lyrics;
          _parsedLyrics = parsed;
          _lyricsSource = '本地缓存';
          _isLoading = false;
        });
        return;
      }

      // 本地无缓存，尝试服务器
      lyrics = await _apiService.getLyrics(
        artist: track.artist,
        title: track.title,
      );
      
      if (!mounted) return;
      
      if (lyrics != null && lyrics.isNotEmpty) {
        // 保存到本地
        await _apiService.saveLyrics(trackId: track.id, lyrics: lyrics);
        final parsed = _parseLyrics(lyrics);
        _safeSetState(() {
          _lyrics = lyrics;
          _parsedLyrics = parsed;
          _lyricsSource = '服务器';
          _isLoading = false;
        });
      } else {
        _safeSetState(() {
          _lyrics = null;
          _parsedLyrics = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      _safeSetState(() {
        _isLoading = false;
        _error = '获取歌词失败';
      });
    }
  }

  // 自动尝试获取歌词
  Future<void> _autoSearchLyrics() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) return;

    _safeSetState(() {
      _isLoading = true;
      _error = null;
    });

    // 先尝试从本地缓存读取
    var lyrics = await _apiService.getCachedLyrics(trackId: track.id);
    
    if (!mounted) return;
    
    if (lyrics != null && lyrics.isNotEmpty) {
      final parsed = _parseLyrics(lyrics);
      _safeSetState(() {
        _lyrics = lyrics;
        _parsedLyrics = parsed;
        _lyricsSource = '本地缓存';
        _isLoading = false;
      });
      return;
    }

    // 尝试服务器
    lyrics = await _apiService.getLyrics(
      artist: track.artist,
      title: track.title,
    );
    
    if (!mounted) return;
    
    if (lyrics != null && lyrics.isNotEmpty) {
      // 保存到本地
      await _apiService.saveLyrics(trackId: track.id, lyrics: lyrics);
      // 加载时间偏移量
      await _loadTimeOffset(track.id);
      final parsed = _parseLyrics(lyrics);
      _safeSetState(() {
        _lyrics = lyrics;
        _parsedLyrics = parsed;
        _lyricsSource = '服务器';
        _isLoading = false;
      });
      return;
    }

    // 尝试网易云音乐
    lyrics = await _apiService.searchLyricsFromNetease(
      artist: track.artist,
      title: track.title,
    );
    
    if (!mounted) return;
    
    if (lyrics != null && lyrics.isNotEmpty) {
      // 保存到本地
      await _apiService.saveLyrics(trackId: track.id, lyrics: lyrics);
      // 加载时间偏移量
      await _loadTimeOffset(track.id);
      final parsed = _parseLyrics(lyrics);
      _safeSetState(() {
        _lyrics = lyrics;
        _parsedLyrics = parsed;
        _lyricsSource = '网易云音乐';
        _isLoading = false;
      });
      return;
    }

    // 所有来源都失败
    _safeSetState(() {
      _isLoading = false;
      _parsedLyrics = [];
      _error = '未找到歌词';
    });
  }

  // 从网易云音乐获取歌词
  Future<void> _loadLyricsFromNetease() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) return;

    _safeSetState(() {
      _isLoading = true;
      _error = null;
    });

    // 加载时间偏移量
    await _loadTimeOffset(track.id);

    try {
      // 搜索歌曲列表
      final songs = await _apiService.searchNeteaseSongs(title: track.title, limit: 10);
      
      if (!mounted) return;
      
      if (songs.isEmpty) {
        _safeSetState(() {
          _isLoading = false;
          _parsedLyrics = [];
          _error = '网易云音乐未找到歌曲';
        });
        return;
      }
      
      // 如果只有一个结果，直接使用
      if (songs.length == 1) {
        final songId = songs[0]['id'] as int;
        await _loadLyricsBySongId(songId, track.id);
        return;
      }
      
      // 多个结果，显示选择对话框
      _safeSetState(() {
        _isLoading = false;
      });
      
      if (!mounted) return;
      
      _showNeteaseSongSelectionDialog(context, songs, track.id);
    } catch (e) {
      _safeSetState(() {
        _isLoading = false;
        _parsedLyrics = [];
        _error = '获取失败: $e';
      });
    }
  }
  
  // 根据歌曲ID加载歌词
  Future<void> _loadLyricsBySongId(int songId, String trackId) async {
    _safeSetState(() {
      _isLoading = true;
      _error = null;
    });
    
    try {
      final lyrics = await _apiService.getNeteaseLyricsBySongId(songId);
      
      if (!mounted) return;
      
      if (lyrics != null && lyrics.isNotEmpty) {
        // 保存到本地
        await _apiService.saveLyrics(trackId: trackId, lyrics: lyrics);
        final parsed = _parseLyrics(lyrics);
        _safeSetState(() {
          _lyrics = lyrics;
          _parsedLyrics = parsed;
          _lyricsSource = '网易云音乐';
          _isLoading = false;
        });
      } else {
        _safeSetState(() {
          _isLoading = false;
          _parsedLyrics = [];
          _error = '该歌曲没有歌词';
        });
      }
    } catch (e) {
      _safeSetState(() {
        _isLoading = false;
        _parsedLyrics = [];
        _error = '获取歌词失败: $e';
      });
    }
  }
  
  // 显示网易云歌曲选择对话框
  void _showNeteaseSongSelectionDialog(
    BuildContext context,
    List<Map<String, dynamic>> initialSongs,
    String trackId,
  ) {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    if (track == null) return;
    
    // 使用 StatefulBuilder 来管理分页状态
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _NeteaseSongSelectionDialog(
        initialSongs: initialSongs,
        trackId: trackId,
        searchTitle: track.title,
        apiService: _apiService,
        onSongSelected: (songId) {
          Navigator.pop(context);
          _loadLyricsBySongId(songId, trackId);
        },
      ),
    );
  }

  // 显示歌词来源选择
  void _showLyricsSourceDialog(BuildContext context) {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    if (track == null) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.8,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[600],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                '选择歌词来源',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${track.title} - ${track.artist}',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              // 自动搜索
              _buildSourceOption(
                icon: Icons.auto_awesome,
                title: '自动搜索',
                subtitle: '依次尝试所有来源',
                color: const Color(0xFF1DB954),
                onTap: () {
                  Navigator.pop(context);
                  _autoSearchLyrics();
                },
              ),
              const Divider(),
              // 服务器
              _buildSourceOption(
                icon: Icons.dns,
                title: '媒体服务器',
                subtitle: '从 Navidrome 获取',
                onTap: () {
                  Navigator.pop(context);
                  _loadLyrics();
                },
              ),
              // 网易云音乐
              _buildSourceOption(
                icon: Icons.music_note,
                title: '网易云音乐',
                subtitle: '国内歌词数据库',
                color: const Color(0xFFE60026),
                onTap: () {
                  Navigator.pop(context);
                  _loadLyricsFromNetease();
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      leading: Icon(icon, color: color ?? Colors.white70),
      title: Text(title),
      subtitle: Text(subtitle, style: TextStyle(color: Colors.grey[500], fontSize: 12)),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }


  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerState>(
      builder: (context, playerState, child) {
        final track = playerState.currentTrack;
        
        // 检测歌曲切换：如果歌曲 ID 变化，重新加载歌词并确保自动播放
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (track != null && track.id != _lastTrackId) {
            print('[歌词页] 检测到歌曲切换: $_lastTrackId -> ${track.id}');
            _lastTrackId = track.id;
            
            // 重置歌词相关状态
            _safeSetState(() {
              _lyrics = null;
              _parsedLyrics = [];
              _currentLineIndex = -1;
              _isLoading = true;
              _error = null;
              _lineKeys.clear(); // 清空行键，避免内存泄漏
            });
            
            // 重新加载歌词
            _loadLyrics();
            
            // 如果播放器处于暂停状态，自动开始播放（确保切换歌曲后自动播放）
            if (!playerState.isPlaying) {
              // 延迟一小段时间确保歌曲已加载
              Future.delayed(const Duration(milliseconds: 200), () {
                if (mounted) {
                  final currentTrack = playerState.currentTrack;
                  if (currentTrack?.id == track.id && !playerState.isPlaying) {
                    print('[歌词页] 自动开始播放新歌曲: ${currentTrack?.title}');
                    playerState.play();
                  }
                }
              });
            }
          }
        });

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track?.title ?? '歌词',
                  style: const TextStyle(fontSize: 16),
                ),
                if (track != null)
                  Text(
                    track.artist,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[400],
                    ),
                  ),
              ],
            ),
            actions: [
              // 时间同步
              IconButton(
                icon: const Icon(Icons.sync),
                onPressed: () => _showTimeSyncDialog(context, playerState),
                tooltip: '同步歌词时间',
              ),
              // 选择来源
              IconButton(
                icon: const Icon(Icons.download),
                onPressed: () => _showLyricsSourceDialog(context),
                tooltip: '获取歌词',
              ),
              // 自动搜索
              IconButton(
                icon: const Icon(Icons.auto_awesome),
                onPressed: _autoSearchLyrics,
                tooltip: '自动搜索',
              ),
            ],
          ),
          body: _buildBody(playerState),
        );
      },
    );
  }

  Widget _buildBody(PlayerState playerState) {
    final track = playerState.currentTrack;

    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在获取歌词...'),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lyrics_outlined, size: 64, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _autoSearchLyrics,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('自动搜索歌词'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _showLyricsSourceDialog(context),
              icon: const Icon(Icons.download),
              label: const Text('选择来源'),
            ),
          ],
        ),
      );
    }

    if (_lyrics == null || _lyrics!.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lyrics_outlined, size: 64, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              '暂无歌词',
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              '点击下方按钮获取歌词',
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _autoSearchLyrics,
              icon: const Icon(Icons.auto_awesome),
              label: const Text('自动搜索歌词'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _showLyricsSourceDialog(context),
              icon: const Icon(Icons.download),
              label: const Text('选择来源'),
            ),
          ],
        ),
      );
    }

    // 更新当前歌词行索引
    final newLineIndex = _getCurrentLineIndex(playerState.position);
    if (newLineIndex != _currentLineIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _currentLineIndex = newLineIndex;
          });
          _scrollToLine(newLineIndex);
        }
      });
    }

    // 如果有解析的歌词，显示带滚动高亮的列表
    if (_parsedLyrics.isNotEmpty) {
      return _buildLyricsListView(track, playerState);
    }

    // 如果没有解析的歌词（纯文本），显示普通文本
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 封面图片
          if (track?.coverUrl != null)
            Container(
              width: 100,
              height: 100,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  track!.coverUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.grey[800],
                      child: const Icon(Icons.music_note, size: 40, color: Colors.white54),
                    );
                  },
                ),
              ),
            ),
          // 歌词来源标识
          _buildSourceBadge(),
          // 歌词文本
          Text(
            _lyrics!,
            style: const TextStyle(
              fontSize: 18,
              height: 2.0,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // 构建歌词来源标识
  Widget _buildSourceBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1DB954).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1DB954).withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, size: 14, color: Color(0xFF1DB954)),
          const SizedBox(width: 4),
          Text(
            '来源: $_lyricsSource',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF1DB954),
            ),
          ),
        ],
      ),
    );
  }

  // 构建带滚动高亮的歌词列表
  Widget _buildLyricsListView(dynamic track, PlayerState playerState) {
    return Column(
      children: [
        // 顶部信息区
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 封面图片
              if (track?.coverUrl != null)
                Container(
                  width: 60,
                  height: 60,
                  margin: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      track!.coverUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey[800],
                          child: const Icon(Icons.music_note, size: 24, color: Colors.white54),
                        );
                      },
                    ),
                  ),
                ),
              _buildSourceBadge(),
            ],
          ),
        ),
        // 歌词列表
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            itemCount: _parsedLyrics.length,
            itemBuilder: (context, index) {
              final line = _parsedLyrics[index];
              final isCurrent = index == _currentLineIndex;
              final isPast = index < _currentLineIndex;
              
              // 为每行创建或获取 GlobalKey
              if (!_lineKeys.containsKey(index)) {
                _lineKeys[index] = GlobalKey();
              }
              final lineKey = _lineKeys[index]!;
              
              return GestureDetector(
                onTap: () {
                  // 点击歌词跳转到对应位置
                  playerState.seek(line.time);
                },
                child: Padding(
                  key: lineKey,
                  padding: const EdgeInsets.symmetric(vertical: 12.0),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 300),
                    style: TextStyle(
                      fontSize: isCurrent ? 22 : 16,
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: isCurrent 
                          ? const Color(0xFF1DB954) 
                          : isPast 
                              ? Colors.grey[600] 
                              : Colors.grey[400],
                      height: 1.5,
                    ),
                    child: Text(
                      line.text,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// 网易云歌曲选择对话框（支持分页）
class _NeteaseSongSelectionDialog extends StatefulWidget {
  final List<Map<String, dynamic>> initialSongs;
  final String trackId;
  final String searchTitle;
  final ApiService apiService;
  final Function(int) onSongSelected;

  const _NeteaseSongSelectionDialog({
    required this.initialSongs,
    required this.trackId,
    required this.searchTitle,
    required this.apiService,
    required this.onSongSelected,
  });

  @override
  State<_NeteaseSongSelectionDialog> createState() => _NeteaseSongSelectionDialogState();
}

class _NeteaseSongSelectionDialogState extends State<_NeteaseSongSelectionDialog> {
  final ScrollController _scrollController = ScrollController();
  List<Map<String, dynamic>> _songs = [];
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentOffset = 0;
  static const int _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _songs = List.from(widget.initialSongs);
    _currentOffset = _songs.length;
    
    // 监听滚动，到底部时加载更多
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _isLoadingMore) return;
    
    // 距离底部 200 像素时加载更多
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    
    setState(() {
      _isLoadingMore = true;
    });
    
    try {
      final moreSongs = await widget.apiService.searchNeteaseSongs(
        title: widget.searchTitle,
        limit: _pageSize,
        offset: _currentOffset,
      );
      
      if (moreSongs.isEmpty) {
        setState(() {
          _hasMore = false;
          _isLoadingMore = false;
        });
        return;
      }
      
      setState(() {
        _songs.addAll(moreSongs);
        _currentOffset += moreSongs.length;
        _hasMore = moreSongs.length >= _pageSize;
        _isLoadingMore = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingMore = false;
        _hasMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, _) => Column(
        children: [
          // 标题栏
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '选择歌曲 (${_songs.length}${_hasMore ? '+' : ''})',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // 歌曲列表
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemCount: _songs.length + (_hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                // 加载更多指示器
                if (index == _songs.length) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: _isLoadingMore
                          ? const CircularProgressIndicator()
                          : TextButton(
                              onPressed: _loadMore,
                              child: const Text('加载更多'),
                            ),
                    ),
                  );
                }
                
                final song = _songs[index];
                final songId = song['id'] as int;
                final songName = song['name'] as String? ?? '未知';
                final artists = song['artists'] as List?;
                String artistName = '未知艺术家';
                if (artists != null && artists.isNotEmpty) {
                  artistName = (artists[0] as Map<String, dynamic>)['name'] as String? ?? '未知艺术家';
                }
                final album = song['album'] as Map<String, dynamic>?;
                final albumName = album?['name'] as String? ?? '';
                
                return ListTile(
                  leading: album?['picUrl'] != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.network(
                            album!['picUrl'] as String,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                width: 56,
                                height: 56,
                                color: Colors.grey[800],
                                child: const Icon(Icons.music_note, color: Colors.white54),
                              );
                            },
                          ),
                        )
                      : Container(
                          width: 56,
                          height: 56,
                          color: Colors.grey[800],
                          child: const Icon(Icons.music_note, color: Colors.white54),
                        ),
                  title: Text(
                    songName,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(artistName),
                      if (albumName.isNotEmpty)
                        Text(
                          albumName,
                          style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                        ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    widget.onSongSelected(songId);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
