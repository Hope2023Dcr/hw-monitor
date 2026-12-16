<img src="src/icon-256.png" width="72" align="left" hspace="12">

# hw-monitor

> 一个 Windows 桌面小工具：在屏幕上悬浮显示 CPU / GPU / 内存占用率。
> 单文件 PowerShell，无依赖，不使用任何第三方库。

![version](https://img.shields.io/badge/version-4.0.4-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-lightgrey)
![dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)

> **v4.0.4**：自带托盘图标（不再是 PowerShell 默认图标）+ 修好了悬浮窗偶尔沉到别的窗口下面。
> 更早的 4.0.3 修掉了「用着用着就不见了」—— 合盖睡眠后进程被系统终止，
> 改用计划任务监听睡眠唤醒事件自动拉起。详见 [CHANGELOG](CHANGELOG.md)。

![首次启动](docs/images/first-run.png)

摆好位置后变成纯文字、背景透明：

![运行效果](docs/images/running-normal.png)

勾选大字体（1.5 倍）：

![大字体](docs/images/running-large.png)

---

## 为什么做这个

市面上的硬件监控要么是全家桶（几十 MB、开机自启一堆服务），要么要装驱动才能读温度。
我只需要**一眼看到 CPU 和内存有没有爆**，不需要历史曲线、不需要报警、不需要托盘堆一排图标。

所以它只有一件事：**把三个数字放在屏幕上**。

## 特点

- **零依赖** — 只用 PowerShell 5.1 自带的 .NET，不装任何东西
- **单文件** — 全部逻辑在一个 `.ps1` 里，约 580 行
- **不挡鼠标** — 摆好后自动开启鼠标穿透，点它下面的窗口完全正常
- **记住位置** — 拖一次就好，下次开机原位显示
- **CPU 采集零开销** — 用 Win32 `GetSystemTimes`，约 1ms，不像 `Get-Counter` 会卡 UI
- **占用极小** — 常驻约 20–30 MB 内存（PowerShell 基础开销）

## 快速开始

```bash
git clone https://github.com/Hope2023Dcr/hw-monitor.git
cd hw-monitor
```

然后双击 `scripts\启动-后台运行.vbs`，或直接运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\src\hw-monitor.ps1
```

### 第一次会看到什么

屏幕底部出现一个深色小块，写着「拖到这里，点一下」：

1. **拖动它**到你想要的位置
2. **点一下它** → 记住位置，立刻开始显示数据

之后每次打开都直接显示数据，停在原位。

## 托盘菜单

右键托盘图标：

| 项 | 作用 |
|---|---|
| 更改位置 | 重新摆放 |
| 切换到 大字体（1.5 倍） / 切换到 小字体 | 字号 12pt ⇄ 18pt |
| 退出 | 关闭程序 |

> 字体项不是勾选框，文字直接显示「点它会变成什么」。

## 显示规则

- 背景完全透明，只有文字（80% 不透明度）
- 文字带深色描边，浅色桌面和深色软件上都能看清
- 任意一项 ≥ 75% 变黄，≥ 90% 变红
- 读不到的值显示 `--`，不会用 0 冒充

## 配置

保存在 `%LOCALAPPDATA%\HwMonitorBar\config.json`：

```json
{
  "posX": 1050,
  "posY": 1350,
  "big": true
}
```

删掉这个文件就恢复首次使用状态。

## 开机自启

```powershell
.\scripts\安装-开机自启.ps1    # 注册计划任务（登录 + 睡眠唤醒），不需要管理员
.\scripts\卸载-开机自启.ps1    # 取消
```

## 已知限制

### GPU 只支持 NVIDIA

通过 `nvidia-smi` 读取。AMD / Intel 显卡会显示 `--`。

如果你需要支持其他显卡，欢迎 PR —— 大致思路是用 `Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine`
性能计数器，但这个计数器在某些系统上被禁用，且数值含义与 `nvidia-smi` 不完全一致。

### 不显示 CPU 温度

**这不是偷懒，是 Windows 的限制。** 实测本机：

| 数据源 | 结果 |
|---|---|
| `MSAcpi_ThermalZoneTemperature`（WMI） | 拒绝访问 |
| `\Thermal Zone Information(\_tz.tz00)` | 可读，但恒为 27~28°C |

判断依据：GPU 已经 76°C 时它还是 27.9°C —— 它测的是主板温区，不是 CPU 核心。

要读真实核心温度必须装带内核驱动的工具（LibreHardwareMonitor / HWiNFO64），
那就违背了「零依赖」的初衷。所以干脆不显示，而不是拿假数据糊弄人。

### 仅限 Windows

依赖 `UpdateLayeredWindow`、`WS_EX_LAYERED` 等 Win32 API，以及 PowerShell 5.1。

## 为什么用 PowerShell 而不是 C#

| | PowerShell | C# |
|---|---|---|
| 分发 | 单个 `.ps1`，复制即用 | 需要编译或发布自包含包（几十 MB） |
| 修改 | 记事本就能改 | 需要 SDK |
| 启动 | 已内置在 Windows | 需要 runtime |

代价是启动稍慢（约 1–2 秒）和内存占用略高。对一个常驻小工具来说可以接受。

## 工作原理

```
┌─────────────────────────────────────────┐
│ 数据采集                                 │
│  CPU  → kernel32!GetSystemTimes         │
│  内存 → kernel32!GlobalMemoryStatusEx   │
│  GPU  → nvidia-smi --query-gpu          │
└────────────────┬────────────────────────┘
                 ↓ 每秒一次
┌─────────────────────────────────────────┐
│ 绘制                                     │
│  GDI+ 画到位图（背景透明，白字 + 黑描边）  │
│  ↓                                       │
│  user32!UpdateLayeredWindow 贴到窗口      │
└────────────────┬────────────────────────┘
                 ↓
┌─────────────────────────────────────────┐
│ 交互                                     │
│  WS_EX_TRANSPARENT  鼠标穿透（显示时）    │
│  去掉该样式          可拖动/点击（摆放时） │
└─────────────────────────────────────────┘
```

几个关键点：

1. **为什么摆放时必须不透明**：`UpdateLayeredWindow` 的 alpha=0 区域，Windows 判定为穿透，
   鼠标事件根本到不了窗口。所以摆放时画实心深色块，保证能抓住。
2. **为什么不用 `Form.Opacity`**：那是整窗统一变淡，背景和文字一起淡，做不出「只要文字」。
3. **GPU 为什么用外部进程**：`nvidia-smi` 每次调用约 200ms，但它只在数据变化时才影响绘制，
   且实测对整体体验无影响。

## 打包发布

```powershell
.\scripts\build.ps1
```

会生成 `dist/hw-monitor-<version>.zip`，内含程序、启动脚本、安装脚本和使用说明。

## 项目结构

```
hw-monitor/
├── src/
│   ├── hw-monitor.ps1            # 主程序（单文件，约 580 行）
│   ├── icon.ico                  # 托盘 / 窗口图标
│   └── icon-256.png              # README 用的图标预览
├── scripts/
│   ├── 启动-后台运行.vbs          # 无窗口启动
│   ├── 停止监控.vbs              # 结束进程
│   ├── 安装-开机自启.ps1
│   ├── 卸载-开机自启.ps1
│   └── build.ps1                 # 打包发布 zip
├── docs/
│   ├── 使用说明.md
│   └── images/                  # README 截图
├── .github/ISSUE_TEMPLATE/
├── README.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
└── .gitignore
```

## 常见问题

**双击 VBS 没反应？**
说明已经在运行了（有单实例锁）。先运行 `停止监控.vbs` 再启动。

**拖不动？**
只有「摆放模式」能拖。托盘右键 → 更改位置，看到深色块后再拖。

**改了脚本中文变乱码？**
PS 5.1 读取 UTF-8 脚本**必须有 BOM**。用 VSCode 保存时选「UTF-8 with BOM」。

**杀毒软件报警？**
PowerShell 脚本 + 注册开机自启，可能被启发式引擎盯上。代码全部开源，可自行审阅。

## License

MIT
