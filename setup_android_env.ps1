# Android SDK 环境变量设置脚本
# 运行此脚本以设置 Android SDK 环境变量（仅当前会话有效）
# 如需永久设置，请手动添加到系统环境变量

$ANDROID_SDK_PATH = "D:\Project\Android\Sdk"

# 设置环境变量（当前会话）
$env:ANDROID_HOME = $ANDROID_SDK_PATH
$env:ANDROID_SDK_ROOT = $ANDROID_SDK_PATH

# 添加到 PATH（当前会话）
$env:PATH = "$ANDROID_SDK_PATH\platform-tools;$ANDROID_SDK_PATH\emulator;$ANDROID_SDK_PATH\tools;$env:PATH"

Write-Host "Android SDK 环境变量已设置（仅当前 PowerShell 会话）" -ForegroundColor Green
Write-Host "ANDROID_HOME = $env:ANDROID_HOME" -ForegroundColor Cyan

Write-Host "`n如需永久设置，请执行以下步骤：" -ForegroundColor Yellow
Write-Host "1. 右键 '此电脑' -> 属性 -> 高级系统设置 -> 环境变量" -ForegroundColor White
Write-Host "2. 在 '系统变量' 中新建或编辑：" -ForegroundColor White
Write-Host "   - ANDROID_HOME = $ANDROID_SDK_PATH" -ForegroundColor White
Write-Host "   - 在 Path 中添加: $ANDROID_SDK_PATH\platform-tools" -ForegroundColor White
Write-Host "   - 在 Path 中添加: $ANDROID_SDK_PATH\emulator" -ForegroundColor White

