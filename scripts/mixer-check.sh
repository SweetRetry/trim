#!/bin/zsh
set -uo pipefail
trim=/Applications/Trim.app/Contents/MacOS/Trim
here=${0:a:h}
tones=$(mktemp -d)
player=${1:-${__CFBundleIdentifier:?pass the bundle id of the app this terminal runs in}}
was=$(defaults read com.sweetretry.trim mixerEnabled 2>/dev/null || echo 0)
limiter=$(defaults read com.sweetretry.trim limiterEnabled 2>/dev/null || echo 0)
failed=0

restore() {
    $trim --do gain $player 1
    $trim --do mute $player off
    $trim --do preset 平直
    [[ $limiter == 1 ]] && $trim --do limiter on
    [[ $was == 1 ]] || $trim --do mixer off
}
trap restore EXIT

expect() {
    local line=$($trim --state | grep '^mixer')
    if [[ $line == *"$2"* ]]; then echo "ok   $1"; else echo "FAIL $1, want $2 in: $line"; failed=1; fi
}

python3 -I $here/tone.py $tones/sine.wav sine 440,0.05,14 || exit 2
python3 -I $here/tone.py $tones/mid.wav sine 1000,0.05,4 || exit 2
python3 -I $here/tone.py $tones/beep.wav square 440,0.02,1 || exit 2

$trim --do mixer on
$trim --do limiter off
$trim --do preset 平直
$trim --do gain $player 0.5
sleep 3

afplay $tones/sine.wav &
sleep 2.6; expect "应用音量 50% 时输出减半" "outputPeak=0.025"
$trim --do gain $player 0.25
sleep 2.4; expect "应用音量 25%" "outputPeak=0.012"
$trim --do gain $player 1
sleep 2.4; expect "应用音量回到 100%" "outputPeak=0.050"
$trim --do mute $player on
sleep 2.4; expect "应用静音后没有输出" "outputPeak=0.000"
$trim --do mute $player off
sleep 2.4; expect "取消静音回到原音量" "outputPeak=0.050"
wait

$trim --do band 5 6
afplay $tones/mid.wav &
sleep 2.8; expect "1 kHz 段加 6 dB 后输出翻倍" "outputPeak=0.100"
wait
$trim --do preset 平直

sleep 9; expect "空闲后回到待命" "io=waiting"
if pmset -g assertions | grep -q preventuseridlesleep; then echo "FAIL 空闲时仍阻止系统休眠"; failed=1; else echo "ok   空闲时不阻止系统休眠"; fi
afplay $tones/beep.wav
sleep 2.3; expect "从待命起播不丢开头，1 秒方波听到约 48000 帧" "heard=[4800"
expect "全程没有过载" "overloads=0"
exit $failed
