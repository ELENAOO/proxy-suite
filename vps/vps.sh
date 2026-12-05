#!/usr/bin/env bash
# ==============================================================================
# VPS 极简节点管理脚本 v2 (快捷命令: vps)
# 官方 SagerNet/sing-box 单核 + Hysteria2 Brutal/跳跃/混淆 + 双栈 IPv6 + 原生 WARP 解锁 + 聚合订阅
# 适用系统：Debian 11/12 / Ubuntu 20.04/22.04/24.04 (amd64 / arm64)
# ==============================================================================
set -euo pipefail

BASE_DIR="/etc/vps-proxy"
BIN_PATH="/usr/local/bin/sing-box"
CLI_PATH="/usr/local/bin/vps"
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

pick_free_port() {
  local p="$1"
  while ss -tuln 2>/dev/null | grep -qE ":${p}[[:space:]]"; do
    p=$(( (RANDOM % 20000) + 35000 ))
  done
  echo "${p}"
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
    apt-get install -y curl openssl jq tar ca-certificates qrencode iptables iproute2 python3 >/dev/null
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y curl openssl jq tar ca-certificates qrencode iptables iproute python3 >/dev/null
  elif command -v yum >/dev/null 2>&1; then
    yum install -y curl openssl jq tar ca-certificates qrencode iptables iproute python3 >/dev/null
  fi
}

install_sing_box() {
  local arch ver url tmpdir
  arch="$(detect_arch)"
  info "获取 SagerNet/sing-box 官方最新版 (${arch})..."
  ver="$(curl -fsSL https://api.github.com/repos/SagerNet/sing-box/releases/latest | jq -r '.tag_name' | sed 's/^v//')"
  [[ -n "${ver}" && "${ver}" != "null" ]] || { err "拉取 sing-box 版本失败，请检查 VPS 网络"; exit 1; }
  url="https://github.com/SagerNet/sing-box/releases/download/v${ver}/sing-box-${ver}-linux-${arch}.tar.gz"
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "${tmpdir}"' RETURN
  curl -fsSL "${url}" -o "${tmpdir}/sb.tar.gz"
  tar -xzf "${tmpdir}/sb.tar.gz" -C "${tmpdir}"
  install -m 755 "${tmpdir}/sing-box-${ver}-linux-${arch}/sing-box" "${BIN_PATH}"
  info "内核已就绪: $("${BIN_PATH}" version | head -n 1)"
}

tune_bbr() {
  info "配置 BBR + fq + 16MB TCP/UDP 缓冲区提速..."
  modprobe tcp_bbr 2>/dev/null || true
  cat > "${SYSCTL_PATH}" <<'EOF'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.tcp_rmem = 4096 87380 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216
net.ipv4.udp_rmem_min = 8192
net.ipv4.udp_wmem_min = 8192
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_slow_start_after_idle = 0
EOF
  sysctl --system >/dev/null 2>&1 || sysctl -p "${SYSCTL_PATH}" >/dev/null 2>&1 || true
  info "拥塞控制算法: $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo unknown)"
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

open_firewall() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "${VLESS_PORT}/tcp" >/dev/null 2>&1 || true
    ufw allow "${HY2_PORT}/udp" >/dev/null 2>&1 || true
    ufw allow "${TUIC_PORT}/udp" >/dev/null 2>&1 || true
    ufw allow "${SUB_PORT}/tcp" >/dev/null 2>&1 || true
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      ufw allow "${HY2_HOP_START}:${HY2_HOP_END}/udp" >/dev/null 2>&1 || true
    fi
  elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    firewall-cmd --permanent --add-port="${VLESS_PORT}/tcp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${HY2_PORT}/udp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${TUIC_PORT}/udp" >/dev/null 2>&1 || true
    firewall-cmd --permanent --add-port="${SUB_PORT}/tcp" >/dev/null 2>&1 || true
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      firewall-cmd --permanent --add-port="${HY2_HOP_START}-${HY2_HOP_END}/udp" >/dev/null 2>&1 || true
    fi
    firewall-cmd --reload >/dev/null 2>&1 || true
  fi
}

