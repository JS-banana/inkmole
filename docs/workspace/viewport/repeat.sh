#!/bin/sh
# Isolated, nonpersistent WebKit sizing fixture. Run with sh from the repo root.
set -eu
cd "$(dirname "$0")"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/inkmole-viewport.XXXXXXXX")"
trap 'rm -r "$scratch"' EXIT
export TMPDIR="$scratch"
xcrun swiftc -swift-version 6 -target "$(uname -m)-apple-macosx15.4" \
    -parse-as-library -default-isolation MainActor -warnings-as-errors \
    -module-cache-path "$scratch/modules" Viewport.swift -o "$scratch/viewport"
"$scratch/viewport"
