#!/usr/bin/env bash
# ==============================================================================
# VPS 极简节点管理脚本 (快捷命令: vps)
# 官方 SagerNet/sing-box 单核 + 内置多设备一键聚合订阅服务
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

save_env() {
  mkdir -p "${BASE_DIR}"
  cat > "${ENV_FILE}" <<EOF
SERVER_IP="${SERVER_IP}"
UUID="${UUID}"
VLESS_PORT="${VLESS_PORT}"
REALITY_SNI="${REALITY_SNI}"
PRIVATE_KEY="${PRIVATE_KEY}"
PUBLIC_KEY="${PUBLIC_KEY}"
SHORT_ID="${SHORT_ID}"
HY2_PORT="${HY2_PORT}"
HY2_PASS="${HY2_PASS}"
HY2_HOP_ENABLE="${HY2_HOP_ENABLE}"
HY2_HOP_START="${HY2_HOP_START}"
HY2_HOP_END="${HY2_HOP_END}"
TUIC_PORT="${TUIC_PORT}"
TUIC_PASS="${TUIC_PASS}"
SELF_SNI="${SELF_SNI}"
SUB_PORT="${SUB_PORT}"
SUB_TOKEN="${SUB_TOKEN}"
EOF
  chmod 600 "${ENV_FILE}"
}

load_env() {
  [[ -f "${ENV_FILE}" ]] || { err "尚未安装，请先选择 1 执行一键安装"; return 1; }
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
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
  cat > "${CONFIG_FILE}" <<EOF
{
  "log": { "level": "warn", "timestamp": true },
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
  "outbounds": [{ "type": "direct", "tag": "direct" }],
  "route": { "rules": [{ "action": "sniff" }], "final": "direct" }
}
EOF
  "${BIN_PATH}" check -c "${CONFIG_FILE}"

  local n_vless="SG-Reality-日常稳定"
  local n_hy2="SG-Hy2-视频极速"
  local n_tuic="SG-TUIC-秒开备用"
  local mport_q=""
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    mport_q="&mport=${HY2_HOP_START}-${HY2_HOP_END}"
  fi

  cat > "${LINKS_FILE}" <<EOF
vless://${UUID}@${SERVER_IP}:${VLESS_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SNI}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#$(urlencode "${n_vless}")
hysteria2://${HY2_PASS}@${SERVER_IP}:${HY2_PORT}?insecure=1&sni=${SELF_SNI}${mport_q}#$(urlencode "${n_hy2}")
tuic://${UUID}:${TUIC_PASS}@${SERVER_IP}:${TUIC_PORT}?congestion_control=bbr&alpn=h3&sni=${SELF_SNI}&udp_relay_mode=native&allow_insecure=1#$(urlencode "${n_tuic}")
EOF
  base64 -w 0 "${LINKS_FILE}" > "${SUB_FILE}" 2>/dev/null || base64 "${LINKS_FILE}" | tr -d '\n' > "${SUB_FILE}"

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
    password: ${HY2_PASS}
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

proxy-groups:
  - name: 🚀 节点选择
    type: select
    proxies: [⚡ 自动测速, ${n_vless}, ${n_hy2}, ${n_tuic}, DIRECT]
  - name: ⚡ 自动测速
    type: url-test
    url: http://www.gstatic.com/generate_204
    interval: 300
    tolerance: 50
    proxies: [${n_vless}, ${n_hy2}, ${n_tuic}]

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
  local sr_qr="sub://$(printf '%s' "${sub_sr}" | base64 -w 0 2>/dev/null || printf '%s' "${sub_sr}" | base64 | tr -d '\n')#SG-VPS"

  echo ""
  echo -e "${CYAN}==================== 多设备一键聚合订阅 ====================${NC}"
  echo -e "${GREEN}★ 通用聚合订阅（Windows/Mac Clash & iPhone 小火箭全用这 1 个）:${NC}"
  echo -e "  ${YELLOW}${sub_auto}${NC}"
  echo ""
  echo -e "  Clash Verge Rev 专用链接: ${sub_clash}"
  echo -e "  Shadowrocket    专用链接: ${sub_sr}"
  echo ""
  echo -e "${CYAN}---------------------- 端口与节点明细 ----------------------${NC}"
  echo -e "1) SG-Reality-日常稳定 : TCP ${GREEN}${VLESS_PORT}${NC} (SNI: ${REALITY_SNI})"
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    echo -e "2) SG-Hy2-视频极速     : UDP ${GREEN}${HY2_PORT}${NC} (端口跳跃: ${HY2_HOP_START}-${HY2_HOP_END})"
  else
    echo -e "2) SG-Hy2-视频极速     : UDP ${GREEN}${HY2_PORT}${NC}"
  fi
  echo -e "3) SG-TUIC-秒开备用    : UDP ${GREEN}${TUIC_PORT}${NC} (BBR / 0-RTT)"
  echo -e "4) 聚合订阅服务端口    : TCP ${GREEN}${SUB_PORT}${NC}"
  echo -e "${YELLOW}※ 若云端有安全组(如甲骨文)，请确保上述端口已放行${NC}"
  echo ""
  if command -v qrencode >/dev/null 2>&1; then
    echo -e "${CYAN}>>> iPhone 小火箭「扫码一键导入全部 3 个节点（聚合订阅）」<<<${NC}"
    qrencode -t ANSIUTF8 "${sr_qr}"
  fi
}

