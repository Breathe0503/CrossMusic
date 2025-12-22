import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/state/player_state.dart';
import '../../core/state/download_state.dart';
import '../../core/services/api_service.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

// 歌词行数据模型
class _LyricLine {
  final Duration time;
  final String text;

  _LyricLine({required this.time, required this.text});
}

class _PlayerPageState extends State<PlayerPage> with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;
  double _dragStartAngle = 0;
  double _dragStartProgress = 0;
  bool _isDragging = false;
  
  // 背景颜色
  Color _dominantColor = const Color(0xFF1DB954);
  Color _secondaryColor = const Color(0xFF121212);
  String? _lastCoverUrl;
  
  // 歌词相关
  final ApiService _apiService = ApiService();
  List<_LyricLine> _parsedLyrics = [];
  String? _currentLyricText;
  String? _lastTrackId;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    );
    _loadLyrics();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  // 从封面图片提取颜色
  Future<void> _extractColors(String? coverUrl) async {
    if (coverUrl == null || coverUrl == _lastCoverUrl) return;
    _lastCoverUrl = coverUrl;

    try {
      final paletteGenerator = await PaletteGenerator.fromImageProvider(
        NetworkImage(coverUrl),
        size: const Size(100, 100),
        maximumColorCount: 16,
      );

      if (mounted) {
        setState(() {
          _dominantColor = paletteGenerator.dominantColor?.color ?? 
                          paletteGenerator.vibrantColor?.color ?? 
                          const Color(0xFF1DB954);
          _secondaryColor = paletteGenerator.darkMutedColor?.color ?? 
                           paletteGenerator.darkVibrantColor?.color ?? 
                           const Color(0xFF121212);
        });
      }
    } catch (e) {
      // 提取失败时使用默认颜色
      if (mounted) {
        setState(() {
          _dominantColor = const Color(0xFF1DB954);
          _secondaryColor = const Color(0xFF121212);
        });
      }
    }
  }

  void _updateRotation(PlayerState playerState) {
    if (playerState.isPlaying && !_isDragging) {
      if (!_rotationController.isAnimating) {
        _rotationController.repeat();
      }
    } else {
      _rotationController.stop();
    }
  }

  // 解析 LRC 格式歌词
  List<_LyricLine> _parseLyrics(String lyrics) {
    final List<_LyricLine> result = [];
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
        
        result.add(_LyricLine(
          time: Duration(minutes: minutes, seconds: seconds, milliseconds: milliseconds),
          text: text,
        ));
      }
    }
    
    // 按时间排序
    result.sort((a, b) => a.time.compareTo(b.time));
    return result;
  }

  // 根据播放位置获取当前歌词
  String? _getCurrentLyric(Duration position) {
    if (_parsedLyrics.isEmpty) return null;
    
    for (int i = _parsedLyrics.length - 1; i >= 0; i--) {
      if (position >= _parsedLyrics[i].time) {
        return _parsedLyrics[i].text;
      }
    }
    return null;
  }

  // 加载歌词
  Future<void> _loadLyrics() async {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final track = playerState.currentTrack;
    
    if (track == null) {
      if (mounted) {
        setState(() {
          _parsedLyrics = [];
          _currentLyricText = null;
          _lastTrackId = null;
        });
      }
      return;
    }

    // 如果歌曲没有变化，不重新加载
    if (track.id == _lastTrackId && _parsedLyrics.isNotEmpty) {
      return;
    }

    _lastTrackId = track.id;

    try {
      // 先尝试从本地缓存获取
      var lyrics = await _apiService.getCachedLyrics(trackId: track.id);
      
      if (lyrics == null || lyrics.isEmpty) {
        // 缓存中没有，尝试从服务器获取
        lyrics = await _apiService.getLyrics(
          artist: track.artist,
          title: track.title,
        );
        
        if (lyrics != null && lyrics.isNotEmpty) {
          // 保存到本地缓存
          await _apiService.saveLyrics(trackId: track.id, lyrics: lyrics);
        }
      }
      
      if (mounted) {
        setState(() {
          if (lyrics != null && lyrics.isNotEmpty) {
            _parsedLyrics = _parseLyrics(lyrics);
          } else {
            _parsedLyrics = [];
          }
          _currentLyricText = null;
        });
      }
    } catch (e) {
      print('加载歌词失败: $e');
      if (mounted) {
        setState(() {
          _parsedLyrics = [];
          _currentLyricText = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerState>(
      builder: (context, playerState, child) {
        final track = playerState.currentTrack;
        
        // 更新旋转状态和提取颜色
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updateRotation(playerState);
          _extractColors(track?.coverUrl);
          
          // 如果歌曲变化，重新加载歌词
          if (track?.id != _lastTrackId) {
            _loadLyrics();
          }
          
          // 更新当前歌词
          final currentLyric = _getCurrentLyric(playerState.position);
          if (currentLyric != _currentLyricText) {
            setState(() {
              _currentLyricText = currentLyric;
            });
          }
        });

        if (track == null) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('播放器'),
            ),
            body: const Center(
              child: Text('没有正在播放的歌曲'),
            ),
          );
        }

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            title: const Text('正在播放'),
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) {
                  _handleMenuAction(context, value, playerState);
                },
                itemBuilder: (context) {
                  final downloadState = Provider.of<DownloadState>(context, listen: false);
                  final track = playerState.currentTrack;
                  final isDownloaded = track != null && downloadState.isDownloaded(track.id);
                  final isDownloading = track != null && downloadState.isDownloading(track.id);
                  
                  return [
                    const PopupMenuItem(
                      value: 'add_to_playlist',
                      child: Row(
                        children: [
                          Icon(Icons.playlist_add, size: 20),
                          SizedBox(width: 12),
                          Text('添加到播放列表'),
                        ],
                      ),
                    ),
                    if (track != null)
                      PopupMenuItem(
                        value: isDownloaded ? 'delete_download' : 'download',
                        child: Row(
                          children: [
                            Icon(
                              isDownloaded ? Icons.delete : Icons.download,
                              size: 20,
                              color: isDownloaded ? Colors.red : null,
                            ),
                            const SizedBox(width: 12),
                            Text(isDownloaded ? '删除下载' : isDownloading ? '下载中...' : '下载到本地'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'view_artist',
                      child: Row(
                        children: [
                          Icon(Icons.person, size: 20),
                          SizedBox(width: 12),
                          Text('查看艺术家'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'share',
                      child: Row(
                        children: [
                          Icon(Icons.share, size: 20),
                          SizedBox(width: 12),
                          Text('分享'),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
          body: Stack(
            children: [
              // 背景渐变（基于封面图片）
              _buildGradientBackground(track.coverUrl),
              // 内容
              Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          SizedBox(height: MediaQuery.of(context).padding.top + 56 + 20),
                          // 碟片
                          _buildDiscPlayer(playerState, track.coverUrl),
                          const SizedBox(height: 30),
                          // 歌曲信息（点击跳转歌词）
                          GestureDetector(
                            onTap: () {
                              context.push('/lyrics');
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    track.title,
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black54,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.lyrics_outlined,
                                  size: 20,
                                  color: Colors.grey[400],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            track.artist,
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.grey[300],
                              shadows: const [
                                Shadow(
                                  color: Colors.black54,
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 30),
                          // 进度条
                          _buildProgressBar(playerState),
                          const SizedBox(height: 24),
                          // 控制按钮
                          _buildControlButtons(playerState),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                  // 底部当前歌词显示
                  _buildCurrentLyric(),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // 构建当前歌词显示
  Widget _buildCurrentLyric() {
    if (_currentLyricText == null || _currentLyricText!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.3),
            Colors.black.withValues(alpha: 0.6),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 歌词文本
          Text(
            _currentLyricText!,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.white,
              shadows: [
                Shadow(
                  color: Colors.black54,
                  blurRadius: 4,
                ),
              ],
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          // 点击查看完整歌词提示
          GestureDetector(
            onTap: () {
              context.push('/lyrics');
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lyrics_outlined,
                  size: 14,
                  color: Colors.grey[400],
                ),
                const SizedBox(width: 4),
                Text(
                  '查看完整歌词',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[400],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 构建渐变背景（基于提取的颜色）
  Widget _buildGradientBackground(String? coverUrl) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _dominantColor.withValues(alpha: 0.8),
            _dominantColor.withValues(alpha: 0.4),
            _secondaryColor.withValues(alpha: 0.9),
            const Color(0xFF121212),
          ],
          stops: const [0.0, 0.3, 0.7, 1.0],
        ),
      ),
    );
  }

  // 构建碟片播放器
  Widget _buildDiscPlayer(PlayerState playerState, String? coverUrl) {
    final size = MediaQuery.of(context).size.width - 80;
    final duration = playerState.duration ?? Duration.zero;
    final position = playerState.position;
    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    return GestureDetector(
      onTap: () {
        // 点击碟片显示歌曲详情
        _showTrackDetails(context, playerState);
      },
      onPanStart: (details) {
        _isDragging = true;
        _rotationController.stop();
        _dragStartAngle = _getAngleFromPosition(details.localPosition, size);
        _dragStartProgress = progress;
      },
      onPanUpdate: (details) {
        if (!_isDragging) return;
        
        final currentAngle = _getAngleFromPosition(details.localPosition, size);
        var angleDiff = currentAngle - _dragStartAngle;
        
        // 处理角度跨越边界的情况
        if (angleDiff > math.pi) {
          angleDiff -= 2 * math.pi;
        } else if (angleDiff < -math.pi) {
          angleDiff += 2 * math.pi;
        }
        
        // 将角度差转换为进度差（一圈对应整首歌）
        final progressDiff = angleDiff / (2 * math.pi);
        var newProgress = (_dragStartProgress + progressDiff).clamp(0.0, 1.0);
        
        // 实时更新进度
        if (duration.inMilliseconds > 0) {
          final newPosition = Duration(
            milliseconds: (newProgress * duration.inMilliseconds).round(),
          );
          playerState.seek(newPosition);
        }
      },
      onPanEnd: (details) {
        _isDragging = false;
        if (playerState.isPlaying) {
          _rotationController.repeat();
        }
      },
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 旋转的碟片
            AnimatedBuilder(
              animation: _rotationController,
              builder: (context, child) {
                return Transform.rotate(
                  angle: _rotationController.value * 2 * math.pi,
                  child: child,
                );
              },
              child: Container(
                width: size - 20,
                height: size - 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // 碟片纹路
                    ...List.generate(8, (index) {
                      return Container(
                        width: size - 20 - (index * 20),
                        height: size - 20 - (index * 20),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.grey[900]!.withValues(alpha: 0.5),
                            width: 1,
                          ),
                        ),
                      );
                    }),
                    // 封面图片（中心）
                    Container(
                      width: size * 0.54,
                      height: size * 0.54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: coverUrl != null
                            ? Image.network(
                                coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return _buildDefaultCover();
                                },
                              )
                            : _buildDefaultCover(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 拖动提示
            if (_isDragging)
              Positioned(
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    _formatDuration(position),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // 计算触摸点相对于中心的角度
  double _getAngleFromPosition(Offset position, double size) {
    final center = Offset(size / 2, size / 2);
    final dx = position.dx - center.dx;
    final dy = position.dy - center.dy;
    return math.atan2(dy, dx);
  }

  Widget _buildDefaultCover() {
    return Container(
      color: Colors.grey[800],
      child: const Icon(
        Icons.music_note,
        size: 60,
        color: Colors.white54,
      ),
    );
  }

  Widget _buildProgressBar(PlayerState playerState) {
    final duration = playerState.duration ?? Duration.zero;
    final position = playerState.position;
    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          ),
          child: Slider(
            value: progress.clamp(0.0, 1.0),
            onChanged: (value) {
              final newPosition = Duration(
                milliseconds: (value * duration.inMilliseconds).round(),
              );
              playerState.seek(newPosition);
            },
            activeColor: const Color(0xFF1DB954),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatDuration(position),
                style: TextStyle(
                  color: Colors.grey[400],
                  fontSize: 12,
                ),
              ),
              Text(
                _formatDuration(duration),
                style: TextStyle(
                  color: Colors.grey[400],
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControlButtons(PlayerState playerState) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 播放模式按钮
        _buildPlayModeButton(playerState),
        const SizedBox(width: 16),
        IconButton(
          icon: const Icon(Icons.skip_previous),
          iconSize: 40,
          onPressed: playerState.queue.isEmpty
              ? null
              : () {
                  playerState.playPrevious();
                },
        ),
        const SizedBox(width: 16),
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1DB954),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: Icon(
              playerState.isPlaying ? Icons.pause : Icons.play_arrow,
            ),
            iconSize: 48,
            color: Colors.white,
            onPressed: () {
              if (playerState.isPlaying) {
                playerState.pause();
              } else {
                playerState.play();
              }
            },
          ),
        ),
        const SizedBox(width: 16),
        IconButton(
          icon: const Icon(Icons.skip_next),
          iconSize: 40,
          onPressed: playerState.queue.isEmpty
              ? null
              : () {
                  playerState.playNext();
                },
        ),
        const SizedBox(width: 16),
        // 队列按钮
        IconButton(
          icon: const Icon(Icons.queue_music),
          iconSize: 28,
          onPressed: () {
            _showQueueBottomSheet(context, playerState);
          },
        ),
      ],
    );
  }

  Widget _buildPlayModeButton(PlayerState playerState) {
    IconData icon;
    Color? color;
    String tooltip;

    switch (playerState.playMode) {
      case PlayMode.sequence:
        icon = Icons.arrow_forward;
        color = null;
        tooltip = '顺序播放';
        break;
      case PlayMode.repeatAll:
        icon = Icons.repeat;
        color = const Color(0xFF1DB954);
        tooltip = '列表循环';
        break;
      case PlayMode.repeatOne:
        icon = Icons.repeat_one;
        color = const Color(0xFF1DB954);
        tooltip = '单曲循环';
        break;
      case PlayMode.shuffle:
        icon = Icons.shuffle;
        color = const Color(0xFF1DB954);
        tooltip = '随机播放';
        break;
    }

    return IconButton(
      icon: Icon(icon, color: color),
      iconSize: 28,
      tooltip: tooltip,
      onPressed: () {
        playerState.togglePlayMode();
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_getNextModeText(playerState.playMode)),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  String _getNextModeText(PlayMode mode) {
    switch (mode) {
      case PlayMode.sequence:
        return '顺序播放';
      case PlayMode.repeatAll:
        return '列表循环';
      case PlayMode.repeatOne:
        return '单曲循环';
      case PlayMode.shuffle:
        return '随机播放';
    }
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _showQueueBottomSheet(BuildContext context, PlayerState playerState) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => _QueueBottomSheetContent(playerState: playerState),
    );
  }

  // 显示歌曲详情
  void _showTrackDetails(BuildContext context, PlayerState playerState) {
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
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 拖动指示器
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[600],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              // 封面图片
              Container(
                width: 120,
                height: 120,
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
                child: track.coverUrl != null
                    ? Image.network(
                        track.coverUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.grey[800],
                            child: const Icon(Icons.music_note, size: 48, color: Colors.white54),
                          );
                        },
                      )
                    : Container(
                        color: Colors.grey[800],
                        child: const Icon(Icons.music_note, size: 48, color: Colors.white54),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            // 标题
            const Text(
              '歌曲详情',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            // 详情列表
            _buildDetailRow('歌曲名称', track.title),
            _buildDetailRow('艺术家', track.artist),
            _buildDetailRow('专辑', track.album ?? '未知专辑'),
            _buildDetailRow('时长', _formatDuration(Duration(seconds: track.duration))),
            const Divider(height: 24),
            // 音频技术信息
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '音频信息',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildDetailRow('格式', track.formatDisplay),
            _buildDetailRow('比特率', track.bitRateDisplay),
            _buildDetailRow('比特深度', track.bitDepthDisplay),
            _buildDetailRow('采样率', track.samplingRateDisplay),
            _buildDetailRow('声道', track.channelDisplay),
            _buildDetailRow('文件大小', track.sizeDisplay),
            const SizedBox(height: 16),
          ],
          ),
        ),
      ),
    );
  }

  // 构建详情行
  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 显示艺术家信息
  void _showArtistInfo(BuildContext context, String artistName) {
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
            // 拖动指示器
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[600],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            // 艺术家图标
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.grey[800],
              ),
              child: const Icon(
                Icons.person,
                size: 48,
                color: Colors.white54,
              ),
            ),
            const SizedBox(height: 16),
            // 艺术家名称
            Text(
              artistName,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            // 搜索按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _searchArtistOnGoogle(artistName),
                icon: const Icon(Icons.search),
                label: const Text('在 Google 搜索艺术家简介'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _searchArtistOnWikipedia(artistName),
                icon: const Icon(Icons.menu_book),
                label: const Text('在维基百科查看'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _searchArtistOnBaidu(artistName),
                icon: const Icon(Icons.language),
                label: const Text('在百度百科查看'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // 在 Google 搜索艺术家
  Future<void> _searchArtistOnGoogle(String artistName) async {
    final query = Uri.encodeComponent('$artistName 歌手 简介');
    final url = Uri.parse('https://www.google.com/search?q=$query');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  // 在维基百科搜索艺术家
  Future<void> _searchArtistOnWikipedia(String artistName) async {
    final query = Uri.encodeComponent(artistName);
    final url = Uri.parse('https://zh.wikipedia.org/wiki/$query');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  // 在百度百科搜索艺术家
  Future<void> _searchArtistOnBaidu(String artistName) async {
    final query = Uri.encodeComponent(artistName);
    final url = Uri.parse('https://baike.baidu.com/item/$query');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _handleMenuAction(
    BuildContext context,
    String action,
    PlayerState playerState,
  ) async {
    final track = playerState.currentTrack;
    if (track == null) return;

    final downloadState = Provider.of<DownloadState>(context, listen: false);

    switch (action) {
      case 'add_to_playlist':
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('添加到播放列表功能待实现'),
            duration: Duration(seconds: 2),
          ),
        );
        break;
      case 'download':
        try {
          await downloadState.downloadTrack(track);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('开始下载 "${track.title}"'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('下载失败: $e'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
        break;
      case 'delete_download':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('删除下载'),
            content: Text('确定要删除 "${track.title}" 的本地文件吗？'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('删除', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        
        if (confirmed == true) {
          try {
            await downloadState.deleteDownloadedTrack(track);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('已删除 "${track.title}"'),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('删除失败: $e'),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          }
        }
        break;
      case 'view_artist':
        _showArtistInfo(context, track.artist);
        break;
      case 'share':
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('分享: ${track.title} - ${track.artist}'),
            duration: const Duration(seconds: 2),
          ),
        );
        break;
    }
  }
}

/// 播放队列底部弹窗内容
class _QueueBottomSheetContent extends StatefulWidget {
  final PlayerState playerState;

  const _QueueBottomSheetContent({
    required this.playerState,
  });

  @override
  State<_QueueBottomSheetContent> createState() => _QueueBottomSheetContentState();
}

class _QueueBottomSheetContentState extends State<_QueueBottomSheetContent> {
  final Map<int, GlobalKey> _itemKeys = {};

  // 滚动到当前播放的歌曲（置于中间位置）
  void _scrollToCurrentTrack(ScrollController scrollController, BuildContext context) {
    final currentTrack = widget.playerState.currentTrack;
    if (currentTrack == null || widget.playerState.queue.isEmpty) return;

    final index = widget.playerState.queue.indexWhere((t) => t.id == currentTrack.id);
    if (index == -1) return;

    // 估算每个列表项的高度（ListTile 的典型高度）
    const double itemHeight = 72.0;
    
    // 获取实际的视口高度（列表可见区域的高度）
    // 使用 scrollController.position.viewportDimension 获取当前视口高度
    final viewportHeight = scrollController.hasClients 
        ? scrollController.position.viewportDimension 
        : MediaQuery.of(context).size.height * 0.6 - 80; // 如果还没有客户端，使用估算值
    
    // 计算目标位置：让目标项位于视口中间
    // 目标项的位置 - 视口高度的一半 + 列表项高度的一半
    final targetItemPosition = index * itemHeight;
    final targetOffset = targetItemPosition - (viewportHeight / 2) + (itemHeight / 2);

    scrollController.animateTo(
      targetOffset.clamp(0.0, scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  // 检查当前播放的歌曲是否在队列中
  bool _isCurrentTrackInQueue() {
    final currentTrack = widget.playerState.currentTrack;
    if (currentTrack == null || widget.playerState.queue.isEmpty) return false;
    return widget.playerState.queue.any((t) => t.id == currentTrack.id);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, dragScrollController) {
        return Stack(
          children: [
            Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '播放队列 (${widget.playerState.queue.length})',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          widget.playerState.clearQueue();
                          Navigator.pop(context);
                        },
                        child: const Text('清空'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: widget.playerState.queue.isEmpty
                      ? const Center(child: Text('队列为空'))
                      : ListView.builder(
                          controller: dragScrollController,
                          itemCount: widget.playerState.queue.length,
                          itemBuilder: (context, index) {
                            final track = widget.playerState.queue[index];
                            final isPlaying = track.id == widget.playerState.currentTrack?.id;
                            
                            // 为每个列表项创建或获取 GlobalKey
                            if (!_itemKeys.containsKey(index)) {
                              _itemKeys[index] = GlobalKey();
                            }
                            
                            return Container(
                              key: _itemKeys[index],
                              child: ListTile(
                                leading: isPlaying
                                    ? const Icon(Icons.play_arrow, color: Color(0xFF1DB954))
                                    : Text('${index + 1}'),
                                title: Text(
                                  track.title,
                                  style: TextStyle(
                                    color: isPlaying ? const Color(0xFF1DB954) : null,
                                    fontWeight: isPlaying ? FontWeight.bold : null,
                                  ),
                                ),
                                subtitle: Text(track.artist),
                                onTap: () {
                                  widget.playerState.playTrack(track, queue: widget.playerState.queue);
                                  Navigator.pop(context);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            // 浮动定位按钮
            if (_isCurrentTrackInQueue())
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton(
                  onPressed: () => _scrollToCurrentTrack(dragScrollController, context),
                  tooltip: '定位到当前播放',
                  backgroundColor: const Color(0xFF1DB954),
                  child: const Icon(Icons.my_location),
                ),
              ),
          ],
        );
      },
    );
  }
}

