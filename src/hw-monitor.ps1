# ============================================================================
#  hw-monitor — CPU / GPU / RAM overlay for Windows
# ----------------------------------------------------------------------------
#  版本 4.0.4
#  License: MIT
#
#  一个只有单一功能的小工具：在屏幕上显示 CPU / GPU / 内存占用率。
#
#  使用（共两步）：
#    1. 启动 → 出现深色小块，拖动到想放的位置
#    2. 点一下小块 → 记住位置，开始显示数据
#
#  托盘右键：更改位置 / 切换字体大小 / 退出
#
#  技术要点：
#    - 背景透明靠 UpdateLayeredWindow 逐像素 alpha，不是 Form.Opacity
#    - 摆放时必须画实心块，因为 alpha=0 区域鼠标点不到
#    - CPU 用 GetSystemTimes（约 1ms），不用会卡 UI 的 Get-Counter
#    - PowerShell 变量名不区分大小写，$hot 会覆盖颜色常量 $HOT（见 v4.0.1）
# ============================================================================

param(
  [int]$IntervalMs = 1000
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------- 单实例 ----------
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Global\HwMonitorBar_Single', [ref]$createdNew)
if (-not $createdNew) { $mutex.Dispose(); exit 0 }

# ---------- 三个 Win32 能力 ----------
Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms @"
using System;
using System.Drawing;
using System.Runtime.InteropServices;

public class W {
  // --- CPU ---
  [StructLayout(LayoutKind.Sequential)]
  struct FT { public uint lo, hi; }
  [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out FT idle, out FT kern, out FT user);
  static ulong _i, _k, _u; static bool _ready;
  static ulong U(FT f) { return ((ulong)f.hi << 32) | f.lo; }

  public static double Cpu() {
    FT i, k, u;
    if (!GetSystemTimes(out i, out k, out u)) return -1;
    ulong ni = U(i), nk = U(k), nu = U(u);
    if (!_ready) { _i = ni; _k = nk; _u = nu; _ready = true; return -1; }
    ulong di = ni - _i, dk = nk - _k, du = nu - _u;
    _i = ni; _k = nk; _u = nu;
    ulong total = dk + du;
    if (total == 0) return 0;
    double v = (double)(total - di) / total * 100.0;
    return v < 0 ? 0 : (v > 100 ? 100 : v);
  }

  // --- 内存 ---
  [StructLayout(LayoutKind.Sequential)]
  struct MS {
    public uint len, load;
    public ulong totalPhys, availPhys, totalPage, availPage, totalVirt, availVirt, availExt;
  }
  [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MS m);
  public static double Mem() {
    MS m = new MS(); m.len = (uint)Marshal.SizeOf(typeof(MS));
    if (!GlobalMemoryStatusEx(ref m)) return -1;
    return (double)m.load;
  }

  // --- 分层窗口（画不透明底色块用）---
  [StructLayout(LayoutKind.Sequential)] public struct PT { public int x, y; }
  [StructLayout(LayoutKind.Sequential)] public struct SZ { public int cx, cy; }
  [StructLayout(LayoutKind.Sequential, Pack = 1)]
  struct BF { public byte op, flags, alpha, fmt; }

  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr hdc);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr hdc);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr hdc, IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("user32.dll", SetLastError = true)]
  static extern bool UpdateLayeredWindow(IntPtr h, IntPtr dst, ref PT dp, ref SZ sz,
    IntPtr src, ref PT sp, int key, ref BF bf, int fl);

  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);

  const int GWL_EX = -20;
  const int EX_LAYERED = 0x80000, EX_TOOL = 0x80, EX_TRANS = 0x20;

  public static void Layered(IntPtr h) {
    SetWindowLong(h, GWL_EX, GetWindowLong(h, GWL_EX) | EX_LAYERED | EX_TOOL);
  }
  // 可点击（摆放时） / 穿透（显示时）
  public static void Clickable(IntPtr h, bool on) {
    int ex = GetWindowLong(h, GWL_EX) | EX_LAYERED | EX_TOOL;
    ex = on ? (ex & ~EX_TRANS) : (ex | EX_TRANS);
    SetWindowLong(h, GWL_EX, ex);
  }
  public static void Move(IntPtr h, int x, int y) {
    SetWindowPos(h, IntPtr.Zero, x, y, 0, 0, 0x0001 | 0x0004 | 0x0010);
  }
  public static int GetExStyle(IntPtr h) { return GetWindowLong(h, GWL_EX); }
  // HWND_TOPMOST = -1；不改变位置和尺寸，只把自己提回最顶层
  public static void SetTopMost(IntPtr h) {
    SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);
  }
  public static bool Paint(IntPtr h, Bitmap bmp, int x, int y) {
    IntPtr sdc = GetDC(IntPtr.Zero), mdc = CreateCompatibleDC(sdc);
    IntPtr hb = IntPtr.Zero, ob = IntPtr.Zero;
    try {
      hb = bmp.GetHbitmap(Color.FromArgb(0));
      ob = SelectObject(mdc, hb);
      SZ sz = new SZ { cx = bmp.Width, cy = bmp.Height };
      PT sp = new PT { x = 0, y = 0 }, dp = new PT { x = x, y = y };
      BF bf = new BF { op = 0, flags = 0, alpha = 255, fmt = 1 };
      return UpdateLayeredWindow(h, sdc, ref dp, ref sz, mdc, ref sp, 0, ref bf, 2);
    } finally {
      if (ob != IntPtr.Zero) SelectObject(mdc, ob);
      if (hb != IntPtr.Zero) DeleteObject(hb);
      DeleteDC(mdc); ReleaseDC(IntPtr.Zero, sdc);
    }
  }
}
"@

