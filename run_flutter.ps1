# CrossMusic Flutter 运行脚本（修复控制台乱码）
# 使用方法: .\run_flutter.ps1

# 设置控制台编码为 UTF-8
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
$OutputEncoding = [System.Text.UTF8Encoding]::new()
chcp 65001 | Out-Null

# 设置 Android SDK 环境变量
$env:ANDROID_HOME = "D:\Project\Android\Sdk"
$env:PATH = "$env:ANDROID_HOME\platform-tools;$env:ANDROID_HOME\emulator;$env:PATH"

Write-Host "环境变量已设置" -ForegroundColor Green
Write-Host "ANDROID_HOME = $env:ANDROID_HOME" -ForegroundColor Cyan

# 检查模拟器是否运行
Write-Host "`n检查设备..." -ForegroundColor Yellow
flutter devices

Write-Host "`n运行 Flutter 应用..." -ForegroundColor Yellow
flutter run

