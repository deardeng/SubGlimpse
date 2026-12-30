# Contributing to SubGlimpse

Small fixes with a reproducible example are welcome. Please use synthetic text and images in reports and tests. Don't attach real mirrored screens, private captions or identifying logs.

## Local checks

Install the [build prerequisites](README.md#build-and-run) and run:

```sh
./build.sh test
```

Run from a macOS desktop session. The tests use AppKit and generated frames, not a live capture, a phone or downloaded translation packs. The build targets the local CPU architecture and signs ad hoc. It never installs the app or downloads dependencies.

## Source map

- `Sources/main.swift` — system window picker, iPhone Mirroring validation, capture lifecycle and serial OCR queue.
- `Sources/Selection.swift` — preview and rectangle selection.
- `Sources/Caption.swift` and `Tesseract.h` — normalized geometry, frame comparison, OCR and noise filtering.
- `Sources/Bar.swift` and `Display.swift` — menu, recent lines, paging and scrolling.
- `Sources/Bilingual.swift` — optional translation using installed Apple language packs.
- `Resources/*.lproj` — keep English and Simplified Chinese strings in sync.
- `Scripts/Icon.swift` — draws the app icon. To refresh the README icon, run `swift Scripts/Icon.swift .build/SubGlimpse.iconset` and copy `icon_128x128@2x.png` from that folder to `Docs/Icon.png`.

## Manual checks for capture or translation changes

1. Launch the built app. Cancel the picker and try a different window; neither should start capture.
2. Select iPhone Mirroring and draw a box around visible subtitles. Check the preview, menu text, copying, and long-line scrolling.
3. Stop and reselect. Check that history and the previous crop image are gone. Check portrait and landscape selection restore separately.
4. Check translation with and without installed languages. A late translation must never replace a newer subtitle.
5. Quit and relaunch. The system picker must appear even if area reuse was enabled.

Please preserve the single-window restriction, local processing and explicit clipboard actions. Document user-visible changes in both READMEs.