# ---------- 配置 ----------
$cfgDir  = Join-Path $env:LOCALAPPDATA 'HwMonitorBar'
$cfgFile = Join-Path $cfgDir 'config.json'

$cfg = @{ posX = -1; posY = -1; big = $false }
if (Test-Path $cfgFile) {
  try {
    $raw = Get-Content $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -ne $raw.posX) { $cfg.posX = [int]$raw.posX }
    if ($null -ne $raw.posY) { $cfg.posY = [int]$raw.posY }
    if ($null -ne $raw.big)  { $cfg.big  = [bool]$raw.big }
  } catch { }
}

function Save-Cfg {
  try {
    if (-not (Test-Path $cfgDir)) { New-Item -ItemType Directory $cfgDir -Force | Out-Null }
    (@{ posX = [int]$script:posX; posY = [int]$script:posY; big = [bool]$script:big } |
      ConvertTo-Json) | Set-Content $cfgFile -Encoding UTF8
  } catch { }
}

# ---------- 尺寸 / 字体 ----------
# 字号：常规 12pt，大字选项 ×1.5 = 18pt
$script:big      = [bool]$cfg.big
$script:basePt   = 12
$script:textA    = 0.80          # 文字不透明度（背景完全透明，只有字参与）

function Get-Font {
  $pt = if ($script:big) { $script:basePt * 1.5 } else { $script:basePt }
  return New-Object System.Drawing.Font('Consolas', $pt, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Point)
}
$script:font = Get-Font

$sample = 'CPU: 100%   GPU: 100%   内存: 100%'
$hint   = '拖到这里，点一下'

function Measure-Size([string]$text) {
  $b = New-Object System.Drawing.Bitmap(1, 1)
  $g = [System.Drawing.Graphics]::FromImage($b)
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
  $s = $g.MeasureString($text, $script:font)
  $g.Dispose(); $b.Dispose()
  return $s
}

# 按当前字号算窗口尺寸（切换大字时重算）
function Update-Size {
  $a = Measure-Size $sample
  $b = Measure-Size ($hint + '    ')
  # MeasureString 返回的是排版框，DrawString 居中绘制时会略超出来；
  # 再加上 8 方向描边向外扩 1px，右边距必须留够，否则末尾字符会被切掉。
  $script:W = [int][Math]::Ceiling([Math]::Max($a.Width, $b.Width)) + 52
  $script:H = [int][Math]::Ceiling([Math]::Max($a.Height, $b.Height)) + 16
}
Update-Size