ensure_v2_defaults() {
  NODE_PREFIX="${NODE_PREFIX:-SG}"
  SERVER_IPV6="${SERVER_IPV6:-$(detect_ipv6)}"
  IPV6_NODES_ENABLE="${IPV6_NODES_ENABLE:-1}"
  HY2_UP_MBPS="${HY2_UP_MBPS:-50}"
  HY2_DOWN_MBPS="${HY2_DOWN_MBPS:-200}"
  HY2_OBFS_ENABLE="${HY2_OBFS_ENABLE:-0}"
  HY2_OBFS_PASS="${HY2_OBFS_PASS:-$(openssl rand -hex 12)}"
  WARP_ENABLE="${WARP_ENABLE:-0}"
  WARP_PRIV_KEY="${WARP_PRIV_KEY:-}"
  WARP_IPV6="${WARP_IPV6:-}"
  WARP_RESERVED="${WARP_RESERVED:-[0, 0, 0]}"
  WARP_ENDPOINT="${WARP_ENDPOINT:-162.159.192.1}"
}

save_env() {
  mkdir -p "${BASE_DIR}"
  cat > "${ENV_FILE}" <<EOF
SERVER_IP="${SERVER_IP}"
SERVER_IPV6="${SERVER_IPV6}"
NODE_PREFIX="${NODE_PREFIX}"
IPV6_NODES_ENABLE="${IPV6_NODES_ENABLE}"
UUID="${UUID}"
VLESS_PORT="${VLESS_PORT}"
REALITY_SNI="${REALITY_SNI}"
PRIVATE_KEY="${PRIVATE_KEY}"
PUBLIC_KEY="${PUBLIC_KEY}"
SHORT_ID="${SHORT_ID}"
HY2_PORT="${HY2_PORT}"
HY2_PASS="${HY2_PASS}"
HY2_UP_MBPS="${HY2_UP_MBPS}"
HY2_DOWN_MBPS="${HY2_DOWN_MBPS}"
HY2_OBFS_ENABLE="${HY2_OBFS_ENABLE}"
HY2_OBFS_PASS="${HY2_OBFS_PASS}"
HY2_HOP_ENABLE="${HY2_HOP_ENABLE}"
HY2_HOP_START="${HY2_HOP_START}"
HY2_HOP_END="${HY2_HOP_END}"
TUIC_PORT="${TUIC_PORT}"
TUIC_PASS="${TUIC_PASS}"
SELF_SNI="${SELF_SNI}"
SUB_PORT="${SUB_PORT}"
SUB_TOKEN="${SUB_TOKEN}"
WARP_ENABLE="${WARP_ENABLE}"
WARP_PRIV_KEY="${WARP_PRIV_KEY}"
WARP_IPV6="${WARP_IPV6}"
WARP_RESERVED="${WARP_RESERVED}"
WARP_ENDPOINT="${WARP_ENDPOINT}"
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
import http.server, os, sys

PORT = int(sys.argv[1])
TOKEN = sys.argv[2]
BASE = "/etc/vps-proxy"

class SubHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?", 1)[0].rstrip("/")
        ua = (self.headers.get("User-Agent") or "").lower()
        target = None
        ctype = "text/plain; charset=utf-8"
        if path == f"/{TOKEN}/clash.yaml":
            target = os.path.join(BASE, "clash.yaml")
            ctype = "text/yaml; charset=utf-8"
        elif path == f"/{TOKEN}/sub.txt":
            target = os.path.join(BASE, "sub.txt")
        elif path == f"/{TOKEN}":
            if any(k in ua for k in ("clash", "mihomo", "verge", "stash")):
                target = os.path.join(BASE, "clash.yaml")
                ctype = "text/yaml; charset=utf-8"
            else:
                target = os.path.join(BASE, "sub.txt")
        if not target or not os.path.isfile(target):
            self.send_response(404)
            self.end_headers()
            return
        with open(target, "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Profile-Update-Interval", "24")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, format, *args):
        pass

if __name__ == "__main__":
    http.server.ThreadingHTTPServer(("0.0.0.0", PORT), SubHandler).serve_forever()
