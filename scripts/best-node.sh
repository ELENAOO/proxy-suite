#!/usr/bin/env bash
# ==============================================================================
# Clash Verge Rev 当前网络环境「真速实测 & 最优节点推荐/自动切换」工具 (macOS / Linux)
# 用法:
#   ./scripts/best-node.sh                 # 实测排行榜并交互确认切换
#   ./scripts/best-node.sh --auto          # 实测后自动切换到当前网络最优节点
# ==============================================================================
set -euo pipefail

GROUP_NAME="${GROUP_NAME:-🚀 节点选择}"
AI_GROUP_NAME="${AI_GROUP_NAME:-🤖 AI 专用}"
BYTES="${BYTES:-10000000}"
MAX_SECONDS="${MAX_SECONDS:-6}"
AUTO_SWITCH=0
[[ "${1:-}" == "--auto" ]] && AUTO_SWITCH=1

# 自动发现 Clash Verge Rev Unix Socket 或本地外部控制端口
SOCK=""
for cand in "/tmp/verge/verge-mihomo.sock" "$HOME/.local/share/io.github.clash-verge-rev.clash-verge-rev/verge-mihomo.sock"; do
  if [[ -S "${cand}" ]]; then
    SOCK="${cand}"
    break
  fi
done

API_BASE="${MIHOMO_API:-http://127.0.0.1:9097}"
api_curl() {
  if [[ -n "${SOCK}" ]]; then
    curl -s --unix-socket "${SOCK}" "http://localhost$1" "${@:2}"
  else
    curl -s "${API_BASE}$1" "${@:2}"
  fi
}

command -v jq >/dev/null 2>&1 || { echo "[ERR] 需要安装 jq (macOS 可执行 brew install jq)"; exit 1; }
command -v curl >/dev/null 2>&1 || { echo "[ERR] 未找到 curl"; exit 1; }

MIXED_PORT="$(api_curl "/configs" | jq -r '."mixed-port" // 7897')"
PROXIES_JSON="$(api_curl "/proxies")"

if ! echo "${PROXIES_JSON}" | jq -e --arg g "${GROUP_NAME}" '.proxies[$g]' >/dev/null 2>&1; then
  GROUP_NAME="$(echo "${PROXIES_JSON}" | jq -r '.proxies | to_entries[] | select(.value.type=="Selector" and .key!="GLOBAL") | .key' | head -n 1)"
fi
[[ -n "${GROUP_NAME}" ]] || { echo "[ERR] 未检测到运行中的 Clash Verge Rev 或可用策略组"; exit 1; }

ORIGINAL_NODE="$(echo "${PROXIES_JSON}" | jq -r --arg g "${GROUP_NAME}" '.proxies[$g].now')"
NODES="$(echo "${PROXIES_JSON}" | jq -r --arg g "${GROUP_NAME}" '
  .proxies as $all |
  $all[$g].all[] |
  select(($all[.].type // "") as $t | ($t != "Direct" and $t != "Reject" and $t != "Selector" and $t != "URLTest" and $t != "Fallback" and $t != "LoadBalance" and $t != "Compatible" and $t != "Pass"))
')"

urlencode() { python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1], safe=''))" "$1"; }