# ---------- 位置 ----------
$scr = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$wa  = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea

# 默认：屏幕底部居中（任务栏上方）
$defX = [int](($wa.Width - $script:W) / 2)
$defY = [int]($wa.Bottom - $script:H - 6)
if ($defY -lt 0) { $defY = 40 }

$script:posX = if ($cfg.posX -ge 0 -and $cfg.posX -lt ($scr.Width - 40)) { $cfg.posX } else { $defX }
$script:posY = if ($cfg.posY -ge 0 -and $cfg.posY -lt ($scr.Height - 20)) { $cfg.posY } else { $defY }

# 有有效保存位置 = 已完成摆放；否则首次使用
$script:placed = ($cfg.posX -ge 0 -and $cfg.posY -ge 0)

# 图标：优先用自带的 icon.ico（青绿悬浮条），找不到才回退到系统默认图标
# 注意：这里必须用 New-Object Icon($path) 的单参数形式。
# 带尺寸的 New-Object Icon($p,$sz,$sz) 在本机实测会导致托盘图标整个不显示
# （图标句柄与 NotifyIcon 生命周期不匹配），已回退，不要改成带尺寸的形式。
function Get-AppIcon {
    $dirs = @($PSScriptRoot,
              (Join-Path $PSScriptRoot 'src'),
              (Split-Path -Parent $PSScriptRoot),
              (Join-Path (Split-Path -Parent $PSScriptRoot) 'app'))
    foreach ($d in $dirs) {
        $p = Join-Path $d 'icon.ico'
        if (Test-Path $p) {
            try { return (New-Object System.Drawing.Icon($p)) } catch { }
        }
    }
    return [System.Drawing.SystemIcons]::Application
}

# ---------- 置顶守护 ----------
# 为什么要自己管：$form.TopMost = $true 只在窗口创建时设置一次。
# 之后 WinForms 的 Move/Paint、DWM 合成、其它程序激活，都可能把 WS_EX_TOPMOST 抹掉，
# 而且抹掉之后不会自己恢复 —— 表现就是"用一会儿就沉到别的窗口下面了"。
# 所以每次刷新都自检一次，掉了就补回来。开销是一次 GetWindowLong，可忽略。
function Ensure-TopMost {
  try {
    $h = $script:form.Handle
    if ($h -eq [IntPtr]::Zero) { return }
    $ex = [W]::GetExStyle($h)
    if (($ex -band 0x8) -eq 0) {
      [void][W]::SetTopMost($h)
    }
  } catch { }
}

# ---------- 窗口 ----------
$form                 = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition   = 'Manual'
$form.TopMost         = $true
$form.ShowInTaskbar   = $false
$form.Text            = '占用率'
$form.Width           = $script:W
$form.Height          = $script:H
$form.BackColor       = [System.Drawing.Color]::FromArgb(1, 2, 3)
$form.Cursor          = [System.Windows.Forms.Cursors]::SizeAll
# 窗口图标同样用自带图标（任务管理器 / Alt+Tab 里能认出是哪个程序）
try { $form.Icon = Get-AppIcon } catch { }

$script:form = $form

# ---------- 绘制 ----------
$BG     = [System.Drawing.Color]::FromArgb(46, 50, 58)
$FG     = [System.Drawing.Color]::FromArgb(240, 244, 250)
$WARN   = [System.Drawing.Color]::FromArgb(255, 200, 90)
$HOT    = [System.Drawing.Color]::FromArgb(255, 110, 110)

