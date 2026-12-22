# 轻预览（LightPreview）

**[下载轻预览 2.0 · macOS 通用版 DMG](https://github.com/chenxiaoxing2001/LightPreview/releases/download/v2.0/2.0.dmg)** · [使用说明](使用说明.txt) · [更新内容与 SHA-256 校验值](https://github.com/chenxiaoxing2001/LightPreview/releases/tag/v2.0)

支持 macOS 11 及以上（Apple 芯片和 Intel）。打开 DMG，将「轻预览」拖入「应用程序」即可安装。应用未经 Apple 公证，首次打开如遇提示，请参阅安装说明。

从源码构建时，请在项目根目录运行下方脚本。

一个照着 macOS「预览」的观感做的小图片浏览器：双击打开一张图，就能用 **← →** 方向键或**触控板双指左右滑动**，在同一个文件夹里的图片之间翻看。

macOS 自带的「预览」一次只认一个文件，方向键也不会换到别的图片；这个 App 把「同目录图片序列」补上了。

底部缩略图栏显示同一文件夹里的图片。点缩略图可直接跳转，按 `⌘T` 可收起或展开。

![轻预览 2.0 主窗口，底部居中显示六张示例图的缩略图](docs/main-window.png)

按 `⌘I` 或点击工具栏的「信息」，可查看当前图片的尺寸、文件大小、格式和色彩信息。

![轻预览 2.0 窗口右上角展开的图片信息面板](docs/image-info.png)

## 兼容性与分发

| | |
| --- | --- |
| 系统 | macOS 11（Big Sur）及以上 |
| 处理器 | Universal：Apple 芯片（arm64）+ Intel（x86_64）都在同一个包里 |
| 签名 | 临时签名（ad-hoc），没有 Apple 开发者证书 |

打包给别人：

```sh
./package.sh        # 产出 安装包/轻预览-<版本>.dmg 和 安装包/轻预览-<版本>-mac.zip
```

- `.dmg` 里除了 App，还放了一份《第一次打开请看这里.txt》和一个指向「应用程序」的快捷方式，拖着装就行；
- `.zip` 适合微信/QQ/邮件发，体积更小；
- `安装包/README.md` 是这份说明的副本，跟安装包一起发出去；`SHA256.txt` 只对两个安装包算校验值，对方可以 `shasum -a 256` 核对。

对方第一次打开会被 Gatekeeper 拦一下（因为没有开发者证书，系统无法验证来源）。说明文件里写了三种过法：系统设置里「仍要打开」（macOS 15+）、Control 点按「打开」（macOS 11–14）、或者终端 `xattr -dr com.apple.quarantine`。一次之后就正常。想彻底免掉这一步，需要 Apple Developer 账号（99 美元/年）做公证（notarization）。

## 本机构建与安装

```sh
./build.sh          # 产出通用版 build/轻预览.app（arm64 + x86_64）
./install.sh        # 装到 ~/Applications 并打开（加 --system 则装到 /Applications）
```

装好后就在「访达 → 前往 → 个人 → 应用程序」里，Launchpad 和 Spotlight 也能搜到「轻预览」。
以后改完代码重新 `./build.sh && ./install.sh` 即可覆盖安装。

只需要系统的 Command Line Tools（`clang`），不需要 Xcode 工程，也不需要 sudo。
装好后可以把 `.app` 拖进程序坞；在 Finder 里对图片选「打开方式 → 轻预览」也行。

## 用法

| 操作 | 效果 |
| --- | --- |
| **←** / **→** | 上一张 / 下一张（到末尾会循环） |
| **触控板双指左右滑动** | 同上，一张一次，带滑动切换动画 |
| `Home` / `End` | 跳到第一张 / 最后一张 |
| 双击画面 | 在「适合窗口」和「实际大小」之间切换 |
| 双指捏合 | 缩放（放大后可双指滚动平移） |
| `⌘0` / `⌘1` | 适合窗口 / 实际大小 |
| `⌘=` / `⌘-` | 放大 / 缩小 |
| `⌘O` | 打开图片或整个文件夹 |
| 拖一张图 / 一个文件夹进窗口 | 打开它 |
| `⌘P` | 打印当前图片（系统打印面板，带预览） |
| 右上角胶囊开关 | 液态玻璃外观 ↔ 经典外观（默认液态玻璃，会记住） |
| 菜单「显示 → 液态玻璃外观」 | 同上，键盘也能切 |
| `⌘⌫` 或工具栏「废纸篓」 | 把当前图片移到废纸篓，然后自动显示下一张 |
| `⌘R` | 在 Finder 中显示当前文件 |
| `⌃⌘F` | 全屏 |

窗口标题显示文件名，副标题显示「第几张 / 共几张」，手动缩放后还会带上百分比。

「显示 → 反转滑动方向」可以调换滑动方向（记在 `~/.defaults` 里，下次仍然生效），觉得顺手方向不合习惯时勾一下即可。

## 行为细节

- **同目录序列**：打开某个文件时，扫描它所在文件夹（不递归），只收图片，用 Finder 一样的自然排序（`1, 2, 10` 而不是 `1, 10, 2`）。隐藏文件跳过。
- **格式**：交给 ImageIO 判断，PNG / JPEG / HEIC / TIFF / GIF / BMP / WebP / RAW 缩略图等系统能解的都能看；按 EXIF 方向自动摆正。
- **大图**：解码时把最长边限制在 12000 像素以内，几千张照片的文件夹翻起来也不会卡；已经看过的图有缓存，前后翻不重新解码，还会顺手预取相邻两张。
- **适合窗口**：小图不放大（100% 封顶），四周留 18pt 空白，和「预览」里图片的呼吸感一致。
- **滑动判定**：双指手势累计横向位移超过 55pt、且横向明显大于纵向才翻一张；一次手势只翻一张，松手才复位。系统「在页面之间轻扫」被识别成 swipe 事件时也能翻；纵向滑动、惯性滚动不会误触发。
- **放大时**：图片比窗口大时，双指滚动优先用于平移，不会误翻页。



## 打印

`⌘P` 或「文件 → 打印…」打开系统打印面板，和「预览」里打印图片是一套东西：左侧实时预览、打印机/份数/纸张/方向都在面板里选，右下角可以「存储为 PDF」。

排版规则：

- **尺寸按图片自身的 DPI** 算（没有 DPI 信息就按 72dpi），所以 300dpi 的扫描件打印出来就是它该有的物理大小，不是被拉满整页；
- 比纸张大就等比缩到能放下，比纸张小就按原尺寸居中，不会被放大糊掉；
- 四周留默认页边距，图片居中；
- 透明底先铺白纸再画图——打印机不认透明，避免出现黑块。

只打印当前这一张，不会把整个文件夹都送去打印。

![打印面板](docs/print.png)

实际输出的页面（1600×1200 的图，等比缩放到纸宽后居中）：

![打印结果](docs/print-page.png)

## 设为默认图片查看器

`tools/setdefault.m` 用 macOS 12 起的 `NSWorkspace` 接口改用户级默认打开方式，覆盖 jpg/jpeg/png/gif/heic/heif/tif/tiff/bmp/webp/avif/ico：

```sh
clang -fobjc-arc -framework Cocoa -framework UniformTypeIdentifiers -o build/tools/setdefault tools/setdefault.m
./build/tools/setdefault --show                                    # 看当前默认
./build/tools/setdefault --set ~/Applications/轻预览.app            # 改成轻预览
```

RAW / PSD / SVG 不动，留给各自的专业工具。想改回系统「预览」，把路径换成 `/System/Applications/Preview.app` 再跑一次 `--set`；只想改某一种格式，用访达选中一个该格式的文件 →「显示简介」→「打开方式」→ 选 App →「全部更改…」。

## 版本记录

- **2.0**：支持多帧动图播放。按 `⌘T` 可打开缩略图导航，`⌘I` 可查看图片信息，`⌘Z` 可撤销移到废纸篓。新增预览旋转、拖拽平移和拷贝图片，并改进了液态玻璃外观和图片缓存。底部缩略图栏在图片多时按可用宽度显示并支持横向滚动，当前缩略图保持居中；扩大相邻大图的缓存，切换照片时新图滑入并淡入、旧图滑出并淡出，顶部标题文字统一按基线对齐。
- **1.4**：加「移到废纸篓」（工具栏按钮 / ⌘⌫），删完自动接上下张；「轻预览」和版本号字号调大。
- **1.3**：工具栏改成图标+文字；加了打印按钮和右上角的胶囊外观开关；新增「液态玻璃」外观（真模糊 + 流动光斑 + 高光，默认开启、可一键切回经典外观并被记住）；标题区显示「轻预览 + 版本号 + 文件名」。
- **1.2**：加上打印（⌘P，系统打印面板 + 实时预览），按 DPI 取自然尺寸、超页等比缩小、透明底铺白。
- **1.1**：改成 Universal（Apple 芯片 + Intel 通用），最低系统降到 macOS 11；修掉“窗口位置记下来后，换过显示器再打开会变成满屏”的问题（超大/越界的窗口记录会自动折回居中）；加了 `package.sh` 分发打包和首次打开说明。
- **1.0**：左右键 / 双指滑动切换同目录图片，缩放、平移、拖放、菜单与默认打开方式。

## 构建与自测

```sh
./build.sh          # 编译 + 生成图标 + ad-hoc 签名
```

验证工具在 `tools/` 下（不算进 App）：

```sh
# 生成 6 张不同比例/透明底的测试图
clang -fobjc-arc -framework Cocoa -o build/tools/maketestimages tools/maketestimages.m
./build/tools/maketestimages samples

# 驱动真实窗口控制器，模拟按键/双指手势并截图（进程内抓自己的窗口，不需要屏幕录制权限）
clang -fobjc-arc -Isrc -framework Cocoa -framework QuartzCore -framework UniformTypeIdentifiers \
  -o build/lpshot tools/lpshot.m src/*.m
./build/lpshot samples build/shots
```

`lpshot` 会在 `build/shots/` 留下空状态、翻页、缩放、透明底、浅色外观和切换动画中间帧的截图，并在终端打印每一步的文件名、缩放比例与窗口标题。

## 代码结构

| 文件 | 作用 |
| --- | --- |
| `src/LPImageSet.m` | 目录扫描、排序、当前索引与前后跳转 |
| `src/LPImageLoader.m` | 后台解码（ImageIO）、内存缓存、相邻预取 |
| `src/LPZoom.m` | 适配/居中/夹取的纯计算，便于单独验证 |
| `src/LPImageCanvasView.m` | 图层渲染、缩放平移、键盘与触控板手势、拖放 |
| `src/LPViewerWindowController.m` | 窗口、工具栏、标题与副标题、菜单动作 |
| `src/LPAppDelegate.m` | 菜单栏、启动参数与 `open` 事件 |
| `tools/makeicon.m` | 画图标并生成 `.iconset` |
| `tools/lpshot.m` | 自动化截图/行为验证 |

> 注：本机 Command Line Tools 里的 Swift 编译器与 SDK 版本不匹配（`import AppKit` 会报 SDK unsupported），所以这个项目用 Objective-C + clang 写，构建更稳。

## 已知限制

- 动图播放最多载入 240 帧。
- 旋转只改变预览方向，不修改原文件；不提供裁剪或标注。
- 只认「同一个文件夹」，不做递归相册、不支持子目录树。
