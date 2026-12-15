#!/bin/zsh
# Usage: scripts/build.sh [--install]
set -euo pipefail
cd "${0:A:h}/.."

identity="Trim Local Signing"
keychain="$HOME/Library/Keychains/trim-signing.keychain-db"
secret="$HOME/.config/trim/signing-password"

if [[ ! -f "$keychain" ]]; then
  work=$(mktemp -d)
  mkdir -p "${secret:h}"
  (umask 077; openssl rand -hex 24 > "$secret")
  cat > "$work/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $identity
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$work/cert.cnf" -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
  openssl pkcs12 -export -legacy -inkey "$work/key.pem" -in "$work/cert.pem" -name "$identity" -out "$work/identity.p12" -passout "pass:$(<$secret)"
  security create-keychain -p "$(<$secret)" "$keychain"
  security set-keychain-settings "$keychain"
  security unlock-keychain -p "$(<$secret)" "$keychain"
  security import "$work/identity.p12" -k "$keychain" -P "$(<$secret)" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$(<$secret)" "$keychain" >/dev/null
  rm -rf "$work"
fi

git config core.hooksPath .githooks

if grep -rnE '\.font\(\.' Sources/Trim | grep -v '\.font(\.trim'; then
  echo "界面字体只用 Controls.swift 里的 Font.trim* 字级" >&2
  exit 1
fi

swift build -c release
app=build/Trim.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/Trim "$app/Contents/MacOS/Trim"
strip -S -x "$app/Contents/MacOS/Trim"
mkdir -p "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
security unlock-keychain -p "$(<$secret)" "$keychain"
codesign --force --sign "$identity" --keychain "$keychain" "$app"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Trim || true
  rm -rf /Applications/Trim.app
  cp -R "$app" /Applications/Trim.app
  open /Applications/Trim.app
fi
