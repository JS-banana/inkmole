#!/bin/bash
# Only newly built Dev bundles enter the archives. Never copy the working .build tree.
set -euo pipefail
work=$(mktemp -d .build/package.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
app="Inkmole Dev.app"
binary="Contents/MacOS/InkmoleDev"
name=Inkmole-Dev-macOS-universal
mkdir "$work/payload" "$work/output"
for arch in arm64 x86_64; do
    make app-build MAC_ARCH="$arch" SWIFT_FLAGS=-O MAC_APP="$work/$arch/$app"
done
xcrun lipo -create "$work/arm64/$app/$binary" "$work/x86_64/$app/$binary" -output "$work/InkmoleDev"
mv "$work/arm64/$app" "$work/payload/"
mv "$work/InkmoleDev" "$work/payload/$app/$binary"
codesign --force --sign - "$work/payload/$app"
bash Tests/CheckBundles.sh --dev "$work/payload/$app"

cp LICENSE "$work/payload/"
ditto -c -k --norsrc --noextattr "$work/payload" "$work/output/$name.zip"
ln -s /Applications "$work/payload/Applications"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "Inkmole Dev" \
    -srcfolder "$work/payload" "$work/output/$name.dmg"
(cd "$work/output" && shasum -a 256 "$name.zip" "$name.dmg" > SHA256SUMS)
bash Tests/CheckDevPackage.sh "$work/output"

mkdir -p .build/Packages
mv "$work/output/$name.zip" "$work/output/$name.dmg" "$work/output/SHA256SUMS" .build/Packages/
echo "Verified Dev packages in .build/Packages/"
