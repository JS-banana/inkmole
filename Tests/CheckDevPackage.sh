#!/bin/bash
# Verify either a local build or a downloaded artifact without opening the app.
set -euo pipefail
directory=${1:-.build/Packages}
name=Inkmole-Dev-macOS-universal
(cd "$directory" && shasum -a 256 "$name.zip" "$name.dmg" | cmp - SHA256SUMS)
work=$(mktemp -d "${TMPDIR:-/tmp}/inkmole.XXXXXXXX")
mounted=false
cleanup() {
    if [[ "$mounted" == true ]]; then
        hdiutil detach -quiet "$work/mount" || exit 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
ditto -x -k "$directory/$name.zip" "$work/zip"
hdiutil verify -quiet "$directory/$name.dmg"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$work/mount" "$directory/$name.dmg"
mounted=true
[[ $(readlink "$work/mount/Applications") == /Applications ]]
for root in "$work/zip" "$work/mount"; do
    app="$root/Inkmole Dev.app"
    cmp LICENSE "$root/LICENSE"
    codesign --verify --strict --all-architectures "$app"
    [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == com.amberkeeper.macos.dev ]]
    [[ -x "$app/Contents/MacOS/InkmoleDev" ]]
    for arch in arm64 x86_64; do
        xcrun lipo "$app/Contents/MacOS/InkmoleDev" -verify_arch "$arch"
    done
done
diff -r "$work/zip/Inkmole Dev.app" "$work/mount/Inkmole Dev.app"
echo "PASS ZIP and DMG: checksums, license, signatures, Dev identity, arm64 + x86_64, identical contents"
