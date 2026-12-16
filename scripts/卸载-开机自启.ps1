# 取消开机自启 / 常驻
# 删除计划任务和旧的快捷方式（两种方式都清，保证干净）

$ErrorActionPreference = 'Stop'

$taskName = 'hw-monitor'
$removed = 0

Write-Host ""
Write-Host "  硬件监控悬浮条 · 取消常驻" -ForegroundColor Cyan
Write-Host "  ----------------------------------------" -ForegroundColor DarkGray

# 1. 删计划任务
$t = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($t) {
  schtasks /Delete /TN $taskName /F 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) {
    Write-Host "  [1/2] 已删除计划任务" -ForegroundColor Green
    $removed++
  } else {
    Write-Host "  [1/2] 删除计划任务失败" -ForegroundColor Yellow
  }
} else {
  Write-Host "  [1/2] 计划任务不存在" -ForegroundColor DarkGray
}

# 2. 删旧快捷方式（兼容老版本）
$startup = [Environment]::GetFolderPath('Startup')
Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -like 'hw-monitor*' -or $_.Name -like '*硬件监控*' } |
  ForEach-Object {
    Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
    Write-Host "  [2/2] 已删除快捷方式: $($_.Name)" -ForegroundColor Green
    $removed++
  }

Write-Host ""
if ($removed -eq 0) {
  Write-Host "  没有找到需要清理的自启项" -ForegroundColor Yellow
} else {
  Write-Host "  已取消自动启动。下次开机不会再出现。" -ForegroundColor Cyan
  Write-Host "  当前正在运行的实例不受影响，托盘右键可退出。" -ForegroundColor DarkGray
}
Write-Host ""
