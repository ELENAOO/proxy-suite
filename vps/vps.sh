#!/usr/bin/env bash
# ==============================================================================
# VPS 极简节点管理脚本 v2.11.3 (快捷命令: sb)
# 官方 SagerNet/sing-box 单核：VLESS-Reality + Hysteria2(自适应BBR + 家宽极速Brutal同端口双模式) + TUIC v5 + AnyTLS(填充抗特征) + 可选 Cloudflare CDN 复活兜底
# 内置：国旗Emoji节点与运营商订阅自动命名 + 极简无套娃分组 + Clash单次刷新整合策略(磁盘缓存容错防503) + Cloudflare域名真TLS证书与沙盒化自适应HTTPS订阅 + 巡检自愈与告警推送 + 一键脱敏排错诊断 + 实时月流量进度条与手动校准 + 防BT封号与双层内网隔离 + 一键智能调优 + 一键安全加固 + 零缓存一键自更新
# 适用系统：Debian 11/12 / Ubuntu 20.04/22.04/24.04 (amd64 / arm64)
# ==============================================================================
set -euo pipefail

SCRIPT_VERSION="v2.11.3"
REPO_SLUG="ELENAOO/proxy-suite"
REPO_RAW_URL="https://raw.githubusercontent.com/${REPO_SLUG}/main/vps/vps.sh"

BASE_DIR="/etc/vps-proxy"
BIN_PATH="/usr/local/bin/sing-box"
CLI_PATH="/usr/local/bin/sb"
LEGACY_CLI_PATH="/usr/local/bin/vps"
SERVICE_NAME="vps-sing-box"
SUB_SERVICE_NAME="vps-sub"
SERVICE_PATH="/etc/systemd/system/${SERVICE_NAME}.service"
SUB_SERVICE_PATH="/etc/systemd/system/${SUB_SERVICE_NAME}.service"
SYSCTL_PATH="/etc/sysctl.d/99-vps-bbr.conf"
ENV_FILE="${BASE_DIR}/env"
CONFIG_FILE="${BASE_DIR}/config.json"
CLASH_FILE="${BASE_DIR}/clash.yaml"
LINKS_FILE="${BASE_DIR}/links.txt"
SUB_FILE="${BASE_DIR}/sub.txt"
SUB_PY="${BASE_DIR}/sub_server.py"
CERT_FILE="${BASE_DIR}/cert.pem"
KEY_FILE="${BASE_DIR}/key.pem"
TLS_CERT_FILE="${BASE_DIR}/fullchain.pem"
TLS_KEY_FILE="${BASE_DIR}/privkey.pem"
CDN_CERT_FILE="${BASE_DIR}/cdn-fullchain.pem"
CDN_KEY_FILE="${BASE_DIR}/cdn-privkey.pem"
CERT_STATE_FILE="${BASE_DIR}/cert_watchdog.state"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info() { echo -e "${GREEN}[INFO]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
err()  { echo -e "${RED}[ERR]${NC} $*" >&2; }

require_root() { [[ "${EUID}" -eq 0 ]] || { err "请先执行 sudo -i 切换到 root 后再运行"; exit 1; }; }

detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64)  echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *) err "不支持的架构: $(uname -m)"; exit 1 ;;
  esac
}

urlencode() { printf '%s' "$1" | jq -sRr @uri; }

country_to_flag() {
  local cc="${1:-SG}"
  python3 - "${cc}" <<'PYF' 2>/dev/null || printf '🌐'
import sys
cc = (sys.argv[1] or "").strip().upper()
if len(cc) == 2 and cc.isalpha():
    print("".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in cc))
else:
    print("🌐")
PYF
}

detect_provider_name() {
  local org
  org="$(curl -4 -fsSL --max-time 5 https://ipinfo.io/org 2>/dev/null | tr -d '\r\n' || true)"
  case "${org,,}" in
    *oracle*)       echo "Oracle" ;;
    *racknerd*)     echo "RackNerd" ;;
    *cloudcone*)    echo "CloudCone" ;;
    *it7*|*bandwagon*) echo "Bandwagon" ;;
    *dmit*)         echo "DMIT" ;;
    *vultr*|*choopa*) echo "Vultr" ;;
    *digitalocean*) echo "DigitalOcean" ;;
    *hetzner*)      echo "Hetzner" ;;
    *linode*|*akamai*) echo "Linode" ;;
    *amazon*|*aws*) echo "AWS" ;;
    *google*)       echo "Google" ;;
    *microsoft*|*azure*) echo "Azure" ;;
    *alibaba*|*aliyun*) echo "Alibaba" ;;
    *tencent*)      echo "Tencent" ;;
    *cloudflare*)   echo "Cloudflare" ;;
    *colocrossing*) echo "ColoCrossing" ;;
    *)
      local cleaned
      cleaned="$(echo "${org}" | sed -E 's/^AS[0-9]+[[:space:]]+//' | awk '{print $1}' | tr -cd 'A-Za-z0-9-')"
      echo "${cleaned:-VPS}"
      ;;
  esac
}

pick_free_port() {
  local p="$1"
  while ss -tuln 2>/dev/null | grep -qE ":${p}[[:space:]]"; do
    p=$(( (RANDOM % 20000) + 35000 ))
  done
  echo "${p}"
}

pick_cf_https_port() {
  local p
  for p in 2053 2083 2087 2096 8443; do
    if ! ss -tuln 2>/dev/null | grep -qE ":${p}[[:space:]]"; then
      echo "${p}"
      return 0
    fi
  done
  echo "2053"
}

detect_ipv4() {
  curl -4 -fsSL --max-time 6 https://api.ipify.org 2>/dev/null \
    || curl -4 -fsSL --max-time 6 https://ifconfig.me 2>/dev/null \
    || true
}

detect_ipv6() {
  local v6
  v6="$(curl -6 -fsSL --max-time 5 https://api64.ipify.org 2>/dev/null || curl -6 -fsSL --max-time 5 https://ifconfig.me 2>/dev/null || true)"
  if [[ "${v6}" == *:* ]]; then
    echo "${v6}"
  else
    echo ""
  fi
}

install_deps() {
  info "安装基础依赖..."
  export DEBIAN_FRONTEND=noninteractive
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -y >/dev/null
    apt-get install -y curl openssl jq tar ca-certificates qrencode iptables iproute2 python3 traceroute vnstat >/dev/null
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y curl openssl jq tar ca-certificates qrencode iptables iproute python3 traceroute vnstat >/dev/null
  elif command -v yum >/dev/null 2>&1; then
    yum install -y curl openssl jq tar ca-certificates qrencode iptables iproute python3 traceroute vnstat >/dev/null
  fi
}

ensure_vnstat() {
  if ! command -v vnstat >/dev/null 2>&1; then
    export DEBIAN_FRONTEND=noninteractive
    if command -v apt-get >/dev/null 2>&1; then
      apt-get update -y >/dev/null 2>&1 || true
      apt-get install -y vnstat >/dev/null 2>&1 || true
    elif command -v dnf >/dev/null 2>&1; then
      dnf install -y vnstat >/dev/null 2>&1 || true
    elif command -v yum >/dev/null 2>&1; then
      yum install -y vnstat >/dev/null 2>&1 || true
    fi
  fi
  if command -v vnstat >/dev/null 2>&1; then
    local iface
    iface="$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
    systemctl enable --now vnstat >/dev/null 2>&1 || true
    if [[ -n "${iface}" ]]; then
      vnstat --add -i "${iface}" >/dev/null 2>&1 || true
    fi
  fi
}

install_sing_box() {
  local arch ver url tmpdir new_bin
  arch="$(detect_arch)"
  info "获取 SagerNet/sing-box 官方最新稳定版 (${arch})..."
  # 优先从无限流的 releases.atom 获取稳定版号，GitHub REST API 作为兜底（防廉价共享 IP 限流 403）
  ver="$(curl -fsSL --max-time 10 https://github.com/SagerNet/sing-box/releases.atom 2>/dev/null \
    | grep -oE '<title>v?[0-9]+\.[0-9]+\.[0-9]+</title>' \
    | head -n 1 | sed -E 's/<\/?title>//g; s/^v//' || true)"
  if [[ -z "${ver}" ]]; then
    ver="$(curl -fsSL --max-time 10 https://api.github.com/repos/SagerNet/sing-box/releases/latest | jq -r '.tag_name' | sed 's/^v//')"
  fi
  [[ -n "${ver}" && "${ver}" != "null" ]] || { err "拉取 sing-box 版本失败，请检查 VPS 网络"; exit 1; }
  url="https://github.com/SagerNet/sing-box/releases/download/v${ver}/sing-box-${ver}-linux-${arch}.tar.gz"
  tmpdir="$(mktemp -d)"
  if ! curl -fsSL "${url}" -o "${tmpdir}/sb.tar.gz" || ! tar -xzf "${tmpdir}/sb.tar.gz" -C "${tmpdir}"; then
    rm -rf "${tmpdir}"
    err "下载或解压 sing-box 失败，已保留原内核未改动"
    return 1
  fi
  new_bin="${tmpdir}/sing-box-${ver}-linux-${arch}/sing-box"
  if [[ -f "${CONFIG_FILE}" ]]; then
    if ! "${new_bin}" check -c "${CONFIG_FILE}"; then
      rm -rf "${tmpdir}"
      err "新版 sing-box (${ver}) 无法通过现有配置校验，已中止覆盖并保留原内核！"
      return 1
    fi
  fi
  install -m 755 "${new_bin}" "${BIN_PATH}"
  rm -rf "${tmpdir}"
  info "内核已就绪: $("${BIN_PATH}" version | head -n 1)"
}

tune_bbr() {
  local profile="${BDP_PROFILE:-asia}"
  local mem_mb max_buf="16777216" def_buf="1048576" tcp_def="87380" backlog="8192"
  mem_mb="$(awk '/MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 1024)"
  if (( mem_mb < 512 )); then
    # 低配小内存 VPS (<512MB) 安全限制 8MB 缓冲，防止 OOM 爆内存
    max_buf="8388608"
    def_buf="524288"
    tcp_def="65536"
    backlog="4096"
    info "检测到低内存 VPS (${mem_mb}MB)，自动应用 8MB 安全 BDP 缓冲防 OOM..."
  elif [[ "${profile}" == "us" ]]; then
    # 高延迟/跨境大缓冲档 BDP 调优：32MB TCP/UDP 缓冲区
    max_buf="33554432"
    def_buf="2097152"
    tcp_def="131072"
    backlog="16384"
    info "应用 BDP 高延迟大缓冲档调优 (内存 ${mem_mb}MB | BBR + fq + 32MB 缓冲)..."
  else
    info "应用 BDP 亚洲近距档调优 (内存 ${mem_mb}MB | BBR + fq + 16MB 缓冲)..."
  fi
  modprobe tcp_bbr 2>/dev/null || true
  cat > "${SYSCTL_PATH}" <<EOF
# VPS Proxy BDP 网络调优 (档位: ${profile}，绝不替换系统内核，安全兼容甲骨文 ARM)
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = ${max_buf}
net.core.wmem_max = ${max_buf}
net.core.rmem_default = ${def_buf}
net.core.wmem_default = ${def_buf}
net.ipv4.tcp_rmem = 4096 ${tcp_def} ${max_buf}
net.ipv4.tcp_wmem = 4096 ${tcp_def} ${max_buf}
net.ipv4.udp_rmem_min = 8192
net.ipv4.udp_wmem_min = 8192
net.core.netdev_max_backlog = ${backlog}
net.core.somaxconn = 8192
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_slow_start_after_idle = 0
EOF
  sysctl --system >/dev/null 2>&1 || sysctl -p "${SYSCTL_PATH}" >/dev/null 2>&1 || true
  info "拥塞控制: $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo unknown) | rmem_max: $(sysctl -n net.core.rmem_max 2>/dev/null || echo unknown)"
}

tune_journald() {
  mkdir -p /etc/systemd/journald.conf.d
  local jconf="/etc/systemd/journald.conf.d/99-vps-limit.conf"
  local jcontent="[Journal]
SystemMaxUse=100M
RuntimeMaxUse=50M
MaxRetentionSec=14day"
  if [[ ! -f "${jconf}" ]] || [[ "$(cat "${jconf}")" != "${jcontent}" ]]; then
    printf '%s\n' "${jcontent}" > "${jconf}"
    systemctl restart systemd-journald >/dev/null 2>&1 || true
  fi
}

pick_best_sni() {
  # 仅在低扎堆 TLS 1.3 + H2 域名池中优选最快的（www.apple.com 仅作为全部不可达时的兜底）
  local candidates=("swdist.apple.com" "itunes.apple.com" "gateway.icloud.com" "www.icloud.com" "addons.mozilla.org" "dl.google.com")
  local best="www.apple.com" best_ms=99999 cand t_sec t_ms code
  for cand in "${candidates[@]}"; do
    local out
    out="$(curl -4 -sI --tlsv1.3 --http2 --max-time 3 -o /dev/null -w '%{http_code}|%{time_connect}' "https://${cand}" 2>/dev/null || echo "000|9")"
    code="${out%%|*}"
    t_sec="${out##*|}"
    if [[ "${code}" =~ ^[234] ]]; then
      t_ms="$(awk -v t="${t_sec}" 'BEGIN {printf "%d", t*1000}' 2>/dev/null || echo 99999)"
      if (( t_ms > 0 && t_ms < best_ms )); then
        best_ms="${t_ms}"
        best="${cand}"
      fi
    fi
  done
  echo "${best}"
}

clear_hop() {
  command -v iptables >/dev/null 2>&1 || return 0
  iptables -t nat -S PREROUTING 2>/dev/null | grep "vps-hy2-hop" | sed 's/^-A /-D /' | xargs -r -L 1 iptables -t nat 2>/dev/null || true
  if command -v ip6tables >/dev/null 2>&1; then
    ip6tables -t nat -S PREROUTING 2>/dev/null | grep "vps-hy2-hop" | sed 's/^-A /-D /' | xargs -r -L 1 ip6tables -t nat 2>/dev/null || true
  fi
}

apply_hop() {
  clear_hop
  [[ "${HY2_HOP_ENABLE:-0}" == "1" ]] || return 0
  command -v iptables >/dev/null 2>&1 || return 0
  iptables -t nat -A PREROUTING -p udp --dport "${HY2_HOP_START}:${HY2_HOP_END}" \
    -m comment --comment "vps-hy2-hop" -j REDIRECT --to-ports "${HY2_PORT}"
  if command -v ip6tables >/dev/null 2>&1; then
    ip6tables -t nat -A PREROUTING -p udp --dport "${HY2_HOP_START}:${HY2_HOP_END}" \
      -m comment --comment "vps-hy2-hop" -j REDIRECT --to-ports "${HY2_PORT}" 2>/dev/null || true
  fi
}

clear_firewall_allow() {
  local bin
  for bin in iptables ip6tables; do
    command -v "${bin}" >/dev/null 2>&1 || continue
    "${bin}" -S INPUT 2>/dev/null | grep "vps-allow" | sed 's/^-A /-D /' | xargs -r -L 1 "${bin}" 2>/dev/null || true
  done
}

iptables_allow_before_reject() {
  local bin="$1" proto="$2" port="$3"
  command -v "${bin}" >/dev/null 2>&1 || return 0
  if "${bin}" -C INPUT -p "${proto}" --dport "${port}" -m comment --comment "vps-allow" -j ACCEPT 2>/dev/null \
    || "${bin}" -C INPUT -p "${proto}" --dport "${port}" -j ACCEPT 2>/dev/null; then
    return 0
  fi
  local line_num policy
  line_num="$("${bin}" -L INPUT --line-numbers -n 2>/dev/null | awk '$2=="REJECT" || $2=="DROP" {print $1; exit}')"
  if [[ -n "${line_num}" ]]; then
    "${bin}" -I INPUT "${line_num}" -p "${proto}" --dport "${port}" -m comment --comment "vps-allow" -j ACCEPT 2>/dev/null || true
  else
    policy="$("${bin}" -S INPUT 2>/dev/null | awk '/^-P INPUT/ {print $3; exit}')"
    if [[ "${policy}" == "DROP" ]]; then
      "${bin}" -A INPUT -p "${proto}" --dport "${port}" -m comment --comment "vps-allow" -j ACCEPT 2>/dev/null || true
    fi
  fi
}

open_firewall() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "${VLESS_PORT}/tcp" >/dev/null 2>&1 || true
    ufw allow "${HY2_PORT}/udp" >/dev/null 2>&1 || true
    ufw allow "${TUIC_PORT}/udp" >/dev/null 2>&1 || true
    ufw allow "${ANYTLS_PORT}/tcp" >/dev/null 2>&1 || true
    ufw allow "${SUB_PORT}/tcp" >/dev/null 2>&1 || true
    if [[ "${CDN_ENABLE:-0}" == "1" ]]; then
      ufw allow "${CDN_PORT}/tcp" >/dev/null 2>&1 || true
    fi
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      ufw allow "${HY2_HOP_START}:${HY2_HOP_END}/udp" >/dev/null 2>&1 || true
    fi
  elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    firewall-cmd --permanent --add-port="${VLESS_PORT}/tcp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${HY2_PORT}/udp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${TUIC_PORT}/udp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${ANYTLS_PORT}/tcp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${SUB_PORT}/tcp" >/dev/null 2>&1 || true
    if [[ "${CDN_ENABLE:-0}" == "1" ]]; then
      firewall-cmd --permanent --add-port="${CDN_PORT}/tcp" >/dev/null 2>&1 || true
    fi
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      firewall-cmd --permanent --add-port="${HY2_HOP_START}-${HY2_HOP_END}/udp" >/dev/null 2>&1 || true
    fi
    firewall-cmd --reload >/dev/null 2>&1 || true
  else
    # 仅在未启用 ufw/firewalld 时管理裸 iptables（甲骨文 OCI 默认场景）：先清理旧 vps-allow 规则防重复累加，再按当前端口重建
    clear_firewall_allow
    local bin
    for bin in iptables ip6tables; do
      iptables_allow_before_reject "${bin}" tcp "${VLESS_PORT}"
      iptables_allow_before_reject "${bin}" udp "${HY2_PORT}"
      iptables_allow_before_reject "${bin}" udp "${TUIC_PORT}"
      iptables_allow_before_reject "${bin}" tcp "${ANYTLS_PORT}"
      iptables_allow_before_reject "${bin}" tcp "${SUB_PORT}"
      if [[ "${CDN_ENABLE:-0}" == "1" ]]; then
        iptables_allow_before_reject "${bin}" tcp "${CDN_PORT}"
      fi
      if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
        iptables_allow_before_reject "${bin}" udp "${HY2_HOP_START}:${HY2_HOP_END}"
      fi
    done
  fi
}

ensure_v2_defaults() {
  NODE_PREFIX="${NODE_PREFIX:-SG}"
  PROVIDER_NAME="${PROVIDER_NAME:-}"
  if [[ -z "${BDP_PROFILE:-}" ]]; then
    if [[ "${NODE_PREFIX^^}" == "US" || "${NODE_PREFIX^^}" == "EU" ]]; then
      BDP_PROFILE="us"
    else
      BDP_PROFILE="asia"
    fi
  fi
  SERVER_IPV6="${SERVER_IPV6:-$(detect_ipv6)}"
  IPV6_NODES_ENABLE="${IPV6_NODES_ENABLE:-1}"
  HY2_CC_MODE="${HY2_CC_MODE:-bbr}"
  HY2_HOME_ENABLE="${HY2_HOME_ENABLE:-1}"
  HY2_UP_MBPS="${HY2_UP_MBPS:-80}"
  HY2_DOWN_MBPS="${HY2_DOWN_MBPS:-300}"
  HY2_OBFS_ENABLE="${HY2_OBFS_ENABLE:-0}"
  HY2_OBFS_PASS="${HY2_OBFS_PASS:-$(openssl rand -hex 12)}"
  ANYTLS_PORT="${ANYTLS_PORT:-$(pick_free_port 54443)}"
  ANYTLS_PASS="${ANYTLS_PASS:-$(openssl rand -hex 16)}"
  WARP_ENABLE="${WARP_ENABLE:-0}"
  WARP_PRIV_KEY="${WARP_PRIV_KEY:-}"
  WARP_IPV6="${WARP_IPV6:-}"
  WARP_RESERVED="${WARP_RESERVED:-[0, 0, 0]}"
  WARP_ENDPOINT="${WARP_ENDPOINT:-162.159.192.1}"
  WARP_EXTRA_DOMAINS="${WARP_EXTRA_DOMAINS:-}"
  TLS_DOMAIN="${TLS_DOMAIN:-}"
  CDN_ENABLE="${CDN_ENABLE:-0}"
  CDN_DOMAIN="${CDN_DOMAIN:-}"
  CDN_PORT="${CDN_PORT:-2053}"
  CDN_WS_PATH="${CDN_WS_PATH:-/ws-$(openssl rand -hex 6)}"
  CDN_EDGE_HOST="${CDN_EDGE_HOST:-}"
  if [[ -z "${CDN_UUID:-}" ]]; then
    if [[ -x "${BIN_PATH}" ]]; then
      CDN_UUID="$("${BIN_PATH}" generate uuid 2>/dev/null || cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "${UUID:-}")"
    else
      CDN_UUID="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "${UUID:-}")"
    fi
  fi
  SUB_NAME="${SUB_NAME:-}"
  TRAFFIC_LIMIT_GB="${TRAFFIC_LIMIT_GB:-10240}"
  TRAFFIC_RESET_DAY="${TRAFFIC_RESET_DAY:-1}"
  TRAFFIC_OFFSET_BYTES="${TRAFFIC_OFFSET_BYTES:-0}"
  TRAFFIC_OFFSET_CYCLE="${TRAFFIC_OFFSET_CYCLE:-}"
  NOTIFY_ENABLE="${NOTIFY_ENABLE:-0}"
  NOTIFY_TYPE="${NOTIFY_TYPE:-}"
  NOTIFY_NODE_LABEL="${NOTIFY_NODE_LABEL:-${NODE_PREFIX}-$(hostname -s 2>/dev/null || echo VPS)}"
  NOTIFY_ON_SUCCESS="${NOTIFY_ON_SUCCESS:-0}"
  NOTIFY_TG_TOKEN="${NOTIFY_TG_TOKEN:-}"
  NOTIFY_TG_CHAT_ID="${NOTIFY_TG_CHAT_ID:-}"
  NOTIFY_BARK_URL="${NOTIFY_BARK_URL:-}"
  NOTIFY_WECOM_URL="${NOTIFY_WECOM_URL:-}"
}

