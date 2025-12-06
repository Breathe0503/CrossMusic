import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'ui/pages/home_page.dart';
import 'ui/pages/search_page.dart';
import 'ui/pages/library_page.dart';
import 'ui/pages/player_page.dart';
import 'ui/pages/playlist_page.dart';
import 'ui/pages/settings_page.dart';
import 'ui/pages/login_page.dart';
import 'ui/pages/lyrics_page.dart';
import 'ui/widgets/bottom_player_bar.dart';
import 'core/state/player_state.dart';

class CrossMusicApp extends StatelessWidget {
  const CrossMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'CrossMusic',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1DB954), // Spotify 绿色
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF121212),
          elevation: 0,
        ),
        // 禁用点击音效和触觉反馈
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        listTileTheme: const ListTileThemeData(
          enableFeedback: false,
        ),
      ),
      routerConfig: _router,
    );
  }
}

final GoRouter _router = GoRouter(
  initialLocation: '/',
  redirect: (context, state) async {
    // 异步检查登录状态
    final isLoggedIn = await _checkLoginStatus();
    final isLoginPage = state.matchedLocation == '/login';
    
    // 如果未登录且不在登录页面，重定向到登录页面
    if (!isLoggedIn && !isLoginPage) {
      return '/login';
    }
    
    // 如果已登录且在登录页面，重定向到首页
    if (isLoggedIn && isLoginPage) {
      return '/';
    }
    
    return null; // 不需要重定向
  },
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) => const MainNavigation(),
    ),
    GoRoute(
      path: '/player',
      builder: (context, state) => const PlayerPage(),
    ),
    GoRoute(
      path: '/playlist/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return PlaylistPage(playlistId: id);
      },
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/lyrics',
      builder: (context, state) => const LyricsPage(),
    ),
  ],
);

// 检查登录状态（异步方法）
Future<bool> _checkLoginStatus() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    // 检查是否有登录标记和必要的配置
    final isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    final hasServerUrl = prefs.getString('navidrome_server_url')?.isNotEmpty ?? false;
    final hasUsername = prefs.getString('navidrome_username')?.isNotEmpty ?? false;
    final hasPassword = prefs.getString('navidrome_password')?.isNotEmpty ?? false;
    
    // 如果所有条件都满足，则认为已登录
    return isLoggedIn && hasServerUrl && hasUsername && hasPassword;
  } catch (e) {
    return false;
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;
  bool _isPlayerBarCollapsed = false;
  final GlobalKey<BottomPlayerBarState> _playerBarKey = GlobalKey<BottomPlayerBarState>();

  final List<Widget> _pages = [
    const HomePage(),
    const SearchPage(),
    const LibraryPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: _pages,
          ),
          // 浮动播放栏按钮（收起状态）
          if (_isPlayerBarCollapsed)
            Consumer<PlayerState>(
              builder: (context, playerState, child) {
                final track = playerState.currentTrack;
                if (track == null) return const SizedBox.shrink();
                
                return Positioned(
                  right: 16,
                  bottom: 80, // 在底部导航栏上方
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        // 展开播放栏：通知 BottomPlayerBar 展开，它会通过回调更新本地状态
                        _playerBarKey.currentState?.expand();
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
                        child: ClipOval(
                          child: track.coverUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: track.coverUrl!,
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
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 全局浮动播放栏（展开状态）
          BottomPlayerBar(
            key: _playerBarKey,
            onCollapsedStateChanged: (isCollapsed) {
              setState(() {
                _isPlayerBarCollapsed = isCollapsed;
              });
            },
          ),
          // 底部导航栏
          NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: '首页',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search),
                label: '搜索',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music),
                label: '音乐库',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

