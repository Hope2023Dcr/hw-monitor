# Disable auto-start on login.
$ErrorActionPreference = 'Stop'

$startup = [Environment]::GetFolderPath('Startup')
$removed = 0

Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -like 'hw-monitor*' -or $_.Name -like '*硬件监控*' } |
  ForEach-Object {
    Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
    Write-Host "Removed: $($_.FullName)" -ForegroundColor Green
    $removed++
  }

if ($removed -eq 0) {
  Write-Host "No auto-start entry found (already removed?)." -ForegroundColor Yellow
} else {
  Write-Host ""
  Write-Host "Auto-start disabled." -ForegroundColor Green
}
