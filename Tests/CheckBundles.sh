#!/bin/bash
# Inspect built resources without launching a development session.
set -euo pipefail
original=docs/images/identity/mole/paper.png
[[ $(shasum -a 256 "$original" | cut -d ' ' -f1) == e22f8889e048df389e9fd1a184b9562d2f4244394cebef1de09306ee4f2b4656 ]]
check() {
    local folder=$1 channel=$2 identifier=$3 locale key file
    local plist="$folder/Contents/Info.plist" base="$folder/Contents/Resources"
    codesign --verify --strict "$folder"
    [[ $(plutil -extract CFBundleIdentifier raw "$plist") == "$identifier" ]]
    [[ $(plutil -extract CFBundleExecutable raw "$plist") == "Inkmole$channel" ]]
    [[ $(plutil -extract CFBundleIconFile raw "$plist") == Inkmole.icns ]]
    cmp .build/Brand/Inkmole.icns "$base/Inkmole.icns"
    for file in chatgpt.svg claude.png deepseek.png; do
        cmp "docs/workspace/assets/$file" "$base/$file"
    done
    case "$channel" in
        Dev|Verify) [[ ! -e "$base/Bookshop.html" && ! -e "$base/bookshop.png" ]] ;;
        Preview|Tests)
            cmp Preview/Bookshop.html "$base/Bookshop.html"
            cmp docs/workspace/sample/bookshop.png "$base/bookshop.png"
            ;;
    esac
    for locale in en zh-Hans zh-Hant; do
        cmp "App/Brand/$locale.lproj/Brand.strings" "$base/$locale.lproj/Brand.strings"
        for key in CFBundleName CFBundleDisplayName; do
            [[ $(plutil -extract "$key" raw "$plist") == "Inkmole $channel" ]]
            [[ $(plutil -extract "$key" raw "$base/$locale.lproj/InfoPlist.strings") == "Inkmole $channel" ]]
        done
        echo "PASS Inkmole $channel ($identifier) $locale"
    done
}
if [[ $# == 2 && $1 == --dev ]]; then
    check "$2" Dev com.amberkeeper.macos.dev
    exit 0
fi
check "$1" Dev com.amberkeeper.macos.dev
check "$2" Preview com.amberkeeper.macos.preview
check "$3" Tests com.amberkeeper.macos.tests
check "$4" Verify com.amberkeeper.validation