PYEOF
  chmod 755 "${SUB_PY}"
}

render_configs() {
  # 1. 构建 Hysteria2 可选 Salamander 混淆段
  local hy2_obfs_json=""
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    hy2_obfs_json="\"obfs\": { \"type\": \"salamander\", \"password\": \"${HY2_OBFS_PASS}\" },"
  fi

  # 2. 构建可选原生 WARP WireGuard Endpoint 与分流规则（专治低价美国 VPS 脏 IP 解锁 AI/流媒体）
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
    warp_route_rule='{ "domain_suffix": ["openai.com", "chatgpt.com", "oaistatic.com", "oaiusercontent.com", "anthropic.com", "claude.ai", "gemini.google.com", "generativelanguage.googleapis.com", "aistudio.google.com", "netflix.com", "nflxvideo.net", "ip.sb"], "action": "route", "outbound": "warp-out" },'
  fi

  # 3. 生成 sing-box 1.12+ 服务端配置
  cat > "${CONFIG_FILE}" <<EOF
{
  "log": { "level": "warn", "timestamp": true },
  "dns": {
    "servers": [
      { "tag": "dns-local", "type": "local" }
    ]
  },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-reality",
      "listen": "::",
      "listen_port": ${VLESS_PORT},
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
      "ignore_client_bandwidth": false,
      ${hy2_obfs_json}
      "masquerade": "https://${SELF_SNI}",
      "tls": {
        "enabled": true,
        "alpn": ["h3"],
        "certificate_path": "${CERT_FILE}",
        "key_path": "${KEY_FILE}"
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
        "certificate_path": "${CERT_FILE}",
        "key_path": "${KEY_FILE}"
      }
    }
  ],
${warp_endpoints_json}
  "outbounds": [{ "type": "direct", "tag": "direct" }],
  "route": {
    "rules": [
      { "action": "sniff" },
      ${warp_route_rule}
      { "action": "resolve", "server": "dns-local", "strategy": "prefer_ipv4" }
    ],
    "final": "direct"
  }
}
EOF
  "${BIN_PATH}" check -c "${CONFIG_FILE}"

  # 4. 节点命名与参数拼接
  local p="${NODE_PREFIX}"
  local n_vless="${p}-Reality-日常稳定"
  local n_hy2="${p}-Hy2-视频极速"
  local n_tuic="${p}-TUIC-秒开备用"
  local n_vless_v6="${p}-Reality-IPv6晚高峰"
  local n_hy2_v6="${p}-Hy2-IPv6极速"

  local mport_q="" obfs_q=""
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    mport_q="&mport=${HY2_HOP_START}-${HY2_HOP_END}"
  fi
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    obfs_q="&obfs=salamander&obfs-password=${HY2_OBFS_PASS}"
  fi
  local bw_q="&upmbps=${HY2_UP_MBPS}&downmbps=${HY2_DOWN_MBPS}"

  # 5. 生成 Shadowrocket 节点链接与 Base64 聚合订阅
  cat > "${LINKS_FILE}" <<EOF
vless://${UUID}@${SERVER_IP}:${VLESS_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#$(urlencode "${n_vless}")
hysteria2://${HY2_PASS}@${SERVER_IP}:${HY2_PORT}?insecure=1&sni=${SELF_SNI}${mport_q}${bw_q}${obfs_q}#$(urlencode "${n_hy2}")
tuic://${UUID}:${TUIC_PASS}@${SERVER_IP}:${TUIC_PORT}?congestion_control=bbr&alpn=h3&sni=${SELF_SNI}&udp_relay_mode=native&allow_insecure=1#$(urlencode "${n_tuic}")
EOF

  local has_v6="0"
  if [[ "${IPV6_NODES_ENABLE}" == "1" && -n "${SERVER_IPV6}" ]]; then
    has_v6="1"
    cat >> "${LINKS_FILE}" <<EOF
