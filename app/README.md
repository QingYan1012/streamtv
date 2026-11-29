# StreamTV

跨平台 IPTV 播放器（Flutter + media_kit），一套代码出 Android / Windows / Linux 三端；
同一个 Android 包同时支持手机与 Android TV。
按 IPTV/M3U 生态的公开互通规范独立实现：读得懂各家列表的写法，也接得住各家列表要求的请求头。

## 功能

- **列表兼容**：M3U/M3U8 方言属性（`tvg-id`/`tvg-name`/`tvg-logo`/`group-title`、`catchup`/`catchup-source`/`catchup-timeshift`/`catchup-max`、`#EXTVLCOPT`、`#KODIPROP`、`http-user-agent`/`http-referer`/`http-header`），以及 APTV 私有头（`#EXT-X-APP`、`#EXT-X-APTV-TYPE`、`#EXT-X-SUB-URL`、`#EXT-X-URLTvg`）。缺 `#EXTM3U` 头的列表不判死。
- **分组与收藏**：按 `group-title` 导航，收藏按流地址记录，整批刷新不丢。
- **节目单**：XMLTV（含 `.gz`）流式解析，按 `tvg-id` 对齐频道，可翻前后几天。
- **回看**：`catchup` 三种模式（`default`/`append`/`shift`）+ 占位符（`${(b)fmt}`、`${(e)fmt}`、`${(utc)}`、`${(lutc)}`），从节目单点某段直接回看。
- **请求头三级合并**：全局设置 → 源级 → 频道级，后者覆盖前者；拉列表、抓节目单、取预览帧、播放、播放重试全走同一份合并结果。
- **脚本订阅**：`.py` / `.php` 既能远程 GET，也能在桌面端交给本机解释器执行（执行前会弹确认）。
- **央视频官方直播**：台名对得上央视编号（如 `CCTV-1`、`CCTV5+体育赛事`）或央视频官网的卫视台名（如 `湖南卫视`）时，频道菜单、播放页和播放失败卡片里会多出「央视频官方直播」。这一档不经过 libmpv：按官方频道 pid 直接打开央视频官网电视直播页（`www.yangshipin.cn/tv/home?pid=…`），画面与解码都由官方播放器负责，本机不抓流。美洲/欧洲版、VIP 与限免轮播没有免费官方页，不出现入口。手机端官方页跟随传感器自动翻转，全屏按钮与双击画面可切到横屏铺满，返回键先退出全屏。
- **图片导入配置**：二维码解码；Windows 桌面端另可调用系统 OCR 识别配置截图。
- **本地播放器**：本地文件与录像走 ModernGlass 风格底栏——一整块带背景模糊的深色玻璃面板，标题、进度、时间、音量、±10 秒、播放组与轨道/倍速/画面/全屏/退出都在同一块里；宽屏三行铺满底部，手机横屏自动收成三行紧凑版，面板不再遮住半个画面。
- **播放页的频道与节目单**：频道列表从右侧滑出、节目单从左侧滑出，互斥打开，面板宽度、圆角、底色、面板头、当前频道卡、全部/收藏标签、分组计数、42dp 行与星标都与央视频官方页同一套；源列表的搜索收进面板头的放大镜（默认不占一行），节目单的日期收进面板头的「今天」胶囊（列表起点与官方页同一行），点往期节目仍可回看。直播时两块面板不再压暗画面，毛玻璃直接透出模糊后的画面；打开时自动滚到当前台/当前节目，同一路地址对应两台时按条目本身定位，不会跳到隔壁行。抽屉内的 `SafeArea` 只让开上下系统栏，不再把横屏左右安全区算进内容——源页此前比官方页在内侧多出约 44dp 的空白带。手机直播的控制层与官方页同一套：顶栏是返回、台名、当前节目，右侧收藏/节目单/全屏/更多；底部单行岛是上一台、播放、下一台、静音+音量、直播时钟、频道/节目单/全屏。单击只唤醒控制层，双击切全屏，Android 返回先退全屏再收抽屉。底部节目条已撤掉，当前节目在顶栏副标题，完整节目单走左侧抽屉；手机直播的抽屉铺开时不压暗画面，点画面空白处或返回键先收抽屉，打开时自动滚到当前台/当前节目。倍速、回看、录制、换源与音量/亮度收进「更多」，窄屏底栏不再溢出。
- **实时预览**：并发取帧池，缩略图落本地缓存。
- **投屏与画中画**：DLNA/SSDP 发现局域网渲染器，把当前流交给电视并显示原始 SOAP 回执；Android 8.0+ 支持系统画中画。
- **手机系统音量**：Android 上普通播放器与央视频官方页的音量都直接调系统媒体流（`STREAM_MUSIC`）——音量键、系统音量面板与应用内滑条是同一档。进页面先读回当前系统音量；音量键的广播、设置项观察者与两秒一次的低频回读三路兜底，个别 ROM 掉事件也不会让滑条停在旧档位。应用内滑条与静音键改的也是系统那一档，官方页网页播放器的软件增益锁死满档，不再维护第二套音量。桌面端仍由应用内音量控制。
- **界面**：默认央视频基调（央视红、平面白/炭黑、频道卡片墙），设置页可切换央视频 / Fluent 2 / 影音渐变；宽屏用 NavigationRail、窄屏用 NavigationBar，明暗可跟随系统或手动指定。手机窄屏下顶栏改成两排（标题 + 短源状态，搜索独占一行），本地导入区、频道筛选与设置分段控件按宽度重排，不把文字压成竖排；横屏侧栏可滚动且「设置」固定在底部，央视频目录在手机上两枚台一排。侧栏当前项只用选中底色与指示条，不再常驻焦点环；遥控走到其他条目时焦点环照常出现。

