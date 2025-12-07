import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/playlist.dart';
import '../../core/services/api_service.dart';
import '../../core/state/player_state.dart';
import '../widgets/track_list_item.dart';

class PlaylistPage extends StatefulWidget {
  final String playlistId;

  const PlaylistPage({
    super.key,
    required this.playlistId,
  });

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  final ApiService _apiService = ApiService();
  Playlist? _playlist;
  bool _isLoading = true;
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _itemKeys = {}; // 用于定位列表项

  @override
  void initState() {
    super.initState();
    _loadPlaylist();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPlaylist() async {
    setState(() => _isLoading = true);
    try {
      final playlist = await _apiService.getPlaylist(widget.playlistId);
      setState(() {
        _playlist = playlist;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载失败: $e')),
        );
      }
    }
  }

  void _playAll() {
    if (_playlist == null || _playlist!.tracks.isEmpty) return;
    
    final playerState = Provider.of<PlayerState>(context, listen: false);
    final firstTrack = _playlist!.tracks.first;
    playerState.playTrack(firstTrack, queue: _playlist!.tracks);
    context.push('/player');
  }

  // 滚动到正在播放的歌曲
  void _scrollToCurrentTrack(PlayerState playerState) {
    if (_playlist == null || playerState.currentTrack == null) return;
    
    final currentTrackId = playerState.currentTrack!.id;
    final index = _playlist!.tracks.indexWhere((t) => t.id == currentTrackId);
    
    if (index == -1) return; // 当前播放的歌曲不在这个播放列表中
    
    // 尝试使用 GlobalKey 和 Scrollable.ensureVisible 获取精确位置
    final key = _itemKeys[index];
    if (key?.currentContext != null) {
      // 使用 Scrollable.ensureVisible 滚动到目标位置
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: 0.1, // 滚动到距离顶部 10% 的位置
      );
      return;
    }
    
    // 如果无法获取精确位置，使用估算方法
    const double itemHeight = 72.0; // ListTile 的典型高度
    const double headerHeight = 300.0; // SliverAppBar 展开高度
    const double infoSectionHeight = 200.0; // 信息区域高度（估算）
    
    final targetOffset = headerHeight + infoSectionHeight + (index * itemHeight);
    
    _scrollController.animateTo(
      targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  // 检查当前播放的歌曲是否在播放列表中
  bool _isCurrentTrackInPlaylist(PlayerState playerState) {
    if (_playlist == null || playerState.currentTrack == null) return false;
    return _playlist!.tracks.any((t) => t.id == playerState.currentTrack!.id);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerState>(
      builder: (context, playerState, child) {
        final showLocateButton = _isCurrentTrackInPlaylist(playerState);
        
        return Scaffold(
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _playlist == null
                  ? const Center(child: Text('歌单不存在'))
                  : CustomScrollView(
                      controller: _scrollController,
                      slivers: [
                    SliverAppBar(
                      expandedHeight: 300,
                      pinned: true,
                      flexibleSpace: FlexibleSpaceBar(
                        title: Text(_playlist!.name),
                        background: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.grey[900]!,
                                Colors.grey[800]!,
                              ],
                            ),
                          ),
                          child: _playlist!.coverUrl != null
                              ? Image.network(
                                  _playlist!.coverUrl!,
                                  fit: BoxFit.cover,
                                )
                              : const Icon(
                                  Icons.music_note,
                                  size: 100,
                                  color: Colors.white54,
                                ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_playlist!.description != null)
                              Text(
                                _playlist!.description!,
                                style: TextStyle(
                                  color: Colors.grey[400],
                                  fontSize: 14,
                                ),
                              ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                ElevatedButton.icon(
                                  onPressed: _playAll,
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('播放全部'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1DB954),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                IconButton(
                                  icon: const Icon(Icons.shuffle),
                                  onPressed: () {
                                    if (_playlist!.tracks.isNotEmpty) {
                                      final playerState = context.read<PlayerState>();
                                      final shuffledTracks = List.of(_playlist!.tracks)..shuffle();
                                      playerState.playTrack(
                                        shuffledTracks.first,
                                        queue: shuffledTracks,
                                      );
                                      playerState.toggleShuffle();
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            Text(
                              '${_playlist!.tracks.length} 首歌曲',
                              style: TextStyle(
                                color: Colors.grey[400],
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final track = _playlist!.tracks[index];
                          
                          // 为每个列表项创建或获取 GlobalKey
                          if (!_itemKeys.containsKey(index)) {
                            _itemKeys[index] = GlobalKey();
                          }
                          
                          return Container(
                            key: _itemKeys[index],
                            child: TrackListItem(
                              track: track,
                              onTap: () {
                                final playerState =
                                    Provider.of<PlayerState>(context, listen: false);
                                playerState.playTrack(track, queue: _playlist!.tracks);
                                context.push('/player');
                              },
                            ),
                          );
                        },
                        childCount: _playlist!.tracks.length,
                      ),
                    ),
                    // 底部安全区域（避免被底部播放栏遮挡）
                    const SliverToBoxAdapter(
                      child: SizedBox(height: 80),
                    ),
                  ],
                    ),
          // 浮动定位按钮
          floatingActionButton: showLocateButton
              ? FloatingActionButton(
                  onPressed: () => _scrollToCurrentTrack(playerState),
                  tooltip: '定位到正在播放',
                  backgroundColor: const Color(0xFF1DB954),
                  child: const Icon(Icons.my_location),
                )
              : null,
        );
      },
    );
  }
}

