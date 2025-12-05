import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/playlist.dart';
import '../../core/services/api_service.dart';
import '../../core/state/player_state.dart';
import '../widgets/playlist_card.dart';
import '../widgets/track_list_item.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ApiService _apiService = ApiService();
  List<Playlist> _featuredAlbums = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // 获取随机专辑作为推荐
      final albums = await _apiService.getAlbumList(
        type: 'random',
        size: 10,
      );
      setState(() {
        _featuredAlbums = albums;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CrossMusic'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              context.push('/settings');
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    '推荐专辑',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    child: _featuredAlbums.isEmpty
                        ? const Center(child: Text('暂无专辑'))
                        : ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _featuredAlbums.length,
                            itemBuilder: (context, index) {
                              final album = _featuredAlbums[index];
                              return Padding(
                                padding: const EdgeInsets.only(right: 16),
                                child: SizedBox(
                                  width: 150,
                                  child: PlaylistCard(
                                    playlist: album,
                                    onTap: () {
                                      context.push('/playlist/${album.id}');
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    '最近播放',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FutureBuilder(
                    future: _apiService.getRecentTracks(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('暂无最近播放'),
                          ),
                        );
                      }
                      final tracks = snapshot.data!;
                      return Column(
                        children: tracks.map((track) {
                          return TrackListItem(
                            track: track,
                            onTap: () {
                              final playerState =
                                  Provider.of<PlayerState>(context, listen: false);
                              playerState.playTrack(track, queue: tracks);
                              context.push('/player');
                            },
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
