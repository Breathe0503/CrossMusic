# CrossMusic - 跨平台音乐播放器

[![License: MITNC-1.1](https://img.shields.io/badge/License-MITNC--1.1-red.svg)](LICENSE)

参考 Spotify 设计的移动端音乐播放器应用，使用 Flutter 开发，支持 iOS 和 Android。

## 📱 功能特性

- ✅ 音乐播放（播放/暂停/上一首/下一首）
- ✅ 播放模式（顺序播放/列表循环/单曲循环/随机播放）
- ✅ 歌单浏览
- ✅ 搜索功能
- ✅ 播放队列管理
- ✅ 最近播放记录
- ✅ 歌词显示（实时歌词、完整歌词页面）
- ✅ Android 状态栏媒体控制
- ✅ 本地音乐文件夹读取（选择文件夹或选择多个音频文件）
- ✅ 现代化 UI 设计（参考 Spotify 风格）

## 🚀 环境要求

### 安装 Flutter

1. **下载 Flutter SDK**
   - 访问 [Flutter 官网](https://flutter.dev/docs/get-started/install)
   - 下载适合你操作系统的 Flutter SDK

2. **Windows 安装步骤**：
   ```bash
   # 1. 解压 Flutter SDK 到任意目录（例如 C:\src\flutter）
   
   # 2. 将 Flutter 添加到系统 PATH
   #    添加 C:\src\flutter\bin 到环境变量 PATH
   
   # 3. 验证安装
   flutter doctor
   ```

3. **安装依赖工具**：
   - **Android Studio**（用于 Android 开发）
     - 下载：https://developer.android.com/studio
     - 安装 Android SDK 和模拟器
   - **Xcode**（仅 macOS，用于 iOS 开发）
     - 从 App Store 安装

4. **配置 Android SDK 环境变量**（Windows）：
   - 如果 Android SDK 安装在 `D:\Project\Android\Sdk`：
     - 右键「此电脑」→ 属性 → 高级系统设置 → 环境变量
     - 新建系统变量 `ANDROID_HOME` = `D:\Project\Android\Sdk`
     - 在系统变量 `Path` 中添加：
       - `%ANDROID_HOME%\platform-tools`
       - `%ANDROID_HOME%\emulator`
   - 或者运行项目根目录的 `setup_android_env.ps1` 脚本（仅当前会话有效）

5. **验证环境**：
   ```bash
   flutter doctor
   ```
   确保所有检查项都通过（或至少 Android/iOS 工具链可用）

## 📦 项目结构

```
lib/
├── main.dart                 # 应用入口
├── app.dart                  # 应用配置和路由
├── core/
│   ├── models/              # 数据模型
│   │   ├── track.dart
│   │   └── playlist.dart
│   ├── services/            # 服务层
│   │   ├── audio_player_service.dart
│   │   ├── api_service.dart
│   │   └── local_music_service.dart
│   └── state/               # 状态管理
│       └── player_state.dart
└── ui/
    ├── pages/               # 页面
    │   ├── home_page.dart
    │   ├── search_page.dart
    │   ├── library_page.dart
    │   ├── playlist_page.dart
    │   └── player_page.dart
    └── widgets/             # UI 组件
        ├── playlist_card.dart
        ├── track_list_item.dart
        └── bottom_player_bar.dart
```

## 🛠️ 安装和运行

### 1. 安装依赖

```bash
flutter pub get
```

### 2. 启动 Android 模拟器

**方式 1：使用命令行启动**：
```bash
# 设置环境变量（如果未永久设置）
$env:ANDROID_HOME = "D:\Project\Android\Sdk"
$env:PATH = "$env:ANDROID_HOME\platform-tools;$env:ANDROID_HOME\emulator;$env:PATH"

# 列出可用模拟器
flutter emulators

# 启动模拟器（替换为你的模拟器名称）
& "$env:ANDROID_HOME\emulator\emulator.exe" -avd Medium_Phone_API_36.1
```

**方式 2：使用 Android Studio**：
- 打开 Android Studio → Device Manager → 选择并启动模拟器

### 3. 运行应用

**在 Android 设备/模拟器上运行**：
```bash
# 确保环境变量已设置
$env:ANDROID_HOME = "D:\Project\Android\Sdk"
$env:PATH = "$env:ANDROID_HOME\platform-tools;$env:ANDROID_HOME\emulator;$env:PATH"

# 查看可用设备
flutter devices

# 运行应用
flutter run

# 或指定设备运行
flutter run -d emulator-5554
```

**在 iOS 设备/模拟器上运行**（仅 macOS）：
```bash
flutter run
```

**指定设备运行**：
```bash
# 查看可用设备
flutter devices

# 在指定设备上运行
flutter run -d <device_id>
```

### 4. 构建发布版本

**Android APK**：
```bash
flutter build apk --release
```

**iOS**（仅 macOS）：
```bash
flutter build ios --release
```

## 🎨 技术栈

- **Flutter** - 跨平台 UI 框架
- **Provider** - 状态管理
- **just_audio** - 音频播放
- **audio_service** - Android 媒体会话控制
- **go_router** - 路由管理
- **http/dio** - 网络请求
- **cached_network_image** - 图片缓存
- **palette_generator** - 颜色提取
- **file_picker** - 选择文件夹/文件
- **flutter_media_metadata** - 本地音频元数据
- **permission_handler** - 存储权限

## 📝 开发说明

### 当前版本：v1.1.0

项目已实现完整的音乐播放功能，包括：
- ✅ 完整的播放控制（播放/暂停/上一首/下一首）
- ✅ 多种播放模式支持（顺序/循环/随机）
- ✅ 播放队列管理
- ✅ 歌词显示功能（实时歌词、完整歌词页面）
- ✅ Android 状态栏媒体控制
- ✅ 与 Navidrome 服务器集成

### 本地音乐使用说明

- 在「音乐库」页切换到 **本地音乐** 标签。
- **选择音乐文件夹**：选择设备上的一个文件夹，应用会递归扫描其中的音频文件（支持 mp3、m4a、flac、ogg、wav、aac、opus）。
- **选择音频文件**：一次选择多个音频文件加入列表（在部分 Android 设备上若无法直接扫描文件夹，可用此方式添加）。
- 首次使用需授予存储/音频读取权限。

### 下一步开发

1. **功能增强**
   - 用户登录/注册
   - 收藏功能
   - 播放历史持久化
   - 下载功能
   - 播放列表创建和管理

2. **体验优化**
   - 添加加载动画
   - 错误处理优化
   - 离线缓存
   - 性能优化

3. **平台支持**
   - iOS 平台优化
   - Windows 平台支持

## 🐛 常见问题

### Flutter 命令未找到
- 确保 Flutter 已添加到系统 PATH
- 重启终端或 IDE

### 无法运行到设备
- 确保设备已连接并开启 USB 调试（Android）
- 确保 Android 模拟器已启动
- 运行 `flutter doctor` 检查环境
- 如果提示找不到 Android SDK，检查 `ANDROID_HOME` 环境变量是否正确设置

### Android SDK 路径问题
- 如果 Android SDK 在非标准位置（如 `D:\Project\Android\Sdk`），需要设置 `ANDROID_HOME` 环境变量
- 运行项目根目录的 `setup_android_env.ps1` 脚本可临时设置（仅当前会话）
- 永久设置请添加到系统环境变量

### 依赖安装失败
- 检查网络连接
- 尝试使用国内镜像：
  ```bash
  export PUB_HOSTED_URL=https://pub.flutter-io.cn
  export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
  ```

## 📋 更新日志

详细的版本更新记录请查看 [CHANGELOG.md](CHANGELOG.md)

### 最新版本 v1.1.0

- ✨ 新增 Android 状态栏媒体控制
- ✨ 新增播放器页面实时歌词显示
- 🐛 修复浮动播放栏重叠问题
- 🐛 修复随机播放模式问题
- 🎨 优化 UI 界面（移除碟片中心圆）

## 📄 许可证

MIT License

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

