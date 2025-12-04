import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/track.dart';
import '../../core/services/api_service.dart';
import '../../core/state/player_state.dart';
import '../widgets/track_list_item.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  List<Track> _searchResults = [];
  List<Track> _recommendedTracks = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  bool _isLoadingRecommended = true;

  @override
  void initState() {
    super.initState();
    _loadRecommendedTracks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecommendedTracks() async {
    setState(() => _isLoadingRecommended = true);
    try {
      // 获取随机推荐歌曲
      final tracks = await _apiService.getRandomSongs(size: 10);
      setState(() {
        _recommendedTracks = tracks;
        _isLoadingRecommended = false;
      });
    } catch (e) {
      setState(() => _isLoadingRecommended = false);
    }
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _hasSearched = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      final results = await _apiService.searchTracks(query);
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    } catch (e) {
      setState(() => _isSearching = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('搜索失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('搜索'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索歌曲、艺术家...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _performSearch('');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                filled: true,
                fillColor: Colors.grey[800],
              ),
              onSubmitted: _performSearch,
              onChanged: (value) {
                setState(() {});
                if (value.isNotEmpty) {
                  _performSearch(value);
                }
              },
            ),
          ),
          Expanded(
            child: _buildContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    // 正在搜索
    if (_isSearching) {
      return const Center(child: CircularProgressIndicator());
    }

    // 显示搜索结果
    if (_hasSearched) {
      if (_searchResults.isEmpty) {
        return const Center(child: Text('未找到相关歌曲'));
      }
      return ListView.builder(
        itemCount: _searchResults.length,
        itemBuilder: (context, index) {
          final track = _searchResults[index];
          return TrackListItem(
            track: track,
            onTap: () {
              final playerState = Provider.of<PlayerState>(context, listen: false);
              playerState.playTrack(track, queue: _searchResults);
              context.push('/player');
            },
          );
        },
      );
    }

    // 显示推荐歌曲
    return _buildRecommendedSection();
  }

  Widget _buildRecommendedSection() {
    return RefreshIndicator(
      onRefresh: _loadRecommendedTracks,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '随机推荐',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  onPressed: _loadRecommendedTracks,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('换一批'),
                ),
              ],
            ),
          ),
          if (_isLoadingRecommended)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_recommendedTracks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.music_off, size: 48, color: Colors.grey[600]),
                    const SizedBox(height: 16),
                    Text(
                      '暂无推荐',
                      style: TextStyle(color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._recommendedTracks.map((track) {
              return TrackListItem(
                track: track,
                onTap: () {
                  final playerState = Provider.of<PlayerState>(context, listen: false);
                  playerState.playTrack(track, queue: _recommendedTracks);
                  context.push('/player');
                },
              );
            }),
          const SizedBox(height: 80), // 底部安全区域
        ],
      ),
    );
  }
}
