#!/bin/bash
# Render each size from the approved, unmodified original. No compositing or cropping.
set -euo pipefail
source_png=$1
destination=$2
directory=$(dirname "$destination")
mkdir -p "$directory"
temporary=$(mktemp -d "$directory/icons.XXXXXXXX")
trap 'rm -rf "$temporary"' EXIT
set_dir="$temporary/Inkmole.iconset"
mkdir "$set_dir"
for points in 16 32 128 256 512; do
    for scale in 1 2; do
        pixels=$((points * scale))
        suffix=
        if ((scale == 2)); then suffix=@2x; fi
        sips -z "$pixels" "$pixels" "$source_png" \
            --out "$set_dir/icon_${points}x${points}$suffix.png" >/dev/null
    done
done
iconutil -c icns "$set_dir" -o "$temporary/Inkmole.icns"
mv "$temporary/Inkmole.icns" "$destination"