vless://${UUID}@[${SERVER_IPV6}]:${VLESS_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#$(urlencode "${n_vless_v6}")
hysteria2://${HY2_PASS}@[${SERVER_IPV6}]:${HY2_PORT}?insecure=1&sni=${SELF_SNI}${mport_q}${bw_q}${obfs_q}#$(urlencode "${n_hy2_v6}")
EOF
  fi
  base64 -w 0 "${LINKS_FILE}" > "${SUB_FILE}" 2>/dev/null || base64 "${LINKS_FILE}" | tr -d '\n' > "${SUB_FILE}"

  # 6. 生成 Clash Verge Rev / Mihomo YAML（带 Brutal 带宽 + 可选混淆 + 可选 IPv6 晚高峰节点）
  cat > "${CLASH_FILE}" <<EOF
mixed-port: 7897
allow-lan: false
mode: rule
log-level: info
ipv6: true
unified-delay: true
tcp-concurrent: true

dns:
  enable: true
  listen: 0.0.0.0:1053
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
  nameserver-policy:
    "geosite:cn,private": [https://223.5.5.5/dns-query, https://doh.pub/dns-query]
  nameserver: [https://1.1.1.1/dns-query, https://8.8.8.8/dns-query]

proxies:
  - name: ${n_vless}
    type: vless
    server: ${SERVER_IP}
    port: ${VLESS_PORT}
    uuid: ${UUID}
    network: tcp
    udp: true
    tls: true
    flow: xtls-rprx-vision
    servername: ${REALITY_SNI}
    reality-opts:
      public-key: ${PUBLIC_KEY}
      short-id: ${SHORT_ID}
    client-fingerprint: chrome

  - name: ${n_hy2}
    type: hysteria2
    server: ${SERVER_IP}
    port: ${HY2_PORT}
EOF
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    echo "    ports: ${HY2_HOP_START}-${HY2_HOP_END}" >> "${CLASH_FILE}"
  fi
  cat >> "${CLASH_FILE}" <<EOF
    up: "${HY2_UP_MBPS} Mbps"
    down: "${HY2_DOWN_MBPS} Mbps"
    password: ${HY2_PASS}
EOF
  if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
    echo "    obfs: salamander" >> "${CLASH_FILE}"
    echo "    obfs-password: ${HY2_OBFS_PASS}" >> "${CLASH_FILE}"
  fi
  cat >> "${CLASH_FILE}" <<EOF
    sni: ${SELF_SNI}
    skip-cert-verify: true
    alpn: [h3]

  - name: ${n_tuic}
    type: tuic
    server: ${SERVER_IP}
    port: ${TUIC_PORT}
    uuid: ${UUID}
    password: ${TUIC_PASS}
    alpn: [h3]
    reduce-rtt: true
    udp-relay-mode: native
    congestion-controller: bbr
    sni: ${SELF_SNI}
    skip-cert-verify: true
EOF

  local all_names="${n_vless}, ${n_hy2}, ${n_tuic}"
  if [[ "${has_v6}" == "1" ]]; then
    all_names="${all_names}, ${n_vless_v6}, ${n_hy2_v6}"
    cat >> "${CLASH_FILE}" <<EOF

  - name: ${n_vless_v6}
    type: vless
    server: "${SERVER_IPV6}"
    port: ${VLESS_PORT}
    uuid: ${UUID}
    network: tcp
    udp: true
    tls: true
    flow: xtls-rprx-vision
    servername: ${REALITY_SNI}
    reality-opts:
      public-key: ${PUBLIC_KEY}
      short-id: ${SHORT_ID}
    client-fingerprint: chrome

  - name: ${n_hy2_v6}
    type: hysteria2
    server: "${SERVER_IPV6}"
    port: ${HY2_PORT}
EOF
    if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
      echo "    ports: ${HY2_HOP_START}-${HY2_HOP_END}" >> "${CLASH_FILE}"
    fi
    cat >> "${CLASH_FILE}" <<EOF
    up: "${HY2_UP_MBPS} Mbps"
    down: "${HY2_DOWN_MBPS} Mbps"
    password: ${HY2_PASS}
EOF
    if [[ "${HY2_OBFS_ENABLE}" == "1" ]]; then
      echo "    obfs: salamander" >> "${CLASH_FILE}"
      echo "    obfs-password: ${HY2_OBFS_PASS}" >> "${CLASH_FILE}"
    fi
    cat >> "${CLASH_FILE}" <<EOF
    sni: ${SELF_SNI}
    skip-cert-verify: true
    alpn: [h3]
EOF
  fi

  cat >> "${CLASH_FILE}" <<EOF

proxy-groups:
  - name: 🚀 节点选择
    type: select
    proxies: [⚡ 自动测速, ${all_names}, DIRECT]
  - name: ⚡ 自动测速
    type: url-test
    url: http://www.gstatic.com/generate_204
    interval: 300
    tolerance: 50
    proxies: [${all_names}]

rules:
  - GEOIP,LAN,DIRECT,no-resolve
  - GEOIP,CN,DIRECT,no-resolve
  - MATCH,🚀 节点选择
EOF
}

setup_systemd() {
  write_sub_server
  cat > "${SERVICE_PATH}" <<EOF
[Unit]
Description=VPS sing-box Service
After=network-online.target nss-lookup.target
Wants=network-online.target

[Service]
Type=simple
ExecStartPre=${CLI_PATH} --apply-hop
ExecStart=${BIN_PATH} run -c ${CONFIG_FILE}
Restart=on-failure
RestartSec=3s
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF

  cat > "${SUB_SERVICE_PATH}" <<EOF
[Unit]
Description=VPS Subscription HTTP Server
After=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 ${SUB_PY} ${SUB_PORT} ${SUB_TOKEN}
Restart=on-failure
RestartSec=3s

[Install]
WantedBy=multi-user.target
EOF

  systemctl daemon-reload
  systemctl enable "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" >/dev/null 2>&1
  systemctl restart "${SERVICE_NAME}" "${SUB_SERVICE_NAME}"
  sleep 1
  systemctl is-active --quiet "${SERVICE_NAME}" || { err "sing-box 启动失败，请运行 journalctl -u ${SERVICE_NAME} -n 20"; exit 1; }
  systemctl is-active --quiet "${SUB_SERVICE_NAME}" || warn "订阅服务未启动，请检查 journalctl -u ${SUB_SERVICE_NAME} -n 10"
}

show_nodes() {
  load_env || return 1
  local sub_auto="http://${SERVER_IP}:${SUB_PORT}/${SUB_TOKEN}"
  local sub_clash="${sub_auto}/clash.yaml"
  local sub_sr="${sub_auto}/sub.txt"
  local sr_qr="sub://$(printf '%s' "${sub_sr}" | base64 -w 0 2>/dev/null || printf '%s' "${sub_sr}" | base64 | tr -d '\n')#${NODE_PREFIX}-VPS"

  echo ""
  echo -e "${CYAN}==================== 多设备一键聚合订阅 (v2) ====================${NC}"
  echo -e "${GREEN}★ 通用聚合订阅（Windows/Mac Clash & iPhone 小火箭全用这 1 个）:${NC}"
  echo -e "  ${YELLOW}${sub_auto}${NC}"
  echo -e "  Clash 专用: ${sub_clash}"
  echo -e "  小火箭专用: ${sub_sr}"
  echo ""
  echo -e "${CYAN}------------------------ 节点与提速参数 ------------------------${NC}"
  echo -e "地区前缀 / IPv4 : ${GREEN}${NODE_PREFIX}${NC} / ${GREEN}${SERVER_IP}${NC}"
  if [[ "${IPV6_NODES_ENABLE}" == "1" && -n "${SERVER_IPV6}" ]]; then
    echo -e "IPv6 晚高峰通道 : ${GREEN}已开启${NC} (${SERVER_IPV6})"
  else
    echo -e "IPv6 晚高峰通道 : 未启用"
  fi
  echo -e "1) ${NODE_PREFIX}-Reality-日常稳定 : TCP ${GREEN}${VLESS_PORT}${NC} (SNI: ${REALITY_SNI})"
  echo -e "2) ${NODE_PREFIX}-Hy2-视频极速     : UDP ${GREEN}${HY2_PORT}${NC} | Brutal ${GREEN}${HY2_UP_MBPS}/${HY2_DOWN_MBPS} Mbps${NC} | 跳跃:${HY2_HOP_ENABLE}(${HY2_HOP_START}-${HY2_HOP_END}) | 混淆:${HY2_OBFS_ENABLE}"
  echo -e "3) ${NODE_PREFIX}-TUIC-秒开备用    : UDP ${GREEN}${TUIC_PORT}${NC} (BBR / 0-RTT)"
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

do_install() {
  install_deps
  install_sing_box
  tune_bbr

  SERVER_IP="$(detect_ipv4)"
  [[ -n "${SERVER_IP}" ]] || { err "自动获取公网 IPv4 失败"; exit 1; }
  SERVER_IPV6="$(detect_ipv6)"

  NODE_PREFIX="SG"
  IPV6_NODES_ENABLE="1"
  VLESS_PORT="$(pick_free_port 443)"
  HY2_PORT="$(pick_free_port 34443)"
  TUIC_PORT="$(pick_free_port 44443)"
  SUB_PORT="$(pick_free_port 38443)"
  SUB_TOKEN="$(openssl rand -hex 16)"
  REALITY_SNI="www.apple.com"
  SELF_SNI="www.bing.com"
  HY2_UP_MBPS="50"
  HY2_DOWN_MBPS="200"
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

  UUID="$("${BIN_PATH}" generate uuid)"
  local kp
  kp="$("${BIN_PATH}" generate reality-keypair)"
  PRIVATE_KEY="$(echo "${kp}" | awk '/PrivateKey:/ {print $2}')"
  PUBLIC_KEY="$(echo "${kp}" | awk '/PublicKey:/ {print $2}')"
  SHORT_ID="$(openssl rand -hex 8)"
  HY2_PASS="$(openssl rand -hex 16)"
  TUIC_PASS="$(openssl rand -hex 16)"

  mkdir -p "${BASE_DIR}"
  openssl req -x509 -nodes -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -keyout "${KEY_FILE}" -out "${CERT_FILE}" -days 3650 -subj "/CN=${SELF_SNI}" >/dev/null 2>&1
  chmod 600 "${KEY_FILE}"

  save_env
  render_configs
  apply_hop
  open_firewall
  setup_systemd

  info "v2 全自动部署完成！以后随时输入 ${GREEN}vps${NC} 打开管理面板。"
  show_nodes
}

do_upgrade() {
  load_env || { do_install; return 0; }
  info "检测到已有部署，执行无损升级至 v2（保留原有端口、密钥与聚合订阅链接）..."
  tune_bbr
  if [[ -z "${SERVER_IPV6}" ]]; then
    SERVER_IPV6="$(detect_ipv6)"
  fi
  save_env
  render_configs
  apply_hop
  open_firewall
  setup_systemd
  info "无损升级完成！已激活 Hysteria2 Brutal (${HY2_UP_MBPS}/${HY2_DOWN_MBPS} Mbps) 与双栈 IPv6 通道。"
  info "请直接到 Windows / Mac / iPhone 客户端点击「更新订阅」，无需重新扫码！"
  show_nodes
}

do_warp_manage() {
  load_env || return 1
  echo ""
  echo -e "${CYAN}--- WARP 原生分流解锁（仅将 AI / Netflix 流量经 WARP 出口，不改系统路由）---${NC}"
  echo -e "当前状态: $( [[ "${WARP_ENABLE}" == "1" ]] && echo -e "${GREEN}已开启${NC}" || echo -e "${YELLOW}已关闭${NC}" )"
  echo "1. 自动注册免费 Cloudflare WARP 账号并开启解锁"
  echo "2. 手动填写已有 WARP WireGuard 密钥并开启"
  echo "3. 关闭 WARP 分流（恢复原生直出）"
  echo "0. 返回"
  read -r -p "请选择 [0-3]: " wc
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
      save_env; render_configs; systemctl restart "${SERVICE_NAME}"
      info "WARP 原生解锁已开启（IPv6: ${WARP_IPV6}, Reserved: ${WARP_RESERVED}）"
      ;;
    2)
      read -r -p "WARP PrivateKey: " WARP_PRIV_KEY
      read -r -p "WARP 内网 IPv6 (如 2606:4700:...): " WARP_IPV6
      read -r -p "WARP Reserved 数组 (如 [12, 34, 56]) [[0, 0, 0]]: " v && WARP_RESERVED="${v:-[0, 0, 0]}"
      read -r -p "WARP Endpoint IP [${WARP_ENDPOINT}]: " v && WARP_ENDPOINT="${v:-${WARP_ENDPOINT}}"
      WARP_ENABLE="1"
      save_env; render_configs; systemctl restart "${SERVICE_NAME}"
      info "WARP 原生解锁已开启"
      ;;
    3)
      WARP_ENABLE="0"
      save_env; render_configs; systemctl restart "${SERVICE_NAME}"
      info "已关闭 WARP 分流，恢复原生直出"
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
  echo -e "\n订阅服务状态: ${sst} (端口: ${SUB_PORT})"
  echo "1. 开启订阅服务"
  echo "2. 临时关闭订阅服务（设备导入完后可关，更隐蔽）"
  echo "3. 重置订阅 Token 链接（旧链接立刻失效）"
  echo "0. 返回"
  read -r -p "请选择 [0-3]: " sc
  case "${sc}" in
    1) systemctl enable --now "${SUB_SERVICE_NAME}" >/dev/null 2>&1 && info "订阅服务已开启" ;;
    2) systemctl disable --now "${SUB_SERVICE_NAME}" >/dev/null 2>&1 && info "订阅服务已关闭（不影响节点正常使用）" ;;
    3) SUB_TOKEN="$(openssl rand -hex 16)"; save_env; setup_systemd; info "订阅链接已重置"; show_nodes ;;
    *) ;;
  esac
}