## 构建

先装 Flutter（本项目用 3.47.x / Dart 3.13.x 开发）。国内网络建议先设镜像：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

依赖都在 `pubspec.yaml`，`packages/core` 是纯 Dart 的解析库，`app` 用 path 依赖它。

### Windows

内嵌官方直播页用的 `flutter_inappwebview_windows` 在配置阶段用 NuGet 拉 WebView2 SDK，
构建机的 PATH 里要有 `nuget.exe`（可从 `dist.nuget.org` 下载，单文件、无需安装）。
运行机的系统里要有 WebView2 Runtime（Win11 自带；Win10 缺的话装 Evergreen 运行时）。

```powershell
cd app
flutter pub get
flutter build windows --release   # 产物 build\windows\x64\runner\Release\，含 streamtv.exe 与 DLL
flutter run -d windows            # 开发运行
```

### Linux

需要系统包（Debian/Ubuntu 名称）：

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev mpv \
  libwpe-1.0-dev libwpewebkit-1.0-dev libwpebackend-fdo-1.0-dev
cd app && flutter pub get && flutter build linux --release   # 产物 build/linux/x64/release/bundle/
```

内嵌浏览器插件 `flutter_inappwebview` 从 6.2 起默认带上 Linux（WPE WebKit）实现，
所以即使本项目的 Linux 版仍用系统浏览器打开官方直播页，构建机也要装上面三个 WPE 开发包。

`libmpv` 是 media_kit 的运行时依赖，缺了能编译但起播会报错。

### Android

下面命令里的 `flutter` 指 Flutter SDK；如果它不在 PATH 里，用完整路径
`C:\Users\Y\tools\flutter\bin\flutter.bat` 代替即可。

Flutter 3.47.7 的 Android 模板固定了下面这组版本，本项目的 `android/` 目录沿用它们：

| 项目 | 版本 |
| --- | --- |
| compileSdk / targetSdk | 36 / 36 |
| minSdk | 24（Android 7.0） |
| Gradle / AGP / Kotlin | 9.3.1 / 9.1.0 / 2.4.0 |
| Java 编译目标 | 17（构建机 JDK 用 17 或 21） |
| NDK | 28.2.13676358（Flutter 模板默认值） |

画中画要求 **Android 8.0（API 26）及以上**；Android 7.x 能装应用，但系统没有 PiP。
Android 端没有 Python/PHP 运行时，脚本订阅只能走远程 GET；配置截图导入只解二维码，不做 OCR。
Android TV（Leanback 启动器）与手机共用同一个包，遥控器键位见第 8 节。

#### 1. 装 JDK

构建机需要 JDK 17 或 21。推荐把现有的 JDK 直接接给 Flutter，不必改系统 PATH
（下面的路径以本机为例，换机器按实际安装位置改）：

```powershell
flutter config --jdk-dir "C:\Program Files\Android\openjdk\jdk-21.0.8"
```

没有 JDK 的机器可以装 Microsoft OpenJDK 21（`winget install Microsoft.OpenJDK.21`）或
Temurin 21；装了 Android Studio 的话，用它的 JBR（`C:\Program Files\Android\Android Studio\jbr`）也可以。
**不要用 JDK 8/11**：Gradle 9.3 与 AGP 9.1 都要求 Java 17 以上。

#### 2. 补齐 Android SDK：cmdline-tools

只装 Android Studio 的 SDK 平台还不够，`sdkmanager` 在 `cmdline-tools` 里。官方命令行工具包
（Windows）解压后里面仍套着一层 `cmdline-tools`，必须把这一层放到 `cmdline-tools\latest`，
否则 `flutter doctor` 会一直报 `cmdline-tools component is missing`：

```powershell
$sdk = "$env:LOCALAPPDATA\Android\sdk"
$zip = "$env:TEMP\commandlinetools-win-16111833_latest.zip"
Invoke-WebRequest -UseBasicParsing `
  "https://dl.google.com/android/repository/commandlinetools-win-16111833_latest.zip" `
  -OutFile $zip