do_install() {
  install_deps
  install_sing_box
  tune_bbr

  SERVER_IP="$(curl -4 -fsSL --max-time 6 https://api.ipify.org 2>/dev/null || curl -4 -fsSL --max-time 6 https://ifconfig.me 2>/dev/null || true)"
  [[ -n "${SERVER_IP}" ]] || { err "自动获取公网 IP 失败"; exit 1; }

  VLESS_PORT="$(pick_free_port 443)"
  HY2_PORT="$(pick_free_port 34443)"
  TUIC_PORT="$(pick_free_port 44443)"
  SUB_PORT="$(pick_free_port 38443)"
  SUB_TOKEN="$(openssl rand -hex 16)"
  REALITY_SNI="www.apple.com"
  SELF_SNI="www.bing.com"
  HY2_HOP_ENABLE="1"
  HY2_HOP_START="20000"
  HY2_HOP_END="29999"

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

  info "全自动部署完成！以后随时输入 ${GREEN}vps${NC} 打开管理面板。"
  show_nodes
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
  echo "当前: VLESS=TCP ${VLESS_PORT}(${REALITY_SNI}) | Hy2=UDP ${HY2_PORT}(跳跃=${HY2_HOP_ENABLE}:${HY2_HOP_START}-${HY2_HOP_END}) | TUIC=UDP ${TUIC_PORT} | 订阅=TCP ${SUB_PORT}"
  read -r -p "VLESS 端口 [${VLESS_PORT}]: " v && VLESS_PORT="${v:-${VLESS_PORT}}"
  read -r -p "Reality SNI [${REALITY_SNI}]: " v && REALITY_SNI="${v:-${REALITY_SNI}}"
  read -r -p "Hy2 UDP 端口 [${HY2_PORT}]: " v && HY2_PORT="${v:-${HY2_PORT}}"
  read -r -p "Hy2 端口跳跃 (1开/0关) [${HY2_HOP_ENABLE}]: " v && HY2_HOP_ENABLE="${v:-${HY2_HOP_ENABLE}}"
  if [[ "${HY2_HOP_ENABLE}" == "1" ]]; then
    read -r -p "跳跃起始端口 [${HY2_HOP_START}]: " v && HY2_HOP_START="${v:-${HY2_HOP_START}}"
    read -r -p "跳跃结束端口 [${HY2_HOP_END}]: " v && HY2_HOP_END="${v:-${HY2_HOP_END}}"
  fi
  read -r -p "TUIC UDP 端口 [${TUIC_PORT}]: " v && TUIC_PORT="${v:-${TUIC_PORT}}"
  read -r -p "订阅 HTTP 端口 [${SUB_PORT}]: " v && SUB_PORT="${v:-${SUB_PORT}}"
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
    echo -e "${CYAN}========= VPS 极简节点管理 (快捷命令: vps) =========${NC}"
    echo -e "节点内核: ${st}   |   聚合订阅服务: ${sst}"
    echo "1. 一键安装 / 重置（全自动 3 协议 + BBR + 聚合订阅）"
    echo "2. 查看聚合订阅链接 & 小火箭一键扫码二维码"
    echo "3. 查看 3 条单节点链接 / 打印 Clash YAML"
    echo "4. 订阅服务开关 / 重置私密订阅链接"
    echo "5. 修改端口 / 伪装域名 / 端口跳跃"
    echo "6. 更新 sing-box 官方最新内核"
    echo "7. 查看运行状态与最近日志 / 重启服务"
    echo "8. 彻底卸载"
    echo "0. 退出"
    echo -e "${CYAN}====================================================${NC}"
    read -r -p "请输入数字 [0-8]: " c
    case "${c}" in
      1) do_install ;;
      2) show_nodes ;;
      3) if [[ -f "${LINKS_FILE}" ]]; then echo "--- 单节点链接 ---"; cat "${LINKS_FILE}"; echo ""; echo "--- Clash YAML ---"; cat "${CLASH_FILE}"; else err "请先执行安装"; fi ;;
      4) do_sub_manage ;;
      5) do_modify ;;
      6) install_sing_box; if [[ -f "${CONFIG_FILE}" ]]; then "${BIN_PATH}" check -c "${CONFIG_FILE}" && systemctl restart "${SERVICE_NAME}" && info "内核更新并重启成功"; fi ;;
      7) systemctl status "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" --no-pager -l || true; read -r -p "是否重启服务？[y/N]: " rr; if [[ "${rr,,}" == "y" ]]; then systemctl restart "${SERVICE_NAME}" "${SUB_SERVICE_NAME}" && info "已重启"; fi ;;
      8) do_uninstall; exit 0 ;;
      0) exit 0 ;;
      *) warn "请输入 0-8" ;;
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
  *)
    show_menu
    ;;
esac
