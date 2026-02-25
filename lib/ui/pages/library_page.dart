import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/models/playlist.dart';
import '../../core/models/track.dart';
import '../../core/services/api_service.dart';
import '../../core/services/local_music_service.dart';
import '../../core/state/player_state.dart';
import '../widgets/playlist_card.dart';
import '../widgets/track_list_item.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  late TabController _tabController;
  
  // 专辑相关状态
  final ScrollController _albumScrollController = ScrollController();
  List<Playlist> _playlists = [];
  bool _isLoadingAlbums = true;
  bool _isLoadingMoreAlbums = false;
  bool _hasMoreAlbums = true;
  int _albumOffset = 0;
  bool _showAlbumScrollToTop = false;  // 是否显示专辑页返回顶部按钮
  
  // 歌曲相关状态
  final ScrollController _songScrollController = ScrollController();
  List<Track> _songs = [];
  bool _isLoadingSongs = false;
  bool _isLoadingMoreSongs = false;
  bool _hasMoreSongs = true;
  int _songOffset = 0;
  bool _songsInitialized = false;  // 标记是否已初始化加载
  int _totalSongCount = 0;  // 歌曲总数
  bool _showScrollToTop = false;  // 是否显示返回顶部按钮
  
  // 本地音乐相关状态
  final LocalMusicService _localMusicService = LocalMusicService();
  final ScrollController _localScrollController = ScrollController();
  List<Track> _localTracks = [];
  bool _isLoadingLocal = false;
  bool _localInitialized = false;
  bool _showLocalScrollToTop = false;
  
  static const int _pageSize = 30;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
    _tabController.addListener(_onTabChanged);
    _albumScrollController.addListener(_onAlbumScroll);
    _songScrollController.addListener(_onSongScroll);
    _localScrollController.addListener(_onLocalScroll);
    _loadSongs();  // 默认加载歌曲
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _albumScrollController.removeListener(_onAlbumScroll);
    _albumScrollController.dispose();
    _songScrollController.removeListener(_onSongScroll);
    _songScrollController.dispose();
    _localScrollController.removeListener(_onLocalScroll);
    _localScrollController.dispose();
    super.dispose();
  }

  bool _albumsInitialized = false;  // 标记专辑是否已初始化加载

  void _onTabChanged() {
    if (_tabController.index == 0 && !_albumsInitialized && !_isLoadingAlbums) {
      _loadPlaylists();
    }
    if (_tabController.index == 1 && !_songsInitialized && !_isLoadingSongs) {
      _loadSongs();
    }
    if (_tabController.index == 2 && !_localInitialized && !_isLoadingLocal) {
      _loadLocalMusic();
    }
  }

  void _onLocalScroll() {
    final showButton = _localScrollController.position.pixels > 500;
    if (showButton != _showLocalScrollToTop) {
      setState(() => _showLocalScrollToTop = showButton);
    }
  }

  void _scrollLocalToTop() {
    _localScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onAlbumScroll() {
    // 加载更多
    if (_albumScrollController.position.pixels >=
        _albumScrollController.position.maxScrollExtent - 200) {
      _loadMorePlaylists();
    }
    
    // 显示/隐藏返回顶部按钮
    final showButton = _albumScrollController.position.pixels > 500;
    if (showButton != _showAlbumScrollToTop) {
      setState(() => _showAlbumScrollToTop = showButton);
    }
  }

  // 专辑页滚动到顶部
  void _scrollAlbumsToTop() {
    _albumScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onSongScroll() {
    // 加载更多
    if (_songScrollController.position.pixels >=
        _songScrollController.position.maxScrollExtent - 200) {
      _loadMoreSongs();
    }
    
    // 显示/隐藏返回顶部按钮
    final showButton = _songScrollController.position.pixels > 500;
    if (showButton != _showScrollToTop) {
      setState(() => _showScrollToTop = showButton);
    }
  }

  // 滚动到顶部
  void _scrollToTop() {
    _songScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  // ========== 专辑加载 ==========
  Future<void> _loadPlaylists() async {
    setState(() {
      _isLoadingAlbums = true;
      _albumsInitialized = true;
      _albumOffset = 0;
      _hasMoreAlbums = true;
    });
    try {
      final playlists = await _apiService.getAlbumList(
        type: 'newest',
        offset: 0,
        size: _pageSize,
      );
      setState(() {
        _playlists = playlists;
        _isLoadingAlbums = false;
        _albumOffset = playlists.length;
        _hasMoreAlbums = playlists.length >= _pageSize;
      });
    } catch (e) {
      setState(() => _isLoadingAlbums = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载专辑失败: $e')),
        );
      }
    }
  }

  Future<void> _loadMorePlaylists() async {
    if (_isLoadingMoreAlbums || !_hasMoreAlbums) return;
    
    setState(() => _isLoadingMoreAlbums = true);
    try {
      final morePlaylists = await _apiService.getAlbumList(
        type: 'newest',
        offset: _albumOffset,
        size: _pageSize,
      );
      setState(() {
        _playlists.addAll(morePlaylists);
        _albumOffset += morePlaylists.length;
        _hasMoreAlbums = morePlaylists.length >= _pageSize;
        _isLoadingMoreAlbums = false;
      });
    } catch (e) {
      setState(() => _isLoadingMoreAlbums = false);
    }
  }

  // ========== 歌曲加载 ==========
  Future<void> _loadSongs() async {
    setState(() {
      _isLoadingSongs = true;
      _songsInitialized = true;
      _songOffset = 0;
      _hasMoreSongs = true;
    });
    try {
      // 同时获取歌曲列表和总数
      final results = await Future.wait([
        _apiService.getAllSongs(offset: 0, size: _pageSize),
        _apiService.getLibraryStats(),
      ]);
      
      final songs = results[0] as List<Track>;
      final stats = results[1] as Map<String, int>;
      
      setState(() {
        _songs = songs;
        _totalSongCount = stats['songCount'] ?? 0;
        _isLoadingSongs = false;
        _songOffset = songs.length;
        _hasMoreSongs = songs.length >= _pageSize;
      });
    } catch (e) {
      setState(() => _isLoadingSongs = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载歌曲失败: $e')),
        );
      }
    }
  }

  Future<void> _loadMoreSongs() async {
    if (_isLoadingMoreSongs || !_hasMoreSongs) return;
    
    setState(() => _isLoadingMoreSongs = true);
    try {
      final moreSongs = await _apiService.getAllSongs(
        offset: _songOffset,
        size: _pageSize,
      );
      setState(() {
        _songs.addAll(moreSongs);
        _songOffset += moreSongs.length;
        _hasMoreSongs = moreSongs.length >= _pageSize;
        _isLoadingMoreSongs = false;
      });
    } catch (e) {
      setState(() => _isLoadingMoreSongs = false);
    }
  }

  // ========== 本地音乐 ==========
  Future<bool> _requestStoragePermission() async {
    if (!await Permission.storage.isGranted &&
        !await Permission.audio.isGranted) {
      final status = await Permission.storage.request();
      if (status.isGranted) return true;
      final audioStatus = await Permission.audio.request();
      return audioStatus.isGranted;
    }
    return true;
  }

  Future<void> _loadLocalMusic() async {
    setState(() {
      _isLoadingLocal = true;
      _localInitialized = true;
    });
    try {
      final tracks = await _localMusicService.scanLocalMusic();
      if (mounted) {
        setState(() {
          _localTracks = tracks;
          _isLoadingLocal = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingLocal = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载本地音乐失败: $e')),
        );
      }
    }
  }

  Future<void> _pickMusicFolder() async {
    final granted = await _requestStoragePermission();
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('需要存储权限才能选择文件夹'),
        ),
      );
      return;
    }
    final path = await _localMusicService.pickFolder();
    if (path == null || !mounted) return;
    await _localMusicService.setMusicFolderPath(path);
    if (path.startsWith('content://') && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前环境无法直接扫描文件夹，请使用「选择音频文件」添加音乐'),
        ),
      );
    }
    await _loadLocalMusic();
  }

  Future<void> _pickAudioFiles() async {
    final granted = await _requestStoragePermission();
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('需要存储权限才能选择文件')),
      );
      return;
    }
    final paths = await _localMusicService.pickAudioFiles();
    if (paths.isEmpty || !mounted) return;
    await _localMusicService.setLocalFilePaths(paths);
    await _loadLocalMusic();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已添加 ${paths.length} 个音频文件')),
      );
    }
  }

  void _playLocalTrack(Track track, int index) {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    playerState.playTrack(track, queue: _localTracks);
    context.push('/player');
  }

  // ========== 播放歌曲 ==========
  void _playTrack(Track track, int index) {
    final playerState = Provider.of<PlayerState>(context, listen: false);
    playerState.playTrack(track, queue: _songs);
    // 跳转到播放页面
    context.push('/player');
  }

  // ========== 播放全部 ==========
  void _playAllSongs() {
    if (_songs.isEmpty) return;
    final playerState = Provider.of<PlayerState>(context, listen: false);
    playerState.playTrack(_songs.first, queue: _songs);
  }

  // ========== 随机播放 ==========
  Future<void> _shufflePlay() async {
    try {
      final randomSongs = await _apiService.getRandomSongs(size: 50);
      if (randomSongs.isNotEmpty && mounted) {
        final playerState = Provider.of<PlayerState>(context, listen: false);
        playerState.playTrack(randomSongs.first, queue: randomSongs);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('随机播放已开始')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('随机播放失败: $e')),
        );
      }
    }
  }

  Future<void> _showCreatePlaylistDialog() async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();

    final result = await showDialog<Map<String, String?>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('创建新歌单'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '歌单名称',
                hintText: '请输入歌单名称',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: '描述（可选）',
                hintText: '请输入歌单描述',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isNotEmpty) {
                Navigator.of(dialogContext).pop({
                  'name': name,
                  'description': descriptionController.text.trim().isEmpty
                      ? null
                      : descriptionController.text.trim(),
                });
              }
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );

    // 延迟到下一帧再 dispose，避免对话框路由拆解时 TextField 仍引用已 dispose 的 controller
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameController.dispose();
      descriptionController.dispose();
    });

    // 然后使用返回的值
    if (result != null && result['name'] != null) {
      await _createPlaylist(
        name: result['name']!,
        description: result['description'],
      );
    }
  }

  Future<void> _createPlaylist({
    required String name,
    String? description,
  }) async {
    try {
      final newPlaylist = await _apiService.createPlaylist(
        name: name,
        description: description,
      );
      setState(() {
        _playlists.insert(0, newPlaylist);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('歌单 "$name" 创建成功'),
            action: SnackBarAction(
              label: '查看',
              onPressed: () {
                context.push('/playlist/${newPlaylist.id}');
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('创建失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的音乐库'),
        actions: [
          IconButton(
            icon: const Icon(Icons.shuffle),
            tooltip: '随机播放',
            onPressed: _shufflePlay,
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '创建歌单',
            onPressed: _showCreatePlaylistDialog,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              context.push('/settings');
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.album), text: '专辑'),
            Tab(icon: Icon(Icons.music_note), text: '全部歌曲'),
            Tab(icon: Icon(Icons.folder), text: '本地音乐'),
          ],
          indicatorColor: theme.colorScheme.primary,
          labelColor: theme.colorScheme.primary,
          unselectedLabelColor: theme.colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAlbumsTab(),
          _buildSongsTab(),
          _buildLocalTab(),
        ],
      ),
    );
  }

  // ========== 专辑标签页 ==========
  Widget _buildAlbumsTab() {
    // 首次进入时触发加载
    if (!_albumsInitialized && !_isLoadingAlbums) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadPlaylists();
      });
      return const Center(child: CircularProgressIndicator());
    }
    
    if (_isLoadingAlbums) {
      return const Center(child: CircularProgressIndicator());
    }
    
    if (_playlists.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.album, size: 64, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              '还没有专辑',
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadPlaylists,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新'),
            ),
          ],
        ),
      );
    }
    
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadPlaylists,
          child: CustomScrollView(
            controller: _albumScrollController,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.72,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final playlist = _playlists[index];
                      return PlaylistCard(
                        playlist: playlist,
                        onTap: () {
                          context.push('/playlist/${playlist.id}');
                        },
                      );
                    },
                    childCount: _playlists.length,
                  ),
                ),
              ),
              if (_isLoadingMoreAlbums)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              if (!_hasMoreAlbums && _playlists.isNotEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        '已经到底啦',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  ),
                ),
              // 底部安全区域
              const SliverToBoxAdapter(
                child: SizedBox(height: 80),
              ),
            ],
          ),
        ),
        // 返回顶部浮动按钮
        if (_showAlbumScrollToTop)
          Positioned(
            right: 16,
            bottom: 96,
            child: FloatingActionButton.small(
              onPressed: _scrollAlbumsToTop,
              tooltip: '返回顶部',
              child: const Icon(Icons.arrow_upward),
            ),
          ),
      ],
    );
  }

  // ========== 歌曲标签页 ==========
  Widget _buildSongsTab() {
    // 首次进入时触发加载
    if (!_songsInitialized && !_isLoadingSongs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadSongs();
      });
      return const Center(child: CircularProgressIndicator());
    }
    
    if (_isLoadingSongs) {
      return const Center(child: CircularProgressIndicator());
    }
    
    if (_songs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.music_off, size: 64, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              '还没有歌曲',
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadSongs,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新'),
            ),
          ],
        ),
      );
    }
    
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadSongs,
          child: CustomScrollView(
            controller: _songScrollController,
            slivers: [
              // 播放全部按钮
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _playAllSongs,
                          icon: const Icon(Icons.play_arrow),
                          label: Text('播放全部${_totalSongCount > 0 ? ' ($_totalSongCount)' : ''}'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.filled(
                        onPressed: _shufflePlay,
                        icon: const Icon(Icons.shuffle),
                        tooltip: '随机播放',
                      ),
                    ],
                  ),
                ),
              ),
              // 歌曲统计
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    _totalSongCount > 0 
                        ? '共 $_totalSongCount 首歌曲（已加载 ${_songs.length}）'
                        : '已加载 ${_songs.length} 首歌曲${_hasMoreSongs ? '+' : ''}',
                    style: TextStyle(
                      color: Colors.grey[500],
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              // 歌曲列表
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final track = _songs[index];
                    return TrackListItem(
                      track: track,
                      onTap: () => _playTrack(track, index),
                    );
                  },
                  childCount: _songs.length,
                ),
              ),
              // 加载更多指示器
              if (_isLoadingMoreSongs)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              // 已加载完毕提示
              if (!_hasMoreSongs && _songs.isNotEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        '已经到底啦',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  ),
                ),
              // 底部安全区域（避免被底部播放栏遮挡）
              const SliverToBoxAdapter(
                child: SizedBox(height: 80),
              ),
            ],
          ),
        ),
        // 返回顶部浮动按钮
        if (_showScrollToTop)
          Positioned(
            right: 16,
            bottom: 96,
            child: FloatingActionButton.small(
              onPressed: _scrollToTop,
              tooltip: '返回顶部',
              child: const Icon(Icons.arrow_upward),
            ),
          ),
      ],
    );
  }

  // ========== 本地音乐标签页 ==========
  Widget _buildLocalTab() {
    if (!_localInitialized && !_isLoadingLocal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadLocalMusic();
      });
      return const Center(child: CircularProgressIndicator());
    }
    if (_isLoadingLocal) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_localTracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.folder, size: 64, color: Colors.grey[600]),
              const SizedBox(height: 16),
              Text(
                '添加本地音乐',
                style: TextStyle(
                  color: Colors.grey[500],
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '选择音乐文件夹或多个音频文件',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _pickMusicFolder,
                icon: const Icon(Icons.folder_open),
                label: const Text('选择音乐文件夹'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickAudioFiles,
                icon: const Icon(Icons.audio_file),
                label: const Text('选择音频文件'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadLocalMusic,
          child: CustomScrollView(
            controller: _localScrollController,
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            if (_localTracks.isNotEmpty) {
                              final playerState = Provider.of<PlayerState>(
                                context,
                                listen: false,
                              );
                              playerState.playTrack(
                                _localTracks.first,
                                queue: _localTracks,
                              );
                            }
                          },
                          icon: const Icon(Icons.play_arrow),
                          label: Text('播放全部 (${_localTracks.length})'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.filled(
                        onPressed: () async {
                          await _pickAudioFiles();
                        },
                        icon: const Icon(Icons.add),
                        tooltip: '添加更多',
                      ),
                    ],
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final track = _localTracks[index];
                    return TrackListItem(
                      track: track,
                      onTap: () => _playLocalTrack(track, index),
                      showDownloadButton: false,
                    );
                  },
                  childCount: _localTracks.length,
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 80),
              ),
            ],
          ),
        ),
        if (_showLocalScrollToTop)
          Positioned(
            right: 16,
            bottom: 96,
            child: FloatingActionButton.small(
              onPressed: _scrollLocalToTop,
              tooltip: '返回顶部',
              child: const Icon(Icons.arrow_upward),
            ),
          ),
      ],
    );
  }
}
