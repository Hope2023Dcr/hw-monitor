# 发布到 GitHub · 操作指南

仓库已经在本地建好并完成首次提交。**剩下的是上传到 GitHub**，这步需要你的账号。

---

## 一、先在 GitHub 建一个空仓库

1. 打开 <https://github.com/new>
2. 填写：

| 字段 | 建议值 |
|---|---|
| Repository name | `hw-monitor` |
| Description | `Minimal CPU / GPU / RAM overlay for Windows. Single PowerShell file, no dependencies.` |
| Visibility | **Public**（要开源就选这个） |
| Initialize this repository with | **全部不勾选**（README / .gitignore / license 都不要，本地已有） |

3. 点 **Create repository**

---

## 二、把本地仓库推上去

建好后 GitHub 会给你一个地址，形如：

```
https://github.com/<你的用户名>/hw-monitor.git
```

打开 PowerShell，执行：

```powershell
cd "D:\Users\2025\Documents\DSH产出\2026-11-28-硬件监控悬浮窗\hw-monitor-open"

git remote add origin https://github.com/<你的用户名>/hw-monitor.git
git branch -M main
git push -u origin main
```

> 第一次推送会弹窗要 GitHub 凭据。用 **Personal Access Token** 当密码
> （GitHub 已不支持账号密码）：Settings → Developer settings → Personal access tokens → 生成，勾 `repo` 权限。

---

## 三、发一个 Release（让别人能直接下载 zip）

1. 仓库页右侧 → **Releases** → **Create a new release**
2. 填：

| 字段 | 值 |
|---|---|
| Choose a tag | `v4.0.0`（新建） |
| Release title | `v4.0.0 — 首个版本` |
| Describe | 见下方模板 |
| Attach binaries | **上传** `dist\hw-monitor-4.0.0.zip` |

3. 点 **Publish release**

### Release 说明模板

```markdown
### 下载即用

下载 `hw-monitor-4.0.0.zip`，解压到任意目录，双击 `启动-后台运行.vbs`。

第一次打开会看到深色小块，拖到想要的位置后点一下，就开始显示数据。

### 功能

- CPU / GPU / 内存占用率，每秒刷新
- 背景透明，只有文字
- 摆好后鼠标穿透，不挡下面的窗口
- 托盘可切换 12pt / 18pt 字号
- 记住位置，下次开机原位显示

### 说明

- 仅支持 Windows + PowerShell 5.1（系统自带）
- GPU 只支持 NVIDIA（通过 nvidia-smi）
- 不显示 CPU 温度（Windows 无可用的可靠接口，详见 README）

LICENSE: MIT
```

---

## 四、上传后建议补充的

### 1. 仓库话题标签

仓库页右上齿轮 → **Topics**，填：

```
windows  powershell  system-monitor  cpu-monitor  overlay  tray  no-dependencies
```

### 2. 社交预览图

Settings → General → Social preview，上传 `docs/images/running-normal.png`

### 3. README 里的链接

README 里有一处占位符要改：

```markdown
git clone https://github.com/<your-name>/hw-monitor.git
```

把 `<your-name>` 换成你的 GitHub 用户名。

---

## 五、本地验证过的东西（可以放心）

| 检查项 | 状态 |
|---|---|
| 所有 `.ps1` 带 UTF-8 BOM（PS 5.1 中文必需） | ✅ |
| 所有 `.vbs` 为 UTF-16 LE（WSH 中文必需） | ✅ |
| `build.ps1` 打包成功 | ✅ 11.6 KB |
| zip 解压后可直接运行 | ✅ 实测启动成功 |
| 解压后中文界面正常 | ✅ 截图确认 |
| BOM 经压缩/解压后保留 | ✅ |
| 单实例锁生效 | ✅ |
| 首次启动进入摆放模式（不建配置） | ✅ |
| `.gitignore` 排除 `dist/` | ✅ |
| 首次提交完成 | ✅ 13 文件 / 1002 行 |

---

## 六、后续发版流程

改了代码之后：

```powershell
cd "D:\Users\2025\Documents\DSH产出\2026-11-28-硬件监控悬浮窗\hw-monitor-open"

# 1. 改 src\hw-monitor.ps1 头部的版本号，例如 4.0.1

# 2. 打包
.\scripts\build.ps1

# 3. 提交
git add -A
git commit -m "fix: 描述改了什么"
git push

# 4. 去 GitHub 建新 tag v4.0.1，上传 dist\hw-monitor-4.0.1.zip
```

### 备忘：两个编码坑

1. **`.ps1` 必须有 BOM** — 否则 PS 5.1 按 GBK 读，中文全乱、语法报错
2. **`.vbs` 必须 UTF-16 LE** — 否则 WSH 读中文注释会乱，甚至吞掉代码行

这两条已经写进 `CONTRIBUTING.md`，别人改代码也会看到。
