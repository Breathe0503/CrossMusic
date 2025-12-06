import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/state/player_state.dart';

class BottomPlayerBar extends StatefulWidget {
  const BottomPlayerBar({super.key, this.onCollapsedStateChanged});

  final ValueChanged<bool>? onCollapsedStateChanged;

  @override
  State<BottomPlayerBar> createState() => BottomPlayerBarState();
}

// 将状态类改为公开，以便从外部访问
class BottomPlayerBarState extends State<BottomPlayerBar> {
  bool _isCollapsed = false;

  @override
  void initState() {
    super.initState();
    // 延迟到构建完成后调用，避免在构建过程中调用 setState
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onCollapsedStateChanged?.call(_isCollapsed);
    });
  }

  void _updateCollapsedState(bool value) {
    if (_isCollapsed != value) {
      setState(() {
        _isCollapsed = value;
      });
      widget.onCollapsedStateChanged?.call(_isCollapsed);
    }
  }

  // 公开方法：展开播放栏
  void expand() {
    _updateCollapsedState(false);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerState>(
      builder: (context, playerState, child) {
        final track = playerState.currentTrack;
        if (track == null) {
          return const SizedBox.shrink();
        }

        final duration = playerState.duration ?? Duration.zero;
        final position = playerState.position;
        final progress = duration.inMilliseconds > 0
            ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
            : 0.0;

        // 收起状态 - 显示小按钮
        if (_isCollapsed) {
          return _buildCollapsedBar(playerState, progress);
        }

        // 展开状态 - 完整播放栏
        return _buildExpandedBar(context, playerState, track, progress);
      },
    );
  }

  // 收起状态 - 迷你圆形碟片（不占据空间）
  Widget _buildCollapsedBar(PlayerState playerState, double progress) {
    return const SizedBox.shrink();
  }

  // 展开状态的完整播放栏
  Widget _buildExpandedBar(
    BuildContext context,
    PlayerState playerState,
    dynamic track,
    double progress,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900],
        border: Border(
          top: BorderSide(
            color: Colors.grey[800]!,
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 进度条
          LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.grey[800],
            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1DB954)),
            minHeight: 2,
          ),
          // 播放信息
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                context.push('/player');
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 12, right: 4, top: 8, bottom: 8),
                child: Row(
                  children: [
                    // 封面（带旋转动画）
                    _AnimatedCover(
                      coverUrl: track.coverUrl,
                      isPlaying: playerState.isPlaying,
                    ),
                    const SizedBox(width: 12),
                    // 歌曲信息
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            track.artist,
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    // 播放/暂停按钮
                    IconButton(
                      icon: Icon(
                        playerState.isPlaying
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        size: 42,
                      ),
                      color: const Color(0xFF1DB954),
                      onPressed: () {
                        if (playerState.isPlaying) {
                          playerState.pause();
                        } else {
                          playerState.play();
                        }
                      },
                    ),
                    // 下一首
                    IconButton(
                      icon: const Icon(Icons.skip_next),
                      color: Colors.white,
                      visualDensity: VisualDensity.compact,
                      onPressed: playerState.queue.isEmpty
                          ? null
                          : () {
                              playerState.playNext();
                            },
                    ),
                    // 关闭按钮
                    IconButton(
                      icon: const Icon(Icons.expand_more),
                      color: Colors.grey[500],
                      visualDensity: VisualDensity.compact,
                      tooltip: '收起',
                      onPressed: () {
                        _updateCollapsedState(true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 迷你碟片按钮
class _MiniDiscButton extends StatefulWidget {
  final String? coverUrl;
  final bool isPlaying;

  const _MiniDiscButton({
    required this.coverUrl,
    required this.isPlaying,
  });

  @override
  State<_MiniDiscButton> createState() => _MiniDiscButtonState();
}

class _MiniDiscButtonState extends State<_MiniDiscButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 8),
      vsync: this,
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(_MiniDiscButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _controller.value * 2 * 3.14159,
          child: child,
        );
      },
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 碟片纹路
            ...List.generate(3, (index) {
              return Container(
                width: 56 - (index * 12).toDouble(),
                height: 56 - (index * 12).toDouble(),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.grey[800]!.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
              );
            }),
            // 中心封面
            ClipOval(
              child: SizedBox(
                width: 28,
                height: 28,
                child: widget.coverUrl != null
                    ? CachedNetworkImage(
                        imageUrl: widget.coverUrl!,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(
                          color: Colors.grey[700],
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (context, url, error) => Container(
                          color: Colors.grey[700],
                          child: const Icon(
                            Icons.music_note,
                            color: Colors.white54,
                            size: 16,
                          ),
                        ),
                      )
                    : Container(
                        color: Colors.grey[700],
                        child: const Icon(
                          Icons.music_note,
                          color: Colors.white54,
                          size: 16,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 带旋转动画的封面组件
class _AnimatedCover extends StatefulWidget {
  final String? coverUrl;
  final bool isPlaying;

  const _AnimatedCover({
    required this.coverUrl,
    required this.isPlaying,
  });

  @override
  State<_AnimatedCover> createState() => _AnimatedCoverState();
}

class _AnimatedCoverState extends State<_AnimatedCover>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 10),
      vsync: this,
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(_AnimatedCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _controller.value * 2 * 3.14159,
          child: child,
        );
      },
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.grey[800],
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 4,
            ),
          ],
        ),
        child: ClipOval(
          child: widget.coverUrl != null
              ? CachedNetworkImage(
                  imageUrl: widget.coverUrl!,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    color: Colors.grey[800],
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (context, url, error) => const Icon(
                    Icons.music_note,
                    color: Colors.white54,
                    size: 24,
                  ),
                )
              : const Icon(
                  Icons.music_note,
                  color: Colors.white54,
                  size: 24,
                ),
        ),
      ),
    );
  }
}