save_env() {
  mkdir -p "${BASE_DIR}"
  chmod 700 "${BASE_DIR}"
  cat > "${ENV_FILE}" <<EOF
SERVER_IP="${SERVER_IP}"
SERVER_IPV6="${SERVER_IPV6}"
NODE_PREFIX="${NODE_PREFIX}"
PROVIDER_NAME="${PROVIDER_NAME}"
BDP_PROFILE="${BDP_PROFILE}"
IPV6_NODES_ENABLE="${IPV6_NODES_ENABLE}"
UUID="${UUID}"
VLESS_PORT="${VLESS_PORT}"
REALITY_SNI="${REALITY_SNI}"
PRIVATE_KEY="${PRIVATE_KEY}"
PUBLIC_KEY="${PUBLIC_KEY}"
SHORT_ID="${SHORT_ID}"
HY2_PORT="${HY2_PORT}"
HY2_PASS="${HY2_PASS}"
HY2_CC_MODE="${HY2_CC_MODE}"
HY2_HOME_ENABLE="${HY2_HOME_ENABLE}"
HY2_UP_MBPS="${HY2_UP_MBPS}"
HY2_DOWN_MBPS="${HY2_DOWN_MBPS}"
HY2_OBFS_ENABLE="${HY2_OBFS_ENABLE}"
HY2_OBFS_PASS="${HY2_OBFS_PASS}"
HY2_HOP_ENABLE="${HY2_HOP_ENABLE}"
HY2_HOP_START="${HY2_HOP_START}"
HY2_HOP_END="${HY2_HOP_END}"
TUIC_PORT="${TUIC_PORT}"
TUIC_PASS="${TUIC_PASS}"
ANYTLS_PORT="${ANYTLS_PORT}"
ANYTLS_PASS="${ANYTLS_PASS}"
SELF_SNI="${SELF_SNI}"
TLS_DOMAIN="${TLS_DOMAIN}"
CDN_ENABLE="${CDN_ENABLE}"
CDN_DOMAIN="${CDN_DOMAIN}"
CDN_PORT="${CDN_PORT}"
CDN_WS_PATH="${CDN_WS_PATH}"
CDN_EDGE_HOST="${CDN_EDGE_HOST}"
CDN_UUID="${CDN_UUID}"
SUB_NAME="${SUB_NAME}"
TRAFFIC_LIMIT_GB="${TRAFFIC_LIMIT_GB}"
TRAFFIC_RESET_DAY="${TRAFFIC_RESET_DAY}"
TRAFFIC_OFFSET_BYTES="${TRAFFIC_OFFSET_BYTES}"
TRAFFIC_OFFSET_CYCLE="${TRAFFIC_OFFSET_CYCLE}"
SUB_PORT="${SUB_PORT}"
SUB_TOKEN="${SUB_TOKEN}"
WARP_ENABLE="${WARP_ENABLE}"
WARP_PRIV_KEY="${WARP_PRIV_KEY}"
WARP_IPV6="${WARP_IPV6}"
WARP_RESERVED="${WARP_RESERVED}"
WARP_ENDPOINT="${WARP_ENDPOINT}"
WARP_EXTRA_DOMAINS="${WARP_EXTRA_DOMAINS}"
NOTIFY_ENABLE="${NOTIFY_ENABLE}"
NOTIFY_TYPE="${NOTIFY_TYPE}"
NOTIFY_NODE_LABEL="${NOTIFY_NODE_LABEL}"
NOTIFY_ON_SUCCESS="${NOTIFY_ON_SUCCESS}"
NOTIFY_TG_TOKEN="${NOTIFY_TG_TOKEN}"
NOTIFY_TG_CHAT_ID="${NOTIFY_TG_CHAT_ID}"
NOTIFY_BARK_URL="${NOTIFY_BARK_URL}"
NOTIFY_WECOM_URL="${NOTIFY_WECOM_URL}"
EOF
  chmod 600 "${ENV_FILE}"
}

load_env() {
  [[ -f "${ENV_FILE}" ]] || { err "尚未安装，请先选择 1 执行一键安装"; return 1; }
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
  ensure_v2_defaults
}