Expand-Archive $zip -DestinationPath "$env:TEMP\android-cmdline-tools" -Force
New-Item -ItemType Directory -Force "$sdk\cmdline-tools" | Out-Null
Move-Item "$env:TEMP\android-cmdline-tools\cmdline-tools" "$sdk\cmdline-tools\latest" -Force
& "$sdk\cmdline-tools\latest\bin\sdkmanager.bat" --version
```

如果 `cmdline-tools\latest` 已经存在，先确认里面的 `bin\sdkmanager.bat` 能用，不要直接覆盖。
安装包的主机在 `dl.google.com`，与 `maven.google.com` 不是同一个站点，国内通常能直接下载。
上面的文件名会随版本更新；如果 404，去 `https://developer.android.com/studio#command-line-tools-only`
找当前的 Windows 包名替换即可。

#### 3. 安装平台、构建工具与 NDK

本项目的 `android/app/build.gradle.kts` 写着 `compileSdk = 36`、`minSdk = 24`、
`ndkVersion = 28.2.13676358`。SDK 平台与构建工具是必须的，NDK 先一起装上最省事：

```powershell
$sdk = "$env:LOCALAPPDATA\Android\sdk"
& "$sdk\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root=$sdk `
  "platform-tools" `
  "platforms;android-36" `
  "build-tools;36.0.0" `
  "ndk;28.2.13676358"
```

`platform-tools` 提供 `adb`；`platforms;android-36` 是 compileSdk；`build-tools;36.0.0` 是
aapt2/d8 这一套。NDK 体积很大（约 1GB），当前依赖大多带预编译 `.so`，如果只是想先试构建，
可以先删掉 `"ndk;28.2.13676358"` 这一项；等构建真的报 NDK 缺失，再把这一项加回来单独装。

本机实测：当前这版 `cmdline-tools`（16111833）的 `sdkmanager` 处理不了带分号的包名，
`ndk;28.2.13676358` 会被拆成两段并报 `Package ndk not found`；
新入口 `android sdk install ndk@28.2.13676358` 又报 `No url for ndk`。
这种情况下手动装 NDK，步骤与校验如下（以 r28c 为例）：

```powershell
$sdk = "$env:LOCALAPPDATA\Android\sdk"
$zip = "$env:TEMP\android-ndk-r28c-windows.zip"
Invoke-WebRequest -UseBasicParsing `
  "https://dl.google.com/android/repository/android-ndk-r28c-windows.zip" -OutFile $zip
