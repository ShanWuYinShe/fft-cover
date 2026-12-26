#!/bin/bash
# 运行端到端冒烟：复用用户已启动的 dev server，使用独立上游 agent-browser 会话。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
URL="${1:-http://localhost:5199/}"
AB="${AGENT_BROWSER_BIN:-agent-browser}"
SESSION="fft-e2e-$$-$(date +%s)"

cleanup() {
  "${AB}" --session "${SESSION}" close >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

"${AB}" --session "${SESSION}" open "${URL}"
"${AB}" --session "${SESSION}" wait --fn "!!document.querySelector('canvas')"
"${AB}" --session "${SESSION}" eval "localStorage.clear(); localStorage.setItem('fft-pointers-flags-v1', JSON.stringify({ seenTitle: true, tutorialSeen: true })); 'ok'"
"${AB}" --session "${SESSION}" reload
"${AB}" --session "${SESSION}" wait --fn "!!document.querySelector('canvas')"
"${AB}" --session "${SESSION}" eval "$(cat "${ROOT}/scripts/e2e-smoke.js")"
"${AB}" --session "${SESSION}" wait --fn "!!sessionStorage.getItem('__e2eSeg1')"
echo "--- segment 1 ---"
"${AB}" --session "${SESSION}" eval "sessionStorage.getItem('__e2eSeg1')"
echo "--- segment 2 ---"
"${AB}" --session "${SESSION}" eval "$(cat "${ROOT}/scripts/e2e-smoke-part2.js")"
