# Build a distributable zip for GitHub Releases.
#
#   .\scripts\build.ps1              # use version from src\hw-monitor.ps1 header
#   .\scripts\build.ps1 -Version 1.0.0
#
# Output: dist\hw-monitor-<version>.zip

param(
  [string]$Version = ''
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$srcFile = Join-Path $root 'src\hw-monitor.ps1'

if (-not (Test-Path $srcFile)) {
  throw "Main script not found: $srcFile"
}

# Pull version out of the header comment if not passed in
if (-not $Version) {
  $m = Select-String -Path $srcFile -Pattern '^\s*#\s*版本\s+([\d.]+)' | Select-Object -First 1
  if ($m) { $Version = $m.Matches[0].Groups[1].Value } else { $Version = '0.0.0' }
}

Write-Host ""
Write-Host "  hw-monitor  ·  build" -ForegroundColor Cyan
Write-Host "  ----------------------------------------" -ForegroundColor DarkGray
Write-Host "  version : $Version"
Write-Host "  source  : $srcFile"
Write-Host ""

$dist    = Join-Path $root 'dist'
$stage   = Join-Path $dist "hw-monitor-$Version"
$zipPath = Join-Path $dist "hw-monitor-$Version.zip"

# Clean previous output
if (Test-Path $stage)   { Remove-Item $stage -Recurse -Force }
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null

# 1. Main script
Copy-Item $srcFile (Join-Path $stage 'hw-monitor.ps1') -Force
Write-Host "  [1/5] main script" -ForegroundColor Green

# 2. Launcher / helper scripts
$scripts = @(
  '启动-后台运行.vbs',
  '停止监控.vbs',
  '安装-开机自启.ps1',
  '卸载-开机自启.ps1'
)
foreach ($s in $scripts) {
  $p = Join-Path $root "scripts\$s"
  if (Test-Path $p) { Copy-Item $p $stage -Force }
}
Write-Host "  [2/5] helper scripts" -ForegroundColor Green

# 3. Icon (tray + window icon; script looks for icon.ico next to itself)
$ico = Join-Path $root 'src\icon.ico'
if (Test-Path $ico) { Copy-Item $ico $stage -Force }
Write-Host "  [3/5] icon" -ForegroundColor Green

# 4. Docs
$doc = Join-Path $root 'docs\使用说明.md'
if (Test-Path $doc) { Copy-Item $doc $stage -Force }
Copy-Item (Join-Path $root 'LICENSE') $stage -Force
Write-Host "  [4/5] docs" -ForegroundColor Green

# 5. Zip
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zipPath -Force
Write-Host "  [5/5] zip" -ForegroundColor Green

Remove-Item $stage -Recurse -Force

$size = [Math]::Round((Get-Item $zipPath).Length / 1KB, 1)
Write-Host ""
Write-Host "  Done: $zipPath  ($size KB)" -ForegroundColor Cyan
Write-Host ""