Get-FileHash $zip -Algorithm SHA1   # 应为 086bba43ff2f5eb0e387b15c8278bb4e0d89ba1d
Expand-Archive $zip -DestinationPath "$env:TEMP\android-ndk" -Force
New-Item -ItemType Directory -Force "$sdk\ndk" | Out-Null
Move-Item "$env:TEMP\android-ndk\android-ndk-r28c" "$sdk\ndk\28.2.13676358" -Force
Get-Content "$sdk\ndk\28.2.13676358\source.properties"   # Pkg.Revision 要等于 28.2.13676358
```

目录名必须是版本号而不是 `android-ndk-r28c`；Flutter 的 Gradle 插件会先找
`sdk\ndk\28.2.13676358`，找不到才去调 `sdkmanager`，所以手动放对位置后构建不会再触发自动安装。

#### 4. 接受许可并检查工具链

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\openjdk\jdk-21.0.8"
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\sdk"
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:Path = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:ANDROID_HOME\platform-tools;$env:Path"

flutter doctor --android-licenses   # 逐个输入 y；许可没接受时 Gradle 会卡在下载平台包
flutter doctor -v
```

`Android toolchain` 一行要看到 SDK 36、Java 17/21、licenses accepted。
如果 `flutter doctor` 的 `Network resources` 报 `maven.google.com` 超时，先不用管：
Gradle 的 `google()` 仓库实际走 `https://dl.google.com/dl/android/maven2/`，与
`flutter doctor` 探测的网站不是同一台；见下一节。

#### 5. 网络与镜像

这台机器实测（2026-10-22）：

- `dl.google.com/dl/android/maven2/` 可达，AGP 9.1.0 的 POM 返回 200；
- Maven Central、`services.gradle.org`、pub.dev 可达；
- `maven.google.com` 网页超时，GitHub 不通；两者都不影响本项目的 Android 构建。

首次构建要下载 Gradle 9.3.1、AGP 9.1.0、Kotlin 2.4.0 和一批依赖，属于正常现象。
如果 Gradle 解析依赖超时，可以在**用户目录**加一个镜像初始化脚本，不要改仓库里的
`android/settings.gradle.kts`（避免影响其他人）：

`%USERPROFILE%\.gradle\init.gradle`：

```groovy
settingsEvaluated { settings ->
    settings.pluginManagement.repositories {
        maven { url 'https://maven.aliyun.com/repository/google' }
        maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }
        maven { url 'https://maven.aliyun.com/repository/public' }
    }
}
allprojects {
    buildscript {
        repositories {
            maven { url 'https://maven.aliyun.com/repository/google' }
            maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }
            maven { url 'https://maven.aliyun.com/repository/public' }
        }
    }
    repositories {
        maven { url 'https://maven.aliyun.com/repository/google' }
        maven { url 'https://maven.aliyun.com/repository/public' }
    }
}
```

阿里云的 `google` 镜像已确认有 AGP 9.1.0；如果某个新版本镜像还没同步，临时加代理再试，
或把 init 脚本移到别处恢复官方源。`services.gradle.org` 的 Gradle 分发包会 307 跳到 GitHub，
GitHub 不通时会报 `Connection refused`，所以仓库里的
`android/gradle/wrapper/gradle-wrapper.properties` 已把 `distributionUrl` 固定为
`https://mirrors.cloud.tencent.com/gradle/gradle-9.3.1-all.zip`（腾讯云镜像分发的官方发行包）。
能直连 GitHub 的环境想换回官方源，把这一行改回 `https\://services.gradle.org/distributions/gradle-9.3.1-all.zip` 即可。
代理写法（把端口换成自己的）：

```powershell
$env:GRADLE_OPTS = "-Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=7890"
```

还有一个不经过 Maven 的下载点：`media_kit_libs_android_video` 在配置阶段会从 GitHub Releases
拉 4 个 libmpv 的 Android jar。GitHub 不通时构建会停在
`A problem occurred evaluating project ':media_kit_libs_android_video'` 并报
`Connection timed out: connect`。可以先用镜像把这 4 个文件放进插件的构建缓存目录，
插件启动时会先按内置 MD5 校验，命中就跳过下载：

