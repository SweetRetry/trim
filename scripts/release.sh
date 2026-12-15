#!/bin/zsh
# Usage: scripts/release.sh notes.md
set -euo pipefail
cd "${0:A:h}/.."

notes=${1:?需要一份发布说明文件}
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
tag="v$version"

fail() { echo "$1" >&2; exit 1 }
[[ -z $(git status --porcelain) ]] || fail "工作区有未提交的改动"
git fetch -q origin main --tags
[[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || fail "本地 main 与远端不一致，先推送"
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "$tag 已发布，先在 Info.plist 里升版本号"

scripts/build.sh
! grep -qa "$HOME" build/Trim.app/Contents/MacOS/Trim || fail "可执行文件里含有本机路径 $HOME"
codesign --verify --strict build/Trim.app

archive=build/Trim-$version.zip
rm -f "$archive"
ditto -c -k --keepParent build/Trim.app "$archive"

gh release create "$tag" "$archive" --target "$(git rev-parse HEAD)" --title "Trim $version" --notes-file "$notes"
git fetch -q origin --tags