write_sub_server() {
  cat > "${SUB_PY}" <<'PYEOF'
#!/usr/bin/env python3
import base64, calendar, datetime, http.server, json, os, socket, ssl, subprocess, sys, threading, time, urllib.parse, urllib.request

BASE = "/etc/vps-proxy"
FULLCHAIN = os.path.join(BASE, "fullchain.pem")
PRIVKEY = os.path.join(BASE, "privkey.pem")
ENV_FILE = os.path.join(BASE, "env")
_STATS_LOCK = threading.Lock()
_STATS_CACHE = {"ts": 0.0, "mtime": 0.0, "data": None}
_CONN_SEM = threading.BoundedSemaphore(12)

def read_env_map():
    env = {}
    if os.path.isfile(ENV_FILE):
        with open(ENV_FILE, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"').strip("'")
    return env

def has_real_tls():
    env = read_env_map()
    domain = env.get("TLS_DOMAIN", "")
    return bool(domain) and os.path.isfile(FULLCHAIN) and os.path.isfile(PRIVKEY) and os.path.getsize(FULLCHAIN) > 0

def get_default_iface():
    try:
        out = subprocess.check_output(["ip", "route", "show", "default"], text=True, timeout=2)
        parts = out.split()
        if "dev" in parts:
            idx = parts.index("dev")
            if idx + 1 < len(parts):
                return parts[idx + 1]
    except Exception:
        pass
    return ""

def compute_cycle(today, reset_day):
    reset_day = max(1, min(28, int(reset_day)))
    y, m, d = today.year, today.month, today.day
    if d >= reset_day:
        start = datetime.date(y, m, reset_day)
        ny, nm = (y + 1, 1) if m == 12 else (y, m + 1)
        nxt = datetime.date(ny, nm, min(reset_day, calendar.monthrange(ny, nm)[1]))
    else:
        py, pm = (y - 1, 12) if m == 1 else (y, m - 1)
        start = datetime.date(py, pm, min(reset_day, calendar.monthrange(py, pm)[1]))
        nxt = datetime.date(y, m, min(reset_day, calendar.monthrange(y, m)[1]))
    return start, nxt

def get_vnstat_tx_bytes(iface, start_date, next_date, reset_day):
    try:
        mode = "m" if reset_day == 1 else "d"
        cmd = ["vnstat", "--json", mode]
        if iface:
            cmd += ["-i", iface]
        raw = subprocess.check_output(cmd, text=True, timeout=3, stderr=subprocess.DEVNULL)
        data = json.loads(raw)
        ifaces = data.get("interfaces") or []
        if not ifaces:
            return None, iface, False
        target = ifaces[0]
        if iface:
            for item in ifaces:
                if item.get("name") == iface:
                    target = item
                    break
        used_iface = target.get("name", iface)
        traffic = target.get("traffic") or {}
        if reset_day == 1:
            for m_item in traffic.get("month") or []:
                dt = m_item.get("date") or {}
                if dt.get("year") == start_date.year and dt.get("month") == start_date.month:
                    return int(m_item.get("tx", 0)), used_iface, True
            return 0, used_iface, True
        else:
            total_tx = 0
            for d_item in traffic.get("day") or []:
                dt = d_item.get("date") or {}
                try:
                    cur = datetime.date(int(dt.get("year")), int(dt.get("month")), int(dt.get("day")))
                    if start_date <= cur < next_date:
                        total_tx += int(d_item.get("tx", 0))
                except Exception:
                    continue
            return total_tx, used_iface, True
    except Exception:
        return None, iface, False

def get_traffic_stats(use_cache=False):
    now = time.monotonic()
    try:
        env_mtime = os.path.getmtime(ENV_FILE) if os.path.isfile(ENV_FILE) else 0.0
    except OSError:
        env_mtime = 0.0
    if use_cache:
        with _STATS_LOCK:
            if (
                _STATS_CACHE["data"] is not None
                and _STATS_CACHE["mtime"] == env_mtime
                and (now - _STATS_CACHE["ts"]) < 15.0
            ):
                return _STATS_CACHE["data"]
    env = read_env_map()
    try:
        limit_gb = max(1.0, float(env.get("TRAFFIC_LIMIT_GB", "10240") or "10240"))
    except Exception:
        limit_gb = 10240.0
    try:
        reset_day = max(1, min(28, int(env.get("TRAFFIC_RESET_DAY", "1") or "1")))
    except Exception:
        reset_day = 1
    try:
        offset_bytes = int(env.get("TRAFFIC_OFFSET_BYTES", "0") or "0")
    except Exception:
        offset_bytes = 0
    offset_cycle = env.get("TRAFFIC_OFFSET_CYCLE", "")

    today = datetime.date.today()
    start_date, next_date = compute_cycle(today, reset_day)
    cycle_id = start_date.strftime("%Y-%m-%d")
    iface = get_default_iface()
    raw_tx, used_iface, vnstat_ok = get_vnstat_tx_bytes(iface, start_date, next_date, reset_day)
    if not vnstat_ok:
        if use_cache:
            with _STATS_LOCK:
                prev = _STATS_CACHE["data"]
            if prev is not None and prev.get("cycle_id") == cycle_id:
                fallback = dict(prev)
                fallback["vnstat_ok"] = False
                return fallback
        raw_tx = 0
    active_offset = offset_bytes if offset_cycle == cycle_id else 0
    used_bytes = max(0, raw_tx + active_offset)
    total_bytes = int(limit_gb * (1024 ** 3))
    remain_bytes = max(0, total_bytes - used_bytes)
    next_ts = int(datetime.datetime(next_date.year, next_date.month, next_date.day).timestamp())
    pct = round((used_bytes / total_bytes) * 100.0, 2) if total_bytes > 0 else 0.0
    result = {
        "vnstat_ok": vnstat_ok,
        "iface": used_iface or "unknown",
        "cycle_id": cycle_id,
        "next_reset": next_date.strftime("%Y-%m-%d"),
        "next_reset_ts": next_ts,
        "reset_day": reset_day,
        "limit_gb": limit_gb,
        "raw_tx_bytes": raw_tx,
        "active_offset_bytes": active_offset,
        "used_bytes": used_bytes,
        "total_bytes": total_bytes,
        "remain_bytes": remain_bytes,
        "used_gb": round(used_bytes / (1024 ** 3), 2),
        "remain_gb": round(remain_bytes / (1024 ** 3), 2),
        "pct": pct,
    }
    if vnstat_ok:
        with _STATS_LOCK:
            _STATS_CACHE["ts"] = now
            _STATS_CACHE["mtime"] = env_mtime
            _STATS_CACHE["data"] = result
    return result

POLICY_URL = 'https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/clash-verge/policy.json'
PERSONAL_URL = 'https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/rules/personal.list'
POLICY_CACHE_FILE = os.environ.get('SUB_POLICY_CACHE', '/var/cache/vps-sub/policy_cache.json')
POLICY_DEDUPE_SEC = 5.0
POLICY_FAIL_COOLDOWN_SEC = 30.0
_policy_lock = threading.Lock()
_policy = None
_policy_ts = 0.0
_policy_fail_ts = 0.0

def validate_policy_dict(p):
    if not isinstance(p, dict) or set(p) != {'dns', 'rules', 'rule-providers', 'sniffer'}:
        raise ValueError('unsupported policy')
    if (not isinstance(p['dns'], dict) or p['dns'].get('listen') != '127.0.0.1:1053' or not p['dns'].get('enable') or
            not isinstance(p['sniffer'], dict) or not isinstance(p['rules'], list) or not p['rules'] or
            not all(isinstance(r, str) for r in p['rules']) or p['rules'][-1] != 'MATCH,DIRECT'):
        raise ValueError('invalid settings')
    providers = p['rule-providers']
    if not isinstance(providers, dict) or 'personal' not in providers:
        raise ValueError('missing personal provider')
    for name, spec in providers.items():
        if not isinstance(spec, dict):
            raise ValueError('invalid provider')
        if name == 'personal':
            if (spec.get('type') != 'inline' or spec.get('behavior') != 'classical' or
                    not isinstance(spec.get('payload'), list) or not spec['payload'] or
                    not all(isinstance(r, str) and r.startswith(('DOMAIN,', 'DOMAIN-SUFFIX,')) and r.count(',') == 1
                            and r.split(',')[1].strip() for r in spec['payload'])):
                raise ValueError('invalid personal list')
            continue
        if (spec.get('type') != 'http' or not str(spec.get('url', '')).startswith('https://raw.githubusercontent.com/') or
                not str(spec.get('path', '')).startswith('./ruleset/') or '..' in spec['path'] or '\\' in spec['path']):
            raise ValueError('invalid provider')
    return {k: json.dumps(v, ensure_ascii=False, separators=(',', ':')) for k, v in p.items()}

def save_policy_cache(p_raw):
    try:
        cache_dir = os.path.dirname(POLICY_CACHE_FILE)
        if cache_dir:
            os.makedirs(cache_dir, exist_ok=True)
        tmp = POLICY_CACHE_FILE + '.tmp'
        with open(tmp, 'w', encoding='utf-8') as f:
            json.dump(p_raw, f, ensure_ascii=False, separators=(',', ':'))
        os.chmod(tmp, 0o600)
        os.replace(tmp, POLICY_CACHE_FILE)
    except Exception as exc:
        print('Clash policy cache write failed:', type(exc).__name__, exc, file=sys.stderr)

def load_policy_cache():
    try:
        if not os.path.isfile(POLICY_CACHE_FILE):
            return None
        with open(POLICY_CACHE_FILE, 'r', encoding='utf-8') as f:
            p_raw = json.load(f)
        return validate_policy_dict(p_raw)
    except Exception as exc:
        print('Clash policy cache load failed:', type(exc).__name__, file=sys.stderr)
        return None

def fetch_policy():
    # 仅下载声明式数据，不携带订阅请求头、地址或节点，不执行远程代码。
    with urllib.request.urlopen(POLICY_URL, timeout=6) as response:
        raw = response.read(262145)
    if not raw or len(raw) > 262144:
        raise ValueError('invalid policy length')
    p = json.loads(raw)
    if not isinstance(p, dict) or not isinstance(p.get('rule-providers'), dict):
        raise ValueError('unsupported policy')
    with urllib.request.urlopen(PERSONAL_URL, timeout=6) as response:
        personal = response.read(131073)
    if len(personal) > 131072:
        raise ValueError('personal list too large')
    entries = [line.strip() for line in personal.decode('utf-8-sig').splitlines()
               if line.strip() and not line.strip().startswith('#')]
    p['rule-providers']['personal'] = {'type': 'inline', 'behavior': 'classical', 'payload': entries}
    serialized = validate_policy_dict(p)
    save_policy_cache(p)
    return serialized

def get_active_policy(refresh=True):
    global _policy, _policy_ts, _policy_fail_ts
    now = time.time()
    if _policy is not None and (
        (not refresh)
        or (now - _policy_ts < POLICY_DEDUPE_SEC)
        or (_policy_fail_ts > 0.0 and (now - _policy_fail_ts < POLICY_FAIL_COOLDOWN_SEC))
    ):
        return _policy
    if _policy_lock.acquire(timeout=14):
        try:
            now = time.time()
            if _policy is not None and (
                (not refresh)
                or (now - _policy_ts < POLICY_DEDUPE_SEC)
                or (_policy_fail_ts > 0.0 and (now - _policy_fail_ts < POLICY_FAIL_COOLDOWN_SEC))
            ):
                return _policy
            if not refresh:
                cached = load_policy_cache()
                if cached is not None:
                    _policy = cached
                    return _policy
            try:
                _policy = fetch_policy()
                _policy_ts = time.time()
                _policy_fail_ts = 0.0
                return _policy
            except Exception as exc:
                print('Clash policy refresh failed, using fallback cache:', type(exc).__name__, file=sys.stderr)
                if _policy is None:
                    _policy = load_policy_cache()
                if _policy is not None:
                    _policy_fail_ts = time.time()
                return _policy
        finally:
            _policy_lock.release()
    return _policy if _policy is not None else load_policy_cache()

def with_policy(data, refresh=True):
    p = get_active_policy(refresh=refresh)
    if not p:
        return None
    prefix, _, rest = data.decode().partition('\ndns:\n')
    _, _, rest = rest.partition('\nproxies:\n')
    nodes, sep, old_rules = rest.partition('\nrules:\n')
    if not sep or '\nproxy-groups:\n' not in nodes:
        return None
    policy_rules = json.loads(p['rules'])
    seen_rules = set(policy_rules)
    bypass = [line.strip()[2:] for line in old_rules.splitlines()
              if line.strip().startswith(('- IP-CIDR,', '- IP-CIDR6,'))
              and line.strip().endswith(',DIRECT,no-resolve')
              and line.strip()[2:] not in seen_rules]
    rules = json.dumps(bypass + policy_rules, ensure_ascii=False)
    return (prefix + '\ndns: ' + p['dns'] + '\nproxies:\n' + nodes +
            '\nsniffer: ' + p['sniffer'] + '\nrule-providers: ' + p['rule-providers'] +
            '\nrules: ' + rules + '\n').encode()

class SubHandler(http.server.BaseHTTPRequestHandler):
    server_version = "nginx"
    sys_version = ""

    def _serve(self, send_body=True):
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path.rstrip("/")
        qs = urllib.parse.parse_qs(parsed.query)
        forced_target = (qs.get("target") or [""])[0].lower()
        ua = (self.headers.get("User-Agent") or "").lower()
        target = None
        is_yaml = False
        ctype = "text/plain; charset=utf-8"
        if path == f"/{TOKEN}/clash.yaml":
            target = os.path.join(BASE, "clash.yaml")
            is_yaml = True
            ctype = "text/yaml; charset=utf-8"
        elif path == f"/{TOKEN}/sub.txt":
            target = os.path.join(BASE, "sub.txt")
        elif path == f"/{TOKEN}":
            if forced_target in ("clash", "mihomo", "yaml"):
                target = os.path.join(BASE, "clash.yaml")
                is_yaml = True
                ctype = "text/yaml; charset=utf-8"
            elif forced_target in ("v2ray", "sr", "shadowrocket", "base64", "txt"):
                target = os.path.join(BASE, "sub.txt")
            elif any(k in ua for k in ("clash", "mihomo", "verge", "stash", "flclash", "meta")):
                target = os.path.join(BASE, "clash.yaml")
                is_yaml = True
                ctype = "text/yaml; charset=utf-8"
            else:
                target = os.path.join(BASE, "sub.txt")
        if not target or not os.path.isfile(target):
            body = b"<html><head><title>404 Not Found</title></head><body><center><h1>404 Not Found</h1></center><hr><center>nginx</center></body></html>"
            self.send_response(404)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            if send_body:
                self.wfile.write(body)
            return
        env = read_env_map()
        prefix = (env.get("NODE_PREFIX", "SG") or "SG").strip().upper()
        flag = "".join(chr(0x1F1E6 + ord(c) - ord("A")) for c in prefix) if (len(prefix) == 2 and prefix.isalpha()) else "🌐"
        provider = (env.get("PROVIDER_NAME", "") or "VPS").strip()
        sub_name = (env.get("SUB_NAME", "") or f"{flag} {provider}").strip()
        if not is_yaml:
            links_path = os.path.join(BASE, "links.txt")
            if os.path.isfile(links_path):
                with open(links_path, "r", encoding="utf-8", errors="ignore") as f:
                    raw_links = f.read().strip()
                payload = f"REMARKS={sub_name}\n{raw_links}\n"
                data = base64.b64encode(payload.encode("utf-8"))
            else:
                with open(target, "rb") as f:
                    data = f.read()
        else:
            with open(target, "rb") as f:
                data = f.read()
            data = with_policy(data, refresh=send_body)
            if data is None:
                self.send_error(503, 'Clash policy unavailable; keep previous profile')
                return
        disp = f"attachment;filename*=UTF-8''{urllib.parse.quote(sub_name)}"
        title_b64 = base64.b64encode(sub_name.encode("utf-8")).decode("ascii")
        stats = get_traffic_stats(use_cache=True)
        userinfo = f"upload=0; download={stats['used_bytes']}; total={stats['total_bytes']}; expire={stats['next_reset_ts']}"
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate")
        self.send_header("Content-Disposition", disp)
        self.send_header("Profile-Title", f"base64:{title_b64}")
        self.send_header("Profile-Update-Interval", "24")
        self.send_header("Subscription-Userinfo", userinfo)
        self.end_headers()
        if send_body:
            self.wfile.write(data)

    def do_GET(self):
        self._serve(send_body=True)

    def do_HEAD(self):
        self._serve(send_body=False)

    def log_message(self, format, *args):
        pass

class DualStackSubServer(http.server.ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    ssl_ctx = None

    def __init__(self, port, handler_cls, ssl_ctx=None):
        self.ssl_ctx = ssl_ctx
        try:
            self.address_family = socket.AF_INET6
            super().__init__(("::", port), handler_cls)
        except OSError:
            self.address_family = socket.AF_INET
            super().__init__(("0.0.0.0", port), handler_cls)

    def server_bind(self):
        if self.address_family == socket.AF_INET6:
            try:
                self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
            except OSError:
                pass
        super().server_bind()

    def process_request_thread(self, request, client_address):
        acquired = _CONN_SEM.acquire(blocking=False)
        if not acquired:
            self.shutdown_request(request)
            return
        try:
            request.settimeout(8)
            if self.ssl_ctx is not None:
                request = self.ssl_ctx.wrap_socket(request, server_side=True)
            self.finish_request(request, client_address)
        except Exception:
            pass
        finally:
            self.shutdown_request(request)
            _CONN_SEM.release()

if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "--stats":
        print(json.dumps(get_traffic_stats(use_cache=False), ensure_ascii=False))
        sys.exit(0)
    if len(sys.argv) >= 2 and sys.argv[1] == "--warm-policy":
        sys.exit(0 if get_active_policy(refresh=True) is not None else 1)
    env_cfg = read_env_map()
    if len(sys.argv) >= 3:
        PORT = int(sys.argv[1])
        TOKEN = sys.argv[2]
    else:
        PORT = int(env_cfg.get("SUB_PORT", "38443") or "38443")
        TOKEN = env_cfg.get("SUB_TOKEN", "")
    if not TOKEN:
        sys.exit(1)
    ctx = None
    if has_real_tls():
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(certfile=FULLCHAIN, keyfile=PRIVKEY)
    httpd = DualStackSubServer(PORT, SubHandler, ssl_ctx=ctx)
    httpd.serve_forever()
PYEOF
  chmod 700 "${SUB_PY}"
}

render_configs() {
  # 0. 判断是否已启用真实域名 TLS 证书（Let's Encrypt）
  # 注意：4 个主力节点保持直连 IPv4 (SERVER_IP) + 真域名 SNI 严验签，避免双栈域名(A+AAAA)把主力节点劫持到易丢包的 IPv6 引发 AnyTLS EOF；2 个 IPv6 专线节点独立走 IPv6
  local use_real_tls="0" active_cert="${CERT_FILE}" active_key="${KEY_FILE}" active_sni="${SELF_SNI}"
  local client_host="${SERVER_IP}" clash_skip_verify="true" sr_insecure_q="insecure=1&" sr_tuic_insecure_q="&allow_insecure=1" sr_any_insecure_q="&insecure=1"
  if [[ -n "${TLS_DOMAIN:-}" && -s "${TLS_CERT_FILE}" && -s "${TLS_KEY_FILE}" ]]; then
    use_real_tls="1"
    active_cert="${TLS_CERT_FILE}"
    active_key="${TLS_KEY_FILE}"
    active_sni="${TLS_DOMAIN}"
    clash_skip_verify="false"
    sr_insecure_q=""
    sr_tuic_insecure_q=""
    sr_any_insecure_q=""
  fi

  # 1. Hysteria2 拥塞控制模式：同端口双模式协商（不填带宽的「Hy2-自适应」自动走 BBR；带带宽的「Hy2-家宽极速」自动走 Brutal）
  local hy2_ignore_bw="false"
  if [[ "${HY2_HOME_ENABLE:-1}" != "1" && "${HY2_CC_MODE:-bbr}" != "brutal" ]]; then
    hy2_ignore_bw="true"
  fi
  local hy2_obfs_json=""
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    hy2_obfs_json="\"obfs\": { \"type\": \"salamander\", \"password\": \"${HY2_OBFS_PASS}\" },"
  fi

  # 1.5 可选 Cloudflare CDN 复活甲兜底入站（VLESS + WebSocket + TLS，独立 CDN_UUID，仅在直连受阻时应急）
  local cdn_inbound_json="" cdn_active="0" cdn_cert="${CERT_FILE}" cdn_key="${KEY_FILE}"
  local active_cdn_uuid="${CDN_UUID:-${UUID}}"
  if [[ "${CDN_ENABLE:-0}" == "1" && -n "${CDN_DOMAIN:-}" ]]; then
    cdn_active="1"
    if [[ -s "${CDN_CERT_FILE}" && -s "${CDN_KEY_FILE}" ]]; then
      cdn_cert="${CDN_CERT_FILE}"
      cdn_key="${CDN_KEY_FILE}"
    fi
    cdn_inbound_json=$(cat <<CEOF
    ,{
      "type": "vless",
      "tag": "vless-cdn-ws",
      "listen": "::",
      "listen_port": ${CDN_PORT},
      "users": [{ "uuid": "${active_cdn_uuid}" }],
      "transport": {
        "type": "ws",
        "path": "${CDN_WS_PATH}"
      },
      "tls": {
        "enabled": true,
        "server_name": "${CDN_DOMAIN}",
        "certificate_path": "${cdn_cert}",
        "key_path": "${cdn_key}"
      }
    }
CEOF
)
  fi

  # 2. 可选原生 WARP WireGuard Endpoint 与分流规则
  local warp_endpoints_json=""
  local warp_route_rule=""
  if [[ "${WARP_ENABLE}" == "1" && -n "${WARP_PRIV_KEY}" && -n "${WARP_IPV6}" ]]; then
    warp_endpoints_json=$(cat <<WEOF
  "endpoints": [
    {
      "type": "wireguard",
      "tag": "warp-out",
      "address": ["172.16.0.2/32", "${WARP_IPV6}/128"],
      "private_key": "${WARP_PRIV_KEY}",
      "peers": [
        {
          "address": "${WARP_ENDPOINT}",
          "port": 2408,
          "public_key": "bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo=",
          "allowed_ips": ["0.0.0.0/0", "::/0"],
          "reserved": ${WARP_RESERVED}
        }
      ]
    }
  ],
WEOF
)
    local warp_domains_json
    warp_domains_json="$(python3 -c '
import json, sys
base = ["openai.com","chatgpt.com","oaistatic.com","oaiusercontent.com","anthropic.com","claude.ai","gemini.google.com","generativelanguage.googleapis.com","aistudio.google.com","netflix.com","nflxvideo.net","ip.sb"]
extra = [x.strip() for x in sys.argv[1].split(",") if x.strip()]
seen = set()
merged = [d for d in base + extra if not (d in seen or seen.add(d))]
print(json.dumps(merged))
' "${WARP_EXTRA_DOMAINS}")"
    warp_route_rule="{ \"domain_suffix\": ${warp_domains_json}, \"action\": \"route\", \"outbound\": \"warp-out\" },"
  fi

  # 3. 生成 sing-box 1.12+/1.14 服务端配置（先写临时文件校验再原子替换，零风险）
  local tmp_cfg="${CONFIG_FILE}.tmp"
  cat > "${tmp_cfg}" <<EOF
{
  "log": { "level": "warn", "timestamp": true },
  "dns": {
    "servers": [
      { "tag": "dns-cf", "type": "https", "server": "1.1.1.1" },
      { "tag": "dns-google", "type": "https", "server": "8.8.8.8" },
      { "tag": "dns-local", "type": "local" }
    ],
    "rules": [
      { "domain_suffix": ["gstatic.com", "google.com", "googleapis.com", "youtube.com", "googlevideo.com"], "action": "route", "server": "dns-google" }
    ],
    "final": "dns-cf"
  },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-reality",
      "listen": "::",
      "listen_port": ${VLESS_PORT},
      "tcp_fast_open": true,
      "users": [{ "uuid": "${UUID}", "flow": "xtls-rprx-vision" }],
      "tls": {
        "enabled": true,
        "server_name": "${REALITY_SNI}",
        "reality": {
          "enabled": true,
          "handshake": { "server": "${REALITY_SNI}", "server_port": 443 },
          "private_key": "${PRIVATE_KEY}",
          "short_id": ["${SHORT_ID}"]
        }
      }
    },
    {
      "type": "hysteria2",
      "tag": "hysteria2",
      "listen": "::",
      "listen_port": ${HY2_PORT},
      "users": [{ "name": "default", "password": "${HY2_PASS}" }],
      "ignore_client_bandwidth": ${hy2_ignore_bw},
      ${hy2_obfs_json}
      "masquerade": "https://${SELF_SNI}",
      "tls": {
        "enabled": true,
        "alpn": ["h3"],
        "certificate_path": "${active_cert}",
        "key_path": "${active_key}"
      }
    },
    {
      "type": "tuic",
      "tag": "tuic",
      "listen": "::",
      "listen_port": ${TUIC_PORT},
      "users": [{ "uuid": "${UUID}", "password": "${TUIC_PASS}" }],
      "congestion_control": "bbr",
      "zero_rtt_handshake": true,
      "tls": {
        "enabled": true,
        "alpn": ["h3"],
        "certificate_path": "${active_cert}",
        "key_path": "${active_key}"
      }
    },
    {
      "type": "anytls",
      "tag": "anytls",
      "listen": "::",
      "listen_port": ${ANYTLS_PORT},
      "tcp_fast_open": true,
      "users": [{ "name": "default", "password": "${ANYTLS_PASS}" }],
      "padding_scheme": [
        "stop=8",
        "0=30-30",
        "1=100-400",
        "2=400-500,c,500-1000,c,500-1000,c,500-1000,c,500-1000",
        "3=9-9,500-1000",
        "4=500-1000",
        "5=500-1000",
        "6=500-1000",
        "7=500-1000"
      ],
      "tls": {
        "enabled": true,
        "server_name": "${active_sni}",
        "certificate_path": "${active_cert}",
        "key_path": "${active_key}"
      }
    }
${cdn_inbound_json}
  ],
${warp_endpoints_json}
  "outbounds": [{ "type": "direct", "tag": "direct" }],
  "route": {
    "default_domain_resolver": {
      "server": "dns-cf",
      "strategy": "prefer_ipv4"
    },
    "rules": [
      { "action": "sniff" },
      { "protocol": "bittorrent", "action": "reject" },
      { "ip_is_private": true, "action": "reject" },
      ${warp_route_rule}
      { "action": "resolve", "strategy": "prefer_ipv4" },
      { "ip_is_private": true, "action": "reject" }
    ],
    "final": "direct"
  }
}
EOF
  if ! "${BIN_PATH}" check -c "${tmp_cfg}"; then
    rm -f "${tmp_cfg}"
    err "sing-box 配置校验未通过，已保留原可用配置未改动"
    exit 1
  fi
  chmod 600 "${tmp_cfg}"
  mv -f "${tmp_cfg}" "${CONFIG_FILE}"

  # 4. 节点命名与参数拼接（自动按地区代码生成国旗 Emoji，简洁明了）
  local flag
  flag="$(country_to_flag "${NODE_PREFIX}")"
  local n_vless="${flag} Reality-日常稳定"
  local n_hy2_home="${flag} Hy2-家宽极速"
  local n_hy2="${flag} Hy2-自适应"
  local n_tuic="${flag} TUIC-秒开备用"
  local n_anytls="${flag} AnyTLS-抗封备用"
  local n_vless_v6="${flag} Reality-IPv6晚高峰"
  local n_hy2_v6="${flag} Hy2-IPv6极速"
  local n_cdn="${flag} CDN-复活备用"
  local cdn_client_host="${CDN_EDGE_HOST:-${CDN_DOMAIN}}"
  local cdn_uri_host="${cdn_client_host}"
  if [[ "${cdn_client_host}" == *:* && "${cdn_client_host}" != \[*\] ]]; then
    cdn_uri_host="[${cdn_client_host}]"
  fi

  local mport_q="" obfs_q="" bw_q="" home_bw_q=""
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    mport_q="&mport=${HY2_HOP_START}-${HY2_HOP_END}"
  fi
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    obfs_q="&obfs=salamander&obfs-password=${HY2_OBFS_PASS}"
  fi
  if [[ "${HY2_HOME_ENABLE:-1}" != "1" && "${HY2_CC_MODE:-bbr}" == "brutal" ]]; then
    bw_q="&upmbps=${HY2_UP_MBPS}&downmbps=${HY2_DOWN_MBPS}"
  fi
  home_bw_q="&upmbps=${HY2_UP_MBPS}&downmbps=${HY2_DOWN_MBPS}"

  # 5. Shadowrocket 链接与 Base64 订阅（绑定真证书后自动取消 insecure；支持 Hy2 自适应 BBR + 家宽 Brutal 双节点同端口共存；客户端 Reality 关闭 TFO 防校园网/移动网握手黑洞）
  cat > "${LINKS_FILE}" <<EOF
vless://${UUID}@${client_host}:${VLESS_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#$(urlencode "${n_vless}")
EOF
  if [[ "${HY2_HOME_ENABLE:-1}" == "1" ]]; then
    cat >> "${LINKS_FILE}" <<EOF
hysteria2://${HY2_PASS}@${client_host}:${HY2_PORT}?${sr_insecure_q}sni=${active_sni}${mport_q}${home_bw_q}${obfs_q}#$(urlencode "${n_hy2_home}")
EOF
  fi
  cat >> "${LINKS_FILE}" <<EOF
hysteria2://${HY2_PASS}@${client_host}:${HY2_PORT}?${sr_insecure_q}sni=${active_sni}${mport_q}${bw_q}${obfs_q}#$(urlencode "${n_hy2}")
tuic://${UUID}:${TUIC_PASS}@${client_host}:${TUIC_PORT}?congestion_control=bbr&alpn=h3&sni=${active_sni}&udp_relay_mode=native&reduce_rtt=1${sr_tuic_insecure_q}#$(urlencode "${n_tuic}")
anytls://${ANYTLS_PASS}@${client_host}:${ANYTLS_PORT}/?sni=${active_sni}${sr_any_insecure_q}#$(urlencode "${n_anytls}")
EOF

  local has_v6="0"
  if [[ "${IPV6_NODES_ENABLE}" == "1" && -n "${SERVER_IPV6}" ]]; then
    has_v6="1"
    cat >> "${LINKS_FILE}" <<EOF
vless://${UUID}@[${SERVER_IPV6}]:${VLESS_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#$(urlencode "${n_vless_v6}")
hysteria2://${HY2_PASS}@[${SERVER_IPV6}]:${HY2_PORT}?${sr_insecure_q}sni=${active_sni}${mport_q}${bw_q}${obfs_q}#$(urlencode "${n_hy2_v6}")
EOF
  fi
  if [[ "${cdn_active}" == "1" ]]; then
    cat >> "${LINKS_FILE}" <<EOF
vless://${active_cdn_uuid}@${cdn_uri_host}:${CDN_PORT}?encryption=none&security=tls&sni=${CDN_DOMAIN}&fp=chrome&type=ws&host=${CDN_DOMAIN}&path=$(urlencode "${CDN_WS_PATH}")#$(urlencode "${n_cdn}")
EOF
  fi
  base64 -w 0 "${LINKS_FILE}" > "${SUB_FILE}" 2>/dev/null || base64 "${LINKS_FILE}" | tr -d '\n' > "${SUB_FILE}"
  chmod 600 "${LINKS_FILE}" "${SUB_FILE}"

  # 6. Clash Verge Rev / Mihomo YAML（全字段加引号防纯数字 short-id/密码类型误判，DNS 仅绑定本机 127.0.0.1，极简无套娃分组）
  cat > "${CLASH_FILE}" <<EOF
mixed-port: 7897
allow-lan: false
mode: rule
log-level: info
ipv6: true
unified-delay: true
tcp-concurrent: true
find-process-mode: strict

dns:
  enable: true
  listen: 127.0.0.1:1053
  ipv6: true
  respect-rules: true
  cache-algorithm: arc
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - "+.lan"
    - "+.local"
    - "+.msftconnecttest.com"
    - "+.msftncsi.com"
    - "localhost.ptlogin2.qq.com"
    - "localhost.sec.qq.com"
    - "localhost.work.weixin.qq.com"
    - "+.in-addr.arpa"
    - "+.ip6.arpa"
    - "time.*.com"
    - "pool.ntp.org"
  default-nameserver: [223.5.5.5, 119.29.29.29]
  proxy-server-nameserver: [https://223.5.5.5/dns-query, https://doh.pub/dns-query]
  direct-nameserver: [https://223.5.5.5/dns-query, https://doh.pub/dns-query]
  direct-nameserver-follow-policy: true
  nameserver-policy:
    "geosite:cn,private": [https://223.5.5.5/dns-query, https://doh.pub/dns-query]
  nameserver: [https://1.1.1.1/dns-query, https://8.8.8.8/dns-query]

proxies:
  - name: "${n_vless}"
    type: vless
    server: "${client_host}"
    port: ${VLESS_PORT}
    uuid: "${UUID}"
    network: tcp
    udp: true
    tfo: false
    tls: true
    flow: xtls-rprx-vision
    servername: "${REALITY_SNI}"
    reality-opts:
      public-key: "${PUBLIC_KEY}"
      short-id: "${SHORT_ID}"
    client-fingerprint: chrome
EOF

  if [[ "${HY2_HOME_ENABLE:-1}" == "1" ]]; then
    cat >> "${CLASH_FILE}" <<EOF

  - name: "${n_hy2_home}"
    type: hysteria2
    server: "${client_host}"
    port: ${HY2_PORT}
EOF
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      echo "    ports: \"${HY2_HOP_START}-${HY2_HOP_END}\"" >> "${CLASH_FILE}"
    fi
    cat >> "${CLASH_FILE}" <<EOF
    up: "${HY2_UP_MBPS} Mbps"
    down: "${HY2_DOWN_MBPS} Mbps"
    password: "${HY2_PASS}"
EOF
    if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
      echo "    obfs: salamander" >> "${CLASH_FILE}"
      echo "    obfs-password: \"${HY2_OBFS_PASS}\"" >> "${CLASH_FILE}"
    fi
    cat >> "${CLASH_FILE}" <<EOF
    sni: "${active_sni}"
    skip-cert-verify: ${clash_skip_verify}
    alpn: [h3]
EOF
  fi

  cat >> "${CLASH_FILE}" <<EOF

  - name: "${n_hy2}"
    type: hysteria2
    server: "${client_host}"
    port: ${HY2_PORT}
EOF
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    echo "    ports: \"${HY2_HOP_START}-${HY2_HOP_END}\"" >> "${CLASH_FILE}"
  fi
  if [[ "${HY2_HOME_ENABLE:-1}" != "1" && "${HY2_CC_MODE:-bbr}" == "brutal" ]]; then
    cat >> "${CLASH_FILE}" <<EOF
    up: "${HY2_UP_MBPS} Mbps"
    down: "${HY2_DOWN_MBPS} Mbps"
EOF
  fi
  cat >> "${CLASH_FILE}" <<EOF
    password: "${HY2_PASS}"
EOF
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    echo "    obfs: salamander" >> "${CLASH_FILE}"
    echo "    obfs-password: \"${HY2_OBFS_PASS}\"" >> "${CLASH_FILE}"
  fi
  cat >> "${CLASH_FILE}" <<EOF
    sni: "${active_sni}"
    skip-cert-verify: ${clash_skip_verify}
    alpn: [h3]

  - name: "${n_tuic}"
    type: tuic
    server: "${client_host}"
    port: ${TUIC_PORT}
    uuid: "${UUID}"
    password: "${TUIC_PASS}"
    alpn: [h3]
    reduce-rtt: true
    udp-relay-mode: native
    congestion-controller: bbr
    sni: "${active_sni}"
    skip-cert-verify: ${clash_skip_verify}

  - name: "${n_anytls}"
    type: anytls
    server: "${client_host}"
    port: ${ANYTLS_PORT}
    password: "${ANYTLS_PASS}"
    client-fingerprint: chrome
    udp: true
    tfo: false
    min-idle-session: 0
    idle-session-check-interval: 30
    idle-session-timeout: 30
    sni: "${active_sni}"
    skip-cert-verify: ${clash_skip_verify}
EOF

  local auto_names="\"${n_vless}\", \"${n_hy2}\", \"${n_tuic}\", \"${n_anytls}\""
  local all_names="\"${n_vless}\""
  if [[ "${HY2_HOME_ENABLE:-1}" == "1" ]]; then
    all_names="${all_names}, \"${n_hy2_home}\""
  fi
  all_names="${all_names}, \"${n_hy2}\", \"${n_tuic}\", \"${n_anytls}\""
  if [[ "${has_v6}" == "1" ]]; then
    auto_names="${auto_names}, \"${n_vless_v6}\", \"${n_hy2_v6}\""
    all_names="${all_names}, \"${n_vless_v6}\", \"${n_hy2_v6}\""
    cat >> "${CLASH_FILE}" <<EOF

  - name: "${n_vless_v6}"
    type: vless
    server: "${SERVER_IPV6}"
    port: ${VLESS_PORT}
    uuid: "${UUID}"
    network: tcp
    udp: true
    tfo: false
    tls: true
    flow: xtls-rprx-vision
    servername: "${REALITY_SNI}"
    reality-opts:
      public-key: "${PUBLIC_KEY}"
      short-id: "${SHORT_ID}"
    client-fingerprint: chrome

  - name: "${n_hy2_v6}"
    type: hysteria2
    server: "${SERVER_IPV6}"
    port: ${HY2_PORT}
EOF
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      echo "    ports: \"${HY2_HOP_START}-${HY2_HOP_END}\"" >> "${CLASH_FILE}"
    fi
    if [[ "${HY2_HOME_ENABLE:-1}" != "1" && "${HY2_CC_MODE:-bbr}" == "brutal" ]]; then
      cat >> "${CLASH_FILE}" <<EOF
    up: "${HY2_UP_MBPS} Mbps"
    down: "${HY2_DOWN_MBPS} Mbps"
EOF
    fi
    cat >> "${CLASH_FILE}" <<EOF
    password: "${HY2_PASS}"
EOF
    if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
      echo "    obfs: salamander" >> "${CLASH_FILE}"
      echo "    obfs-password: \"${HY2_OBFS_PASS}\"" >> "${CLASH_FILE}"
    fi
    cat >> "${CLASH_FILE}" <<EOF
    sni: "${active_sni}"
    skip-cert-verify: ${clash_skip_verify}
    alpn: [h3]
EOF
  fi

  if [[ "${cdn_active}" == "1" ]]; then
    all_names="${all_names}, \"${n_cdn}\""
    cat >> "${CLASH_FILE}" <<EOF

  - name: "${n_cdn}"
    type: vless
    server: "${cdn_client_host}"
    port: ${CDN_PORT}
    uuid: "${active_cdn_uuid}"
    network: ws
    udp: false
    tls: true
    servername: "${CDN_DOMAIN}"
    skip-cert-verify: false
    client-fingerprint: chrome
    ws-opts:
      path: "${CDN_WS_PATH}"
      headers:
        Host: "${CDN_DOMAIN}"
EOF
  fi

  cat >> "${CLASH_FILE}" <<EOF

proxy-groups:
  - name: "🚀 节点选择"
    type: select
    proxies: [${all_names}, "⚡ 自动测速", "DIRECT"]
  - name: "⚡ 自动测速"
    type: url-test
    url: "https://www.gstatic.com/generate_204"
    interval: 600
    tolerance: 30
    lazy: true
    proxies: [${auto_names}]

rules:
  - IP-CIDR,${SERVER_IP}/32,DIRECT,no-resolve
$(if [[ -n "${SERVER_IPV6:-}" ]]; then printf '  - IP-CIDR6,%s/128,DIRECT,no-resolve' "${SERVER_IPV6}"; fi)
  - IP-CIDR,1.1.1.1/32,🚀 节点选择,no-resolve
  - IP-CIDR,8.8.8.8/32,🚀 节点选择,no-resolve
  - GEOIP,LAN,DIRECT,no-resolve
  - GEOIP,CN,DIRECT,no-resolve
  - MATCH,DIRECT
EOF
  chmod 600 "${CLASH_FILE}"
}

reload_sing_box() {
  if systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
    systemctl reload "${SERVICE_NAME}" 2>/dev/null || systemctl restart "${SERVICE_NAME}"
  else
    systemctl restart "${SERVICE_NAME}"
  fi
}

restart_sub_if_enabled() {
  if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null || systemctl is-enabled --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then
    systemctl restart "${SUB_SERVICE_NAME}"
    return 0
  fi
  return 1
}

cleanup_legacy_cli() {
  local self_path
  self_path="$(readlink -f "$0" 2>/dev/null || echo "$0")"
  if [[ -f "${self_path}" && "${self_path}" != "${CLI_PATH}" ]]; then
    install -m 755 "${self_path}" "${CLI_PATH}"
  elif [[ ! -f "${CLI_PATH}" && -f "${LEGACY_CLI_PATH}" ]]; then
    install -m 755 "${LEGACY_CLI_PATH}" "${CLI_PATH}"
  fi
  if [[ -e "${LEGACY_CLI_PATH}" && "${LEGACY_CLI_PATH}" != "${CLI_PATH}" ]]; then
    rm -f "${LEGACY_CLI_PATH}"
    info "已自动移除旧快捷命令 ${LEGACY_CLI_PATH}，统一使用 ${GREEN}sb${NC}"
  fi
}

setup_systemd() {
  local soft_mode="${1:-}"
  write_sub_server
  # 若用户此前在菜单 4->2 手动关闭并禁用了订阅服务，则升级/重载时尊重该开关，不擅自重启
  local sub_was_disabled="0"
  if [[ -f "${SUB_SERVICE_PATH}" ]] && ! systemctl is-enabled --quiet "${SUB_SERVICE_NAME}" 2>/dev/null && ! systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then
    sub_was_disabled="1"
  fi
  local new_svc new_sub_svc need_restart=0
  new_svc="[Unit]
Description=VPS sing-box Service
After=network-online.target nss-lookup.target
Wants=network-online.target

[Service]
Type=simple
ExecStartPre=${CLI_PATH} --apply-hop
ExecStart=${BIN_PATH} run -c ${CONFIG_FILE}
ExecReload=/bin/kill -HUP \$MAINPID
Restart=on-failure
RestartSec=3s
LimitNOFILE=1048576
TasksMax=infinity
OOMScoreAdjust=-500
MemoryHigh=75%

[Install]
WantedBy=multi-user.target"

  new_sub_svc="[Unit]
Description=VPS Subscription HTTP Server
After=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 ${SUB_PY}
Restart=on-failure
RestartSec=3s
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectControlGroups=true
ReadOnlyPaths=${BASE_DIR}
CacheDirectory=vps-sub
CacheDirectoryMode=0700
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX AF_NETLINK
MemoryMax=128M
TasksMax=32

[Install]
WantedBy=multi-user.target"

  if [[ ! -f "${SERVICE_PATH}" ]] || [[ "$(cat "${SERVICE_PATH}")" != "${new_svc}" ]]; then
    printf '%s\n' "${new_svc}" > "${SERVICE_PATH}"
    need_restart=1
  fi
  if [[ ! -f "${SUB_SERVICE_PATH}" ]] || [[ "$(cat "${SUB_SERVICE_PATH}")" != "${new_sub_svc}" ]]; then
    printf '%s\n' "${new_sub_svc}" > "${SUB_SERVICE_PATH}"
    need_restart=1
  fi

  systemctl daemon-reload
  systemctl enable "${SERVICE_NAME}" >/dev/null 2>&1
  if [[ "${sub_was_disabled}" == "0" ]]; then
    systemctl enable "${SUB_SERVICE_NAME}" >/dev/null 2>&1
  fi

  if [[ "${soft_mode}" == "--no-reload" && "${need_restart}" == "0" ]] && systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
    if [[ "${sub_was_disabled}" == "0" ]]; then
      systemctl restart "${SUB_SERVICE_NAME}"
    fi
  elif [[ "${soft_mode}" == "--soft" && "${need_restart}" == "0" ]] && systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
    reload_sing_box
    if [[ "${sub_was_disabled}" == "0" ]]; then
      systemctl restart "${SUB_SERVICE_NAME}"
    fi
  else
    systemctl restart "${SERVICE_NAME}"
    if [[ "${sub_was_disabled}" == "0" ]]; then
      systemctl restart "${SUB_SERVICE_NAME}"
    fi
  fi
  sleep 1
  systemctl is-active --quiet "${SERVICE_NAME}" || { err "sing-box 启动失败，请运行 journalctl -u ${SERVICE_NAME} -n 20"; exit 1; }
  if [[ "${sub_was_disabled}" == "0" ]]; then
    systemctl is-active --quiet "${SUB_SERVICE_NAME}" || warn "订阅服务未启动，请检查 journalctl -u ${SUB_SERVICE_NAME} -n 10"
    mkdir -p /var/cache/vps-sub && chmod 700 /var/cache/vps-sub
    python3 "${SUB_PY}" --warm-policy >/dev/null 2>&1 || true
  else
    info "检测到订阅服务此前已手动关闭，本次更新保持关闭状态（如需开启请进菜单 4 -> 1）"
  fi
  if command -v crontab >/dev/null 2>&1; then
    ensure_cert_watchdog_cron >/dev/null 2>&1 || true
  fi
}

show_nodes() {
  load_env || return 1
  local sub_scheme="http" sub_host="${SERVER_IP}" tls_status="${YELLOW}自签模式 (无域名)${NC}" active_sni="${SELF_SNI}"
  if [[ -n "${TLS_DOMAIN:-}" && -s "${TLS_CERT_FILE}" && -s "${TLS_KEY_FILE}" ]]; then
    sub_scheme="https"
    sub_host="${TLS_DOMAIN}"
    tls_status="${GREEN}真证书已启用 (${TLS_DOMAIN} | HTTPS 加密订阅 + 严格验签)${NC}"
    active_sni="${TLS_DOMAIN}"
  fi
  local sub_auto="${sub_scheme}://${sub_host}:${SUB_PORT}/${SUB_TOKEN}"
  local sub_clash="${sub_auto}/clash.yaml"
  local sub_sr="${sub_auto}/sub.txt"
  local flag
  flag="$(country_to_flag "${NODE_PREFIX}")"
  local default_sub_name="${flag} ${PROVIDER_NAME:-VPS}"
  local display_name="${SUB_NAME:-${default_sub_name}}"
  local sr_qr="sub://$(printf '%s' "${sub_auto}" | base64 -w 0 2>/dev/null || printf '%s' "${sub_auto}" | base64 | tr -d '\n')#$(urlencode "${display_name}")"

  echo ""
  echo -e "${CYAN}=================== 多设备一键聚合订阅 (${SCRIPT_VERSION}) ===================${NC}"
  echo -e "${GREEN}★ 通用自适应聚合订阅（Windows/Mac Clash & iPhone 小火箭全用这 1 个，自动识别客户端并自动命名）:${NC}"
  echo -e "  ${YELLOW}${sub_auto}${NC}"
  echo -e "  订阅名称  : ${GREEN}${display_name}${NC} (自动每 24h 刷新 | 附带实时流量进度条)"
  echo -e "  Clash 兼容: ${sub_clash}"
  echo -e "  小火箭兼容: ${sub_sr}"
  echo ""
  echo -e "${CYAN}------------------------- 节点与提速参数 -------------------------${NC}"
  echo -e "TLS 域名真证书  : ${tls_status}"
  echo -e "地区 / 运营商   : ${GREEN}${flag} ${NODE_PREFIX} / ${PROVIDER_NAME:-VPS}${NC} | BDP: ${GREEN}${BDP_PROFILE}${NC} | IPv4: ${GREEN}${SERVER_IP}${NC}"
  if [[ "${IPV6_NODES_ENABLE}" == "1" && -n "${SERVER_IPV6}" ]]; then
    echo -e "IPv6 晚高峰通道 : ${GREEN}已开启${NC} (${SERVER_IPV6})"
  else
    echo -e "IPv6 晚高峰通道 : 未启用"
  fi
  echo -e "1) ${flag} Reality-日常稳定 : TCP ${GREEN}${VLESS_PORT}${NC} (SNI: ${REALITY_SNI}，校园网/日常主力)"
  if [[ "${HY2_HOME_ENABLE:-1}" == "1" ]]; then
    echo -e "2) ${flag} Hy2-家宽极速     : UDP ${GREEN}${HY2_PORT}${NC} | 家宽专享 Brutal ${GREEN}${HY2_UP_MBPS}/${HY2_DOWN_MBPS} Mbps${NC} | 跳跃:${HY2_HOP_ENABLE}(${HY2_HOP_START}-${HY2_HOP_END})"
  fi
  echo -e "3) ${flag} Hy2-自适应       : UDP ${GREEN}${HY2_PORT}${NC} | 拥塞:${GREEN}自适应 BBR${NC} (校园网/5G 不丢包) | 混淆:${HY2_OBFS_ENABLE}"
  echo -e "4) ${flag} TUIC-秒开备用    : UDP ${GREEN}${TUIC_PORT}${NC} (BBR / 0-RTT)"
  echo -e "5) ${flag} AnyTLS-抗封备用  : TCP ${GREEN}${ANYTLS_PORT}${NC} (SNI: ${active_sni})"
  if [[ "${CDN_ENABLE:-0}" == "1" && -n "${CDN_DOMAIN:-}" ]]; then
    echo -e "6) ${flag} CDN-复活备用     : TCP ${GREEN}${CDN_PORT}${NC} (CF 橙云: ${CDN_DOMAIN} | WS 兜底，平时不参与测速)"
  else
    echo -e "Cloudflare CDN 复活甲: 未开启（如需防直连失联兜底，可在菜单 11 开启）"
  fi
  if [[ "${WARP_ENABLE}" == "1" ]]; then
    echo -e "WARP AI/流媒体解锁: ${GREEN}已开启${NC} (Endpoint: ${WARP_ENDPOINT}:2408)"
  else
    echo -e "WARP AI/流媒体解锁: 关闭 (原生直出)"
  fi
  echo -e "聚合订阅服务端口  : TCP ${GREEN}${SUB_PORT}${NC}"
  echo ""
  if command -v qrencode >/dev/null 2>&1; then
    echo -e "${CYAN}>>> iPhone 小火箭「扫码一键导入聚合订阅」<<<${NC}"
    qrencode -t ANSIUTF8 "${sr_qr}"
  fi
}

classify_route() {
  local out="$1"
  if echo "${out}" | grep -qE "59\.43\."; then echo "电信 CN2 GIA/GT (优质)"
  elif echo "${out}" | grep -qE "202\.97\."; then echo "电信 163 骨干网 (普通)"
  elif echo "${out}" | grep -qE "218\.105\.|210\.51\.|9929"; then echo "联通 AS9929 (优质)"
  elif echo "${out}" | grep -qE "219\.158\."; then echo "联通 4837 (普通/良好)"
  elif echo "${out}" | grep -qE "223\.120\.|221\.183\."; then echo "移动 CMI/CMIN2 (直连/良好)"
  else echo "国际中转/普通线路"
  fi
}

do_check() {
  echo ""
  echo -e "${CYAN}=================== VPS 一键精准网络体检 ===================${NC}"
  # 1. 内核与加速参数
  echo -e "${YELLOW}[1/4] 系统与内核调优状态${NC}"
  echo "  内核版本 : $(uname -r) ($(uname -m))"
  echo "  拥塞控制 : $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo unknown) | 队列: $(sysctl -n net.core.default_qdisc 2>/dev/null || echo unknown)"
  echo "  缓冲上限 : rmem_max=$(( $(sysctl -n net.core.rmem_max 2>/dev/null || echo 0) / 1048576 ))MB / wmem_max=$(( $(sysctl -n net.core.wmem_max 2>/dev/null || echo 0) / 1048576 ))MB"
  if [[ -f "${ENV_FILE}" ]]; then
    # shellcheck disable=SC1090
    source "${ENV_FILE}"
    local sni_code
    sni_code="$(curl -4 -sI --tlsv1.3 --http2 --max-time 3 -o /dev/null -w '%{http_code}' "https://${REALITY_SNI:-www.apple.com}" 2>/dev/null || echo 000)"
    echo "  伪装 SNI : ${REALITY_SNI:-www.apple.com} (TLS 1.3 + H2 状态: HTTP ${sni_code})"
  fi

  # 2. 双栈 IP 与归属
  echo -e "\n${YELLOW}[2/4] 公网双栈与归属信息${NC}"
  local ip4 ip6 ipinfo
  ip4="$(detect_ipv4)"
  ip6="$(detect_ipv6)"
  ipinfo="$(curl -4 -fsSL --max-time 6 https://ipinfo.io/json 2>/dev/null || true)"
  if [[ -n "${ipinfo}" ]]; then
    echo "  IPv4 地址: ${ip4} ($(echo "${ipinfo}" | jq -r '[.country, .city, .org] | join(" / ")' 2>/dev/null || echo unknown))"
  else
    echo "  IPv4 地址: ${ip4:-无}"
  fi
  if [[ -f "${ENV_FILE}" ]]; then
    # shellcheck disable=SC1090
    source "${ENV_FILE}"
    if [[ -n "${ip4}" && -n "${SERVER_IP:-}" && "${ip4}" != "${SERVER_IP}" ]]; then
      echo -e "  ${RED}[警告] 检测到本机公网 IPv4 已从 ${SERVER_IP} 变更为 ${ip4}！请执行 sb --upgrade 或菜单 8 自动同步节点地址！${NC}"
    fi
    if [[ -n "${ip6}" && -n "${SERVER_IPV6:-}" && "${ip6}" != "${SERVER_IPV6}" ]]; then
      echo -e "  ${YELLOW}[提示] 检测到本机公网 IPv6 已从 ${SERVER_IPV6} 变更为 ${ip6}，建议执行菜单 8 同步。${NC}"
    fi
  fi
  echo "  IPv6 地址: ${ip6:-无 (仅 IPv4)}"

  # 3. AI 与流媒体原生解锁探测
  echo -e "\n${YELLOW}[3/4] AI 与流媒体原生解锁检测 (IPv4 直出)${NC}"
  local need_warp=0
  local code_oai code_gem code_cla code_nf1 code_nf2
  code_oai="$(curl -4 -s -o /dev/null -w '%{http_code}' --max-time 6 -A 'Mozilla/5.0' https://chatgpt.com 2>/dev/null || echo 000)"
  code_gem="$(curl -4 -s -o /dev/null -w '%{http_code}' --max-time 6 -A 'Mozilla/5.0' https://gemini.google.com 2>/dev/null || echo 000)"
  code_cla="$(curl -4 -s -o /dev/null -w '%{http_code}' --max-time 6 -A 'Mozilla/5.0' https://claude.ai 2>/dev/null || echo 000)"
  code_nf1="$(curl -4 -sL -o /dev/null -w '%{http_code}' --max-time 6 -A 'Mozilla/5.0' https://www.netflix.com/title/81280792 2>/dev/null || echo 000)"
  code_nf2="$(curl -4 -sL -o /dev/null -w '%{http_code}' --max-time 6 -A 'Mozilla/5.0' https://www.netflix.com/title/70143836 2>/dev/null || echo 000)"

  if [[ "${code_oai}" == "200" || "${code_oai}" == "301" || "${code_oai}" == "302" || "${code_oai}" == "307" ]]; then
    echo -e "  ChatGPT  : ${GREEN}原生可访问${NC} (HTTP ${code_oai})"
  else
    echo -e "  ChatGPT  : ${RED}受限/风控${NC} (HTTP ${code_oai})"; need_warp=1
  fi
  if [[ "${code_gem}" == "200" || "${code_gem}" == "301" || "${code_gem}" == "302" ]]; then
    echo -e "  Gemini   : ${GREEN}原生可访问${NC} (HTTP ${code_gem})"
  else
    echo -e "  Gemini   : ${RED}受限${NC} (HTTP ${code_gem})"; need_warp=1
  fi
  if [[ "${code_cla}" == "200" || "${code_cla}" == "301" || "${code_cla}" == "302" || "${code_cla}" == "307" ]]; then
    echo -e "  Claude   : ${GREEN}原生可访问${NC} (HTTP ${code_cla})"
  else
    echo -e "  Claude   : ${YELLOW}可能风控/需验证${NC} (HTTP ${code_cla})"
  fi
  if [[ "${code_nf2}" == "200" ]]; then
    echo -e "  Netflix  : ${GREEN}完整解锁非自制剧${NC}"
  elif [[ "${code_nf1}" == "200" ]]; then
    echo -e "  Netflix  : ${YELLOW}仅解锁自制剧${NC}"
  else
    echo -e "  Netflix  : ${RED}未解锁${NC} (HTTP ${code_nf1}/${code_nf2})"
  fi

  # 4. 三网回程路由 + 丢包 + 国际出口单线程测速
  echo -e "\n${YELLOW}[4/4] 三网回程路由、延迟丢包与单线程出口测速${NC}"
  local targets=("广州电信|202.96.128.86" "上海联通|210.22.70.3" "北京移动|221.179.155.161")
  local item label tip tr_out rtype ping_raw loss avg ping_stat
  for item in "${targets[@]}"; do
    label="${item%%|*}"
    tip="${item##*|}"
    ping_raw="$(ping -4 -c 4 -i 0.3 -W 2 "${tip}" 2>/dev/null || true)"
    loss="$(echo "${ping_raw}" | grep -oE '[0-9]+(\.[0-9]+)?% packet loss' | head -n 1 | awk '{print $1}' || true)"
    avg="$(echo "${ping_raw}" | awk -F'/' '/rtt|round-trip/ {printf "%.1fms", $5}' || true)"
    if [[ -n "${avg}" ]]; then
      ping_stat="丢包:${loss:-0%} 均延:${avg}"
    elif [[ -n "${loss}" ]]; then
      ping_stat="丢包:${loss} (目标禁Ping或超时)"
    else
      ping_stat="ping超时"
    fi
    if command -v traceroute >/dev/null 2>&1; then
      tr_out="$(traceroute -4 -n -m 12 -w 1 -q 1 "${tip}" 2>/dev/null || true)"
      rtype="$(classify_route "${tr_out}")"
    else
      rtype="未装traceroute"
    fi
    echo "  ${label} (${tip}): ${rtype} | ${ping_stat}"
  done

  local dl_bps dl_mbps
  dl_bps="$(curl -4 -s -o /dev/null -w '%{speed_download}' --max-time 12 'https://speed.cloudflare.com/__down?bytes=25000000' 2>/dev/null || echo 0)"
  dl_mbps="$(python3 -c "print(f'{float(${dl_bps})*8/1000000:.1f}')" 2>/dev/null || echo 0)"
  echo -e "  Cloudflare 25MB 单线程测速: ${GREEN}${dl_mbps} Mbps${NC}"

  # 总结优化建议
  echo -e "\n${CYAN}>>> 针对本机的优化建议 <<<${NC}"
  if [[ "${need_warp}" == "1" ]]; then
    echo -e "  • ${YELLOW}检测到部分 AI 原生受限，建议在菜单按 6 开启原生 WARP 分流解锁。${NC}"
  else
    echo -e "  • ${GREEN}AI 原生解锁干净，无需开启 WARP（原生直出延迟最低）。${NC}"
  fi
  if [[ -n "${ip6}" ]]; then
    echo -e "  • ${GREEN}本机支持公网 IPv6，晚高峰建议优先测试「IPv6晚高峰 / Hy2-IPv6极速」节点。${NC}"
  fi
  echo -e "  • 若校园网/运营商屏蔽 UDP，请直接在客户端主分组切换到「Reality-日常稳定」(TCP)；如仍受限可进菜单 5 开启 Hy2 Salamander 混淆。"
}

do_self_update() {
  local latest_sha fetch_url tmp_script
  latest_sha="$(curl -fsSL --max-time 8 "https://github.com/${REPO_SLUG}/commits/main.atom" 2>/dev/null \
    | grep -oE 'Commit/[0-9a-f]{40}' | head -n 1 | cut -d'/' -f2 || true)"
  if [[ -n "${latest_sha}" ]]; then
    fetch_url="https://raw.githubusercontent.com/${REPO_SLUG}/${latest_sha}/vps/vps.sh"
    info "正在从 GitHub 实时拉取最新版 sb 管理脚本 (commit ${latest_sha:0:7})..."
  else
    fetch_url="${REPO_RAW_URL}"
    info "正在从 GitHub 拉取最新版 sb 管理脚本 (${fetch_url})..."
  fi
  tmp_script="$(mktemp)"
  if ! curl -fsSL --max-time 15 "${fetch_url}" -o "${tmp_script}"; then
    rm -f "${tmp_script}"
    err "拉取新脚本失败，请检查 VPS 网络"
    return 1
  fi
  if ! bash -n "${tmp_script}"; then
    rm -f "${tmp_script}"
    err "下载的新脚本语法校验未通过，已中止更新"
    return 1
  fi
  install -m 755 "${tmp_script}" "${CLI_PATH}"
  rm -f "${tmp_script}"
  cleanup_legacy_cli
  info "脚本已更新完毕，正在执行无损同步..."
  exec "${CLI_PATH}" --upgrade
}

do_install() {
  if [[ -f "${ENV_FILE}" ]]; then
    warn "检测到本机已有部署（${ENV_FILE}），重新安装将生成全新端口、密钥与订阅链接（旧设备需重新导入）！"
    local confirm_reinstall
    read -e -r -p "确认清空并全新重装？（若只想保留原配置升级请选 N 并使用菜单 8）[y/N]: " confirm_reinstall
    [[ "${confirm_reinstall,,}" == "y" ]] || { info "已取消重装，原配置未改动"; return 0; }
  fi
  install_deps
  install_sing_box

  SERVER_IP="$(detect_ipv4)"
  [[ -n "${SERVER_IP}" ]] || { err "自动获取公网 IPv4 失败"; exit 1; }
  SERVER_IPV6="$(detect_ipv6)"

  NODE_PREFIX="$(curl -4 -fsSL --max-time 5 https://ipinfo.io/country 2>/dev/null | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]' || true)"
  [[ "${NODE_PREFIX}" =~ ^[A-Z]{2}$ ]] || NODE_PREFIX="SG"
  PROVIDER_NAME="$(detect_provider_name)"
  BDP_PROFILE="asia"
  [[ "${NODE_PREFIX}" =~ ^(US|CA|GB|DE|FR|NL|AU)$ ]] && BDP_PROFILE="us"
  IPV6_NODES_ENABLE="1"
  VLESS_PORT="$(pick_free_port 443)"
  HY2_PORT="$(pick_free_port 34443)"
  TUIC_PORT="$(pick_free_port 44443)"
  ANYTLS_PORT="$(pick_free_port 54443)"
  SUB_PORT="$(pick_free_port 38443)"
  SUB_TOKEN="$(openssl rand -hex 16)"
  REALITY_SNI="$(pick_best_sni)"
  SELF_SNI="www.bing.com"
  TLS_DOMAIN=""
  CDN_ENABLE="0"
  CDN_DOMAIN=""
  CDN_PORT="$(pick_cf_https_port)"
  CDN_WS_PATH="/ws-$(openssl rand -hex 6)"
  CDN_EDGE_HOST=""
  SUB_NAME=""
  TRAFFIC_LIMIT_GB="10240"
  TRAFFIC_RESET_DAY="1"
  TRAFFIC_OFFSET_BYTES="0"
  TRAFFIC_OFFSET_CYCLE=""
  HY2_CC_MODE="bbr"
  HY2_HOME_ENABLE="1"
  HY2_UP_MBPS="80"
  HY2_DOWN_MBPS="300"
  HY2_OBFS_ENABLE="0"
  HY2_OBFS_PASS="$(openssl rand -hex 12)"
  HY2_HOP_ENABLE="1"
  HY2_HOP_START="20000"
  HY2_HOP_END="29999"
  WARP_ENABLE="0"
  WARP_PRIV_KEY=""
  WARP_IPV6=""
  WARP_RESERVED="[0, 0, 0]"
  WARP_ENDPOINT="162.159.192.1"
  WARP_EXTRA_DOMAINS=""
  NOTIFY_ENABLE="0"
  NOTIFY_TYPE=""
  NOTIFY_NODE_LABEL="${NODE_PREFIX}-$(hostname -s 2>/dev/null || echo VPS)"
  NOTIFY_ON_SUCCESS="0"
  NOTIFY_TG_TOKEN=""
  NOTIFY_TG_CHAT_ID=""
  NOTIFY_BARK_URL=""
  NOTIFY_WECOM_URL=""

  tune_bbr
  tune_journald
  ensure_vnstat

  UUID="$("${BIN_PATH}" generate uuid)"
  CDN_UUID="$("${BIN_PATH}" generate uuid)"
  local kp
  kp="$("${BIN_PATH}" generate reality-keypair)"
  PRIVATE_KEY="$(echo "${kp}" | awk '/PrivateKey:/ {print $2}')"
  PUBLIC_KEY="$(echo "${kp}" | awk '/PublicKey:/ {print $2}')"
  SHORT_ID="$(openssl rand -hex 8)"
  HY2_PASS="$(openssl rand -hex 16)"
  TUIC_PASS="$(openssl rand -hex 16)"
  ANYTLS_PASS="$(openssl rand -hex 16)"

  mkdir -p "${BASE_DIR}"
  chmod 700 "${BASE_DIR}"
  openssl req -x509 -nodes -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -keyout "${KEY_FILE}" -out "${CERT_FILE}" -days 3650 -subj "/CN=${SELF_SNI}" >/dev/null 2>&1
  chmod 600 "${KEY_FILE}"

  save_env
  render_configs
  apply_hop
  open_firewall
  cleanup_legacy_cli
  setup_systemd

  info "${SCRIPT_VERSION} 全自动部署完成！以后随时输入 ${GREEN}sb${NC} 打开管理面板。"
  show_nodes
}

do_upgrade() {
  load_env || { do_install; return 0; }
  info "检测到已有部署，执行无损升级至 ${SCRIPT_VERSION}（保留原有端口、密钥与聚合订阅链接）..."
  if ! command -v traceroute >/dev/null 2>&1 || ! command -v vnstat >/dev/null 2>&1; then
    install_deps
  fi
  tune_bbr
  tune_journald
  ensure_vnstat

  # 自动识别运营商名称（如 Oracle / RackNerd，用于「🇸🇬 Oracle」风格订阅命名）
  if [[ -z "${PROVIDER_NAME:-}" ]]; then
    PROVIDER_NAME="$(detect_provider_name)"
    info "已自动识别运营商名称: ${GREEN}$(country_to_flag "${NODE_PREFIX}") ${PROVIDER_NAME}${NC}"
  fi

  # 自动检测公网 IPv4 / IPv6 变化并同步
  local cur_v4 cur_v6
  cur_v4="$(detect_ipv4)"
  if [[ -n "${cur_v4}" && "${cur_v4}" != "${SERVER_IP}" ]]; then
    warn "检测到公网 IPv4 已变更 (${SERVER_IP} -> ${cur_v4})，已自动更新节点地址！（如已绑定域名请同步修改 Cloudflare DNS A 记录）"
    SERVER_IP="${cur_v4}"
  fi
  cur_v6="$(detect_ipv6)"
  if [[ -n "${cur_v6}" && "${cur_v6}" != "${SERVER_IPV6}" ]]; then
    info "检测到公网 IPv6 更新 (${SERVER_IPV6:-无} -> ${cur_v6})，已自动同步"
    SERVER_IPV6="${cur_v6}"
  fi

  local old_cfg_hash="" new_cfg_hash=""
  [[ -f "${CONFIG_FILE}" ]] && old_cfg_hash="$(sha256sum "${CONFIG_FILE}" | awk '{print $1}')"
  save_env
  render_configs
  apply_hop
  open_firewall
  cleanup_legacy_cli
  [[ -f "${CONFIG_FILE}" ]] && new_cfg_hash="$(sha256sum "${CONFIG_FILE}" | awk '{print $1}')"
  if [[ "${old_cfg_hash}" == "${new_cfg_hash}" ]]; then
    setup_systemd --no-reload
  else
    setup_systemd --soft
  fi
  local hy2_desc="自适应 BBR + 家宽极速(${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M)"
  [[ "${HY2_HOME_ENABLE:-1}" != "1" ]] && hy2_desc="自适应 BBR"
  info "无损升级完成！订阅名称: $(country_to_flag "${NODE_PREFIX}") ${SUB_NAME:-${PROVIDER_NAME:-VPS}} | Hy2: ${hy2_desc} | 双栈 IPv6 + BDP(${BDP_PROFILE})。"
  info "快捷管理命令已统一为 ${GREEN}sb${NC}，请直接到 Windows / Mac / iPhone 客户端点击「更新订阅」，无需重新扫码！"
  show_nodes
}

do_warp_manage() {
  load_env || return 1
  echo ""
  echo -e "${CYAN}--- WARP 原生分流解锁（仅将指定域名经 WARP 出口，不改系统路由）---${NC}"
  echo -e "当前状态  : $( [[ "${WARP_ENABLE}" == "1" ]] && echo -e "${GREEN}已开启${NC}" || echo -e "${YELLOW}已关闭${NC}" )"
  echo -e "附加域名  : ${WARP_EXTRA_DOMAINS:-无 (默认解锁 OpenAI/Claude/Gemini/Netflix)}"
  echo "1. 自动注册免费 Cloudflare WARP 账号并开启解锁"
  echo "2. 手动填写已有 WARP WireGuard 密钥并开启"
  echo "3. 关闭 WARP 分流（恢复原生直出）"
  echo "4. 自定义追加走 WARP 的域名后缀（逗号分隔，如 reddit.com,disneyplus.com）"
  echo "0. 返回"
  read -e -r -p "请选择 [0-4]: " wc
  case "${wc}" in
    1)
      info "正在向 Cloudflare WARP API 注册免费 WireGuard 凭证..."
      local wgkp wg_priv wg_pub reg_resp client_id v6_addr res_json
      wgkp="$("${BIN_PATH}" generate wg-keypair)"
      wg_priv="$(echo "${wgkp}" | awk '/PrivateKey:/ {print $2}')"
      wg_pub="$(echo "${wgkp}" | awk '/PublicKey:/ {print $2}')"
      reg_resp="$(curl -fsSL --max-time 15 -X POST "https://api.cloudflareclient.com/v0a2158/reg" \
        -H "Content-Type: application/json" \
        -H "User-Agent: okhttp/3.12.1" \
        -d "{\"key\":\"${wg_pub}\",\"install_id\":\"\",\"fcm_token\":\"\",\"tos\":\"$(date -u +%Y-%m-%dT%H:%M:%S.000Z)\",\"model\":\"PC\",\"serial_number\":\"\",\"locale\":\"en_US\"}" || true)"
      v6_addr="$(echo "${reg_resp}" | jq -r '.config.interface.addresses.v6 // empty' 2>/dev/null || true)"
      client_id="$(echo "${reg_resp}" | jq -r '.config.client_id // empty' 2>/dev/null || true)"
      if [[ -z "${v6_addr}" || -z "${client_id}" ]]; then
        err "自动注册失败（Cloudflare 接口限流或网络异常），可选 2 手动填入 WARP 密钥"
        return 1
      fi
      res_json="$(python3 -c "import base64,sys; b=base64.b64decode(sys.argv[1]); print(list(b[:3]))" "${client_id}")"
      WARP_PRIV_KEY="${wg_priv}"
      WARP_IPV6="${v6_addr}"
      WARP_RESERVED="${res_json}"
      WARP_ENABLE="1"
      save_env; render_configs; reload_sing_box
      info "WARP 原生解锁已热重载开启（IPv6: ${WARP_IPV6}, Reserved: ${WARP_RESERVED}）"
      ;;
    2)
      read -r -s -p "WARP PrivateKey (输入不回显): " WARP_PRIV_KEY; echo ""
      read -e -r -p "WARP 内网 IPv6 (如 2606:4700:...): " WARP_IPV6
      read -e -r -p "WARP Reserved 数组 (如 [12, 34, 56]) [[0, 0, 0]]: " v && WARP_RESERVED="${v:-[0, 0, 0]}"
      read -e -r -p "WARP Endpoint IP [${WARP_ENDPOINT}]: " v && WARP_ENDPOINT="${v:-${WARP_ENDPOINT}}"
      WARP_ENABLE="1"
      save_env; render_configs; reload_sing_box
      info "WARP 原生解锁已热重载开启"
      ;;
    3)
      WARP_ENABLE="0"
      save_env; render_configs; reload_sing_box
      info "已热重载关闭 WARP 分流，恢复原生直出"
      ;;
    4)
      read -e -r -p "追加域名后缀（英文逗号分隔，留空清空附加项）[${WARP_EXTRA_DOMAINS}]: " WARP_EXTRA_DOMAINS
      save_env; render_configs; reload_sing_box
      info "自定义 WARP 域名已热重载生效"
      ;;
    *) ;;
  esac
}

