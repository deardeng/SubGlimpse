<p align="center"><img src="Docs/Icon.png" width="92" alt=""></p>
<h1 align="center">SubGlimpse</h1>
<p align="center"><strong>手机听播客，Mac 菜单栏看字幕。</strong></p>
<p align="center"><a href="README.md">English</a> · 简体中文</p>

![iPhone 镜像中播放英语播客，Mac 菜单栏滚动显示对应字幕](Docs/SubGlimpse.gif)

*播客片段来自《Daily Cup English》。菜单栏滚动效果由实录中识别清晰的字幕帧合成。 · [查看静态示意图](Docs/Preview.svg)*

听英语播客时，没听清就抬眼看一句，不用来回切窗口。SubGlimpse 直接识别「iPhone 镜像」里看得见的字幕，压在画面里的硬字幕也能读。不接管播放，不下载字幕，也不做语音转写。

- **本地识别**：支持英语和简体中文，不需要 API Key、浏览器插件或额外账号。
- **菜单栏显示**：四档宽度，长句可以平滑滚动或分段显示。
- **回看最近 12 句**：点击单句复制，也可以按播放顺序复制全部。
- **可选离线翻译**：使用 Mac 已安装的翻译语言包，在中英文之间互译。

## 构建与运行

需要 macOS 15.2 或更新版本、能正常使用的 [iPhone 镜像](https://support.apple.com/zh-cn/120421)、带 macOS 15.2 及以上 SDK 的 Xcode 或命令行工具，以及 Tesseract 5。在项目根目录运行：

```sh
brew install tesseract
./build.sh
open .build/SubGlimpse.app
```

中英文识别模型已随项目提供。**运行时仍需保留 Tesseract**，因为应用动态链接本机的库。如果不用 Homebrew，可将 `TESSERACT_PREFIX` 指向包含 `include/` 和 `lib/` 的安装目录。目前是本地签名的源码构建版，不是可直接分发的独立安装包。

想长期使用，退出 SubGlimpse 后把 `.build/SubGlimpse.app` 拖到「应用程序」。更新时先退出，重新构建并替换原来的副本。点菜单栏字幕，第一行就是当前运行的版本号。

## 第一次使用

1. 在 Mac 打开「iPhone 镜像」，通过镜像操作手机播放视频。打开字幕，等播放控件消失。
2. 启动 SubGlimpse，在系统窗口选择器中选「iPhone 镜像」。选错窗口会停止，不会改抓整个屏幕。
3. 在预览里框住一到两行字幕，横向留够长句的宽度，避开弹幕、进度条和其他文字。按回车开始。
4. 点击菜单栏字幕，可以检查选区、复制字幕或修改显示方式。手机切换到私人内容前，先点「停止识别」。

横竖屏分别记忆选区。勾选「下次自动使用此区域」，窗口比例相近时会跳过框选预览，但每次启动仍要手动选镜像窗口。需要调整时点「选择镜像窗口并重新框选…」。

想看译文，先在「系统设置 → 通用 → 语言与地区 → 翻译语言」下载英语和简体中文，再勾选「中英互译 · 离线」。只看原文不需要翻译包。

## 隐私与限制

ScreenCaptureKit 每秒最多提供 3 帧所选**窗口**的画面。预览时能看到整个窗口，只有框选区域会送给本机 Tesseract。SubGlimpse 不采集声音，不把截图或字幕写入文件。最近字幕仅保留在内存里，停止、重选或退出时清空。只有主动复制才写入剪贴板。显示偏好和选区位置保存在本机。

SubGlimpse 不访问视频平台，也不把字幕发给服务器。手机播放仍使用手机的网络，镜像也需要设备间通信。框内任何可见文字都可能被读到，包括通知。

- **选区内未读到字**：点菜单看预览，放大视频、缩小选区，尽量避开复杂背景。小字和花体字可能误识别。
- **画面未更新或黑屏**：检查镜像连接，保持视频可见。纯音频后台播放和不允许捕获的画面不支持。
- **找不到菜单栏字幕**：应用运行时重新打开 SubGlimpse，在鼠标旁的菜单里选「字幕显示 → 迷你」。迷你模式下没有字幕时显示「字幕」，点开可查看完整状态。

## 参与开发

`./build.sh test` 会构建应用、校验模型和签名，并测试 OCR 及中英文菜单。测试不需要连接手机。代码结构和手动验证步骤见[贡献指南](CONTRIBUTING.md)。

## 友情链接

欢迎 [LINUX DO](https://linux.do/) 的佬友们一起改进 SubGlimpse。遇到字幕识别不准的情况，可以在 [GitHub Issues](https://github.com/deardeng/SubGlimpse/issues) 留下字幕原文和菜单栏识别结果，方便大家一起排查。

## 许可

SubGlimpse 使用 [MIT 许可](LICENSE)。随附的 [Tesseract 模型](Resources/tessdata/LICENSE) 使用 Apache-2.0 许可。详见[第三方声明](THIRD_PARTY_NOTICES.md)。