do_modify() {
  load_env || return 1
  echo ""
  echo "当前: 地区=${NODE_PREFIX} | IPv6通道=${IPV6_NODES_ENABLE} | VLESS=${VLESS_PORT}(${REALITY_SNI}) | Hy2=${HY2_PORT}(Brutal ${HY2_UP_MBPS}/${HY2_DOWN_MBPS}M, 跳跃=${HY2_HOP_ENABLE}, 混淆=${HY2_OBFS_ENABLE}) | TUIC=${TUIC_PORT}"
  read -r -p "节点地区前缀 (如 SG / US) [${NODE_PREFIX}]: " v && NODE_PREFIX="${v:-${NODE_PREFIX}}"
  read -r -p "启用 IPv6 晚高峰专属节点 (1开/0关) [${IPV6_NODES_ENABLE}]: " v && IPV6_NODES_ENABLE="${v:-${IPV6_NODES_ENABLE}}"
  read -r -p "Hy2 客户端上行 Brutal 带宽 Mbps [${HY2_UP_MBPS}]: " v && HY2_UP_MBPS="${v:-${HY2_UP_MBPS}}"
  read -r -p "Hy2 客户端下行 Brutal 带宽 Mbps [${HY2_DOWN_MBPS}]: " v && HY2_DOWN_MBPS="${v:-${HY2_DOWN_MBPS}}"
  read -r -p "Hy2 Salamander 混淆 (1开/0关，运营商严控UDP时开) [${HY2_OBFS_ENABLE}]: " v && HY2_OBFS_ENABLE="${v:-${HY2_OBFS_ENABLE}}"
  read -r -p "Hy2 端口跳跃 (1开/0关) [${HY2_HOP_ENABLE}]: " v && HY2_HOP_ENABLE="${v:-${HY2_HOP_ENABLE}}"
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    read -r -p "跳跃起始端口 [${HY2_HOP_START}]: " v && HY2_HOP_START="${v:-${HY2_HOP_START}}"
    read -r -p "跳跃结束端口 [${HY2_HOP_END}]: " v && HY2_HOP_END="${v:-${HY2_HOP_END}}"
  fi
  read -r -p "VLESS 端口 [${VLESS_PORT}]: " v && VLESS_PORT="${v:-${VLESS_PORT}}"
  read -r -p "Reality SNI [${REALITY_SNI}]: " v && REALITY_SNI="${v:-${REALITY_SNI}}"
  read -r -p "Hy2 UDP 主端口 [${HY2_PORT}]: " v && HY2_PORT="${v:-${HY2_PORT}}"
  read -r -p "TUIC UDP 端口 [${TUIC_PORT}]: " v && TUIC_PORT="${v:-${TUIC_PORT}}"
  save_env; render_configs; apply_hop; open_firewall; setup_systemd
  info "已更新！所有设备点一下「更新订阅」即可自动同步"; show_nodes
}

