#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Keep test images distinct. A missing identity must never downgrade a release.
mode=${1:-dev}
case "$mode" in
    release) ./notarize.sh check ;;
    local)
        : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to your persistent code signing identity}"
        ;;
    dev) ;;
    *) echo "Usage: ./build.sh [dev|local|release]" >&2; exit 2 ;;
esac
if [[ "$mode" != dev && "$SIGN_IDENTITY" == - ]]; then
    echo "A persistent identity is required" >&2
    exit 2
fi

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
if [[ "$mode" == release ]]; then
    name="$(plutil -extract assetPrefix raw ZenApp.json)-$version"
else
    name="SwitchZen-$version-$mode"
fi
mkdir -p dist
stage=$(mktemp -d "${TMPDIR:-/tmp}/switchzen.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/image/SwitchZen.app"
mkdir -p "$app/Contents/MacOS"
for arch in arm64 x86_64; do
    swift build -c release --arch "$arch"
    # Some toolchains share the products directory across architectures.
    bin=$(swift build -c release --arch "$arch" --show-bin-path)
    cp "$bin/SwitchZen" "$stage/SwitchZen-$arch"
done
exe="$app/Contents/MacOS/SwitchZen"
lipo -create "$stage/SwitchZen-arm64" "$stage/SwitchZen-x86_64" -output "$exe"
archs=$(lipo -archs "$exe")
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
for arch in arm64 x86_64; do
    if [[ " $archs " != *" $arch "* ]]; then
        echo "Missing $arch slice in SwitchZen (found: $archs)" >&2
        exit 1
    fi
    target=$(xcrun vtool -arch "$arch" -show-build "$exe" | awk '$1 == "minos" {print $2}')
    [[ "$target" == "$minimum" ]] || { echo "Wrong $arch minimum OS: $target" >&2; exit 1; }
done
strip -S "$exe"
icons="$stage/AppIcon.iconset"
mkdir -p "$icons" "$app/Contents/Resources"
for side in 16 32 128 256 512; do
    sips -z "$side" "$side" Resources/AppIcon.png --out "$icons/icon_${side}x${side}.png" >/dev/null
    sips -z "$((side*2))" "$((side*2))" Resources/AppIcon.png --out "$icons/icon_${side}x${side}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarTemplate*.png "$app/Contents/Resources/"
cp -R Resources/en.lproj "$app/Contents/Resources/"
sparkle=$(find .build/artifacts -type d -name Sparkle.xcframework -print -quit)
test -n "$sparkle"
mkdir -p "$app/Contents/Frameworks"
ditto "$sparkle/macos-arm64_x86_64/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp "$(dirname "$sparkle")/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
# Copy only the text. A hidden checkout flag becomes FinderInfo on HFS+ images.
cat .build/checkouts/zen-kit/LICENSE > "$app/Contents/Resources/ZenKit-LICENSE.txt"
chmod 0644 "$app/Contents/Resources/ZenKit-LICENSE.txt"
install -m 0644 LICENSE "$app/Contents/Resources/LICENSE.txt"
install -m 0644 NOTICE "$app/Contents/Resources/NOTICE.txt"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
xattr -cr "$app"

case "$mode" in
    dev) codesign --force --sign - "$app" ;;
    local) codesign --force --options runtime --timestamp=none --sign "$SIGN_IDENTITY" "$app" ;;
    release) ./notarize.sh sign-app "$app" ;;
esac
codesign --verify --deep --all-architectures --strict "$app"
codesign -dr - "$app"
if [[ "$mode" == local ]]; then
    requirement=$(codesign -dr - "$app" 2>&1 | sed -n 's/^designated => //p')
    if [[ -z "$requirement" || "$requirement" == *cdhash* ]]; then
        echo "Signature has no stable designated requirement" >&2
        exit 1
    fi
fi

ln -s /Applications "$stage/image/Applications"
image="$stage/$name.dmg"
hdiutil create -quiet -format UDZO -fs HFS+ -volname SwitchZen -srcfolder "$stage/image" "$image"
if [[ "$mode" == release ]]; then
    ./notarize.sh submit "$image"
fi
hdiutil verify -quiet "$image"
# Publish only the verified app and image. Avoid overwriting another signing mode's bundle.
out="dist/$mode"
mkdir -p "$out"
if [[ -e "$out/SwitchZen.app" ]]; then mv "$out/SwitchZen.app" "$stage/previous.app"; fi
mv "$app" "$out/SwitchZen.app"
mv "$image" "$out/"
(cd "$out" && LC_ALL=C shasum -a 256 "$name.dmg" > "$name.dmg.sha256")
echo "$out/$name.dmg"