```powershell
$dst = "W:\streamtv\app\build\media_kit_libs_android_video\v1.1.7"
New-Item -ItemType Directory -Force $dst | Out-Null
$base = "https://ghfast.top/https://github.com/media-kit/libmpv-android-video-build/releases/download/v1.1.7"
foreach ($f in "default-arm64-v8a.jar", "default-armeabi-v7a.jar", "default-x86_64.jar", "default-x86.jar") {
  Invoke-WebRequest -UseBasicParsing "$base/$f" -OutFile "$dst\$f"
}
```

| 文件 | 大小 | MD5 |
| --- | --- | --- |
| default-arm64-v8a.jar | 5,729,978 | 83df25b61193af8fa815e373143ac9af |
| default-armeabi-v7a.jar | 5,499,353 | 22e21526fefc0a2b8f17adbec9f57590 |
| default-x86_64.jar | 6,516,632 | 6fa26bf0459b11f1c0b0dbc29e5b940d |
| default-x86.jar | 5,839,220 | 0d742b756dc9d1fcd84ea271d8b68f32 |

MD5 对不上时插件会删掉文件并重新走 GitHub，所以不要跳过校验。换 media_kit 版本后
版本号和校验值都要按 `media_kit_libs_android_video` 的 `android/build.gradle` 更新。

#### 6. 构建

```powershell
cd W:\streamtv\app
flutter pub get
flutter build apk --release --target-platform android-arm64 --no-tree-shake-icons
```

- 现代手机几乎都是 arm64，单架构包最小、最快；
- 不知道设备架构或要给模拟器用：`flutter build apk --release`（通用包，体积大）；
- 要同时出三种架构：`flutter build apk --release --split-per-abi`；
- 本机的图标树摇会报 `IconTreeShakerException: ConstFinder failure ... Out of memory`（清掉
  `build\flutter_assets` 旧暂存后必现）。带 `--no-tree-shake-icons` 会打包完整
  `lucide.ttf`（约 926KB、1932 个字形），包大约 +0.9MB，但每次都能稳定出包，也不用担心
  新加的图标不在子集里；不带它的包小一点，前提是本机树摇没报错；
- 首次构建 10–20 分钟都正常，后续增量构建通常 1–3 分钟。

产物在：

```text
W:\streamtv\app\build\app\outputs\flutter-apk\
  app-release.apk                    # 单架构或通用包
  app-arm64-v8a-release.apk          # 只有 --split-per-abi 时才有
  app-armeabi-v7a-release.apk
  app-x86_64-release.apk
```

当前 `android/app/build.gradle.kts` 的 release 用的是 debug 签名，装机测试够用；
上架应用商店要另建 keystore，并把 `key.properties` 排除在版本库外。

#### 7. 安装、启动与看日志

手机打开「开发者选项 → USB 调试」，数据线连上后在手机上确认 RSA 指纹：

```powershell
adb devices                       # 状态要是 device；unauthorized 表示还没在手机上点允许
adb install -r build\app\outputs\flutter-apk\app-release.apk
adb shell am start -n app.streamtv.streamtv/.MainActivity
```

用 `--split-per-abi` 时安装对应架构那一个；`INSTALL_FAILED_NO_MATCHING_ABIS` 就是装错了架构。
`INSTALL_FAILED_UPDATE_INCOMPATIBLE` 表示签名/包名冲突，需要先卸载旧版
（`adb uninstall app.streamtv.streamtv`，会清掉应用内数据，先导出配置）。

想先确认「能装、能启动、能起播」，可以用 `flutter run -d 设备序列号` 跑 debug 版；
画中画的代码在 debug 和 release 是同一套，最终验收再用 release 包。

无线调试（Android 11+）：开发者选项 → 无线调试 → 使用配对码配对，然后：

```powershell
adb pair 手机IP:配对端口
adb connect 手机IP:调试端口
```

看日志：

```powershell
adb logcat -s flutter
adb logcat | Select-String -Pattern "streamtv","libmpv","media_kit"
```

