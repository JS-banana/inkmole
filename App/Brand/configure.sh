#!/bin/bash
set -euo pipefail
contents="$1/Contents"
channel=$2
case "$channel" in
    Dev)     id=com.amberkeeper.macos.dev;     label=开发版 ;;
    Preview) id=com.amberkeeper.macos.preview; label=预览版 ;;
    Tests)   id=com.amberkeeper.macos.tests;   label=测试版 ;;
    Verify)  id=com.amberkeeper.validation;    label=验证版 ;;
    *) exit 1 ;;
esac
plist=App/Info.plist
if [[ "$channel" == Verify ]]; then plist=Validation/WebKit/Info.plist; fi
mkdir -p "$contents/MacOS" "$contents/Resources"
cp "$plist" "$contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$id" "$contents/Info.plist"
plutil -replace CFBundleExecutable -string "Inkmole$channel" "$contents/Info.plist"
for key in CFBundleName CFBundleDisplayName; do
    plutil -replace "$key" -string "Inkmole $channel" "$contents/Info.plist"
done
cp .build/Brand/Inkmole.icns "$contents/Resources/"
for locale in en zh-Hans zh-Hant; do
    folder="$contents/Resources/$locale.lproj"
    mkdir -p "$folder"
    name="Inkmole $channel"
    strings=en
    if [[ "$locale" == zh-* ]]; then
        name="小矿灯$label"
        strings=zh-Hans
    fi
    printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$name" "$name" > "$folder/InfoPlist.strings"
    cp "App/Brand/$strings.lproj/Brand.strings" "$folder/"
    plutil -lint -s "$folder/"*.strings
done
