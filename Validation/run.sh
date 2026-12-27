#!/bin/bash
set -euo pipefail
app=.build/AmberKeeperValidation.app/Contents/MacOS/AmberKeeperValidation
run=$(mktemp -d .build/amberkeeper.XXXXXXXX)
umask 077
idA=
idB=
status=0
pids=()
cleanup() {
    if [[ -n "$idB" ]]; then
        "$app" profiles "$portA" "$portB" remove "$idA" "$idB" || status=1
    fi
    for pid in "${pids[@]}"; do
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    done
    rm -rf "$run"
    if ((status != 0)); then exit 1; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM
for profile in a b; do
    .build/amberkeeper-origin Validation/WebKit/Chat.html > "$run/$profile" &
    pids+=("$!")
done
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 1 -subj /CN=localhost \
    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -addext 'extendedKeyUsage=serverAuth' \
    -keyout "$run/key.pem" -out "$run/cert.pem" 2>"$run/openssl.log" || { cat "$run/openssl.log"; exit 1; }
/usr/bin/openssl x509 -in "$run/cert.pem" -outform der -out "$run/cert.der"
/usr/bin/python3 Validation/Origin/https.py Validation/WebKit/Chat.html "$run/cert.pem" "$run/key.pem" > "$run/tls" &
pids+=("$!")
for ((i=0; i<100; i++)); do
    if [[ -s "$run/a" && -s "$run/b" && -s "$run/tls" ]]; then break; fi
    sleep .05
done
[[ -s "$run/a" && -s "$run/b" && -s "$run/tls" ]] || { echo "Origins failed to start" >&2; exit 1; }
read -r portA < "$run/a"
read -r portB < "$run/b"
read -r tls < "$run/tls"
idA=$(uuidgen)
idB=$(uuidgen)
"$app" profiles "$portA" "$portB" seed "$idA" "$idB"
"$app" profiles "$portA" "$portB" resume "$idA" "$idB"
"$app" web "$portA" "$portB" "$tls" "$run/cert.der"