do_sub_manage() {
  load_env || return 1
  local sst="${RED}已关闭${NC}"
  if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then
    sst="${GREEN}运行中${NC}"
  fi
  local flag def_name
  flag="$(country_to_flag "${NODE_PREFIX}")"
  def_name="${flag} ${PROVIDER_NAME:-VPS}"
  echo -e "\n订阅服务状态: ${sst} (端口: ${SUB_PORT} | 自动命名: ${GREEN}${SUB_NAME:-${def_name}}${NC})"
  echo "1. 开启订阅服务"
  echo "2. 临时关闭订阅服务（设备导入完后可关，更隐蔽）"
  echo "3. 重置订阅 Token 链接（旧链接立刻失效）"
  echo "4. 自定义订阅显示名称（客户端导入时自动命名，如 🇸🇬 甲骨文 / 🇺🇸 RackNerd）"
  echo "0. 返回"
  read -e -r -p "请选择 [0-4]: " sc
  case "${sc}" in
    1) systemctl enable --now "${SUB_SERVICE_NAME}" >/dev/null 2>&1 && info "订阅服务已开启" ;;
    2) systemctl disable --now "${SUB_SERVICE_NAME}" >/dev/null 2>&1 && info "订阅服务已关闭（不影响节点正常使用）" ;;
    3)
      SUB_TOKEN="$(openssl rand -hex 16)"
      save_env
      if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then
        systemctl restart "${SUB_SERVICE_NAME}"
      fi
      info "订阅链接 Token 已重置（旧订阅链接立刻失效；注意：已导入客户端的旧节点密码仍可用，如需一并作废请在菜单 1 重置）"
      show_nodes
      ;;
    4)
      local new_sub_name
      read -e -r -p "请输入订阅名称（留空恢复默认 ${def_name}）[${SUB_NAME:-${def_name}}]: " new_sub_name
      SUB_NAME="$(echo "${new_sub_name}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
      save_env
      info "订阅自动命名已更新为: ${GREEN}${SUB_NAME:-${def_name}}${NC}（无需重启服务，客户端刷新即生效）"
      ;;
    *) ;;
  esac
}