do_uninstall() {
  read -r -p "确认彻底卸载 vps 节点、订阅服务与配置？[y/N]: " ans
  [[ "${ans,,}" == "y" ]] || return 0
  systemctl stop "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" 2>/dev/null || true
  systemctl disable "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" 2>/dev/null || true
  rm -f "${SERVICE_PATH}" "${SUB_SERVICE_PATH}" "${BIN_PATH}" "${CLI_PATH}" "${SYSCTL_PATH}"
  clear_hop
  rm -rf "${BASE_DIR}"
  systemctl daemon-reload
  info "卸载完成"
}

show_menu() {
  while true; do
    local st="${RED}未运行${NC}" sst="${RED}已关闭${NC}"
    if systemctl is-active --quiet "${SERVICE_NAME}" 2>/dev/null; then st="${GREEN}运行中${NC}"; fi
    if systemctl is-active --quiet "${SUB_SERVICE_NAME}" 2>/dev/null; then sst="${GREEN}运行中${NC}"; fi
    echo ""
    echo -e "${CYAN}========= VPS 极简节点管理 v2 (快捷命令: vps) =========${NC}"
    echo -e "节点内核: ${st}   |   聚合订阅服务: ${sst}"
    echo "1. 全新一键安装 / 重置（3 协议 + Brutal + IPv6 + 聚合订阅）"
    echo "2. 查看聚合订阅链接 & 小火箭扫码二维码"
    echo "3. 查看单节点链接 / 打印 Clash YAML"
    echo "4. 订阅服务开关 / 重置私密订阅链接"
    echo "5. 性能与参数调优（Brutal 带宽 / 混淆 / IPv6 / 地区 / 端口）"
    echo "6. WARP 原生解锁管理（廉价美机解锁 GPT / Gemini / Netflix）"
    echo "7. 更新 sing-box 官方最新内核"
    echo "8. 查看运行状态与日志 / 重启服务"
    echo "9. 彻底卸载"
    echo "0. 退出"
    echo -e "${CYAN}=======================================================${NC}"
    read -r -p "请输入数字 [0-9]: " c
    case "${c}" in
      1) do_install ;;
      2) show_nodes ;;
      3) if [[ -f "${LINKS_FILE}" ]]; then echo "--- 单节点链接 ---"; cat "${LINKS_FILE}"; echo ""; echo "--- Clash YAML ---"; cat "${CLASH_FILE}"; else err "请先执行安装"; fi ;;
      4) do_sub_manage ;;
      5) do_modify ;;
      6) do_warp_manage ;;
      7) install_sing_box; if [[ -f "${CONFIG_FILE}" ]]; then "${BIN_PATH}" check -c "${CONFIG_FILE}" && systemctl restart "${SERVICE_NAME}" && info "内核更新并重启成功"; fi ;;
      8) systemctl status "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" --no-pager -l || true; read -r -p "是否重启服务？[y/N]: " rr; if [[ "${rr,,}" == "y" ]]; then systemctl restart "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" && info "已重启"; fi ;;
      9) do_uninstall; exit 0 ;;
      0) exit 0 ;;
      *) warn "请输入 0-9" ;;
    esac
  done
}

require_root
case "${1:-}" in
  --apply-hop)
    if [[ -f "${ENV_FILE}" ]]; then
      # shellcheck disable=SC1090
      source "${ENV_FILE}"
      apply_hop
    fi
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
