#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# -gt 1 || ( $# -eq 1 && "${1:-}" != test ) ]]; then
    echo "Usage: ./build.sh [test]" >&2
    exit 2
fi
if [[ $(uname -s) != Darwin ]] || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Build on macOS with Xcode or the Xcode Command Line Tools." >&2
    exit 1
fi
if [[ -z ${TESSERACT_PREFIX:-} ]] && command -v brew >/dev/null; then
    TESSERACT_PREFIX="$(brew --prefix tesseract)"
fi
tess=${TESSERACT_PREFIX:-}
if [[ -z "$tess" || ! -f "$tess/include/tesseract/capi.h" || ! -f "$tess/lib/libtesseract.dylib" ]]; then
    echo "Install Tesseract 5 (brew install tesseract) or set TESSERACT_PREFIX." >&2
    exit 1
fi

plutil -lint Resources/Info.plist Resources/*.lproj/*.strings
(cd Resources/tessdata && shasum -a 256 -c SHA256SUMS)
min_os=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
swift_flags=(-target "$(uname -m)-apple-macos$min_os" -O)
ocr_flags=(-I "$tess/include" -L "$tess/lib" -ltesseract -import-objc-header Sources/Tesseract.h)

mkdir -p .build
stage=$(mktemp -d .build/stage.XXXXXX)
trap 'rm -r "$stage"' EXIT
app="$stage/SubGlimpse.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/*.lproj Resources/tessdata LICENSE THIRD_PARTY_NOTICES.md "$res/"
swift Scripts/Icon.swift "$stage/SubGlimpse.iconset"
iconutil -c icns "$stage/SubGlimpse.iconset" -o "$res/SubGlimpse.icns"
swiftc "${swift_flags[@]}" "${ocr_flags[@]}" Sources/*.swift -o "$app/Contents/MacOS/SubGlimpse"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

if [[ ${1:-} == test ]]; then
    swiftc "${swift_flags[@]}" "${ocr_flags[@]}" Sources/Caption.swift Tests/CaptionTests.swift -o "$stage/test-ocr"
    "$stage/test-ocr" "$res/tessdata"

    # Give the display tests real localized bundle resources, not a running capture session.
    tests="$stage/DisplayTests.bundle/Contents"
    mkdir -p "$tests/MacOS" "$tests/Resources"
    cp -R "$res"/*.lproj "$tests/Resources/"
    cp "$app/Contents/Info.plist" "$tests/"
    plutil -replace CFBundleExecutable -string DisplayTests "$tests/Info.plist"
    plutil -replace CFBundleIdentifier -string local.subglimpse.tests "$tests/Info.plist"
    swiftc "${swift_flags[@]}" Sources/{Bar,Bilingual,Display,Strings}.swift Tests/DisplayTests.swift -o "$tests/MacOS/DisplayTests"
    for language in en zh-Hans; do
        "$tests/MacOS/DisplayTests" "$language" -AppleLanguages "($language)"
    done
fi

if [[ -e .build/SubGlimpse.app ]]; then mv .build/SubGlimpse.app "$stage/previous.app"; fi
mv "$app" .build/SubGlimpse.app
echo "Built .build/SubGlimpse.app"
