import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/state/player_state.dart';
import '../../core/services/api_service.dart';

class LyricsPage extends StatefulWidget {
  const LyricsPage({super.key});

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage> {
  final ApiService _apiService = ApiService();
  String? _lyrics;
  bool _isLoading = true;
  String? _error;
  String _lyricsSource = '服务器';

  @override
  void initState() {
    super.initState();
    _loadLyrics();
  }

  // 从服务器获取歌词
  Future<void> _loadLyrics() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) {
      setState(() {
        _isLoading = false;
        _error = '没有正在播放的歌曲';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final lyrics = await _apiService.getLyrics(
        artist: track.artist,
        title: track.title,
      );
      setState(() {
        _lyrics = lyrics;
        _lyricsSource = '服务器';
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = '获取歌词失败';
      });
    }
  }

  // 从网易云音乐获取歌词
  Future<void> _loadLyricsFromNetease() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final lyrics = await _apiService.searchLyricsFromNetease(
        artist: track.artist,
        title: track.title,
      );
      
      if (lyrics != null && lyrics.isNotEmpty) {
        setState(() {
          _lyrics = lyrics;
          _lyricsSource = '网易云音乐';
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _error = '网易云音乐未找到歌词';
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = '获取失败: $e';
      });
    }
  }

  // 从 QQ 音乐获取歌词
  Future<void> _loadLyricsFromQQ() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final lyrics = await _apiService.searchLyricsFromQQ(
        artist: track.artist,
        title: track.title,
      );
      
      if (lyrics != null && lyrics.isNotEmpty) {
        setState(() {
          _lyrics = lyrics;
          _lyricsSource = 'QQ音乐';
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _error = 'QQ音乐未找到歌词';
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = '获取失败: $e';
      });
    }
  }

  // 自动尝试多个来源获取歌词
  Future<void> _autoSearchLyrics() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    // 先尝试服务器
    var lyrics = await _apiService.getLyrics(
      artist: track.artist,
      title: track.title,
    );
    
    if (lyrics != null && lyrics.isNotEmpty) {
      setState(() {
        _lyrics = lyrics;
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
    
    if (lyrics != null && lyrics.isNotEmpty) {
      setState(() {
        _lyrics = lyrics;
        _lyricsSource = '网易云音乐';
        _isLoading = false;
      });
      return;
    }

    // 尝试 QQ 音乐
    lyrics = await _apiService.searchLyricsFromQQ(
      artist: track.artist,
      title: track.title,
    );
    
    if (lyrics != null && lyrics.isNotEmpty) {
      setState(() {
        _lyrics = lyrics;
        _lyricsSource = 'QQ音乐';
        _isLoading = false;
      });
      return;
    }

    // 所有来源都失败
    setState(() {
      _isLoading = false;
      _error = '所有来源均未找到歌词';
    });
  }

  // 显示歌词来源选择
  void _showLyricsSourceDialog(BuildContext context) {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    if (track == null) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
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
              icon: Icons.cloud_outlined,
              title: '网易云音乐',
              subtitle: '在线搜索歌词',
              onTap: () {
                Navigator.pop(context);
                _loadLyricsFromNetease();
              },
            ),
            // QQ音乐
            _buildSourceOption(
              icon: Icons.music_note_outlined,
              title: 'QQ 音乐',
              subtitle: '在线搜索歌词',
              onTap: () {
                Navigator.pop(context);
                _loadLyricsFromQQ();
              },
            ),
            const SizedBox(height: 16),
          ],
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

    return SingleChildScrollView(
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
          Container(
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
          ),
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
}
