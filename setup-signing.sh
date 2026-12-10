#!/bin/bash
# One-time setup: creates a self-signed code signing certificate in the login keychain.
# build.sh signs with it, so macOS keeps TypeVoice's permissions across rebuilds.
# The key has no "always allow" entry: every signing asks for your login keychain password,
# so other programs can't quietly sign themselves as TypeVoice.
set -euo pipefail
NAME="TypeVoice Local Signing"

if security find-certificate -c "$NAME" >/dev/null 2>&1; then
    echo "Already set up: $NAME"
    exit 0
fi

# macOS's own LibreSSL: Homebrew's OpenSSL 3+ writes PKCS12 files that `security import` rejects.
OPENSSL=/usr/bin/openssl
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$NAME" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -addext "basicConstraints=critical,CA:false" \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
PASS=$("$OPENSSL" rand -hex 16)  # throwaway password, only for the import below
"$OPENSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout "pass:$PASS"
security import "$TMP/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS"

echo "Created: $NAME. Rebuild with ./build.sh. When macOS asks for the keychain password, click Allow (not Always Allow)."
