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

  @override
  void initState() {
    super.initState();
    _loadPlaylist();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _playlist == null
              ? const Center(child: Text('歌单不存在'))
              : CustomScrollView(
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
                          return TrackListItem(
                            track: track,
                            onTap: () {
                              final playerState =
                                  Provider.of<PlayerState>(context, listen: false);
                              playerState.playTrack(track, queue: _playlist!.tracks);
                              context.push('/player');
                            },
                          );
                        },
                        childCount: _playlist!.tracks.length,
                      ),
                    ),
                  ],
                ),
    );
  }
}