do_auto_tune() {
  load_env || return 1
  echo ""
  echo -e "${CYAN}============= 一键智能全自动调优（无需手动设置） =============${NC}"

  local cpu_cores mem_mb country v6_now
  cpu_cores="$(nproc 2>/dev/null || echo 1)"
  mem_mb="$(awk '/MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 1024)"
  info "[1/5] 探测硬件规格: ${cpu_cores} 核 CPU | ${mem_mb}MB 内存 | 架构 $(uname -m)"

  # 1. 自动识别 VPS 地区前缀与运营商名称
  country="$(curl -4 -fsSL --max-time 6 https://ipinfo.io/country 2>/dev/null | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]' || true)"
  if [[ "${country}" =~ ^[A-Z]{2}$ ]]; then
    NODE_PREFIX="${country}"
    [[ -n "${PROVIDER_NAME:-}" ]] || PROVIDER_NAME="$(detect_provider_name)"
    info "[2/5] 自动识别地区与运营商: ${GREEN}$(country_to_flag "${NODE_PREFIX}") ${NODE_PREFIX} / ${PROVIDER_NAME:-VPS}${NC}"
  else
    warn "[2/5] 地区自动探测超时，保留原前缀: ${NODE_PREFIX}"
  fi

  # 2. 自动探测三网回程延迟并决策最佳 BDP 档位
  local targets=("202.96.128.86" "210.22.70.3" "221.179.155.161")
  local rtt_sum=0 rtt_cnt=0 tip avg_one avg_rtt=0
  for tip in "${targets[@]}"; do
    avg_one="$(ping -4 -c 3 -i 0.2 -W 1 "${tip}" 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%d", $5}' || true)"
    if [[ -n "${avg_one}" && "${avg_one}" -gt 0 ]]; then
      rtt_sum=$((rtt_sum + avg_one))
      rtt_cnt=$((rtt_cnt + 1))
    fi
  done
  if (( rtt_cnt > 0 )); then
    avg_rtt=$((rtt_sum / rtt_cnt))
  fi

  if [[ "${NODE_PREFIX}" =~ ^(US|CA|GB|DE|FR|NL|AU|SE|CH|FI|NO|PL|IT|ES)$ ]] || (( avg_rtt >= 140 )); then
    BDP_PROFILE="us"
  else
    BDP_PROFILE="asia"
  fi
  local bdp_desc="亚洲近距 16MB 缓冲"
  if (( mem_mb < 512 )); then
    bdp_desc="小内存安全 8MB 缓冲 (防 OOM)"
  elif [[ "${BDP_PROFILE}" == "us" ]]; then
    bdp_desc="高延迟大缓冲档 32MB 缓冲"
  fi
  info "[3/5] 回程平均延迟: $( (( avg_rtt > 0 )) && echo "${avg_rtt}ms" || echo "受限/按地区判定" ) -> 自动选定 BDP: ${GREEN}${BDP_PROFILE}${NC} (${bdp_desc})"

  # 3. 实测国际出口单线程带宽仅作参考，Hy2 默认保持自适应 BBR（完美适配家宽 / 校园网 / 5G 切换不丢包）
  local dl_bps dl_mbps_int
  dl_bps="$(curl -4 -s -o /dev/null -w '%{speed_download}' --max-time 8 'https://speed.cloudflare.com/__down?bytes=20000000' 2>/dev/null || echo 0)"
  dl_mbps_int="$(python3 -c "print(int(float('${dl_bps:-0}')*8/1000000))" 2>/dev/null || echo 0)"
  if [[ "${HY2_CC_MODE:-bbr}" == "brutal" ]]; then
    info "[4/5] 实测国际出口速率: ${GREEN}${dl_mbps_int} Mbps${NC} | 保持您手动设定的 Hy2 Brutal (${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M)"
  else
    HY2_CC_MODE="bbr"
    info "[4/5] 实测国际出口速率: ${GREEN}${dl_mbps_int} Mbps${NC} -> Hy2 保持${GREEN}自适应 BBR${NC}（跨家宽/校园网/5G 自动调速不丢包）"
  fi

  # 4. 自动验证双栈公网 IPv6 实际连通性 + 保障端口跳跃常开
  v6_now="$(detect_ipv6)"
  if [[ -n "${v6_now}" ]]; then
    SERVER_IPV6="${v6_now}"
    IPV6_NODES_ENABLE="1"
    info "[5/5] 公网 IPv6 连通正常 (${SERVER_IPV6}) -> 已自动开启 IPv6 晚高峰专线节点"
  else
    SERVER_IPV6=""
    IPV6_NODES_ENABLE="0"
    info "[5/5] 未检测到公网 IPv6 -> 已自动关闭 IPv6 节点（避免生成无效节点）"
  fi
  HY2_HOP_ENABLE="1"

  # 4.5 Reality 伪装域名防扎堆自动优选（若当前为高频默认 www.apple.com 或探测不可达则自动换最优低扎堆域名）
  local cur_sni_code
  cur_sni_code="$(curl -4 -sI --tlsv1.3 --http2 --max-time 3 -o /dev/null -w '%{http_code}' "https://${REALITY_SNI}" 2>/dev/null || echo 000)"
  if [[ "${REALITY_SNI}" == "www.apple.com" || ! "${cur_sni_code}" =~ ^[234] ]]; then
    local best_sni
    best_sni="$(pick_best_sni)"
    if [[ -n "${best_sni}" && "${best_sni}" != "${REALITY_SNI}" ]]; then
      REALITY_SNI="${best_sni}"
      info "已自动将 Reality 伪装域名优选为低扎堆 TLS 1.3 目标: ${GREEN}${REALITY_SNI}${NC}"
    fi
  fi

  # 5. 应用内核调优、日志封顶、保存配置；仅当服务端 config.json 实际变化时才重载内核（彻底防 FinalShell 闪断）
  local old_cfg_hash="" new_cfg_hash=""
  [[ -f "${CONFIG_FILE}" ]] && old_cfg_hash="$(sha256sum "${CONFIG_FILE}" | awk '{print $1}')"
  save_env
  tune_bbr
  tune_journald
  render_configs
  apply_hop
  open_firewall
  [[ -f "${CONFIG_FILE}" ]] && new_cfg_hash="$(sha256sum "${CONFIG_FILE}" | awk '{print $1}')"
  if [[ "${old_cfg_hash}" != "${new_cfg_hash}" ]] || ! systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
    reload_sing_box
  else
    info "服务端核心配置未变化，跳过内核重启（当前 SSH 与代理连接 100% 零中断）"
  fi

  # 6. 顺手检测 AI 原生解锁，给出是否需要开 WARP 的提示
  local code_oai code_gem
  code_oai="$(curl -4 -s -o /dev/null -w '%{http_code}' --max-time 5 -A 'Mozilla/5.0' https://chatgpt.com 2>/dev/null || echo 000)"
  code_gem="$(curl -4 -s -o /dev/null -w '%{http_code}' --max-time 5 -A 'Mozilla/5.0' https://gemini.google.com 2>/dev/null || echo 000)"

  echo ""
  echo -e "${GREEN}=================== 一键最佳调优已完成（零断流） ===================${NC}"
  echo -e "  地区前缀      : ${GREEN}${NODE_PREFIX}${NC} | Reality SNI: ${GREEN}${REALITY_SNI}${NC}"
  echo -e "  内核 BDP 调优 : ${GREEN}BBR + fq + TFO + ${bdp_desc}${NC} | 日志封顶: ${GREEN}100MB${NC}"
  echo -e "  隐私与防封    : ${GREEN}DoH 加密解析 (1.1.1.1) + 自动拦截 BT/P2P 与内网回流 + AnyTLS 填充抗特征${NC}"
  local hy2_summary="自适应 BBR + 家宽极速 Brutal (${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M)"
  [[ "${HY2_HOME_ENABLE:-1}" != "1" ]] && hy2_summary="自适应 BBR (多网络自动伸缩)"
  echo -e "  Hy2 拥塞控制  : ${GREEN}${hy2_summary}${NC} | 端口跳跃: ${GREEN}已开启 (${HY2_HOP_START}-${HY2_HOP_END})${NC}"
  echo -e "  双栈 IPv6     : $( [[ "${IPV6_NODES_ENABLE}" == "1" ]] && echo -e "${GREEN}已开启 (${SERVER_IPV6})${NC}" || echo -e "${YELLOW}无公网 IPv6，已自动关闭${NC}" )"
  if [[ "${code_oai}" != "200" && "${code_oai}" != "301" && "${code_oai}" != "302" && "${code_oai}" != "307" ]] || [[ "${code_gem}" != "200" && "${code_gem}" != "301" && "${code_gem}" != "302" ]]; then
    echo -e "  AI 解锁建议   : ${YELLOW}检测到原生访问 AI 受限 (GPT:${code_oai} / Gemini:${code_gem})，建议主菜单按 6 开启原生 WARP 解锁${NC}"
  else
    echo -e "  AI 解锁状态   : ${GREEN}ChatGPT / Gemini 原生干净，无需开启 WARP（直出延迟最低）${NC}"
  fi
  echo -e "  ${CYAN}提示：所有设备直接点一下「更新订阅」即可自动同步最新最佳参数！${NC}"
}

