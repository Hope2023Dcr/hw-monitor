# Enable auto-start on login.
# Creates a shortcut in the current user's Startup folder (no admin rights needed).
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$vbs  = Join-Path $here '启动-后台运行.vbs'

if (-not (Test-Path $vbs)) {
  Write-Host "Cannot find: $vbs" -ForegroundColor Red
  Write-Host "Run this script from the scripts\ folder." -ForegroundColor Yellow
  exit 1
}

$startup = [Environment]::GetFolderPath('Startup')

# Remove any previous shortcuts so we never end up starting two copies.
Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -like 'hw-monitor*' -or $_.Name -like '*硬件监控*' } |
  ForEach-Object {
    Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
  }

$lnkPath = Join-Path $startup 'hw-monitor.lnk'

$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($lnkPath)
$sc.TargetPath       = $vbs
$sc.WorkingDirectory = $here
$sc.WindowStyle      = 7
$sc.Description      = 'hw-monitor (CPU / GPU / RAM overlay)'
$sc.Save()

Write-Host "Auto-start enabled:" -ForegroundColor Green
Write-Host "  $lnkPath"
Write-Host ""
Write-Host "Start it now by double-clicking 启动-后台运行.vbs" -ForegroundColor DarkGray