function Draw([string]$text, [System.Drawing.Color]$fg, [bool]$withHandle) {
  $bmp = New-Object System.Drawing.Bitmap($script:W, $script:H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.Clear([System.Drawing.Color]::Transparent)
  $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

  $sf = New-Object System.Drawing.StringFormat
  $sf.Alignment     = [System.Drawing.StringAlignment]::Center
  $sf.LineAlignment = [System.Drawing.StringAlignment]::Center

  if ($withHandle) {
    # ===== 摆放模式：实心深色块 =====
    # 必须不透明：因为 alpha=0 的区域 Windows 判定为穿透，鼠标抓不住。
    $r = 7
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc(0, 0, $r, $r, 180, 90)
    $p.AddArc($script:W - $r, 0, $r, $r, 270, 90)
    $p.AddArc($script:W - $r, $script:H - $r, $r, $r, 0, 90)
    $p.AddArc(0, $script:H - $r, $r, $r, 90, 90)
    $p.CloseFigure()
    $bg = New-Object System.Drawing.SolidBrush($BG)
    $g.FillPath($bg, $p)
    $bg.Dispose()
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 90, 96, 108), 1)
    $g.DrawPath($pen, $p)
    $pen.Dispose(); $p.Dispose()

    # 左侧三点手柄
    $dot = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 170, 185, 205))
    for ($i = 0; $i -lt 3; $i++) {
      $cy = [int]($script:H / 2) - 8 + $i * 8
      $g.FillEllipse($dot, 9, ($cy - 1.5), 3, 3)
    }
    $dot.Dispose()

    $rect = New-Object System.Drawing.RectangleF(20, 0, [float]($script:W - 26), [float]$script:H)
    $br = New-Object System.Drawing.SolidBrush($fg)
    $g.DrawString($text, $script:font, $br, $rect, $sf)
    $br.Dispose()
  } else {
    # ===== 运行模式：背景完全透明，只有文字（80% 不透明）=====
    # 文字加一圈深色描边，保证在浅色桌面/白底网页上也看得清。
    $rect = New-Object System.Drawing.RectangleF(0, 0, [float]$script:W, [float]$script:H)

    $shA = [int](255 * $script:textA * 0.85)
    if ($shA -gt 0) {
      $sh = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb($shA, 0, 0, 0))
      foreach ($d in @(@(-1,0), @(1,0), @(0,-1), @(0,1), @(-1,-1), @(1,-1), @(-1,1), @(1,1))) {
        $r2 = New-Object System.Drawing.RectangleF([float]$d[0], [float]$d[1], [float]$script:W, [float]$script:H)
        $g.DrawString($text, $script:font, $sh, $r2, $sf)
      }
      $sh.Dispose()
    }

    $fgA = [int](255 * $script:textA)
    $br = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb($fgA, $fg.R, $fg.G, $fg.B))
    $g.DrawString($text, $script:font, $br, $rect, $sf)
    $br.Dispose()
  }

  $sf.Dispose(); $g.Dispose()

  [W]::Paint($script:form.Handle, $bmp, $script:posX, $script:posY) | Out-Null
  $bmp.Dispose()

  # UpdateLayeredWindow 会重新设置窗口内容，顺手确认一次还在最上层
  if (-not $withHandle) { Ensure-TopMost }
}

