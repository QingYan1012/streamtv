# StreamTV

🌐 **语言 / Language**：[🇨🇳 简体中文](README.md) | [🇺🇸 English](README.en.md) | [🇯🇵 日本語](README.ja.md) | [🇰🇷 한국어](README.ko.md)

跨平台开源 M3U / IPTV 播放器（基于 Flutter + `media_kit` / `libmpv`），一套代码支持 **Windows / Android（手机 & Android TV）/ Linux**。

> [!NOTE]
> - 本项目**不内置任何直播源或频道地址**，所有资料内容均来源于网络公开资源，仅供学习交流与测试研究使用。
> - 如涉及版权或侵权问题，请联系 **chuxinbengui@gmail.com**，核实后将第一时间删除。
> - 本项目代码基于 **MIT License** 完全开源。
>
> 配套的 7×24h 自动扫描聚合源仓库见：**[QingYan1012/streamtv-sources](https://github.com/QingYan1012/streamtv-sources)**
> - 🌐 正常频道总表（国内推荐）：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/live.m3u`
> - 🌐 正常频道总表（国内备用）：`https://fastly.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/live.m3u`
> - 🇨🇳 国内汇整源（国内推荐）：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/playlists/cn.m3u`
> - 🇨🇳 国内央视频道：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/playlists/cn_cctv.m3u`
> - 🇨🇳 国内地方电视：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/playlists/cn_local.m3u`
> - 🇨🇳 国内三方源：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/playlists/cn_third.m3u`
> - 🇺🇸 英语频道（GitHub）：`https://raw.githubusercontent.com/QingYan1012/streamtv-sources/main/playlists/en.m3u`
> - 🇯🇵 日语频道（GitHub）：`https://raw.githubusercontent.com/QingYan1012/streamtv-sources/main/playlists/ja.m3u`
> - 🇰🇷 韩语频道（GitHub）：`https://raw.githubusercontent.com/QingYan1012/streamtv-sources/main/playlists/ko.m3u`
> - 🌐 多语种频道（GitHub）：`https://raw.githubusercontent.com/QingYan1012/streamtv-sources/main/playlists/multi.m3u`
> - 🔞 18+ 独立源（国内推荐，按需订阅）：`https://gcore.jsdelivr.net/gh/QingYan1012/streamtv-sources@main/adult.m3u`

---

## 界面预览

### 首页（全新品牌标识 + 快速选台 + 最近观看）
![StreamTV 首页](docs/screenshots/v0132_home.png)

### 频道墙（同频道多路合并 + 实时节目单进度 + 悬浮迷你播放器）
![StreamTV 频道墙](docs/screenshots/v0132_channels.png)

### 节目单（TiviMate 风格横向时间轴 + 实时红线 + 一键回看）
![StreamTV 节目单](docs/screenshots/v0132_guide.png)

### 订阅源管理（自动巡检 + 本机脚本服务 + 状态指示）
![StreamTV 订阅源](docs/screenshots/v0132_sources.png)

---

## 核心特性

- **多格式订阅兼容**：完整支持 M3U / M3U8 方言属性（`tvg-id`、`tvg-name`、`tvg-logo`、`group-title`、`catchup*`、`#EXTVLCOPT`、`#KODIPROP`）及 APTV 头（`#EXT-X-SUB-URL`、`#EXT-X-URLTvg`）。
- **同频道智能合并与多路切换**：按分组、按订阅源、同名合并三种视图均自动将同名频道收拢为一张卡片，支持手动挑选备用线路，并在播放失败时结合测活状态自动连续换源。
- **GitHub 源多镜像回退与缓存优化**：内置 `raw.githubusercontent.com` → `gcore` / `fastly` / `cdn.jsdelivr.net` 自动回退与 `Accept-Encoding: identity` 防旧缓存处理；支持 ETag / Last-Modified 条件请求与并发刷新。
- **启动自动拉取 + 6 小时静默刷新**：每次启动自动静默拉取 XMLTV 节目单，后台每 6 小时静默自动刷新已启用的订阅源与节目单；关闭的订阅源彻底不参与频道与统计展示。
- **7 天回看与节目单**：流式解析 XMLTV（含 `.gz`），自动按 `tvg-id` / 台名对齐，支持 `default` / `append` / `shift` 回看时间窗。
- **央视频官方直播页**：匹配央视与主流卫视频道时，支持通过内嵌浏览器直接打开官网高清直播页（不抓流、官方播放器解码）。
- **现代播放控制与硬件适配**：贴边影院级控制栏、胶囊音量滑块、左右滑动调音量/亮度、倍速、逐帧、外挂字幕、画面比例、DLNA 投屏、Android 画中画与遥控器 D-Pad 导航。

---

## 安装与构建

- **直接使用**：前往 [Releases](https://github.com/QingYan1012/streamtv/releases) 下载：
  - Windows x64 便携版：`streamtv-*-windows-x64-portable.zip`（解压后运行 `streamtv.exe`）
  - Android / Android TV：`streamtv-*-android.apk`
- **从源码构建**：详细构建步骤（Windows / Linux / Android）请查看 [app/README.md](app/README.md)，版本变更记录见 [changelog.md](changelog.md)。
