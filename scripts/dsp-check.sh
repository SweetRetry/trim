#!/bin/zsh
set -euo pipefail
root=${0:a:h:h}
out=$(mktemp -d)/dsp_check
clang -O2 -Wall -I $root/Sources/AudioDSP/include $root/Sources/AudioDSP/mixer.c $root/scripts/dsp_check.c -framework CoreAudio -o $out
$out