# ---------- 数据 ----------
$hasNv = $false; $nvPath = $null
foreach ($p in @(
    (Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'),
    (Join-Path ${env:ProgramFiles} 'NVIDIA Corporation\NVSMI\nvidia-smi.exe')
  )) {
  if (Test-Path $p) { $hasNv = $true; $nvPath = $p; break }
}

function Get-Gpu {
  if ($hasNv) {
    try {
      $r = & $nvPath --query-gpu='utilization.gpu' --format=csv,noheader,nounits 2>$null
      if ($r) {
        $v = [double]((($r | Select-Object -First 1) -split ',')[0].Trim())
        if (-not [double]::IsNaN($v)) { return $v }
      }
    } catch { }
  }
  return $null
}

function Fmt($v) {
  if ($null -eq $v -or [double]$v -lt 0) { return '--' }
  return ('{0:N0}%' -f [double]$v)
}

[void][W]::Cpu()
Start-Sleep -Milliseconds 100
[void][W]::Cpu()

# ---------- 状态 ----------
$script:placing   = -not $script:placed     # 未摆放 → 进入摆放模式
$script:dragOn    = $false
$script:downX     = 0; $script:downY = 0
$script:winX      = 0; $script:winY  = 0
$script:moved     = 0
$script:lastText  = ''
$script:lastColor = $FG
$script:tick      = 0      # 计数用：定期强制重绘 + 自检置顶

$script:refresh = {
  if ($script:placing) { return }
  $cpu = [W]::Cpu()
  $mem = [W]::Mem()
  $gpu = Get-Gpu

  $text = 'CPU: {0}   GPU: {1}   内存: {2}' -f (Fmt $cpu), (Fmt $gpu), (Fmt $mem)

  # 注意：PowerShell 变量名不区分大小写，这里不能用 $hot，否则会覆盖颜色常量 $HOT
  $peak = 0
  foreach ($v in @($cpu, $gpu, $mem)) {
    if ($null -ne $v -and [double]$v -ge 0) { $peak = [Math]::Max($peak, [double]$v) }
  }
  $c = if ($peak -ge 90) { $HOT } elseif ($peak -ge 75) { $WARN } else { $FG }
  if ($c -isnot [System.Drawing.Color]) { $c = $FG }

  # 每轮都自检置顶（一次 GetWindowLong，开销可忽略）
  Ensure-TopMost

  # 只在内容变化时重绘 —— 但必须周期性强制重绘一次。
  # 原因：UpdateLayeredWindow 的位图内容在被其他窗口遮挡、桌面切换、DWM 重排后
  # 会丢失且不会自动恢复。如果只看"内容有没有变"，内容不变时就不会重绘，
  # 窗口就会一直空着 —— 表现为"悬浮窗有时莫名其妙不见了"。
  # 原来每 5 次（5 秒）重绘一次，空白窗口会持续到下一次重绘，看起来就是"闪一下消失几秒"。
  # 改成每 2 次（2 秒）重绘，并配合 Ensure-TopMost 保证重绘后仍在最上层。
  $script:tick++
  $changed = ($text -ne $script:lastText -or $c.ToArgb() -ne $script:lastColor.ToArgb())
  if ($changed -or ($script:tick % 2) -eq 0) {
    $script:lastText = $text
    $script:lastColor = $c
    Draw $text $c $false
  }
}

# ---------- 摆放模式 ----------
function Start-Placement {
  $script:placing = $true
  $timer.Stop()
  [void][W]::Clickable($script:form.Handle, $true)   # 关穿透，才能拖/点
  $script:form.Cursor = [System.Windows.Forms.Cursors]::SizeAll
  Draw $hint $FG $true
}

function Finish-Placement {
  $script:placing = $false
  [void][W]::Clickable($script:form.Handle, $false)  # 开穿透，不挡点击
  $script:form.Cursor = [System.Windows.Forms.Cursors]::Default
  Save-Cfg
  $script:lastText = ''
  & $script:refresh
  $timer.Start()
}

# ---------- 拖动 / 点击 ----------
$form.add_MouseDown({
  param($s, $e)
  if (-not $script:placing) { return }
  if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
  $script:dragOn = $true
  $script:moved  = 0
  $c = [System.Windows.Forms.Cursor]::Position
  $script:downX = $c.X; $script:downY = $c.Y
  $script:winX  = $script:posX; $script:winY = $script:posY
})

$form.add_MouseMove({
  param($s, $e)
  if (-not $script:dragOn) { return }
  $c  = [System.Windows.Forms.Cursor]::Position
  $dx = $c.X - $script:downX
  $dy = $c.Y - $script:downY
  $script:moved = [Math]::Max($script:moved, [Math]::Abs($dx) + [Math]::Abs($dy))

  $nx = $script:winX + $dx
  $ny = $script:winY + $dy
  $nx = [Math]::Max(0, [Math]::Min($nx, $scr.Width  - $script:W))
  $ny = [Math]::Max(0, [Math]::Min($ny, $scr.Height - $script:H))
  $script:posX = $nx
  $script:posY = $ny
  Draw $hint $FG $true
})

$form.add_MouseUp({
  param($s, $e)
  if (-not $script:dragOn) { return }
  $script:dragOn = $false
  # 几乎没移动 = 点击 → 完成摆放
  if ($script:moved -le 4) { Finish-Placement }
})

# ---------- 托盘 ----------
# 顺序很重要：WinForms 要求先把 Icon / Text / ContextMenuStrip 全部配好，
# 最后再置 Visible=$true。先 Visible 再挂菜单会让 shell 重建图标，
# 实测表现为「图标注册成功但托盘里始终不显示」。
# 置 Visible 后还必须调用一次 DoEvents 让消息泵处理 shell 的通知消息，
# 否则后续直接进入 Application.Run 前这段空白期图标不会落到托盘上。
$notify         = New-Object System.Windows.Forms.NotifyIcon
$script:trayIcon = Get-AppIcon        # 必须保留强引用，否则图标句柄可能被 GC 回收
$notify.Icon    = $script:trayIcon
$notify.Text    = '占用率'

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.ShowImageMargin = $false

$miPos = New-Object System.Windows.Forms.ToolStripMenuItem
$miPos.Text = '更改位置'
$miPos.add_Click({ Start-Placement })

# 字体切换：菜单文字显示「点了会变成什么」，而不是勾选当前状态
# 当前是常规 → 显示「切换到 大字体」；当前是大字 → 显示「切换到 小字体」
function Update-FontMenuText {
  if ($script:big) {
    $miBig.Text = '切换到 小字体'
  } else {
    $miBig.Text = '切换到 大字体（1.5 倍）'
  }
}

$miBig = New-Object System.Windows.Forms.ToolStripMenuItem
$miBig.CheckOnClick = $false
$miBig.add_Click({
  # 切换字号
  $script:big = -not $script:big

  if ($script:font) { $script:font.Dispose() }
  $script:font = Get-Font
  Update-Size
  $script:form.Width  = $script:W
  $script:form.Height = $script:H

  # 尺寸变了，防止跑出屏幕
  $script:posX = [Math]::Max(0, [Math]::Min($script:posX, $scr.Width  - $script:W))
  $script:posY = [Math]::Max(0, [Math]::Min($script:posY, $scr.Height - $script:H))

  Update-FontMenuText
  Save-Cfg
  if ($script:placing) {
    Draw $hint $FG $true
  } else {
    $script:lastText = ''
    & $script:refresh
  }
})
Update-FontMenuText

$miExit = New-Object System.Windows.Forms.ToolStripMenuItem
$miExit.Text = '退出'
$miExit.add_Click({
  $timer.Stop()
  $notify.Visible = $false
  $notify.Dispose()
  [System.Windows.Forms.Application]::Exit()
})

$menu.Items.Add($miPos) | Out-Null
$menu.Items.Add($miBig) | Out-Null
$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null
$menu.Items.Add($miExit) | Out-Null

$notify.ContextMenuStrip = $menu

# 全部配好之后再显示，并抽一次消息泵把 shell 的通知消息处理掉
$notify.Visible = $true
[System.Windows.Forms.Application]::DoEvents()

$timer          = New-Object System.Windows.Forms.Timer
$timer.Interval = [Math]::Max(250, $IntervalMs)
$timer.add_Tick($script:refresh)

$form.add_Shown({
  [W]::Layered($script:form.Handle)
  if ($script:placing) {
    [void][W]::Clickable($script:form.Handle, $true)
    Draw $hint $FG $true
  } else {
    [void][W]::Clickable($script:form.Handle, $false)
    $script:form.Cursor = [System.Windows.Forms.Cursors]::Default
    & $script:refresh
    $timer.Start()
  }
})

$form.add_FormClosing({
  $timer.Stop()
  $notify.Visible = $false
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