do_modify_manual() {
  load_env || return 1
  echo ""
  echo "当前: 地区=${NODE_PREFIX}($(country_to_flag "${NODE_PREFIX}")) | 运营商=${PROVIDER_NAME:-VPS} | BDP=${BDP_PROFILE} | IPv6=${IPV6_NODES_ENABLE} | Hy2家宽专享=${HY2_HOME_ENABLE}(${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M)"
  local old_vless="${VLESS_PORT}" old_sni="${REALITY_SNI}" old_hy2="${HY2_PORT}" old_hy2_home="${HY2_HOME_ENABLE}" old_hy2_cc="${HY2_CC_MODE}" old_obfs="${HY2_OBFS_ENABLE}" old_tuic="${TUIC_PORT}" old_any="${ANYTLS_PORT}"
  read -e -r -p "节点地区代码 (如 SG / US / JP，自动转国旗 Emoji) [${NODE_PREFIX}]: " v && NODE_PREFIX="${v:-${NODE_PREFIX}}"
  read -e -r -p "运营商名称 (用于订阅名称如 Oracle / RackNerd) [${PROVIDER_NAME:-VPS}]: " v && PROVIDER_NAME="${v:-${PROVIDER_NAME:-VPS}}"
  read -e -r -p "BDP 缓冲调优档位 (asia=16M / us=32M高延迟美机) [${BDP_PROFILE}]: " v && BDP_PROFILE="${v:-${BDP_PROFILE}}"
  read -e -r -p "启用 IPv6 晚高峰专属节点 (1开/0关) [${IPV6_NODES_ENABLE}]: " v && IPV6_NODES_ENABLE="${v:-${IPV6_NODES_ENABLE}}"
  read -e -r -p "生成「Hy2-家宽极速」Brutal 专享节点 (1开/0关) [${HY2_HOME_ENABLE}]: " v && HY2_HOME_ENABLE="${v:-${HY2_HOME_ENABLE}}"
  if [[ "${HY2_HOME_ENABLE}" == "1" ]]; then
    read -e -r -p "家宽极速 Brutal 上行 Mbps (建议为家里实测上传的 70%-80%) [${HY2_UP_MBPS}]: " v && HY2_UP_MBPS="${v:-${HY2_UP_MBPS}}"
    read -e -r -p "家宽极速 Brutal 下行 Mbps (建议为家里实测下载的 50%-60%) [${HY2_DOWN_MBPS}]: " v && HY2_DOWN_MBPS="${v:-${HY2_DOWN_MBPS}}"
  fi
  read -e -r -p "Hy2 Salamander 混淆 (1开/0关，运营商严控UDP时开) [${HY2_OBFS_ENABLE}]: " v && HY2_OBFS_ENABLE="${v:-${HY2_OBFS_ENABLE}}"
  read -e -r -p "Hy2 端口跳跃 (1开/0关) [${HY2_HOP_ENABLE}]: " v && HY2_HOP_ENABLE="${v:-${HY2_HOP_ENABLE}}"
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    read -e -r -p "跳跃起始端口 [${HY2_HOP_START}]: " v && HY2_HOP_START="${v:-${HY2_HOP_START}}"
    read -e -r -p "跳跃结束端口 [${HY2_HOP_END}]: " v && HY2_HOP_END="${v:-${HY2_HOP_END}}"
  fi
  read -e -r -p "VLESS 端口 [${VLESS_PORT}]: " v && VLESS_PORT="${v:-${VLESS_PORT}}"
  read -e -r -p "Reality SNI [${REALITY_SNI}]: " v && REALITY_SNI="${v:-${REALITY_SNI}}"
  read -e -r -p "Hy2 UDP 主端口 [${HY2_PORT}]: " v && HY2_PORT="${v:-${HY2_PORT}}"
  read -e -r -p "TUIC UDP 端口 [${TUIC_PORT}]: " v && TUIC_PORT="${v:-${TUIC_PORT}}"
  read -e -r -p "AnyTLS TCP 端口 [${ANYTLS_PORT}]: " v && ANYTLS_PORT="${v:-${ANYTLS_PORT}}"
  save_env; tune_bbr; render_configs; apply_hop; open_firewall
  if [[ "${old_vless}" != "${VLESS_PORT}" || "${old_sni}" != "${REALITY_SNI}" || "${old_hy2}" != "${HY2_PORT}" || "${old_hy2_home}" != "${HY2_HOME_ENABLE}" || "${old_hy2_cc}" != "${HY2_CC_MODE}" || "${old_obfs}" != "${HY2_OBFS_ENABLE}" || "${old_tuic}" != "${TUIC_PORT}" || "${old_any}" != "${ANYTLS_PORT}" ]]; then
    reload_sing_box
    info "内核已平滑热重载！"
  else
    info "参数已更新（无需重启内核，当前连接零中断）！"
  fi
  info "所有设备点一下「更新订阅」即可自动同步"; show_nodes
}

do_modify() {
  load_env || return 1
  echo ""
  echo -e "${CYAN}--- 性能与参数调优 ---${NC}"
  local hy2_cur="自适应 BBR + 家宽极速(${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M)"
  [[ "${HY2_HOME_ENABLE:-1}" != "1" ]] && hy2_cur="自适应 BBR"
  echo -e "当前: $(country_to_flag "${NODE_PREFIX}") ${NODE_PREFIX}(${PROVIDER_NAME:-VPS}) | BDP=${GREEN}${BDP_PROFILE}${NC} | Hy2=${GREEN}${hy2_cur}${NC} | 跳跃=${HY2_HOP_ENABLE} | 混淆=${HY2_OBFS_ENABLE} | IPv6=${IPV6_NODES_ENABLE}"
  echo "1. 一键智能全自动调优（推荐，直接回车自动按本机硬件/延迟/带宽调至最佳）"
  echo "2. 手动高级微调（仅需单独修改端口 / SNI / Salamander 混淆时使用）"
  echo "0. 返回"
  read -e -r -p "请选择 [默认 1]: " mc
  case "${mc:-1}" in
    1) do_auto_tune ;;
    2) do_modify_manual ;;
    0) ;;
    *) warn "请输入 0-2" ;;
  esac
}

do_harden() {
  echo ""
  echo -e "${CYAN}============= VPS 系统安全一键加固（防爆破 / 自动安全补丁 / 日志封顶） =============${NC}"
  # 1. 日志封顶防撑爆磁盘
  tune_journald
  info "[1/3] 已将 systemd-journald 系统日志封顶为 100MB / 14 天滚动清理"

  # 2. 自动识别当前 SSH 端口并部署 fail2ban 防暴力破解（绝不修改 SSH 密码登录方式，防锁死）
  local ssh_port
  ssh_port="$(ss -tlpn 2>/dev/null | awk '/sshd/ {gsub(/.*:/, "", $4); print $4; exit}')"
  if [[ -z "${ssh_port}" || ! "${ssh_port}" =~ ^[0-9]+$ ]]; then
    ssh_port="$(grep -E '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}' | head -n 1 || echo 22)"
  fi
  ssh_port="${ssh_port:-22}"

  export DEBIAN_FRONTEND=noninteractive
  if command -v apt-get >/dev/null 2>&1; then
    info "[2/3] 正在安装/启用 fail2ban 防 SSH 爆破（自动保护端口 ${ssh_port}）与无人值守安全补丁..."
    apt-get update -y >/dev/null 2>&1 || true
    apt-get install -y fail2ban unattended-upgrades >/dev/null 2>&1 || true
    mkdir -p /etc/fail2ban/jail.d
    cat > /etc/fail2ban/jail.d/99-vps-ssh.local <<FEOF
[sshd]
enabled = true
port = ${ssh_port}
maxretry = 5
findtime = 10m
bantime = 1h
FEOF
    systemctl enable --now fail2ban >/dev/null 2>&1 || true
    systemctl restart fail2ban >/dev/null 2>&1 || true

    # 仅开启安全补丁自动更新，不自动重启、不跨大版本
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<UEOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
UEOF
    systemctl enable --now unattended-upgrades >/dev/null 2>&1 || true
  elif command -v dnf >/dev/null 2>&1; then
    info "[2/3] 正在安装/启用 fail2ban 防 SSH 爆破（端口 ${ssh_port}）..."
    dnf install -y fail2ban >/dev/null 2>&1 || true
    systemctl enable --now fail2ban >/dev/null 2>&1 || true
  fi

  # 3. 安全状态巡检报告（真实检查服务与规则生效状态）
  local f2b_st="未运行" upg_st="未启用/非APT系统" pwd_auth="默认/可能开启" sub_st="已关闭(最安全)"
  if systemctl is-active --quiet fail2ban 2>/dev/null; then
    if command -v fail2ban-client >/dev/null 2>&1 && fail2ban-client status sshd >/dev/null 2>&1; then
      f2b_st="运行中 (sshd 监控生效，端口 ${ssh_port}，5次输错封禁1小时)"
    else
      f2b_st="服务运行中，但 sshd 规则未激活（请检查 journalctl -u fail2ban）"
    fi
  fi
  if command -v apt-get >/dev/null 2>&1; then
    if systemctl is-enabled --quiet apt-daily-upgrade.timer 2>/dev/null || systemctl is-active --quiet unattended-upgrades 2>/dev/null; then
      upg_st="已启用（apt-daily-upgrade 生效，仅打安全补丁、绝不换内核）"
    else
      upg_st="未生效（请检查 unattended-upgrades 状态）"
    fi
  fi
  if sshd -T 2>/dev/null | grep -qi "^passwordauthentication no"; then
    pwd_auth="已关闭（仅密钥登录，极安全）"
  fi
  systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null && sub_st="运行中（设备全部导入完后可在菜单 4->2 临时关闭）"

  echo ""
  echo -e "${GREEN}=================== 安全加固与状态巡检完成 ===================${NC}"
  echo -e "  Fail2ban 防爆破 : ${GREEN}${f2b_st}${NC}"
  echo -e "  安全补丁自动更  : ${GREEN}${upg_st}${NC}"
  echo -e "  系统日志上限    : ${GREEN}100MB / 14 天自动滚动清理${NC}"
  echo -e "  SSH 密码登录    : ${YELLOW}${pwd_auth}${NC} (当前端口: ${ssh_port})"
  echo -e "  防 BT / 内网拦截: ${GREEN}已在 sing-box 内核层开启（含解析前后双层私网拦截）${NC}"
  echo -e "  聚合订阅暴露面  : ${CYAN}${sub_st}${NC}"
}

send_notify() {
  local title="$1" body="$2"
  [[ "${NOTIFY_ENABLE:-0}" == "1" ]] || return 1
  local label="${NOTIFY_NODE_LABEL:-${NODE_PREFIX:-VPS}-$(hostname -s 2>/dev/null || echo host)}"
  local full_title="[${label}] ${title}"
  local full_text="${full_title}
机器标识: ${label}
公网 IP : ${SERVER_IP:-unknown}
${body}"
  case "${NOTIFY_TYPE:-}" in
    telegram)
      [[ -n "${NOTIFY_TG_TOKEN:-}" && -n "${NOTIFY_TG_CHAT_ID:-}" ]] || return 1
      python3 - "${NOTIFY_TG_TOKEN}" "${NOTIFY_TG_CHAT_ID}" "${full_text}" <<'PYN'
import json, sys, urllib.request
token, chat_id, text = sys.argv[1], sys.argv[2], sys.argv[3]
url = f"https://api.telegram.org/bot{token}/sendMessage"
payload = json.dumps({"chat_id": chat_id, "text": text, "disable_web_page_preview": True}).encode("utf-8")
req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json"})
with urllib.request.urlopen(req, timeout=15) as resp:
    data = json.loads(resp.read().decode("utf-8", errors="ignore"))
    if not data.get("ok"):
        sys.exit(1)
PYN
      ;;
    bark)
      [[ -n "${NOTIFY_BARK_URL:-}" ]] || return 1
      python3 - "${NOTIFY_BARK_URL}" "${full_title}" "机器标识: ${label} | IP: ${SERVER_IP:-unknown}
${body}" <<'PYN'
import json, sys, urllib.request
url, title, body = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3]
payload = json.dumps({"title": title, "body": body, "group": "VPS-Proxy"}).encode("utf-8")
req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json; charset=utf-8"})
with urllib.request.urlopen(req, timeout=15) as resp:
    if resp.status >= 400:
        sys.exit(1)
PYN
      ;;
    wecom)
      [[ -n "${NOTIFY_WECOM_URL:-}" ]] || return 1
      python3 - "${NOTIFY_WECOM_URL}" "${full_text}" <<'PYN'
import json, sys, urllib.request
url, text = sys.argv[1], sys.argv[2]
payload = json.dumps({"msgtype": "text", "text": {"content": text}}).encode("utf-8")
req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json; charset=utf-8"})
with urllib.request.urlopen(req, timeout=15) as resp:
    data = json.loads(resp.read().decode("utf-8", errors="ignore"))
    if data.get("errcode", 0) != 0:
        sys.exit(1)
PYN
      ;;
    *)
      return 1
      ;;
  esac
}

ensure_cert_watchdog_cron() {
  if ! command -v crontab >/dev/null 2>&1 && command -v apt-get >/dev/null 2>&1; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get install -y cron >/dev/null 2>&1 || true
    systemctl enable --now cron >/dev/null 2>&1 || true
  fi
  command -v crontab >/dev/null 2>&1 || return 0
  local cur_cron
  cur_cron="$(crontab -l 2>/dev/null | grep -v 'sb --cert-watchdog' || true)"
  {
    [[ -n "${cur_cron}" ]] && printf '%s\n' "${cur_cron}"
    echo "17 4 * * * ${CLI_PATH} --cert-watchdog >/dev/null 2>&1"
  } | crontab -
}

remove_cert_watchdog_cron() {
  command -v crontab >/dev/null 2>&1 || return 0
  local cur_cron
  cur_cron="$(crontab -l 2>/dev/null | grep -v 'sb --cert-watchdog' || true)"
  if [[ -n "${cur_cron}" ]]; then
    printf '%s\n' "${cur_cron}" | crontab -
  else
    crontab -r 2>/dev/null || true
  fi
}

do_cert_watchdog() {
  load_env 2>/dev/null || return 0
  local acme_bin="/root/.acme.sh/acme.sh"
  local state_json="{}"
  [[ -f "${CERT_STATE_FILE}" ]] && state_json="$(cat "${CERT_STATE_FILE}" 2>/dev/null || echo '{}')"
  local now_ts
  now_ts="$(date +%s)"

  # 1. 节点核心服务存活自检与自动拉起抢救（与消息通知解耦，即使关闭通知也会自动自愈）
  if ! systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
    systemctl restart "${SERVICE_NAME}" >/dev/null 2>&1 || true
    sleep 2
    if systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then
      send_notify "⚠️ 节点服务曾异常停止（已自动拉起）" "服务: ${SERVICE_NAME}
检测到节点核心一度停止，巡检已自动重启恢复正常。如频繁出现请登录检查 journalctl -u ${SERVICE_NAME}。" || true
    else
      send_notify "🚨 节点服务掉线且自动拉起失败" "服务: ${SERVICE_NAME}
巡检尝试自动重启未成功，请尽快登录该 VPS 检查 journalctl -u ${SERVICE_NAME} -n 30！" || true
    fi
  fi

  # 2. 月出站流量 80% / 90% 防偷跑预警（同一账期每档仅告警一次，换周期自动归零；vnstat 异常时不误报为 0）
  if [[ -f "${SUB_PY}" ]]; then
    local tf_json tf_ok tf_used tf_limit tf_remain tf_pct tf_cycle tf_warned_cycle tf_warned_tier tf_tier vn_last_alert
    tf_json="$(python3 "${SUB_PY}" --stats 2>/dev/null || true)"
    if [[ -n "${tf_json}" ]]; then
      tf_ok="$(echo "${tf_json}" | jq -r 'if .vnstat_ok == false then "false" else "true" end' 2>/dev/null || echo "false")"
      if [[ "${tf_ok}" != "true" ]]; then
        vn_last_alert="$(echo "${state_json}" | jq -r '.vnstat_last_alert // 0' 2>/dev/null || echo 0)"
        if (( now_ts - vn_last_alert >= 82800 )); then
          if send_notify "⚠️ 流量统计 vnstat 读取异常" "巡检未能从 vnstat 读取本周期出站流量（已跳过本次 80%/90% 阈值判断，避免误判为 0）。请登录检查 systemctl status vnstat。"; then
            state_json="$(echo "${state_json}" | jq --argjson v "${now_ts}" '.vnstat_last_alert=$v' 2>/dev/null || echo "${state_json}")"
          fi
        fi
      else
        tf_used="$(echo "${tf_json}" | jq -r '.used_gb // 0' 2>/dev/null || echo 0)"
        tf_limit="$(echo "${tf_json}" | jq -r '.limit_gb // 10240' 2>/dev/null || echo 10240)"
        tf_remain="$(echo "${tf_json}" | jq -r '.remain_gb // 0' 2>/dev/null || echo 0)"
        tf_pct="$(echo "${tf_json}" | jq -r '.pct // 0' 2>/dev/null || echo 0)"
        tf_cycle="$(echo "${tf_json}" | jq -r '.cycle_id // ""' 2>/dev/null || true)"
        tf_tier="$(python3 -c "p=float('${tf_pct:-0}'); print(90 if p>=90 else (80 if p>=80 else 0))" 2>/dev/null || echo 0)"
        if (( tf_tier > 0 )) && [[ -n "${tf_cycle}" ]]; then
          tf_warned_cycle="$(echo "${state_json}" | jq -r '.tf_warned_cycle // ""' 2>/dev/null || true)"
          tf_warned_tier="$(echo "${state_json}" | jq -r '.tf_warned_tier // 0' 2>/dev/null || echo 0)"
          [[ "${tf_warned_cycle}" == "${tf_cycle}" ]] || tf_warned_tier=0
          if (( tf_tier > tf_warned_tier )); then
            if send_notify "🚨 月流量超 ${tf_tier}% 防偷跑预警" "本周期起始: ${tf_cycle}
当前出站已用: ${tf_used} GB / ${tf_limit} GB (${tf_pct}%)
剩余配额: ${tf_remain} GB
请检查是否有设备软件异常偷跑流量，防止超出免费配额产生账单！"; then
              state_json="$(echo "${state_json}" | jq --arg c "${tf_cycle}" --argjson t "${tf_tier}" '.tf_warned_cycle=$c | .tf_warned_tier=$t' 2>/dev/null || echo "${state_json}")"
            fi
          fi
        fi
      fi
    fi
  fi

  # 3. 公网 IPv4 变动静默检测（同一天内防重复轰炸）
  local cur_v4 last_ip_alert
  cur_v4="$(detect_ipv4)"
  if [[ -n "${cur_v4}" && -n "${SERVER_IP:-}" && "${cur_v4}" != "${SERVER_IP}" ]]; then
    last_ip_alert="$(echo "${state_json}" | jq -r '.ip_last_alert // 0' 2>/dev/null || echo 0)"
    if (( now_ts - last_ip_alert >= 82800 )); then
      if send_notify "⚠️ 公网 IPv4 发生变动提醒" "原记录 IP: ${SERVER_IP}
当前新 IP: ${cur_v4}
请尽快登录该 VPS 执行 sb -> 8 自动同步节点地址，并在 Cloudflare 更新域名 A 记录！"; then
        state_json="$(echo "${state_json}" | jq --argjson v "${now_ts}" '.ip_last_alert=$v' 2>/dev/null || echo "${state_json}")"
      fi
    fi
  fi

  # 4. 主力与 CDN TLS 证书自动续签巡检
  local targets=()
  [[ -n "${TLS_DOMAIN:-}" && -s "${TLS_CERT_FILE}" ]] && targets+=("main|${TLS_DOMAIN}|${TLS_CERT_FILE}")
  [[ "${CDN_ENABLE:-0}" == "1" && -n "${CDN_DOMAIN:-}" && -s "${CDN_CERT_FILE}" ]] && targets+=("cdn|${CDN_DOMAIN}|${CDN_CERT_FILE}")

  local item tag dom cfile end_str end_ts days_left serial prev_serial last_alert alert_gap
  for item in "${targets[@]}"; do
    tag="${item%%|*}"
    local rest="${item#*|}"
    dom="${rest%%|*}"
    cfile="${rest##*|}"

    end_str="$(openssl x509 -enddate -noout -in "${cfile}" 2>/dev/null | cut -d'=' -f2 || true)"
    serial="$(openssl x509 -serial -noout -in "${cfile}" 2>/dev/null | cut -d'=' -f2 || true)"
    [[ -n "${end_str}" ]] || continue
    end_ts="$(date -d "${end_str}" +%s 2>/dev/null || echo 0)"
    days_left=$(( (end_ts - now_ts) / 86400 ))

    # 若剩余 <= 25 天（正常第 60 天就会自动续签），说明自动续签异常：先主动尝试抢救一次 acme.sh --cron
    if (( days_left <= 25 )) && [[ -x "${acme_bin}" ]]; then
      "${acme_bin}" --cron --home /root/.acme.sh >/dev/null 2>&1 || true
      end_str="$(openssl x509 -enddate -noout -in "${cfile}" 2>/dev/null | cut -d'=' -f2 || true)"
      serial="$(openssl x509 -serial -noout -in "${cfile}" 2>/dev/null | cut -d'=' -f2 || true)"
      end_ts="$(date -d "${end_str}" +%s 2>/dev/null || echo 0)"
      days_left=$(( (end_ts - now_ts) / 86400 ))
    fi

    prev_serial="$(echo "${state_json}" | jq -r --arg k "${tag}_serial" '.[$k] // ""' 2>/dev/null || true)"
    last_alert="$(echo "${state_json}" | jq -r --arg k "${tag}_last_alert" '.[$k] // 0' 2>/dev/null || echo 0)"

    if (( days_left <= 25 )); then
      alert_gap=259200
      (( days_left <= 7 )) && alert_gap=82800
      if (( now_ts - last_alert >= alert_gap )); then
        if send_notify "🚨 证书自动续签失败告警" "域名: ${dom}
剩余有效期: ${days_left} 天 (到期: ${end_str})
已尝试自动抢救续签但仍未成功，请尽快登录该 VPS 执行 sb -> 11 检查 Cloudflare Token 或 DNS 解析！"; then
          state_json="$(echo "${state_json}" | jq --arg k "${tag}_last_alert" --argjson v "${now_ts}" '.[$k]=$v' 2>/dev/null || echo "${state_json}")"
        fi
      fi
    else
      if [[ -n "${prev_serial}" && -n "${serial}" && "${prev_serial}" != "${serial}" && "${NOTIFY_ON_SUCCESS:-0}" == "1" ]]; then
        send_notify "✅ 证书自动续签成功" "域名: ${dom}
新到期时间: ${end_str} (剩余 ${days_left} 天)
节点与 HTTPS 订阅已自动热重载。" || true
      fi
    fi

    if [[ -n "${serial}" ]]; then
      state_json="$(echo "${state_json}" | jq --arg k "${tag}_serial" --arg v "${serial}" '.[$k]=$v' 2>/dev/null || echo "${state_json}")"
    fi
  done

  printf '%s\n' "${state_json}" > "${CERT_STATE_FILE}"
  chmod 600 "${CERT_STATE_FILE}"
}

