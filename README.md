# CrossMusic - 跨平台音乐播放器

参考 Spotify 设计的移动端音乐播放器应用，使用 Flutter 开发，支持 iOS 和 Android。

## 📱 功能特性

- ✅ 音乐播放（播放/暂停/上一首/下一首）
- ✅ 歌单浏览
- ✅ 搜索功能
- ✅ 播放队列管理
- ✅ 最近播放记录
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
│   │   └── api_service.dart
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
- **go_router** - 路由管理
- **http/dio** - 网络请求

## 📝 开发说明

### 当前状态

项目已包含基础架构和 UI 框架，使用模拟数据进行开发。

### 下一步开发

1. **连接后端 API**
   - 修改 `lib/core/services/api_service.dart`
   - 将 `baseUrl` 替换为实际后端地址
   - 实现真实的 API 调用

2. **添加更多功能**
   - 用户登录/注册
   - 收藏功能
   - 播放历史持久化
   - 歌词显示
   - 下载功能

3. **优化体验**
   - 添加加载动画
   - 错误处理优化
   - 离线缓存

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

## 📄 许可证

MIT License

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

