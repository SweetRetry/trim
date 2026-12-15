#!/bin/zsh
# Claude Code PostToolUse hook for Bash: after the agent pushes main, run release.sh and report back to the agent and the user.
set -uo pipefail
command=$(jq -r '.tool_input.command // empty')
[[ $command =~ '(^|[;&|][[:space:]]*)git( -C [^ ]+)? push' && $command != *--dry-run* ]] || exit 0
cd "${0:A:h}/.."
[[ $(git branch --show-current) == main ]] || exit 0

output=$(scripts/release.sh 2>&1)
if [[ $? -eq 0 ]]; then
  jq -n --arg out "$output" '{systemMessage: ("发布检查：" + ($out | split("\n") | last)), hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: ("scripts/release.sh:\n" + $out)}}'
else
  jq -n --arg out "$output" '{decision: "block", reason: ("推送成功，但 scripts/release.sh 失败:\n" + $out), systemMessage: "发布失败，详见对话"}'
fi