#### 8. Android TV

同一个 APK 同时支持手机与 Android TV：清单里挂了 `LAUNCHER` 与 `LEANBACK_LAUNCHER`
两个入口，电视桌面显示 320×180 的 `tv_banner`，触摸屏声明为非必需。

安装（电视与电脑在同一局域网，先在电视开发者选项里开网络调试）：

```powershell
adb connect 电视IP:5555
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

也可以用 U 盘或电视自带的应用安装器装同一个包。电视桌面出现 StreamTV 横幅后打开。

遥控器（按 Android TV 播放器的通行习惯分派，与手机触屏互不影响）：

- 直播播放页：控制层收起时按方向键先唤回浮层；点播的左右键直接快退/快进 10 秒
  （直播不能跳，只唤回浮层）；OK 暂停/继续。控制层已展开、焦点还在画面上时，
  上下键把焦点送进控制岛的播放/暂停键，左右键在点播里继续寻像；焦点到了按钮上，
  方向键就只在控件之间移动，OK 激活。
- 央视频官方页：OK 暂停/继续；画面持焦时任意方向键唤回并聚焦播放键；焦点进控制岛后
  交给 Flutter 的焦点遍历。CH+/CH- 换台，播放/暂停/停止等媒体键由官方页自己接住，
  不再落到后台那路 libmpv。节目单打开时上下键滚节目列表，不会误换台。
- 返回键分层退出：先收频道/节目单抽屉，再收控制浮层，最后才离开播放页；全屏时先退全屏。
- 手机端保持触屏逻辑：点画面显隐浮层、纵向滑动调音量/亮度，系统音量键与页面滑条共用
  `STREAM_MUSIC` 一档。
- 手机上的触屏高亮规则不作用于电视：电视按硬件按键，焦点环照常显示；侧栏当前项
  只显示选中底色，不描外层框。

设备识别走原生 `UiMode == television` 或 Leanback / Television 特征，任一成立即按电视处理；
桌面取证时可用 `STREAMTV_TV=1` 在 Windows 上模拟电视方向键语义。

这一版把电视与手机的按键域拆开：电视按「方向键唤层 / OK 播放暂停 / 左右寻像 / 返回分层退出」
走，手机仍是触屏手势与系统音量。10-foot 字号、电视安全边距和真机遥控手感还需要在
电视上实测后再调。

#### 9. 画中画验收（Android 8.0+）

先确认设备支持 PiP：

```powershell
adb shell pm list features | Select-String picture_in_picture
```

没输出说明这台设备/ROM 不支持 PiP，换真机再测。支持的话：

1. 打开任意频道，等画面出来；
2. 按 Home（Android 12+ 自动进 PiP，8–11 由 Activity 的 `onUserLeaveHint` 进入），
   或在播放页点「更多」→「画中画」；
3. 预期：系统出现一个小窗，视频继续，播放页的顶栏/底栏/侧栏都隐藏；点小窗回到全屏，
   拖动可换位置，关闭小窗退出。

部分国产 ROM 默认禁止第三方应用 PiP，需要手动开：
`设置 → 应用 → 特殊权限 / 特殊应用权限 → 画中画 → streamtv`
（应用名以系统显示为准；MIUI、ColorOS、EMUI 的入口名称略有不同）。
找不到时用系统设置里的搜索框搜「画中画」。

如果 PiP 小窗黑屏但声音还在，先记录手机型号、Android 版本和
`adb logcat`；这是 media_kit 的纹理在 PiP 合成层里的兼容问题，需要按机型排查。
如果按 Home 不自动进，先检查上面的特殊权限，再确认没有开启省电模式限制后台。

#### 10. 常见报错

| 现象 | 处理 |
| --- | --- |
| `cmdline-tools component is missing` | 按第 2 节装到 `sdk\cmdline-tools\latest`，确认 `bin\sdkmanager.bat` 存在 |
| `Android license status unknown` | 执行 `flutter doctor --android-licenses`；cmdline-tools 缺失时即使许可已接受也会显示未知 |
| `Could not resolve com.android.tools.build:gradle:9.1.0` | 网络问题。先访问 `https://dl.google.com/dl/android/maven2/com/android/tools/build/gradle/9.1.0/gradle-9.1.0.pom` 确认返回 200；再按第 5 节配镜像或代理。`maven.google.com` 超时不是判据 |
| `Unsupported class file major version` / `Could not determine java version` | JDK 版本不对。用 `flutter config --jdk-dir` 指向 JDK 17/21，并确认 `$env:JAVA_HOME\bin\java.exe -version` 输出正确 |
| `NDK at ... did not have a source.properties file` / `No version of NDK matched 28.2.13676358` | 目录名要是版本号（`sdk\ndk\28.2.13676358`）。`sdkmanager "ndk;28.2.13676358"` 报 `Package ndk not found` 时按第 3 节手动解压安装 |
| `Android sdkmanager did not install NDK ...` | Flutter 自动装 NDK 失败（sdkmanager 分号参数问题）。按第 3 节手动装好后重新构建，插件会直接复用 `sdk\ndk\28.2.13676358` |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 旧包签名不同：`adb uninstall app.streamtv.streamtv` 再装。会清应用数据，先导出配置 |
| `INSTALL_FAILED_NO_MATCHING_ABIS` | 装错架构。手机用 arm64 包或通用包；模拟器用 x86_64 包 |
| `Gradle build daemon disappeared` / `OutOfMemoryError` | `gradle.properties` 里的 `-Xmx8G` 对内存小的机器过大，改成 `-Xmx4G`；关掉其他 Gradle/Android Studio 进程 |
| `Could not close incremental caches ...` / `this and base files have different roots` | 项目在 W: 而 pub 缓存在 C:，Kotlin 增量编译的跨盘符 bug。在 `GRADLE_USER_HOME\gradle.properties` 写 `kotlin.incremental=false` 后重试（本机是 `W:\streamtv\.gradle-user-home\gradle.properties`） |
| 长时间卡在 `Running Gradle task 'assembleRelease'` | 首次构建在下载 Gradle 9.3.1 与 AGP/Kotlin 依赖，属正常；网络慢时按第 5 节换镜像，或加 `--verbose` 看卡在哪一步 |
| `File lock` / build 目录覆盖失败 | 关掉正在运行的 streamtv、Android Studio 和另一个 Gradle 进程；`flutter clean` 后重试 |
| PiP 入口点不进去 | 先确认 Android 8.0+ 与 `pm list features` 输出，再检查 ROM 的画中画特殊权限（第 8 节） |

