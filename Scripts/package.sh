#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-universal}"
case "$mode" in native|universal) ;; *) exit 2 ;; esac
version="${VERSION:-0.1.0}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
dir=".build/$mode"
mkdir -p "$dir"
app="$dir/Fluent Cursor.app"
exe="$app/Contents/MacOS/fluent-cursor"
info="$app/Contents/Info.plist"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 644 Resources/FluentCursor.icns LICENSE "$app/Contents/Resources/"
if [ "$mode" = universal ]; then
    for arch in arm64 x86_64; do
        swiftc -O -target "$arch-apple-macosx14.0" Sources/FluentCursor/*.swift -o "$dir/$arch"
    done
    lipo -create "$dir/arm64" "$dir/x86_64" -output "$exe"
    for arch in arm64 x86_64; do lipo -archs "$exe" | grep -qw "$arch"; done
    minimum=14.0
else
    install -m 755 .build/fluent-cursor "$exe"
    minimum=$(vtool -show-build "$exe" | awk '/minos/ {print $2;exit}')
fi
plutil -create xml1 "$info"
plutil -insert CFBundleIdentifier -string local.fluent-cursor "$info"
plutil -insert CFBundleExecutable -string fluent-cursor "$info"
plutil -insert CFBundleName -string "Fluent Cursor" "$info"
plutil -insert CFBundlePackageType -string APPL "$info"
plutil -insert CFBundleShortVersionString -string "$version" "$info"
plutil -insert CFBundleIconFile -string FluentCursor.icns "$info"
plutil -insert CFBundleVersion -string "$version" "$info"
plutil -insert LSMinimumSystemVersion -string "$minimum" "$info"
plutil -insert LSUIElement -bool true "$info"
plutil -insert NSHighResolutionCapable -bool true "$info"
plutil -lint "$info"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [ "$mode" = universal ]; then
    zip="Fluent-Cursor-$version-macOS-universal.zip"
    ditto -c -k --norsrc --keepParent "$app" "$dir/$zip"
    (cd "$dir" && shasum -a 256 "$zip" > SHA256SUMS)
fi
