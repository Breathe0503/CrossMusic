import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/playlist.dart';
import '../../core/services/api_service.dart';
import '../widgets/playlist_card.dart';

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
              child: _featuredAlbums.isEmpty
                  ? const Center(child: Text('暂无专辑'))
                  : CustomScrollView(
                      slivers: [
                        // 推荐专辑标题
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: Text(
                              '推荐专辑',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        // 专辑网格
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverGrid(
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              childAspectRatio: 0.75,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final album = _featuredAlbums[index];
                                return PlaylistCard(
                                  playlist: album,
                                  onTap: () {
                                    context.push('/playlist/${album.id}');
                                  },
                                );
                              },
                              childCount: _featuredAlbums.length,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
    );
  }
}