do_cert_notify_manage() {
  load_env || return 1
  while true; do
    echo ""
    echo -e "${CYAN}--- 运维巡检告警推送（证书续签 / 80%流量防偷跑 / 服务掉线自愈 / IP变动，自带机器标识）---${NC}"
    if [[ "${NOTIFY_ENABLE:-0}" == "1" ]]; then
      echo -e "当前状态 : ${GREEN}已开启${NC} | 通道: ${GREEN}${NOTIFY_TYPE}${NC} | 机器标识: ${GREEN}${NOTIFY_NODE_LABEL}${NC}"
      echo -e "提醒策略 : $( [[ "${NOTIFY_ON_SUCCESS:-0}" == "1" ]] && echo "续签失败告警 + 续签成功报平安" || echo "仅续签失败时告警（平时静默零打扰）" )"
    else
      echo -e "当前状态 : ${YELLOW}未开启${NC}"
    fi
    echo "1. 配置 Telegram Bot 推送（⭐ 推荐：电脑+手机同步收）"
    echo "2. 配置 iPhone Bark 推送（⭐ 推荐：苹果原生效锁屏弹窗，不依赖代理）"
    echo "3. 配置企业微信群机器人 Webhook 推送"
    echo "4. 修改本机推送备注名（多台 VPS 时用于区分是哪台机器，当前: ${NOTIFY_NODE_LABEL}）"
    echo "5. 切换提醒策略（仅失败告警 / 失败和成功都提醒）"
    echo "6. 立即发送一条测试消息（验证手机能否秒收）"
    echo "7. 关闭证书续签推送通知"
    echo "0. 返回"
    read -e -r -p "请选择 [0-7]: " nc
    case "${nc}" in
      1)
        local lbl tg_tok tg_cid
        read -e -r -p "请给这台 VPS 起个推送备注名（如 新加坡甲骨文 / 美西备用机）[${NOTIFY_NODE_LABEL}]: " lbl
        NOTIFY_NODE_LABEL="${lbl:-${NOTIFY_NODE_LABEL}}"
        read -r -s -p "请输入 Telegram Bot Token（从 @BotFather 获取，输入不回显）: " tg_tok; echo ""
        tg_tok="$(echo "${tg_tok}" | tr -d '[:space:]')"
        [[ -n "${tg_tok}" ]] || { err "Bot Token 不能为空"; continue; }
        read -e -r -p "请输入你的 Telegram Chat ID（纯数字，如 123456789）[${NOTIFY_TG_CHAT_ID}]: " tg_cid
        tg_cid="$(echo "${tg_cid:-${NOTIFY_TG_CHAT_ID}}" | tr -d '[:space:]')"
        [[ -n "${tg_cid}" ]] || { err "Chat ID 不能为空"; continue; }
        NOTIFY_TYPE="telegram"
        NOTIFY_TG_TOKEN="${tg_tok}"
        NOTIFY_TG_CHAT_ID="${tg_cid}"
        NOTIFY_ENABLE="1"
        save_env
        ensure_cert_watchdog_cron
        info "正在发送测试消息到 Telegram..."
        if send_notify "✅ 运维巡检告警配置成功" "域名: ${TLS_DOMAIN:-尚未绑定}
后续每日 04:17 自动静默巡检：证书续签失败、80%/90% 流量防偷跑、节点掉线自愈与公网 IP 变动均将第一时间推送告警。"; then
          info "测试消息发送成功！请查看你的 Telegram，确认能看到「[${NOTIFY_NODE_LABEL}]」标识。"
        else
          err "测试消息发送失败！请检查 Bot Token、Chat ID 是否正确，以及是否已先给机器人点过 Start。"
        fi
        ;;
      2)
        local lbl bark_u
        read -e -r -p "请给这台 VPS 起个推送备注名（如 新加坡甲骨文 / 美西备用机）[${NOTIFY_NODE_LABEL}]: " lbl
        NOTIFY_NODE_LABEL="${lbl:-${NOTIFY_NODE_LABEL}}"
        read -r -s -p "请输入 Bark 专属推送 URL（如 https://api.day.app/你的Key，输入不回显）: " bark_u; echo ""
        bark_u="$(echo "${bark_u}" | tr -d '[:space:]')"
        [[ "${bark_u}" == http* ]] || { err "Bark URL 格式无效（应以 https:// 开头）"; continue; }
        NOTIFY_TYPE="bark"
        NOTIFY_BARK_URL="${bark_u}"
        NOTIFY_ENABLE="1"
        save_env
        ensure_cert_watchdog_cron
        info "正在发送测试消息到 iPhone Bark..."
        if send_notify "✅ 证书巡检通知配置成功" "域名: ${TLS_DOMAIN:-尚未绑定}，后续续签异常将自动推送到此设备。"; then
          info "测试消息发送成功！请查看你的 iPhone 弹窗。"
        else
          err "Bark 推送失败，请检查 URL 是否复制完整。"
        fi
        ;;
      3)
        local lbl we_u
        read -e -r -p "请给这台 VPS 起个推送备注名（如 新加坡甲骨文）[${NOTIFY_NODE_LABEL}]: " lbl
        NOTIFY_NODE_LABEL="${lbl:-${NOTIFY_NODE_LABEL}}"
        read -r -s -p "请输入企业微信群机器人 Webhook URL（输入不回显）: " we_u; echo ""
        we_u="$(echo "${we_u}" | tr -d '[:space:]')"
        [[ "${we_u}" == http* ]] || { err "Webhook URL 格式无效"; continue; }
        NOTIFY_TYPE="wecom"
        NOTIFY_WECOM_URL="${we_u}"
        NOTIFY_ENABLE="1"
        save_env
        ensure_cert_watchdog_cron
        info "正在发送测试消息到企业微信..."
        if send_notify "✅ 证书巡检通知配置成功" "域名: ${TLS_DOMAIN:-尚未绑定}，后续续签异常将自动告警。"; then
          info "测试消息发送成功！"
        else
          err "企业微信推送失败，请检查 Webhook 地址。"
        fi
        ;;
      4)
        local lbl
        read -e -r -p "请输入新的机器推送备注名 [${NOTIFY_NODE_LABEL}]: " lbl
        NOTIFY_NODE_LABEL="${lbl:-${NOTIFY_NODE_LABEL}}"
        save_env
        info "本机推送备注名已更新为: ${GREEN}${NOTIFY_NODE_LABEL}${NC}"
        ;;
      5)
        if [[ "${NOTIFY_ON_SUCCESS:-0}" == "1" ]]; then
          NOTIFY_ON_SUCCESS="0"
          info "已切换为：仅在证书续签失败时告警（平时静默）"
        else
          NOTIFY_ON_SUCCESS="1"
          info "已切换为：续签失败告警 + 续签成功报平安"
        fi
        save_env
        ;;
      6)
        if [[ "${NOTIFY_ENABLE:-0}" != "1" ]]; then
          warn "请先通过 1/2/3 配置推送通道"
          continue
        fi
        if send_notify "🔔 手动测试通知" "域名: ${TLS_DOMAIN:-尚未绑定}
这是一条来自 ${NOTIFY_NODE_LABEL} 的测试消息，收到即代表告警通道畅通！"; then
          info "测试消息已送达！"
        else
          err "测试消息发送失败，请检查网络或重新配置凭据"
        fi
        ;;
      7)
        NOTIFY_ENABLE="0"
        save_env
        remove_cert_watchdog_cron
        info "已关闭证书续签推送通知并移除巡检任务"
        ;;
      0) return 0 ;;
      *) warn "请输入 0-7" ;;
    esac
  done
}

do_cdn_setup() {
  load_env || return 1
  local acme_bin="/root/.acme.sh/acme.sh"
  echo ""
  echo -e "${CYAN}--- 开启 Cloudflare CDN 复活甲兜底节点（VLESS + WS + TLS）---${NC}"
  echo -e "${YELLOW}[重要提醒]${NC} 请先在 Cloudflare DNS 为一个**独立子域名**（如 cdn.example.com）添加指向 ${GREEN}${SERVER_IP}${NC} 的 A 记录，并开启**小黄云（已代理）**！"
  echo -e "           切勿给主力直连域名（${TLS_DOMAIN:-无}）开小黄云，否则直连 Hy2/TUIC/AnyTLS 和订阅会受阻。"
  local cdn_dom cdn_p cdn_edge
  read -e -r -p "请输入已开小黄云的 CDN 子域名 [${CDN_DOMAIN}]: " cdn_dom
  cdn_dom="${cdn_dom:-${CDN_DOMAIN}}"
  cdn_dom="$(echo "${cdn_dom}" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
  [[ -n "${cdn_dom}" && "${cdn_dom}" == *.* ]] || { err "域名格式无效"; return 1; }
  if [[ -n "${TLS_DOMAIN:-}" && "${cdn_dom}" == "${TLS_DOMAIN}" ]]; then
    err "CDN 子域名不能与主力直连域名 (${TLS_DOMAIN}) 相同！请单独新建一个子域名（如 cdn.${TLS_DOMAIN#*.}）并开小黄云"
    return 1
  fi

  local def_port="${CDN_PORT:-$(pick_cf_https_port)}"
  read -e -r -p "Cloudflare HTTPS 端口 (仅支持 2053/2083/2087/2096/8443) [${def_port}]: " cdn_p
  cdn_p="${cdn_p:-${def_port}}"
  if [[ ! "${cdn_p}" =~ ^(2053|2083|2087|2096|8443)$ ]]; then
    err "Cloudflare 橙云仅支持 HTTPS 端口 2053 / 2083 / 2087 / 2096 / 8443"
    return 1
  fi

  read -e -r -p "可选：Cloudflare 优选域名/优选 IP（一般直接回车留空，默认直连 ${cdn_dom}）[${CDN_EDGE_HOST}]: " cdn_edge
  cdn_edge="$(echo "${cdn_edge:-${CDN_EDGE_HOST}}" | tr -d '[:space:]')"

  # 若本机已有 acme.sh 且存有 CF_Token，自动为 CDN 域名签发独立真证书以支持 CF SSL=Full (Strict)
  local has_saved_cf="0"
  if [[ -x "${acme_bin}" && -f "/root/.acme.sh/account.conf" ]] && grep -q "SAVED_CF_Token=" /root/.acme.sh/account.conf 2>/dev/null; then
    has_saved_cf="1"
  fi
  if [[ "${has_saved_cf}" == "1" ]]; then
    local issue_ans
    read -e -r -p "检测到本机已保存 Cloudflare API Token，是否为 ${cdn_dom} 自动签发独立真证书（支持 CF 严格 SSL）？[Y/n]: " issue_ans
    if [[ "${issue_ans,,}" != "n" ]]; then
      info "正在为 ${cdn_dom} 申请 Let's Encrypt ECC-256 证书（约 20~40 秒）..."
      if "${acme_bin}" --issue --dns dns_cf -d "${cdn_dom}" --keylength ec-256 --server letsencrypt --force; then
        mkdir -p "${BASE_DIR}"
        "${acme_bin}" --install-cert -d "${cdn_dom}" --ecc \
          --fullchain-file "${CDN_CERT_FILE}" \
          --key-file "${CDN_KEY_FILE}" \
          --reloadcmd "chmod 600 ${CDN_KEY_FILE} && systemctl reload ${SERVICE_NAME}"
        chmod 600 "${CDN_KEY_FILE}"
        info "CDN 独立真证书签发成功（兼容 Cloudflare SSL 完全严格模式）！"
      else
        warn "CDN 独立真证书签发失败，将自动回退使用源站自签证书（请确保 Cloudflare SSL/TLS 模式为「完全 Full」）"
      fi
    fi
  else
    warn "未检测到已存 Cloudflare API Token，CDN 源站将使用自签证书（请确保 Cloudflare 该域名的 SSL/TLS 模式设为「完全 Full」）"
  fi

  CDN_ENABLE="1"
  CDN_DOMAIN="${cdn_dom}"
  CDN_PORT="${cdn_p}"
  CDN_EDGE_HOST="${cdn_edge}"
  [[ -n "${CDN_WS_PATH:-}" ]] || CDN_WS_PATH="/ws-$(openssl rand -hex 6)"
  [[ -n "${CDN_UUID:-}" ]] || CDN_UUID="$("${BIN_PATH}" generate uuid 2>/dev/null || echo "${UUID}")"

  save_env
  render_configs
  open_firewall
  reload_sing_box
  info "Cloudflare CDN 复活甲兜底节点 ($(country_to_flag "${NODE_PREFIX}") CDN-复活备用) 已热重载开启（已分配独立 CDN_UUID）！"
  echo -e "${YELLOW}[云防火墙必看提醒] 若使用甲骨文 OCI / 阿里云 / AWS 等云主机，请务必到云商后台「安全列表 / 安全组」手动放行入站 TCP 端口 ${CDN_PORT}，否则 Cloudflare 边缘将无法回源！${NC}"
  info "该节点平时不会进入自动测速池、不影响日常网速；仅在直连受阻时兜底。请到各端点击「更新订阅」即可同步！"
  show_nodes
}

do_domain_tls() {
  load_env || return 1
  local acme_bin="/root/.acme.sh/acme.sh"
  echo ""
  echo -e "${CYAN}--- 绑定域名 / 真 TLS 证书 / Cloudflare CDN 复活甲 / 续签通知 ---${NC}"
  if [[ -n "${TLS_DOMAIN:-}" && -s "${TLS_CERT_FILE}" && -s "${TLS_KEY_FILE}" ]]; then
    local expire_date
    expire_date="$(openssl x509 -enddate -noout -in "${TLS_CERT_FILE}" 2>/dev/null | cut -d'=' -f2 || echo unknown)"
    echo -e "主力直连真证书 : ${GREEN}已启用${NC} | 域名: ${GREEN}${TLS_DOMAIN}${NC} | 到期: ${expire_date}"
  else
    echo -e "主力直连真证书 : ${YELLOW}未绑定域名（当前为自签证书 + HTTP 订阅）${NC}"
  fi
  if [[ "${CDN_ENABLE:-0}" == "1" && -n "${CDN_DOMAIN:-}" ]]; then
    echo -e "CDN 复活甲兜底 : ${GREEN}已开启${NC} | 域名: ${GREEN}${CDN_DOMAIN}${NC} | 端口: ${CDN_PORT} | 路径: ${CDN_WS_PATH}"
  else
    echo -e "CDN 复活甲兜底 : ${YELLOW}未开启${NC}（直连被阻断时的应急救命通道，平时不参与测速）"
  fi
  if [[ "${NOTIFY_ENABLE:-0}" == "1" ]]; then
    echo -e "续签告警推送   : ${GREEN}已开启${NC} (${NOTIFY_TYPE} | 机器标识: ${NOTIFY_NODE_LABEL})"
  else
    echo -e "续签告警推送   : ${YELLOW}未开启${NC}（支持 Telegram / iPhone Bark / 企业微信）"
  fi
  echo "1. 一键绑定 Cloudflare 灰云子域名并签发真证书（主力直连 + HTTPS 订阅）"
  echo "2. 解绑主力域名，恢复无域名自签模式"
  echo "3. 查看当前证书到期时间与 acme.sh 自动续签任务"
  echo "4. 开启 / 配置 Cloudflare CDN 复活甲兜底节点（需另建橙云子域名）"
  echo "5. 关闭 Cloudflare CDN 复活甲兜底节点"
  echo "6. 配置证书续签告警推送通知（Telegram / Bark / 企业微信，带机器标识）"
  echo "0. 返回"
  read -e -r -p "请选择 [0-6]: " dc
  case "${dc}" in
    1)
      local domain cf_token
      read -e -r -p "请输入已解析到本机的子域名（如 sg.example.com，CF 需关小黄云）[${TLS_DOMAIN}]: " domain
      domain="${domain:-${TLS_DOMAIN}}"
      domain="$(echo "${domain}" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
      [[ -n "${domain}" && "${domain}" == *.* ]] || { err "域名格式无效"; return 1; }
      read -r -s -p "请输入 Cloudflare 最小权限 DNS API Token (CF_Token，输入不回显): " cf_token; echo ""
      cf_token="$(echo "${cf_token}" | tr -d '[:space:]')"
      [[ -n "${cf_token}" ]] || { err "CF_Token 不能为空"; return 1; }

      # 确保 cron 已安装以支持 60 天静默自动续签
      if ! command -v crontab >/dev/null 2>&1 && command -v apt-get >/dev/null 2>&1; then
        export DEBIAN_FRONTEND=noninteractive
        apt-get install -y cron >/dev/null 2>&1 || true
        systemctl enable --now cron >/dev/null 2>&1 || true
      fi

      if [[ ! -x "${acme_bin}" ]]; then
        info "正在安装轻量 acme.sh（纯 Shell，零内存常驻）..."
        curl -fsSL https://get.acme.sh | sh -s "email=admin@${domain}" >/dev/null
      fi
      "${acme_bin}" --set-default-ca --server letsencrypt >/dev/null 2>&1 || true

      info "正在通过 Cloudflare DNS-01 申请 ${domain} 的 ECC-256 真证书（约需 20~40 秒，无需开放 80 端口）..."
      if ! CF_Token="${cf_token}" "${acme_bin}" --issue --dns dns_cf -d "${domain}" --keylength ec-256 --server letsencrypt --force; then
        err "证书签发失败，请检查子域名是否属于该 API Token 授权的域名区域，或稍后重试"
        return 1
      fi

      mkdir -p "${BASE_DIR}"
      chmod 700 "${BASE_DIR}"
      "${acme_bin}" --install-cert -d "${domain}" --ecc \
        --fullchain-file "${TLS_CERT_FILE}" \
        --key-file "${TLS_KEY_FILE}" \
        --reloadcmd "chmod 600 ${TLS_KEY_FILE} && systemctl reload ${SERVICE_NAME} && (systemctl is-active --quiet ${SUB_SERVICE_NAME} && systemctl restart ${SUB_SERVICE_NAME} || true)"
      chmod 600 "${TLS_KEY_FILE}"

      TLS_DOMAIN="${domain}"
      save_env
      write_sub_server
      render_configs
      reload_sing_box
      if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then
        systemctl restart "${SUB_SERVICE_NAME}"
      fi
      sleep 1

      if curl -fsSL --max-time 6 -o /dev/null "https://${TLS_DOMAIN}:${SUB_PORT}/${SUB_TOKEN}" 2>/dev/null; then
        info "HTTPS 真证书验证 100% 通过！（已彻底取消 skip-cert-verify，且每 60 天自动续签）"
      else
        warn "证书已签发生效；若刚新建 DNS 解析，请等 1 分钟 DNS 全球生效后再刷新客户端"
      fi
      echo -e "${YELLOW}[重要提示] 聚合订阅已升级为 HTTPS，请将电脑 Clash Verge Rev 的订阅链接更新为下方新 https:// 链接，iPhone 小火箭直接扫下方新二维码即可！${NC}"
      show_nodes
      ;;
    2)
      TLS_DOMAIN=""
      save_env
      write_sub_server
      render_configs
      reload_sing_box
      if ! restart_sub_if_enabled; then
        info "订阅服务此前已手动关闭，本次保持关闭状态（如需开启请进菜单 4 -> 1）"
      fi
      info "已解绑域名并恢复无域名自签模式（HTTP 订阅）"
      show_nodes
      ;;
    3)
      if [[ -s "${TLS_CERT_FILE}" ]]; then
        openssl x509 -subject -issuer -dates -noout -in "${TLS_CERT_FILE}" || true
      else
        warn "当前未安装主力域名真证书"
      fi
      if [[ -s "${CDN_CERT_FILE}" ]]; then
        echo "--- CDN 兜底证书 ---"
        openssl x509 -subject -issuer -dates -noout -in "${CDN_CERT_FILE}" || true
      fi
      echo "--- 定时自动续签任务 ---"
      crontab -l 2>/dev/null | grep -i acme || echo "未检测到 cron 任务"
      ;;
    4) do_cdn_setup ;;
    5)
      CDN_ENABLE="0"
      save_env
      render_configs
      reload_sing_box
      info "已关闭 Cloudflare CDN 复活甲兜底节点（请刷新客户端订阅同步）"
      ;;
    6) do_cert_notify_manage ;;
    *) ;;
  esac
}

do_traffic_manage() {
  load_env || return 1
  ensure_vnstat
  [[ -f "${SUB_PY}" ]] || write_sub_server
  while true; do
    local st_json used_gb remain_gb limit_gb pct cycle_id next_reset raw_tx iface reset_day
    st_json="$(python3 "${SUB_PY}" --stats 2>/dev/null || echo '{}')"
    used_gb="$(echo "${st_json}" | jq -r '.used_gb // 0')"
    remain_gb="$(echo "${st_json}" | jq -r '.remain_gb // 0')"
    limit_gb="$(echo "${st_json}" | jq -r '.limit_gb // 10240')"
    pct="$(echo "${st_json}" | jq -r '.pct // 0')"
    cycle_id="$(echo "${st_json}" | jq -r '.cycle_id // ""')"
    next_reset="$(echo "${st_json}" | jq -r '.next_reset // ""')"
    raw_tx="$(echo "${st_json}" | jq -r '.raw_tx_bytes // 0')"
    iface="$(echo "${st_json}" | jq -r '.iface // "unknown"')"
    reset_day="$(echo "${st_json}" | jq -r '.reset_day // 1')"

    local raw_gb
    raw_gb="$(python3 -c "print(round(int('${raw_tx:-0}')/(1024**3), 2))" 2>/dev/null || echo 0)"
    echo ""
    echo -e "${CYAN}--- 流量配额与手动校准（电脑/小火箭订阅卡片同步原生显示进度条）---${NC}"
    echo -e "监控网卡 / 周期 : ${iface} | 本周期起始: ${cycle_id} | 下次重置: ${GREEN}${next_reset}${NC} (每月 ${reset_day} 号)"
    echo -e "当前出站已用    : ${GREEN}${used_gb} GB${NC} / ${limit_gb} GB  (剩余: ${GREEN}${remain_gb} GB${NC} | 占比: ${pct}%)"
    echo -e "vnstat 原始读数 : ${raw_gb} GB (手动校准周期: ${TRAFFIC_OFFSET_CYCLE:-无}，换周期自动归零)"
    echo "1. 手动校准本周期已用流量（输入云商后台看到的已用 GB，后续自动累加）"
    echo "2. 设置月流量上限与每月重置日（甲骨文默认 10240 GB / 1 号，适配任意 VPS）"
    echo "3. 清除手动校准偏移（恢复纯 vnstat 原始读数）"
    echo "4. 查看 vnstat 每日 / 每月网卡流量明细"
    echo "0. 返回"
    read -e -r -p "请选择 [0-4]: " tc
    case "${tc}" in
      1)
        local target_gb new_offset
        read -e -r -p "请输入云商后台显示的本周期已用出站流量 (单位 GB，支持小数如 35.5): " target_gb
        if ! [[ "${target_gb}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
          err "请输入有效数字（如 35.5 或 120）"
          continue
        fi
        new_offset="$(python3 -c "print(int(round(float('${target_gb}')*(1024**3))) - int('${raw_tx:-0}'))" 2>/dev/null || echo 0)"
        TRAFFIC_OFFSET_BYTES="${new_offset}"
        TRAFFIC_OFFSET_CYCLE="${cycle_id}"
        save_env
        info "已精准校准本周期已用流量为 ${GREEN}${target_gb} GB${NC}！（后续新增流量将自动在此基础上累加，下周期自动归零）"
        info "请到 Clash Verge Rev 或 iPhone 小火箭点一下「更新订阅」，进度条将立刻同步！"
        ;;
      2)
        local nl nr
        read -e -r -p "月出站流量配额 GB (甲骨文 10TB 填 10240，1TB 小鸡填 1024) [${TRAFFIC_LIMIT_GB}]: " nl
        nl="${nl:-${TRAFFIC_LIMIT_GB}}"
        if ! [[ "${nl}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then err "配额必须是数字"; continue; fi
        read -e -r -p "每月重置日 [1-28，甲骨文自然月填 1] [${TRAFFIC_RESET_DAY}]: " nr
        nr="${nr:-${TRAFFIC_RESET_DAY}}"
        if ! [[ "${nr}" =~ ^[0-9]+$ ]] || (( nr < 1 || nr > 28 )); then err "重置日必须是 1 到 28 的整数"; continue; fi
        TRAFFIC_LIMIT_GB="${nl}"
        TRAFFIC_RESET_DAY="${nr}"
        save_env
        info "已更新配额为 ${GREEN}${TRAFFIC_LIMIT_GB} GB / 每月 ${TRAFFIC_RESET_DAY} 号重置${NC}，客户端点「更新订阅」立即生效！"
        ;;
      3)
        TRAFFIC_OFFSET_BYTES="0"
        TRAFFIC_OFFSET_CYCLE=""
        save_env
        info "已清除手动校准偏移，恢复纯 vnstat 原始统计"
        ;;
      4)
        if command -v vnstat >/dev/null 2>&1; then
          vnstat -d || true
          echo ""
          vnstat -m || true
        else
          warn "未安装 vnstat"
        fi
        ;;
      0) return 0 ;;
      *) warn "请输入 0-4" ;;
    esac
  done
}