换 JDK、AGP 或 Flutter 版本后遇到莫名的缓存错误，先 `flutter clean`；仍然报错再删项目里的
`android\.gradle`（只是构建缓存，不会碰订阅数据或应用数据库）。

#### 11. 本机现状（2026-10-23 核对）

- Flutter 3.47.7 在 `C:\Users\Y\tools\flutter`（未加入系统 PATH，脚本里用
  `/c/Users/Y/tools/flutter/bin` 或 `flutter.bat` 的完整路径）；
- Android SDK 在 `C:\Users\Y\AppData\Local\Android\sdk`，已有 platforms 36/36.1、
  build-tools 35/36、platform-tools（adb 37.0.1）、cmdline-tools latest；
- JDK 21.0.8：`C:\Program Files\Android\openjdk\jdk-21.0.8`，已用
  `flutter config --jdk-dir` 接给 Flutter；
- NDK 28.2.13676358 已手动解压到 `sdk\ndk\28.2.13676358`（sdkmanager 装不了，见第 3 节）；
- Gradle 用户目录放在 `W:\streamtv\.gradle-user-home`（C 盘只剩约 7GB），其中
  `gradle.properties` 设了 `kotlin.incremental=false` 规避跨盘缓存错误；构建时必须把
  `GRADLE_USER_HOME` 指到这里（`$env:GRADLE_USER_HOME='W:\streamtv\.gradle-user-home'`），
  否则 Gradle 读的是 C 盘默认用户目录，增量缓存在 C:\W 双盘间关不掉，
  Kotlin 编译会报「Could not close incremental caches」而失败；