SWITCHED_FINAL=0
cleanup() {
  if [[ "${SWITCHED_FINAL}" == "0" && -n "${ORIGINAL_NODE}" ]]; then
    local eg
    eg="$(urlencode "${GROUP_NAME}")"
    api_curl "/proxies/${eg}" -X PUT -H "Content-Type: application/json" -d "$(jq -nc --arg n "${ORIGINAL_NODE}" '{name:$n}')" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

echo ""
echo "================ 当前网络环境 · 节点真实速度体检 ================"
echo "检测策略组 : ${GROUP_NAME} (当前: ${ORIGINAL_NODE}) | 代理口: 127.0.0.1:${MIXED_PORT}"
echo ""

TMP_RES="$(mktemp)"
trap 'rm -f "${TMP_RES}"; cleanup' EXIT

ENC_GROUP="$(urlencode "${GROUP_NAME}")"
echo "[1/2] 正在检测延迟与真实下载速度 (单节点 $((BYTES/1000000))MB / 限时 ${MAX_SECONDS}s)..."
while IFS= read -r node; do
  [[ -z "${node}" ]] && continue
  enc_n="$(urlencode "${node}")"
  delay="$(api_curl "/proxies/${enc_n}/delay?timeout=4000&url=http://www.gstatic.com/generate_204" | jq -r '.delay // 0' 2>/dev/null || echo 0)"
  if [[ "${delay}" -le 0 ]]; then
    printf "  • %-26s 超时/不可用\n" "${node}"
    printf "0\t99999\t0.0\t%s\n" "${node}" >> "${TMP_RES}"
    continue
  fi
  api_curl "/proxies/${ENC_GROUP}" -X PUT -H "Content-Type: application/json" -d "$(jq -nc --arg n "${node}" '{name:$n}')" >/dev/null
  sleep 0.25
  bps="$(curl -x "http://127.0.0.1:${MIXED_PORT}" --max-time "${MAX_SECONDS}" -s -o /dev/null -w '%{speed_download}' "https://speed.cloudflare.com/__down?bytes=${BYTES}" 2>/dev/null || echo 0)"
  mbps="$(awk -v b="${bps}" 'BEGIN {printf "%.1f", b*8/1000000}')"
  printf "  • %-26s 实测下载: %6s Mbps | 延迟: %4s ms\n" "${node}" "${mbps}" "${delay}"
  printf "1\t%s\t%s\t%s\n" "${delay}" "${mbps}" "${node}" >> "${TMP_RES}"
done <<< "${NODES}"

echo ""
echo "=================== 当前网络最优节点排行榜 ==================="
SORTED="$(sort -t$'\t' -k1,1nr -k3,3nr -k2,2n "${TMP_RES}")"
RANK=1
BEST_NODE=""
BEST_MBPS="0"
BEST_DELAY="0"
while IFS=$'\t' read -r alive delay mbps name; do
  if [[ "${alive}" == "0" ]]; then
    printf "  #%d  %-26s  [超时不可用]\n" "${RANK}" "${name}"
  elif [[ "${RANK}" == "1" ]]; then
    BEST_NODE="${name}"; BEST_MBPS="${mbps}"; BEST_DELAY="${delay}"
    printf "  #%d  %-26s  %6s Mbps  |  延迟 %4s ms  << 当前网络最优\n" "${RANK}" "${name}" "${mbps}" "${delay}"
  else
    printf "  #%d  %-26s  %6s Mbps  |  延迟 %4s ms\n" "${RANK}" "${name}" "${mbps}" "${delay}"
  fi
  RANK=$((RANK + 1))
done <<< "${SORTED}"

[[ -n "${BEST_NODE}" ]] || { echo "[ERR] 当前网络无可用节点"; exit 1; }
echo ""
echo "★ 推荐节点: ${BEST_NODE}（实测 ${BEST_MBPS} Mbps / ${BEST_DELAY} ms）"

DO_SWITCH=0
if [[ "${AUTO_SWITCH}" == "1" ]]; then
  DO_SWITCH=1
else
  read -r -p "是否立即切换至 [${BEST_NODE}]？[Y/n，直接回车切换]: " ans
  if [[ -z "${ans}" || "${ans,,}" == "y" ]]; then
    DO_SWITCH=1
  fi
fi

if [[ "${DO_SWITCH}" == "1" ]]; then
  api_curl "/proxies/${ENC_GROUP}" -X PUT -H "Content-Type: application/json" -d "$(jq -nc --arg n "${BEST_NODE}" '{name:$n}')" >/dev/null
  if echo "${PROXIES_JSON}" | jq -e --arg g "${AI_GROUP_NAME}" --arg n "${BEST_NODE}" '.proxies[$g].all | index($n)' >/dev/null 2>&1; then
    ENC_AI="$(urlencode "${AI_GROUP_NAME}")"
    api_curl "/proxies/${ENC_AI}" -X PUT -H "Content-Type: application/json" -d "$(jq -nc --arg n "${BEST_NODE}" '{name:$n}')" >/dev/null
  fi
  SWITCHED_FINAL=1
  echo "[OK] 已将 [${GROUP_NAME}] 切换为当前网络最优节点: ${BEST_NODE}"
fi