probe_doh_json() {
  local url="$1" extra_hdr="${2:-}"
  local resp_tmp meta http_code latency dns_status
  resp_tmp="$(mktemp /tmp/sb-doh.XXXXXX)"
  if [[ -n "${extra_hdr}" ]]; then
    meta="$(curl -4 -sS -o "${resp_tmp}" -w '%{http_code} %{time_total}' --max-time 4 -H "${extra_hdr}" "${url}" 2>/dev/null || echo '000 0')"
  else
    meta="$(curl -4 -sS -o "${resp_tmp}" -w '%{http_code} %{time_total}' --max-time 4 "${url}" 2>/dev/null || echo '000 0')"
  fi
  http_code="${meta%% *}"
  latency="${meta#* }"
  dns_status="$(python3 - "${resp_tmp}" <<'PYDOH' 2>/dev/null || echo 'FAIL'
import json, sys
try:
    with open(sys.argv[1], 'r', encoding='utf-8', errors='ignore') as f:
        d = json.load(f)
    if d.get('Status') == 0 and d.get('Answer'):
        print('OK')
    else:
        print(f"RCODE={d.get('Status', 'unknown')}")
except Exception:
    print('FAIL')
PYDOH
)"
  rm -f "${resp_tmp}"
  echo "HTTP ${http_code} / ${latency}s | 解析=${dns_status}"
}

do_diag() {
  load_env 2>/dev/null || true
  local arg_raw="${*:-24}"
  arg_raw="$(echo "${arg_raw}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [[ -n "${arg_raw}" ]] || arg_raw="24"

  local mode="hours" hours="24" win_since="" win_until="" win_desc="最近 24 小时"
  if [[ "${arg_raw}" =~ ^[0-9]+$ ]]; then
    hours="${arg_raw}"
    if (( hours < 1 || hours > 168 )); then
      hours=24
    fi
    win_desc="最近 ${hours} 小时"
  else
    local parsed_win
    parsed_win="$(python3 - "${arg_raw}" <<'PYWIN' 2>/dev/null || true
import datetime, sys
raw = sys.argv[1].strip()
now = datetime.datetime.now()
dt = None
for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S", "%H:%M"):
    try:
        dt = datetime.datetime.strptime(raw, fmt)
        if fmt == "%H:%M":
            dt = now.replace(hour=dt.hour, minute=dt.minute, second=0, microsecond=0)
            if dt > now + datetime.timedelta(minutes=5):
                dt -= datetime.timedelta(days=1)
        break
    except ValueError:
        continue
if dt is not None:
    s = (dt - datetime.timedelta(minutes=20)).strftime("%Y-%m-%d %H:%M:%S")
    u = (dt + datetime.timedelta(minutes=20)).strftime("%Y-%m-%d %H:%M:%S")
    print(f"{s}|{u}")
PYWIN
)"
    if [[ -n "${parsed_win}" && "${parsed_win}" == *"|"* ]]; then
      mode="window"
      win_since="${parsed_win%%|*}"
      win_until="${parsed_win#*|}"
      win_desc="精准故障窗口 ${win_since} ~ ${win_until}"
    else
      warn "时间格式无法识别（支持小时数如 24，或时间点如 10:30 / 2026-12-13 10:30），已回退为最近 24 小时"
    fi
  fi

  local out_file="/tmp/sb-diag-sanitized.txt"
  local raw_tmp
  raw_tmp="$(mktemp /tmp/sb-diag-raw.XXXXXX)"
  chmod 600 "${raw_tmp}"

  local cache_status="暂无缓存"
  if [[ -s /var/cache/vps-sub/policy_cache.json ]]; then
    local cache_mtime
    cache_mtime="$(date -r /var/cache/vps-sub/policy_cache.json '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '未知时间')"
    cache_status="已就绪（最后更新: ${cache_mtime}）"
  fi

  {
    echo "================ Proxy Suite 脱敏排错诊断报告 ================"
    echo "生成时间     : $(date '+%Y-%m-%d %H:%M:%S %Z') | 检索范围: ${win_desc}"
    echo "脚本版本     : ${SCRIPT_VERSION} | 架构: $(uname -m) | 内核: $(uname -r)"
    echo "系统启动时间 : $(uptime -s 2>/dev/null || echo unknown) | 运行负载: $(uptime 2>/dev/null | sed 's/.*load average:/load average:/')"
    echo "内存 / 磁盘  : $(free -h 2>/dev/null | awk '/^Mem:/ {print $3"/"$2}') | 根分区 $(df -h / 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')"
    echo "sing-box内核 : $([[ -x "${BIN_PATH}" ]] && "${BIN_PATH}" version 2>/dev/null | head -n 1 || echo 未安装)"
    echo "节点功能开关 : 地区=${NODE_PREFIX:-unknown} | 真证书=$([[ -n "${TLS_DOMAIN:-}" && -s "${TLS_CERT_FILE}" ]] && echo 已启用 || echo 未启用) | CDN=${CDN_ENABLE:-0} | WARP=${WARP_ENABLE:-0} | IPv6=${IPV6_NODES_ENABLE:-0} | 通知=${NOTIFY_ENABLE:-0}"
    echo ""
    echo "--- 1. 核心服务状态与重启计数 ---"
    for svc in "${SERVICE_NAME}" "${SUB_SERVICE_NAME}"; do
      echo "[${svc}] active=$(systemctl is-active "${svc}" 2>/dev/null || echo unknown) | enabled=$(systemctl is-enabled "${svc}" 2>/dev/null || echo unknown) | $(systemctl show "${svc}" -p NRestarts -p ActiveEnterTimestamp -p Result 2>/dev/null | tr '\n' ' ')"
    done
    echo ""
    echo "--- 2. 上游 DNS 连通性与真实解析 ---"
    local cf_res gg_res gh_code
    cf_res="$(probe_doh_json 'https://1.1.1.1/dns-query?name=www.gstatic.com&type=A' 'accept: application/dns-json')"
    gg_res="$(probe_doh_json 'https://8.8.8.8/resolve?name=www.gstatic.com&type=A')"
    gh_code="$(curl -4 -s -o /dev/null -w 'HTTP %{http_code} / %{time_total}s' --max-time 5 'https://raw.githubusercontent.com/ELENAOO/proxy-suite/main/rules/personal.list' 2>/dev/null || echo 'fail')"
    echo "Cloudflare DoH (1.1.1.1) : ${cf_res}"
    echo "Google DoH     (8.8.8.8) : ${gg_res}"
    echo "GitHub 共享规则拉取      : ${gh_code}"
    echo "策略磁盘缓存             : ${cache_status}"
    echo ""
    echo "--- 3. TLS 证书有效期 ---"
    if [[ -s "${TLS_CERT_FILE}" ]]; then
      echo "主力证书到期 : $(openssl x509 -enddate -noout -in "${TLS_CERT_FILE}" 2>/dev/null | cut -d'=' -f2 || echo unknown)"
    else
      echo "主力证书到期 : 未绑定"
    fi
    if [[ "${CDN_ENABLE:-0}" == "1" && -s "${CDN_CERT_FILE}" ]]; then
      echo "CDN 证书到期 : $(openssl x509 -enddate -noout -in "${CDN_CERT_FILE}" 2>/dev/null | cut -d'=' -f2 || echo unknown)"
    fi
    echo ""
    echo "--- 4. 本周期流量统计 ---"
    if [[ -f "${SUB_PY}" ]]; then
      python3 "${SUB_PY}" --stats 2>/dev/null | jq -r 'if .vnstat_ok == false then "vnstat 读取失败（请检查 vnstatd 服务）" else "已用: \(.used_gb) GB / \(.limit_gb) GB (\(.pct)%) | 剩余: \(.remain_gb) GB | 下次重置: \(.next_reset)" end' 2>/dev/null || echo "读取失败"
    fi
    echo ""
    echo "--- 5. ${win_desc} 内核 OOM、订阅服务与 sing-box 日志 ---"
    local j_args=()
    if [[ "${mode}" == "window" ]]; then
      j_args=(--since "${win_since}" --until "${win_until}" --no-pager)
    else
      j_args=(--since "${hours} hours ago" --no-pager)
    fi
    local oom_logs sub_logs sb_err_all sb_err_count sb_logs
    oom_logs="$(journalctl -k "${j_args[@]}" 2>/dev/null | grep -Ei 'oom|out of memory|killed process' | tail -n 10 || true)"
    echo "OOM 告警: ${oom_logs:-无}"
    sub_logs="$(journalctl -u "${SUB_SERVICE_NAME}" "${j_args[@]}" 2>/dev/null | grep -Ei 'error|fail|exception|traceback|warn|started|stopped' | tail -n 20 || true)"
    echo "[vps-sub 关键记录]:"
    if [[ -n "${sub_logs}" ]]; then
      echo "${sub_logs}"
    else
      echo "该范围内无异常记录"
    fi
    if [[ "${mode}" == "window" ]]; then
      sb_logs="$(journalctl -u "${SERVICE_NAME}" "${j_args[@]}" 2>/dev/null | tail -n 120 || true)"
      echo "[vps-sing-box 故障窗口完整日志]（最多 120 条）:"
      echo "${sb_logs:-该时间窗口内无 sing-box 日志}"
    else
      sb_err_all="$(journalctl -u "${SERVICE_NAME}" "${j_args[@]}" 2>/dev/null | grep -Ei 'error|fatal|warn|timeout|eof|reset|refused|dns|tls|started|stopped|reloading' || true)"
      sb_err_count="$(printf '%s\n' "${sb_err_all}" | sed '/^$/d' | wc -l | tr -d ' ')"
      echo "[vps-sing-box 关键日志]（${hours}h 共命中 ${sb_err_count} 条，展示最新最多 60 条；如需查更早时间点请传 HH:MM）:"
      if [[ -n "${sb_err_all}" ]]; then
        printf '%s\n' "${sb_err_all}" | tail -n 60
      else
        sb_logs="$(journalctl -u "${SERVICE_NAME}" "${j_args[@]}" 2>/dev/null | tail -n 20 || true)"
        echo "${sb_logs:-最近 ${hours} 小时无异常日志}"
      fi
    fi
    echo "=============================================================="
  } >"${raw_tmp}" 2>&1

  python3 - "${ENV_FILE}" "${raw_tmp}" "${out_file}" <<'PYDIAG'
import os, re, sys

env_path, raw_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(raw_path, "r", encoding="utf-8", errors="ignore") as f:
    text = f.read()

secrets = []
if os.path.isfile(env_path):
    with open(env_path, "r", encoding="utf-8", errors="ignore") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            k = k.strip()
            v = v.strip().strip('"').strip("'")
            if k in (
                "SERVER_IP", "SERVER_IPV6", "TLS_DOMAIN", "CDN_DOMAIN", "CDN_EDGE_HOST",
                "UUID", "CDN_UUID", "PRIVATE_KEY", "PUBLIC_KEY", "SHORT_ID",
                "HY2_PASS", "HY2_OBFS_PASS", "TUIC_PASS", "ANYTLS_PASS", "SUB_TOKEN",
                "WARP_PRIV_KEY", "WARP_IPV6", "NOTIFY_TG_TOKEN", "NOTIFY_TG_CHAT_ID",
                "NOTIFY_BARK_URL", "NOTIFY_WECOM_URL", "CDN_WS_PATH",
            ) and len(v) >= 4:
                secrets.append((k, v))

for k, v in sorted(secrets, key=lambda x: len(x[1]), reverse=True):
    text = text.replace(v, f"<{k}>")

# 兜底脱敏任意公网 IPv4（保留 1.1.1.1 / 8.8.8.8 / 127.0.0.1）与 IPv6 / UUID
def mask_v4(m):
    ip = m.group(0)
    if ip in ("1.1.1.1", "8.8.8.8", "127.0.0.1", "0.0.0.0"):
        return ip
    return "<IPv4>"

text = re.sub(r'\b(?:\d{1,3}\.){3}\d{1,3}\b', mask_v4, text)
text = re.sub(r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b', '<UUID>', text)
text = re.sub(r'(?:[0-9a-fA-F]{0,4}:){3,7}[0-9a-fA-F]{1,4}', '<IPv6>', text)

with open(out_path, "w", encoding="utf-8") as f:
    f.write(text)
os.chmod(out_path, 0o600)
print(text)
PYDIAG
  rm -f "${raw_tmp}"
  info "以上报告已自动脱敏并保存至: ${GREEN}${out_file}${NC}（可直接复制发给 AI 排错）"
}

do_uninstall() {
  read -e -r -p "确认彻底卸载 sb 节点、订阅服务与配置？[y/N]: " ans
  [[ "${ans,,}" == "y" ]] || return 0
  systemctl stop "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" 2>/dev/null || true
  systemctl disable "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" 2>/dev/null || true
  rm -f "${SERVICE_PATH}" "${SUB_SERVICE_PATH}" "${BIN_PATH}" "${CLI_PATH}" "${LEGACY_CLI_PATH}" "${SYSCTL_PATH}"
  clear_hop
  clear_firewall_allow
  remove_cert_watchdog_cron
  rm -rf "${BASE_DIR}" /var/cache/vps-sub
  systemctl daemon-reload
  info "卸载完成"
}

show_menu() {
  while true; do
    local st="${RED}未运行${NC}" sst="${RED}已关闭${NC}"
    if systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then st="${GREEN}运行中${NC}"; fi
    if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then sst="${GREEN}运行中${NC}"; fi
    local tf_line=""
    if [[ -f "${SUB_PY}" && -f "${ENV_FILE}" ]]; then
      local tf_json tf_ok tf_used tf_limit tf_remain tf_pct tf_color="${GREEN}"
      tf_json="$(python3 "${SUB_PY}" --stats 2>/dev/null || true)"
      if [[ -n "${tf_json}" ]]; then
        tf_ok="$(echo "${tf_json}" | jq -r 'if .vnstat_ok == false then "false" else "true" end' 2>/dev/null || echo "false")"
        if [[ "${tf_ok}" != "true" ]]; then
          tf_line="本周期出站: ${YELLOW}vnstat 读取异常（请检查 vnstatd 服务）${NC}"
        else
          tf_used="$(echo "${tf_json}" | jq -r '.used_gb // 0' 2>/dev/null || echo 0)"
          tf_limit="$(echo "${tf_json}" | jq -r '.limit_gb // 10240' 2>/dev/null || echo 10240)"
          tf_remain="$(echo "${tf_json}" | jq -r '.remain_gb // 0' 2>/dev/null || echo 0)"
          tf_pct="$(echo "${tf_json}" | jq -r '.pct // 0' 2>/dev/null || echo 0)"
          if python3 -c "import sys; sys.exit(0 if float('${tf_pct}')>=90 else 1)" 2>/dev/null; then
            tf_color="${RED}"
          elif python3 -c "import sys; sys.exit(0 if float('${tf_pct}')>=80 else 1)" 2>/dev/null; then
            tf_color="${YELLOW}"
          fi
          tf_line="本周期出站: ${tf_color}${tf_used} GB${NC} / ${tf_limit} GB (剩余 ${tf_remain} GB | ${tf_pct}%)"
        fi
      fi
    fi
    echo ""
    echo -e "${CYAN}========= VPS 极简节点管理 ${SCRIPT_VERSION} (快捷命令: sb) =========${NC}"
    echo -e "节点内核: ${st}   |   聚合订阅服务: ${sst}"
    [[ -n "${tf_line}" ]] && echo -e "${tf_line}"
    echo "1. 全新一键安装 / 重置（4 协议 + 自适应BBR + IPv6 + 聚合订阅）"
    echo "2. 查看聚合订阅链接 & 小火箭扫码二维码"
    echo "3. 查看单节点链接 / 打印 Clash YAML"
    echo "4. 订阅服务开关 / 自定义名称 / 重置私密订阅链接"
    echo "5. 一键智能全自动调优（自动按本机硬件/延迟调至最佳）"
    echo "6. WARP 原生解锁管理（支持自定义域名，廉价美机解锁 GPT/Netflix）"
    echo "7. 一键网络体检（三网回程 / AI与流媒体解锁 / 单线程测速）"
    echo "8. 一键拉取最新脚本并更新（GitHub 无损同步）"
    echo "9. 更新官方 sing-box 内核（先校验配置再覆盖）"
    echo "10. 一键系统安全加固（Fail2ban 防爆破 / 自动安全补丁 / 日志封顶）"
    echo "11. 绑定域名 / 真 TLS 证书 / CDN 复活甲 / 续签告警通知"
    echo "12. 流量配额与手动校准（10TB 剩余显示 / 自定义月配额 / 重置日）"
    echo "13. 查看运行状态 / 一键脱敏排错诊断 / 重启服务"
    echo "14. 彻底卸载"
    echo "0. 退出"
    echo -e "${CYAN}===========================================================${NC}"
    read -e -r -p "请输入数字 [0-14]: " c
    case "${c}" in
      1) do_install || true ;;
      2) show_nodes || true ;;
      3) if [[ -f "${LINKS_FILE}" ]]; then echo "--- 单节点链接 ---"; cat "${LINKS_FILE}"; echo ""; echo "--- Clash YAML ---"; cat "${CLASH_FILE}"; else err "请先执行安装"; fi ;;
      4) do_sub_manage || true ;;
      5) do_modify || true ;;
      6) do_warp_manage || true ;;
      7) do_check || true ;;
      8) do_self_update || true ;;
      9)
        if install_sing_box && [[ -f "${CONFIG_FILE}" ]]; then
          systemctl restart "${SERVICE_NAME}" && info "内核更新并重启成功"
        fi
        ;;
      10) do_harden || true ;;
      11) do_domain_tls || true ;;
      12) do_traffic_manage || true ;;
      13)
        echo ""
        echo "1. 查看服务运行状态"
        echo "2. 一键生成脱敏排错诊断报告（支持 24h 回溯或按故障时间点如 10:30 精准查）"
        echo "3. 重启服务（尊重订阅关闭状态）"
        echo "0. 返回"
        read -e -r -p "请选择 [0-3]: " sc13
        case "${sc13}" in
          1) systemctl status "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" --no-pager -l || true ;;
          2)
            local diag_arg
            read -e -r -p "请输入回溯小时数（回车默认 24）或故障时间点（如 10:30 / 2026-12-13 10:30）: " diag_arg
            do_diag "${diag_arg:-24}" || true
            ;;
          3)
            systemctl restart "${SERVICE_NAME}"
            if restart_sub_if_enabled; then
              info "节点与订阅服务已重启"
            else
              info "节点服务已重启（订阅服务此前已手动关闭，本次保持关闭状态）"
            fi
            ;;
          *) ;;
        esac
        ;;
      14) do_uninstall; exit 0 ;;
      0) exit 0 ;;
      *) warn "请输入 0-14" ;;
    esac
  done
}

require_root
case "${1:-}" in
  --apply-hop)
    if [[ -f "${ENV_FILE}" ]]; then
      # shellcheck disable=SC1090
      source "${ENV_FILE}"
      ensure_v2_defaults
      apply_hop
      open_firewall
    fi
    exit 0
    ;;
  --diag)
    shift
    do_diag "${*:-24}"
    exit 0
    ;;
  --install)
    do_install
    exit 0
    ;;
  --upgrade)
    do_upgrade
    exit 0
    ;;
  --check)
    do_check
    exit 0
    ;;
  --auto-tune)
    do_auto_tune
    exit 0
    ;;
  --harden)
    do_harden
    exit 0
    ;;
  --bind-domain)
    do_domain_tls
    exit 0
    ;;
  --cdn)
    do_cdn_setup
    exit 0
    ;;
  --cert-notify)
    do_cert_notify_manage
    exit 0
    ;;
  --cert-watchdog)
    do_cert_watchdog
    exit 0
    ;;
  --traffic)
    do_traffic_manage
    exit 0
    ;;
  --self-update)
    do_self_update
    exit 0
    ;;
  --setup)
    if [[ -f "${ENV_FILE}" ]]; then
      do_upgrade
    else
      do_install
    fi
    exit 0
    ;;
  *)
    show_menu
    ;;
esac
