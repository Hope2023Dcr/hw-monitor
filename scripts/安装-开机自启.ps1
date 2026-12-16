# 启用开机自启 + 睡眠唤醒自动恢复
# 用 Windows 计划任务实现（比放快捷方式更可靠：睡眠/休眠后能自动拉起）
# 当前用户任务，不需要管理员权限。

$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$vbs  = Join-Path $here '启动-后台运行.vbs'

if (-not (Test-Path $vbs)) {
  Write-Host "找不到启动脚本: $vbs" -ForegroundColor Red
  exit 1
}

$taskName = 'hw-monitor'
$user     = "$env:USERDOMAIN\$env:USERNAME"

Write-Host ""
Write-Host "  硬件监控悬浮条 · 设置常驻" -ForegroundColor Cyan
Write-Host "  ----------------------------------------" -ForegroundColor DarkGray

# 1. 先删掉旧的同名任务和旧快捷方式
# 注意：schtasks 删除不存在的任务会返回非 0 并写 stderr，
# 在 ErrorActionPreference=Stop 下会中断脚本，所以这里单独放宽
$prevEAP = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
schtasks /Delete /TN $taskName /F 2>&1 | Out-Null
$ErrorActionPreference = $prevEAP

$oldLnk = Join-Path ([Environment]::GetFolderPath('Startup')) '硬件监控悬浮条.lnk'
if (Test-Path $oldLnk) { Remove-Item $oldLnk -Force -ErrorAction SilentlyContinue }
Write-Host "  [1/3] 已清理旧配置" -ForegroundColor Green

# 2. 生成任务 XML
$xmlPath = Join-Path $env:TEMP "hw-monitor-task-$([guid]::NewGuid().ToString('N').Substring(0,6)).xml"

$xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>硬件占用率悬浮条 - 登录时启动、睡眠唤醒后自动恢复</Description>
    <URI>\$taskName</URI>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Enabled>true</Enabled>
      <UserId>$user</UserId>
      <Delay>PT5S</Delay>
    </LogonTrigger>
    <EventTrigger>
      <Enabled>true</Enabled>
      <Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name='Microsoft-Windows-Power-Troubleshooter'] and (EventID=1)]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription>
      <Delay>PT3S</Delay>
    </EventTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$user</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>7</Priority>
    <RestartOnFailure>
      <Interval>PT1M</Interval>
      <Count>3</Count>
    </RestartOnFailure>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>wscript.exe</Command>
      <Arguments>"$vbs"</Arguments>
      <WorkingDirectory>$here</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@

[System.IO.File]::WriteAllText($xmlPath, $xml, [System.Text.Encoding]::Unicode)

$prevEAP2 = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$result = schtasks /Create /TN $taskName /XML $xmlPath /F 2>&1
$createCode = $LASTEXITCODE
$ErrorActionPreference = $prevEAP2
Remove-Item $xmlPath -Force -ErrorAction SilentlyContinue

if ($createCode -ne 0) {
  Write-Host "  [2/3] 创建计划任务失败" -ForegroundColor Red
  Write-Host "        $result" -ForegroundColor DarkGray
  exit 1
}
Write-Host "  [2/3] 已创建计划任务（登录 + 唤醒 双触发）" -ForegroundColor Green

# 3. 立刻启动一次
Start-Process wscript.exe -ArgumentList "`"$vbs`""
Write-Host "  [3/3] 已启动" -ForegroundColor Green

Write-Host ""
Write-Host "  完成。现在它会：开机登录后自动出现，睡眠唤醒后自动恢复。" -ForegroundColor Cyan
Write-Host "  取消请运行：卸载-开机自启.ps1" -ForegroundColor DarkGray
Write-Host ""
