import 'dart:math' as math;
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

/// 预览：CrossMusicApp
/// 在 IDE 中可以使用此函数预览应用主题
Widget previewCrossMusicApp() {
  return MaterialApp(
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
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      listTileTheme: const ListTileThemeData(
        enableFeedback: false,
      ),
    ),
    home: Scaffold(
      appBar: AppBar(title: const Text('CrossMusic Preview')),
      body: const Center(
        child: Text(
          'CrossMusic App Preview',
          style: TextStyle(fontSize: 24),
        ),
      ),
    ),
  );
}

final GoRouter _router = GoRouter(
  initialLocation: '/',
  redirect: (context, state) async {
    final isLoggedIn = await _checkLoginStatus();
    final skipLogin = await _hasSkippedLogin();
    final isLoginPage = state.matchedLocation == '/login';
    // 已登录或选择了暂不登录，均可进入应用
    final canEnterApp = isLoggedIn || skipLogin;

    // 不能进入且不在登录页时，跳转到登录页
    if (!canEnterApp && !isLoginPage) {
      return '/login';
    }

    // 已登录且在登录页，跳转到首页
    if (isLoggedIn && isLoginPage) {
      return '/';
    }

    // 选择了暂不登录且在登录页，跳转到首页
    if (skipLogin && isLoginPage) {
      return '/';
    }

    return null;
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
    final isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    final hasServerUrl = prefs.getString('navidrome_server_url')?.isNotEmpty ?? false;
    final hasUsername = prefs.getString('navidrome_username')?.isNotEmpty ?? false;
    final hasPassword = prefs.getString('navidrome_password')?.isNotEmpty ?? false;
    return isLoggedIn && hasServerUrl && hasUsername && hasPassword;
  } catch (e) {
    return false;
  }
}

/// 是否选择了「暂不登录」直接进入
Future<bool> _hasSkippedLogin() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('skip_login') ?? false;
  } catch (e) {
    return false;
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  bool _isPlayerBarCollapsed = false;
  final GlobalKey<BottomPlayerBarState> _playerBarKey = GlobalKey<BottomPlayerBarState>();
  late AnimationController _rotationController;

  final List<Widget> _pages = [
    const HomePage(),
    const SearchPage(),
    const LibraryPage(),
  ];

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10), // 10秒转一圈
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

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
                
                // 根据播放状态控制旋转动画
                if (playerState.isPlaying) {
                  if (!_rotationController.isAnimating) {
                    _rotationController.repeat();
                  }
                } else {
                  if (_rotationController.isAnimating) {
                    _rotationController.stop();
                  }
                }
                
                return Positioned(
                  right: 16,
                  bottom: 22,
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
                          child: AnimatedBuilder(
                            animation: _rotationController,
                            builder: (context, child) {
                              return Transform.rotate(
                                angle: _rotationController.value * 2 * math.pi,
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
                              );
                            },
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

/// 预览：MainNavigation
/// 在 IDE 中可以使用此函数预览主导航界面
Widget previewMainNavigation() {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1DB954),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF121212),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF121212),
        elevation: 0,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    ),
    home: const MainNavigation(),
  );
}

