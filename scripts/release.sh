#!/bin/zsh
# Usage: scripts/release.sh
# Publishes Resources/Info.plist's version with docs/releases/<version>.md as notes, or does nothing when that version is already tagged.
set -euo pipefail
cd "${0:A:h}/.."

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
tag="v$version"
notes=docs/releases/$version.md
keychain="$HOME/Library/Keychains/trim-signing.keychain-db"
fingerprint=DCE761C3770BB3D0CB1B0745C881D9F3540A20F92E84361BFCF568C669FE580A

fail() { echo "$1" >&2; exit 1 }
git fetch -q origin main --tags
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  echo "$tag 已发布，跳过"
  exit 0
fi
[[ -f $notes ]] || fail "缺少发布说明 $notes"
[[ -z $(git status --porcelain) ]] || fail "工作区有未提交的改动"
[[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || fail "本地 main 与远端不一致，先推送"

scripts/build.sh
[[ $(security find-certificate -c "Trim Local Signing" -Z "$keychain" | awk '/SHA-256/ {print $3}') == $fingerprint ]] ||
  fail "签名证书不是 Trim 的发布身份，用它发布会让用户已给的系统授权失效"
! grep -qa "$HOME" build/Trim.app/Contents/MacOS/Trim || fail "可执行文件里含有本机路径 $HOME"
codesign --verify --strict build/Trim.app

archive=build/Trim-$version.zip
rm -f "$archive"
ditto -c -k --keepParent build/Trim.app "$archive"

gh release create "$tag" "$archive" --target "$(git rev-parse HEAD)" --title "Trim $version" --notes-file "$notes"
git fetch -q origin --tags
