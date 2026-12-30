<p align="center"><img src="Docs/Icon.png" width="92" alt=""></p>
<h1 align="center">SubGlimpse</h1>
<p align="center"><strong>Listen on your iPhone. Read subtitles in your Mac menu bar.</strong></p>
<p align="center">English · <a href="README.zh-CN.md">简体中文</a></p>

![Podcast subtitles from iPhone Mirroring scroll across the Mac menu bar](Docs/SubGlimpse.gif)

*Clip from Daily Cup English. Menu bar scrolling recreated from selected OCR frames. · [Static preview](Docs/Preview.svg)*

Missed a word in a podcast? Glance up instead of switching apps. SubGlimpse reads the subtitles already visible in **iPhone Mirroring**. It works with burned-in captions, too. It doesn't play the video, fetch a transcript, or transcribe audio.

- **Local OCR** for English and Simplified Chinese. No API key, browser extension or account for SubGlimpse.
- **One line in the menu bar.** Scroll long sentences or page through them. Choose from four widths.
- **Review the last 12 lines.** Click a line to copy it, or copy the session history in playback order.
- **Optional offline translation** between English and Simplified Chinese using installed Apple language packs.

## Build and run

You'll need macOS 15.2 or later, working [iPhone Mirroring](https://support.apple.com/en-us/120421), Xcode or the Command Line Tools with a macOS 15.2+ SDK, and Tesseract 5. From the project root:

```sh
brew install tesseract
./build.sh
open .build/SubGlimpse.app
```

The English and Chinese OCR models are included. **Keep Tesseract installed:** the locally signed app links to its dynamic library. If you use another installation, set `TESSERACT_PREFIX` to its prefix containing `include/` and `lib/`. This is a source build, not a standalone notarized download.

To keep the app, quit SubGlimpse and copy `.build/SubGlimpse.app` to Applications. To update, rebuild and replace that copy while SubGlimpse is closed. Click the menu bar subtitle to see the running version.

## Read your first subtitle

1. Open **iPhone Mirroring** on your Mac. Play a video on your iPhone through the mirrored window, turn on captions, and wait for the playback controls to fade.
2. Launch SubGlimpse. Choose **iPhone Mirroring** in the macOS window picker. SubGlimpse rejects other windows and never falls back to the whole screen.
3. Drag a rectangle around one or two subtitle lines. Leave room for longer lines but avoid the progress bar and overlays. Press **Return**.
4. Click the menu bar text to inspect the crop, copy a line, or change the display. Choose **Stop Recognition** before opening private content on the phone.

SubGlimpse remembers the area separately for portrait and landscape. **Reuse this area automatically** skips the preview for a similar aspect ratio, not the system picker. To adjust the crop, choose **Reselect Window and Area…**.

For translation, first install English and Simplified Chinese in **System Settings → General → Language & Region → Translation Languages**. Then select **English ↔ Chinese · Offline**. These packs are not required for OCR.

## Privacy and limits

ScreenCaptureKit supplies frames of the selected **window** at up to 3 fps. The preview shows that window; only the cropped pixels go to Tesseract. SubGlimpse captures no audio and does not save screenshots or transcripts to disk. History lives in memory until you stop, reselect or quit. Copying is explicit. Display preferences and crop geometry are stored locally.

SubGlimpse does not contact video services or send subtitles to a server. Playback on the phone and Apple's mirroring connection still use their own connections. Anything visible inside the crop can be read, including notifications.

- **No text?** Check the crop in the menu. Enlarge the video or remove busy backgrounds and overlays. Small or stylized text can be misread.
- **No picture?** Check the mirroring connection and keep the video visible. Audio-only playback and capture-restricted video are not supported.
- **No menu item?** Reopen the running app to access the menu at the pointer. Choose **Subtitle Display → Mini**. In Mini mode, click **CC** to see the full status when no subtitles are visible.

## Development

Run `./build.sh test` to build, verify the models and signature, and run the OCR and menu tests. No phone is needed for tests. See [Contributing](CONTRIBUTING.md) for the source map and manual checks.

## Community

We welcome feedback and contributions from [LINUX DO](https://linux.do/) and beyond. If SubGlimpse misreads a subtitle, [open an issue](https://github.com/deardeng/SubGlimpse/issues) with the expected text and what appeared in the menu bar.

## License

[MIT](LICENSE) for SubGlimpse. The bundled [Tesseract models](Resources/tessdata/LICENSE) are Apache-2.0. See [third-party notices](THIRD_PARTY_NOTICES.md).
