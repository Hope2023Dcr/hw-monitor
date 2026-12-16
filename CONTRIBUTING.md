# Contributing

Thanks for wanting to help. This is a small tool and I'd like to keep it small.

## Before you start

Please **open an issue first** for anything beyond a trivial fix. I'd rather discuss
whether a feature belongs here than have you spend an evening on a PR I'll decline.

## What fits

✅ Bug fixes
✅ Better CPU/GPU data sources that keep zero dependencies
✅ Docs, translations, screenshots
✅ Performance improvements that don't add complexity

## What probably doesn't fit

❌ History graphs, alerts, notifications — that's a different product
❌ Config UI windows — the tray menu is the UI
❌ Bundled dependencies (even small ones)
❌ Multi-monitor layouts beyond "clamp to primary screen"

The whole point is **one job, one file, ~580 lines**. If a change doubles the size,
it needs a very good reason.

## Development

No build step. Edit `src/hw-monitor.ps1` and run it:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\src\hw-monitor.ps1
```

Running from a console gives you a visible window and any errors.

### Encoding matters

**Save every `.ps1` as UTF-8 with BOM.**

PowerShell 5.1 reads UTF-8 files *without* a BOM as GBK on Chinese Windows,
which turns every Chinese string into mojibake and throws parser errors.
This has bitten this project before.

In VSCode: bottom-right encoding → Save with Encoding → UTF-8 with BOM.

`.vbs` files are stored as UTF-16 LE (WSH needs it for non-ASCII). If you edit one,
save it back the same way.

### Variables are case-insensitive

**PowerShell treats `$hot` and `$HOT` as the same variable.**

This caused a real crash in v4.0.0: a local `$hot` (peak usage) silently overwrote
the `$HOT` color constant. Everything worked below 90% usage; at ≥90% the code
tried `Int32.ToArgb()` and the overlay blew up.

Rules that follow from this:

- Colour constants are `$FG`, `$WARN`, `$HOT` — never reuse those names locally
  (including lowercase or camelCase variants).
- If you need a "peak" value, call it `$peak`, `$maxUse`, anything unambiguous.
- Keep the `$c -isnot [System.Drawing.Color]` guard in `refresh` — it turns a
  type mix-up into a harmless fallback instead of a crash.

### Testing checklist

Before opening a PR, verify by hand:

- [ ] First run shows the placement bar, does **not** show live data
- [ ] Drag moves the window and it stays under the cursor
- [ ] Single click commits the position and starts showing data
- [ ] Config file appears at `%LOCALAPPDATA%\HwMonitorBar\config.json`
- [ ] Restart restores the saved position
- [ ] Clicking through the overlay reaches the window beneath
- [ ] Tray menu: "更改位置" re-enters placement mode
- [ ] Tray menu: font toggle changes size and the label flips
- [ ] Second launch exits immediately (single-instance lock)

## Commit messages

Conventional commits, English or Chinese both fine:

```
fix: 托盘图标重复出现，加单实例锁
feat: 字体切换 12pt / 18pt
docs: 补充 GPU 只支持 NVIDIA 的说明
```