- 已产出 `build\app\outputs\flutter-apk\app-release.apk`（0.1.15 / versionCode 16，
  69,248,082 字节，debug 签名，SHA1 `3076e1e2251d071f59866fabd1b8bc373d24cbe1`，
  SHA256 `b870482b9da2f189c9b13c00ed1700d32f5c7ace5beec281785ae41750d06b20`，
  arm64 的 `libapp.so`、手机直播与官方页同款单行控制岛、顶栏/底栏图标间距、与官方页同构的
  频道/节目单面板、本地播放玻璃面板、系统音量通道、TV 检测通道与 320×180 电视横幅都在内；
  0.1.15 把播放页的节目单按钮收成每页一颗：源播放页动作岛与官方页顶栏重复的「节目单」都删掉，
  底部控制岛那颗保留（键位 S/E 不变）；「播放设置」弹层（底栏/手机直播顶栏的 ⋯/⋮）统一铺
  节目单抽屉同款液态玻璃——暗色磨砂 + 白字行 + 强调色开关，内容在玻璃内滚动、高度封顶 3/4 屏，
  小屏安卓上不再显示不全；从弹层开的「倍速」列表同款照套。
  0.1.14 修掉抽屉内侧的一条系统安全区空带：横屏时源页把左右安全区也算进了面板内容，
  比官方页多出约 44dp；现在抽屉只让开上下系统栏。
  0.1.13 把源播放页的频道/节目单面板按官方页重新对位：搜索改到面板头的放大镜、日期改到
  面板头的「今天」胶囊，列表第一行的纵向起点与官方页一致；直播抽屉不再压暗画面，背景模糊
  直接透出画面；当前台/当前节目自动定位按条目身份匹配，并修正 44dp 行高估算与一址两台时
  列表建不出来的重复 Key 问题。0.1.12 已把两块抽屉统一成悬浮液态玻璃：`liquid_glass.dart`
  一份 20dp 圆角、8dp 悬浮边距、背景模糊 + 顶部高光 + 冷色反光边，当前频道卡、全部/收藏胶囊、
  选中频道行、节目单卡片与日期胶囊两边共用；再往前还修了其余页面的窄屏排版（节目单定位、
  来源页脚本服务标题、本地导入按钮、首页播放卡、频道页提示行、设置页说明、订阅源按钮，
  以及 356dp/285dp 央视频台名）。图标字体用完整 lucide.ttf，包内 libmpv 仍带三种 ABI 的
  `.so`，所以单架构包也只小一点），当前没有连接的 Android 设备。

所以在这台机器上，最短路径是：配置 JDK → 解压 cmdline-tools 到 `latest` → 装 NDK
→ 接受许可 → 预置 libmpv 的 4 个 jar（第 5 节）→ `flutter doctor -v` 通过后执行第 6 节构建。
换一台机器的常规路径见第 1–6 节，不需要这些本机兜底步骤。

## 自检

```bash
cd packages/core && dart test            # 解析层：M3U 方言、catchup、XMLTV、请求头合并
cd app && flutter test                   # 导入解析、二维码、Windows OCR、主题
cd app && dart run tool/db_smoke.dart    # 真实 SQLite：建表/迁移/收藏/节目单/meta 往返
cd app && dart run tool/script_smoke.dart # 真跑本机 Python/PHP 脚本订阅
cd app && flutter analyze --no-pub
```

`db_smoke`/`script_smoke` 需要 PATH 能找到 `sqlite3.dll` 与相应解释器。

Windows 上还留了一个界面取证脚本：把应用窗口截下来并统计亮度，用来确认主题真的渲染成了亮色而不是进程活着。

```powershell
powershell -File tool\capture_window.ps1   # 输出 tool\capture.png 与 tool\capture.txt
```

## 边界

本项目不内置任何直播源，也不复制 APTV 的代码、名称或图标。APTV 仓库里的列表是第三方转播流，其 README 明确「禁止传播」，因此列表、EPG 与 UA 都由使用者自己填。
