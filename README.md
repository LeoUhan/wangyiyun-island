# 网易云音乐灵动歌词岛

在 Mac 上听网易云音乐时，桌面歌词容易被窗口挡住，也会占用屏幕空间。这个小工具把正在播放的歌词放进一个可拖动的悬浮岛：工作时看一行歌词，想看歌曲信息时切到豪华版。

### 简洁版

适合写文档、开会记笔记、看网页等需要把注意力留在当前窗口的场景。它只占屏幕顶部一小条空间，显示正在唱的这一句；看一眼就能继续工作。

![简洁版歌词岛](screenshots/island.jpg)

### 豪华版

适合专心听歌、跟唱，或想顺手切歌的时候。左侧显示专辑封面、歌名、歌手、播放进度和控制按钮，右侧同时显示上一句、当前句和下一句歌词。当前句会突出显示，便于跟上歌曲。

![豪华版歌词岛](screenshots/deluxe.jpg)

## 日常使用

歌词岛悬浮在其他窗口上方，并能在不同桌面空间显示。工作时选简洁版，休息或专心听歌时切到豪华版；按住顶部拖动到顺手的位置，重新打开后会记住这个位置。两种布局都支持五种动态背景。

程序直接读取这台 Mac 上网易云音乐发布的“正在播放”信息，跟随歌曲、暂停状态和播放进度更新。歌词会自动向 LRCLIB 和网易云音乐查询，不需要复制粘贴。背景提供夜幕、极光、深海、日落、霓虹五种动态效果，可在界面中切换。

## 运行

需要 macOS、网易云音乐客户端、网络连接，以及 Xcode Command Line Tools（`swiftc`）。本项目在 macOS 15.6.1 上开发和验证。

```bash
git clone https://github.com/LeoUhan/wangyiyun-island.git
cd wangyiyun-island
./run.sh
```

运行后，歌词岛会出现在屏幕顶部。点击双层方框图标切换简洁版与豪华版，点击调色盘切换背景。按住歌词岛顶部的文字或空白处拖动。菜单栏的 ♫ 可显示、隐藏或退出程序。

`run.sh` 会在当前目录编译可执行文件并启动。开发时也可以单独编译：

```bash
swiftc -parse-as-library -o LyricsIsland main.swift -framework SwiftUI -framework AppKit
./LyricsIsland
```

## 工作方式

- `nowplaying.jxa` 通过 macOS 自带的 `osascript` 读取系统正在播放的歌曲、歌手、时长、状态和进度。网易云在部分歌曲上只更新采样时间，所以程序会根据时间戳补算实时进度。
- `main.swift` 根据歌曲信息查询 LRCLIB 的同步歌词，并结合网易云本地播放列表中的歌曲 ID 查询网易云歌词。专辑封面也从播放列表中的歌曲信息取得。
- SwiftUI 绘制简洁版、豪华版和动态背景；悬浮窗口由 AppKit 管理。

## 已知限制

- 仅针对 macOS 版网易云音乐开发。播放信息读取依赖 macOS 的私有 MediaRemote 框架；系统更新后可能需要适配。
- 歌词和封面取决于在线词库及网易云本地播放列表。曲目缺少同步歌词或信息匹配失败时，可能只显示歌曲信息。
- 播放控制也调用 MediaRemote，控制的是系统当前的播放来源；同时播放多个媒体应用时，行为可能受系统当前媒体焦点影响。
- 这是从源码运行的个人项目，尚未制作签名安装包。

## 文件

- `main.swift`：窗口、播放状态、歌词查询、界面与背景效果
- `nowplaying.jxa`：读取系统播放信息
- `run.sh`：编译并运行
- `screenshots/`：实际运行截图

`nowplaying.jxa` 的读取方式改编自 [mac-now-playing](https://github.com/kernoeb/mac-now-playing)，遵循其 MIT 许可，见 `THIRD_PARTY_LICENSE.txt`。
